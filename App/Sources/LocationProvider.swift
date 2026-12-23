import CoreLocation
import UIKit

/// One-shot position fix: good enough to find the session in the building.
final class LocationProvider: NSObject, CLLocationManagerDelegate {

    enum LocationError: LocalizedError {
        case denied, unavailable
        var errorDescription: String? {
            switch self {
            case .denied: return String(localized: "Location is off. The app needs it once to find the khutbah where you are.")
            case .unavailable: return String(localized: "Your position could not be found. Try again in a moment.")
            }
        }
    }

    private let manager = CLLocationManager()
    /// Everyone who waits for the current search (starting to record can fall
    /// into the search of the start screen: both get the same answer).
    private var waiting: [CheckedContinuation<CLLocation, Error>] = []
    private var best: CLLocation?
    private var timeout: DispatchWorkItem?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var isDenied: Bool {
        let s = manager.authorizationStatus
        return s == .denied || s == .restricted
    }

    /// "Precise Location" is off: iOS only gives an area of a few kilometres.
    var isCoarse: Bool { manager.accuracyAuthorization == .reducedAccuracy }

    /// Asks (iOS dialog) for the exact position this one time.
    @MainActor
    func askForPrecise() async {
        guard isCoarse else { return }
        try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "FindMosque")
    }

    @MainActor
    func currentLocation() async throws -> CLLocation {
        if isDenied { throw LocationError.denied }
        return try await withCheckedThrowingContinuation { cont in
            self.waiting.append(cont)
            guard self.waiting.count == 1 else { return }
            self.best = nil
            if self.manager.authorizationStatus == .notDetermined {
                self.manager.requestWhenInUseAuthorization()
            } else {
                self.begin()
            }
        }
    }

    private func begin() {
        manager.startUpdatingLocation()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if let best = self.best { self.finish(.success(best)) } else { self.finish(.failure(LocationError.unavailable)) }
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        timeout?.cancel()
        manager.stopUpdatingLocation()
        let all = waiting
        waiting = []
        all.forEach { $0.resume(with: result) }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard !waiting.isEmpty else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: begin()
        case .denied, .restricted: finish(.failure(LocationError.denied))
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // iOS first repeats an old position; that may be the last mosque.
        for loc in locations where loc.horizontalAccuracy >= 0 && -loc.timestamp.timeIntervalSinceNow < 15 {
            if best == nil || loc.horizontalAccuracy < best!.horizontalAccuracy { best = loc }
        }
        // Accurate enough to tell buildings apart: stop early.
        if let best, best.horizontalAccuracy <= 65 { finish(.success(best)) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code == .denied { finish(.failure(LocationError.denied)) }
    }
}

/// Whether the app may use the location. The app only works with it:
/// it is how the phone finds the khutbah of the mosque it is in.
@MainActor
final class LocationGate: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationGate()
    @Published private(set) var status: CLAuthorizationStatus
    private let manager = CLLocationManager()

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
    }

    /// Screenshot runs can show the refused state (the simulator can't refuse).
    private let forcedOff = UserDefaults.standard.bool(forKey: "fakeLocationOff")

    var allowed: Bool { !forcedOff && (status == .authorizedWhenInUse || status == .authorizedAlways) }
    var undecided: Bool { !forcedOff && status == .notDetermined }
    var blocked: Bool { forcedOff || status == .denied || status == .restricted }

    /// iOS asks only once; after a no, only the Settings app can change it.
    func ask() {
        if undecided { manager.requestWhenInUseAuthorization() } else if blocked { openSettings() }
    }

    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    func refresh() { status = manager.authorizationStatus }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in self.status = s }
    }
}
