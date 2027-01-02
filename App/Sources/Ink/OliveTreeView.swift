import MetalKit
import QuartzCore
import SwiftUI

/// What moves the tree.
enum InkWind {
    /// Nobody listens: a calm breeze, as in the design.
    case calm
    /// The microphone level, 0 to 1, asked before each picture on the main thread.
    case level(() -> Float)
}

/// The start picture: prayer rug and tasbih over the branch of an old olive tree.
/// Fills its space; put it behind the page and ignore the safe area.
struct OliveTreeView: View {
    var wind: InkWind = .calm
    /// Height at the bottom for words and buttons. On short screens the picture shrinks above it.
    var textHeight: CGFloat = 240
    /// False while something covers the page.
    var moving = true

    var body: some View {
        InkTreePicture(motif: .tree, wind: wind, textHeight: textHeight, moving: moving)
    }
}

/// While waiting for the imam: only the branch, it moves with the voice.
/// As wide as the screen; its upper edge belongs `top` points (times width / 402) below the top of the screen.
struct OliveBranchView: View {
    static let top: CGFloat = CGFloat(InkTreeLayout.branchTop)

    /// The microphone level, 0 to 1 (LevelBox).
    var level: () -> Float
    var moving = true

    var body: some View {
        InkTreePicture(motif: .branch, wind: .level(level), textHeight: 0, moving: moving)
            .aspectRatio(CGFloat(402 / InkTreeLayout.branchHeight), contentMode: .fit)
    }
}

private struct InkTreePicture: View {
    let motif: InkTreeScene.Motif
    let wind: InkWind
    let textHeight: CGFloat
    let moving: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var power = InkTreePower()
    @State private var kit: InkTreeKit?
    @State private var broken = false
    @State private var visible = true

    private var night: Bool { scheme == .dark }

    var body: some View {
        ZStack {
            Color.clear
            if let kit, kit.scene.night == night {
                InkTreeSurface(kit: kit, motif: motif, wind: wind, textHeight: textHeight,
                               running: moving && visible && phase == .active && !reduceMotion,
                               still: reduceMotion, asleep: phase == .background, slow: power.saving)
                    .id(ObjectIdentifier(kit))
                    .transition(.opacity)
            } else if broken || kit != nil {   // no Metal, or day just became night
                InkTreeStill(motif: motif, night: night, textHeight: textHeight)
            }
        }
        .clipped()
        .task(id: night) { await load(night) }
        .onAppear {
            visible = true
            if motif == .tree && kit == nil {
                kit = InkTreeKit.ready(night: night)
                if kit == nil { StartPicture.shared.begins() }
            }
        }
        .onDisappear {
            visible = false
            if motif == .tree { StartPicture.shared.isThere() }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @MainActor private func load(_ night: Bool) async {
        if let kit, kit.scene.night == night { StartPicture.shared.isThere(); return }
        let motif = self.motif
        let made: InkTreeKit? = await Task.detached(priority: .userInitiated) {
            motif == .tree ? InkTreeKit.tree(night: night) : InkTreeKit(motif, night: night)
        }.value
        if Task.isCancelled { return }
        withAnimation(.easeOut(duration: 0.25)) {
            kit = made
            broken = made == nil
        }
        // It fades in over a quarter of a second, still below the paper of the start.
        guard motif == .tree else { return }
        try? await Task.sleep(for: .milliseconds(300))
        StartPicture.shared.isThere()
    }
}

/// Fewer pictures when the battery is to be saved or the phone is hot.
private final class InkTreePower: ObservableObject {
    @Published private(set) var saving = InkTreePower.now
    private var watchers: [NSObjectProtocol] = []

    private static var now: Bool {
        let p = ProcessInfo.processInfo
        return p.isLowPowerModeEnabled || p.thermalState == .serious || p.thermalState == .critical
    }

    init() {
        let names: [Notification.Name] = [.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification]
        for name in names {
            watchers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.saving = InkTreePower.now
            })
        }
    }

    deinit { watchers.forEach { NotificationCenter.default.removeObserver($0) } }
}

private struct InkTreeSurface: UIViewRepresentable {
    let kit: InkTreeKit
    let motif: InkTreeScene.Motif
    let wind: InkWind
    let textHeight: CGFloat
    let running: Bool
    let still: Bool
    let asleep: Bool
    let slow: Bool

    func makeCoordinator() -> Painter { Painter(kit: kit, motif: motif) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: kit.engine.device)
        view.colorPixelFormat = InkTreeEngine.pixels
        view.isOpaque = false
        view.backgroundColor = .clear
        (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        let painter = context.coordinator
        painter.wind = wind
        painter.textHeight = Double(textHeight)
        painter.still = still
        painter.asleep = asleep
        // The branch can move for an hour while the phone waits for the imam.
        view.preferredFramesPerSecond = slow || motif == .branch ? 30 : 60
        view.enableSetNeedsDisplay = !running
        view.isPaused = !running
        if !running { view.setNeedsDisplay() }
    }

    static func dismantleUIView(_ view: MTKView, coordinator: Painter) {
        view.isPaused = true
        view.delegate = nil
    }

    final class Painter: NSObject, MTKViewDelegate {
        /// The tree begins in a pose that looks good, and stays in it when nothing may move.
        private static let begin = 7.3

        var wind: InkWind = .calm
        var textHeight = 0.0
        var still = false
        var asleep = false
        private let kit: InkTreeKit
        private let motif: InkTreeScene.Motif
        private let voice = InkVoice(from: Painter.begin)
        private var clock = Painter.begin
        private var last: CFTimeInterval = 0

        init(kit: InkTreeKit, motif: InkTreeScene.Motif) {
            self.kit = kit
            self.motif = motif
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            if view.isPaused { view.setNeedsDisplay() }
        }

        func draw(in view: MTKView) {
            let size: CGSize = view.bounds.size
            guard !asleep, size.width > 1, size.height > 1, let drawable = view.currentDrawable else { return }
            // After a pause the wind goes on where it was.
            let now: CFTimeInterval = CACurrentMediaTime()
            if !view.isPaused { clock += min(max(now - last, 0), 0.1) }
            last = now

            var layout = InkTreeLayout.branch(width: Double(size.width))
            if motif == .tree {
                layout = InkTreeLayout.tree(width: Double(size.width), height: Double(size.height), text: textHeight)
            }
            var heard: (Double) -> Double = { InkBreeze.at($0) }
            if !still, case .level(let level) = wind {
                let voice = self.voice
                voice.hear(Double(level()), at: clock)
                heard = { voice.at($0) }
            }
            kit.draw(still ? Painter.begin : clock, layout: layout, size: size, on: drawable, drawable.texture, voice: heard)
        }
    }
}

/// The same picture as a photo, where Metal is missing.
private struct InkTreeStill: View {
    let motif: InkTreeScene.Motif
    let night: Bool
    let textHeight: CGFloat

    private var image: UIImage? {
        let name: String = (motif == .tree ? "tree-still-" : "branch-still-") + (night ? "night" : "day")
        guard let path = InkTreeFiles.url(name, "jpg")?.path else { return nil }
        return UIImage(contentsOfFile: path)
    }

    var body: some View {
        GeometryReader { space in
            if let image {
                let frame: CGRect = place(space.size)
                Image(uiImage: image)
                    .resizable()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
    }

    private func place(_ size: CGSize) -> CGRect {
        if motif == .branch { return CGRect(origin: .zero, size: size) }
        let l = InkTreeLayout.tree(width: Double(size.width), height: Double(size.height), text: Double(textHeight))
        return CGRect(x: l.left, y: -l.above * l.scale, width: 402 * l.scale, height: 874 * l.scale)
    }
}
