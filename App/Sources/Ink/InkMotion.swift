import Combine
import SwiftUI
import UIKit

/// The time for a drawing that moves. It stands still with "Reduce Motion" and
/// while the app is not in front, and moves with half the pictures when the
/// phone saves power or is hot.
struct InkClock<Content: View>: View {
    /// Pictures a second.
    var rate: Double = 20
    /// The moment shown when nothing may move.
    var still: Double = 7.3
    var runs = true
    @ViewBuilder var content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var start = Date()
    @State private var spares = InkPower.spares

    var body: some View {
        let moves = runs && !reduceMotion
        let gap = 1 / (spares ? rate / 2 : rate)
        TimelineView(.animation(minimumInterval: gap, paused: !moves || phase != .active)) { line in
            content(moves ? line.date.timeIntervalSince(start) : still)
        }
        .onReceive(InkPower.changes) { _ in spares = InkPower.spares }
    }
}

enum InkPower {
    static var spares: Bool {
        let info = ProcessInfo.processInfo
        return info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
    }

    static let changes: AnyPublisher<Notification, Never> = {
        let center = NotificationCenter.default
        return center.publisher(for: .NSProcessInfoPowerStateDidChange)
            .merge(with: center.publisher(for: ProcessInfo.thermalStateDidChangeNotification))
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }()
}

/// Remembers the last loudness, so a wave can run along a thread, and makes it soft.
final class InkLevelTrail {
    private var seen: [(time: Double, level: Double)] = []
    private var soft = 0.0

    /// `level` 0 to 1.
    func add(_ level: Double, at time: Double) {
        if let last = seen.last, time <= last.time { return }
        let wanted = InkThreadMath.clamp(level)
        soft += (wanted - soft) * (wanted > soft ? 0.45 : 0.18)
        seen.append((time, soft))
        if seen.count > 60 { seen.removeFirst(seen.count - 60) }
    }

    func level(at time: Double) -> Double {
        for s in seen.reversed() where s.time <= time { return s.level }
        return seen.first?.level ?? 0
    }
}

/// Pictures of the design, in the variant for day or night.
enum InkArt {
    static func image(_ name: String, night: Bool) -> UIImage {
        let traits = UITraitCollection(userInterfaceStyle: night ? .dark : .light)
        return UIImage(named: name, in: nil, compatibleWith: traits) ?? UIImage()
    }

    /// For a Canvas.
    static func drawn(_ name: String, _ g: GraphicsContext, night: Bool) -> GraphicsContext.ResolvedImage {
        g.resolve(Image(uiImage: image(name, night: night)))
    }
}

extension GraphicsContext {
    /// Draws in the points of the design.
    func at(_ x: Double, _ y: Double, scale: Double = 1, turn: Double = 0) -> GraphicsContext {
        var g = self
        g.translateBy(x: CGFloat(x), y: CGFloat(y))
        if turn != 0 { g.rotate(by: .radians(turn)) }
        if scale != 1 { g.scaleBy(x: CGFloat(scale), y: CGFloat(scale)) }
        return g
    }

    /// The picture with its middle at the origin.
    func middle(_ image: ResolvedImage, size: CGSize) {
        draw(image, in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
    }
}
