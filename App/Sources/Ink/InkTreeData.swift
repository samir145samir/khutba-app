import Foundation

/// What scripts/ink/tree.cjs wrote: where each stamp is on the sheet,
/// and where each leaf, bead and fringe hangs. Lengths are points of a 402 wide screen.
struct InkTreeData: Decodable {
    struct Sheet: Decodable {
        /// Width and height in pixels.
        let size: [Double]
        /// x, y, width, height in pixels; then width, height and anchor in the stamp's own units.
        let at: [String: [Double]]
    }

    struct Hanging: Decodable {
        let s: String
        /// x, y, angle, size, how wide it is seen, phase.
        let v: [Double]
    }

    struct Twig: Decodable {
        let wood: String
        let px: Double
        let py: Double
        /// How late the wind reaches it.
        let far: Double
        let phase: Double
        /// Grows from the trunk and does not follow the branch.
        let free: Bool
        let front: Bool
        /// So many leaves are only a shadow under the wood.
        let under: Int
        let leaves: [Hanging]
        let olives: [Hanging]
    }

    struct Bead: Decodable {
        /// Which bead stamp, -1: one of the two red discs.
        let s: Int
        let back: Bool
        let at: [Double]
        let from: [Double]
        let to: [Double]
    }

    struct ThreadPoint: Decodable {
        let back: Bool
        let at: [Double]
    }

    struct Scene: Decodable {
        /// Height and thickness of the branch for each x from -20.
        let line: [Double]
        let thick: [Double]
        let twigs: [Twig]
        let waitTwigs: [Twig]
        let beads: [Bead]
        let thread: [ThreadPoint]
        /// The lowest point of the tasbih and its distance from the middle of the branch.
        let low: Double
        let high: Double
        let radius: Double
        let stampRadius: Double
        /// Place along the edge, length, lean, and the spread of four hairs.
        let fringes: [[Double]]
    }

    let day: Sheet
    let night: Sheet
    let scene: Scene
}

/// The soft noise of the design. Same numbers, so the same picture.
struct InkTreeNoise {
    private let table: [Double]

    init() {
        var seed: UInt32 = 90210
        var numbers: [Double] = []
        numbers.reserveCapacity(4096)
        for _ in 0..<4096 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            numbers.append(Double(Float(Double(seed) / 4_294_967_296)))
        }
        table = numbers
    }

    func at(_ a: Double, _ b: Double) -> Double {
        let fa: Double = a.rounded(.down)
        let fb: Double = b.rounded(.down)
        let i = Int(fa)
        let j = Int(fb)
        let u: Double = InkTreeMath.smooth(a - fa)
        let v: Double = InkTreeMath.smooth(b - fb)
        let top: Double = InkTreeMath.mix(grid(i, j), grid(i + 1, j), u)
        let low: Double = InkTreeMath.mix(grid(i, j + 1), grid(i + 1, j + 1), u)
        return InkTreeMath.mix(top, low, v)
    }

    private func grid(_ i: Int, _ j: Int) -> Double { table[(i * 157 + j * 1201) & 4095] }
}

enum InkTreeMath {
    static func clamp(_ v: Double, _ low: Double = 0, _ high: Double = 1) -> Double { v < low ? low : (v > high ? high : v) }
    static func mix(_ a: Double, _ b: Double, _ f: Double) -> Double { a + (b - a) * f }
    static func smooth(_ f: Double) -> Double { f * f * (3 - 2 * f) }
}

/// The calm breeze of the start page: a voice that comes and goes, 0 to 1.
enum InkBreeze {
    static func at(_ t: Double) -> Double {
        let phrase: Double = min(1, max(0, (soft(t * 0.42) - 0.2) * 4))
        let syllable: Double = 0.35 + 0.65 * soft(t * 4)
        let mood: Double = 0.55 + 0.45 * soft(t + 40)
        return phrase * syllable * mood
    }

    private static func random(_ x: Double) -> Double {
        let s: Double = sin(x * 127.1) * 43758.5453
        return s - s.rounded(.down)
    }

    private static func soft(_ x: Double) -> Double {
        let i: Double = x.rounded(.down)
        let u: Double = InkTreeMath.smooth(x - i)
        return random(i) * (1 - u) + random(i + 1) * u
    }
}

/// Remembers the last seconds of the microphone level, because the wind needs
/// time from the trunk to the tips. One writer and one reader on the same thread.
final class InkVoice {
    private static let perSecond = 60.0
    private static let count = 512
    private var past = [Double](repeating: 0, count: InkVoice.count)
    private var last: Int
    private var now = 0.0
    /// The loudest of the last seconds: a phone far from the speaker moves the tree too.
    private var loudest = 0.25

    /// Silence before `t`.
    init(from t: Double) { last = Int(t * InkVoice.perSecond) - 1 }

    func hear(_ level: Double, at t: Double) {
        let step = Int(t * Self.perSecond)
        guard step > last else { return }
        let clean: Double = level.isFinite ? InkTreeMath.clamp(level) : 0
        let first: Int = max(last + 1, step - Self.count + 1)
        for s in first...step {
            loudest = max(0.25, clean, loudest * 0.9985)
            let goal: Double = min(1, clean * 0.85 / loudest)
            now += (goal - now) * (goal > now ? 0.22 : 0.055)
            past[s % Self.count] = now
        }
        last = step
    }

    func at(_ t: Double) -> Double {
        let p: Double = t * Self.perSecond
        let step = Int(p.rounded(.down))
        guard last >= 0, step >= 0, step > last - Self.count else { return 0 }
        let a: Double = past[min(step, last) % Self.count]
        let b: Double = past[min(step + 1, last) % Self.count]
        return InkTreeMath.mix(a, b, p - p.rounded(.down))
    }
}

/// How the picture sits in its view. The drawing is 402 points wide and grows with the screen.
struct InkTreeLayout {
    /// The rug with its fringes ends here, also in the wind.
    static let rugEnds = 596.0
    /// So much of the twigs may slide out at the top.
    static let spare = 40.0
    /// Where the picture of the lone branch begins, and how high it is.
    static let branchTop = 76.0
    static let branchHeight = 296.0

    let scale: Double
    /// Left edge of the drawing in the view: on short screens it is smaller and keeps to the right, where the trunk is.
    let left: Double
    /// So many points of the drawing are above the view.
    let above: Double
    /// Lower end of the view in the drawing.
    let ground: Double

    /// `text`: height at the bottom that belongs to words and buttons.
    static func tree(width: Double, height: Double, text: Double) -> InkTreeLayout {
        let full: Double = max(width, 1) / 402
        let room: Double = max(200, (height - text) / full)
        let above: Double = min(spare, max(0, rugEnds - room))
        let scale: Double = full * min(1, room / (rugEnds - above))
        return InkTreeLayout(scale: scale, left: width - 402 * scale, above: above, ground: height / scale + above)
    }

    static func branch(width: Double) -> InkTreeLayout {
        InkTreeLayout(scale: max(width, 1) / 402, left: 0, above: branchTop, ground: branchTop + branchHeight)
    }
}
