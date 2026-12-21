import SwiftUI
import MapKit

/// Mosques from Apple Maps plus our own "live" pins where a khutbah is being
/// translated right now. A live pin always shows, even where Apple Maps knows
/// no mosque.
struct MapScreen: View {
    @EnvironmentObject private var session: LiveSession
    @Binding var tab: AppTab

    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var mosques: [MosquePin] = []
    @State private var live: [LivePin] = []
    @State private var selected: LivePin?
    @State private var region: MKCoordinateRegion?

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                UserAnnotation()
                ForEach(mosques) { m in
                    Marker(m.name, systemImage: "moon.stars.fill", coordinate: m.coordinate)
                        .tint(Theme.gold)
                }
                ForEach(live) { spot in
                    Annotation("", coordinate: spot.coordinate, anchor: .bottom) {
                        LiveBadge(listeners: spot.listeners)
                            .onTapGesture { selected = spot }
                    }
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }
            .onMapCameraChange(frequency: .onEnd) { ctx in
                region = ctx.region
                Task { await load(ctx.region) }
            }
            .task {
                // Live pins change; refresh while the map is open.
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 30_000_000_000)
                    if let region { await loadLive(region) }
                }
            }
            .navigationTitle("Mosques")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(item: $selected) { spot in
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Circle().fill(Theme.live).frame(width: 10, height: 10)
                        Text("Live khutbah").font(.headline)
                    }
                    Text(spot.subtitle).foregroundStyle(Theme.secondary)
                    Button {
                        selected = nil
                        tab = .live
                        Task { await session.readAlong(sessionID: spot.id, place: spot.placeName) }
                    } label: {
                        Text("Read along")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(Theme.gold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding(24)
                .presentationDetents([.height(220)])
            }
        }
    }

    private func load(_ region: MKCoordinateRegion) async {
        async let a: Void = loadMosques(region)
        async let b: Void = loadLive(region)
        _ = await (a, b)
    }

    private func loadMosques(_ region: MKCoordinateRegion) async {
        // Apple's search returns the most relevant places in view; skip it
        // when zoomed out too far to be useful.
        guard region.span.latitudeDelta < 1.5 else { return }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = "mosque"
        req.resultTypes = .pointOfInterest
        req.region = region
        guard let res = try? await MKLocalSearch(request: req).start() else { return }
        var seen = Set(mosques.map(\.id))
        var merged = mosques
        for item in res.mapItems {
            let pin = MosquePin(item: item)
            if !seen.contains(pin.id) { merged.append(pin); seen.insert(pin.id) }
        }
        mosques = Array(merged.suffix(300))
    }

    private func loadLive(_ region: MKCoordinateRegion) async {
        let config = ServerConfig.current()
        guard let base = config.baseURL else { return }
        let km = max(2, min(500, region.span.latitudeDelta * 111 / 2 * 1.5))
        var comps = URLComponents(url: base.appendingPathComponent("v1/nearby"), resolvingAgainstBaseURL: false)
        comps?.queryItems = [
            URLQueryItem(name: "lat", value: String(region.center.latitude)),
            URLQueryItem(name: "lon", value: String(region.center.longitude)),
            URLQueryItem(name: "km", value: String(Int(km))),
        ]
        guard let url = comps?.url else { return }
        var req = URLRequest(url: url)
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        struct Out: Decodable { let sessions: [LivePin.Wire] }
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let out = try? JSONDecoder().decode(Out.self, from: data) else { return }
        live = out.sessions.filter(\.live).map { w in
            LivePin(wire: w, placeName: nearestMosqueName(to: CLLocationCoordinate2D(latitude: w.lat, longitude: w.lon)))
        }
    }

    private func nearestMosqueName(to c: CLLocationCoordinate2D) -> String? {
        let here = CLLocation(latitude: c.latitude, longitude: c.longitude)
        return mosques
            .map { ($0, CLLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude).distance(from: here)) }
            .filter { $0.1 < 200 }
            .min { $0.1 < $1.1 }?.0.name
    }
}

enum AppTab: Hashable { case live, map, library }

struct MosquePin: Identifiable {
    let id: String
    let name: String
    let coordinate: CLLocationCoordinate2D

    init(item: MKMapItem) {
        let c = item.placemark.coordinate
        coordinate = c
        name = item.name ?? "Mosque"
        id = "\(name)|\((c.latitude * 10_000).rounded())|\((c.longitude * 10_000).rounded())"
    }
}

struct LivePin: Identifiable {
    struct Wire: Decodable { let id: String; let lat: Double; let lon: Double; let live: Bool; let listeners: Int }
    let id: String
    let coordinate: CLLocationCoordinate2D
    let listeners: Int
    let placeName: String?

    init(wire: Wire, placeName: String?) {
        id = wire.id
        coordinate = CLLocationCoordinate2D(latitude: wire.lat, longitude: wire.lon)
        listeners = wire.listeners
        self.placeName = placeName
    }

    var subtitle: String {
        let who = listeners == 1 ? String(localized: "1 person reading") : String(localized: "\(listeners) people reading")
        return [placeName, who].compactMap { $0 }.joined(separator: " · ")
    }
}

struct LiveBadge: View {
    let listeners: Int
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(.white).frame(width: 7, height: 7).opacity(pulse ? 0.35 : 1)
            Text("LIVE").font(.caption2.weight(.heavy))
            if listeners > 0 { Text("\(listeners)").font(.caption2.weight(.semibold)) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Theme.live, in: Capsule())
        .shadow(radius: 2, y: 1)
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true } }
        .accessibilityLabel("Live khutbah, \(listeners) reading")
    }
}
