import Foundation

/// A point of a drawing, in points of the design (402 wide).
struct InkSpot: Equatable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// The same numbers in the same order every time: a drawing must not change by itself.
struct InkDice {
    private var seed: UInt32

    init(_ seed: UInt32) { self.seed = seed }

    /// 0 to 1.
    mutating func next() -> Double {
        seed = seed &* 1664525 &+ 1013904223
        return Double(seed) / 4294967296
    }
}

/// What the threads, beads and the loom are drawn from. Only numbers, no screen.
enum InkThreadMath {
    private static let table: [Double] = {
        var dice = InkDice(90210)
        return (0..<4096).map { _ in dice.next() }
    }()

    static func clamp(_ v: Double, _ low: Double = 0, _ high: Double = 1) -> Double { min(high, max(low, v)) }
    static func mix(_ a: Double, _ b: Double, _ f: Double) -> Double { a + (b - a) * f }
    static func smooth(_ f: Double) -> Double { f * f * (3 - 2 * f) }
    /// 0 before, 1 after, soft in between.
    static func ease(_ f: Double) -> Double { smooth(clamp(f)) }

    private static func value(_ i: Int, _ j: Int) -> Double { table[(i &* 157 &+ j &* 1201) & 4095] }

    /// Soft noise, 0 to 1.
    static func noise(_ a: Double, _ b: Double) -> Double {
        let fa = a.rounded(.down), fb = b.rounded(.down)
        let i = Int(fa), j = Int(fb)
        let u = smooth(a - fa), v = smooth(b - fb)
        let top = mix(value(i, j), value(i + 1, j), u)
        let bottom = mix(value(i, j + 1), value(i + 1, j + 1), u)
        return mix(top, bottom, v)
    }

    /// A calm movement for pictures that have no microphone to follow, 0 to 1.
    static func breath(_ t: Double) -> Double {
        let slow = noise(t * 0.42, 7), quick = noise(t * 3, 11)
        return clamp((slow - 0.2) * 1.6) * (0.5 + 0.5 * quick)
    }

    // MARK: The woollen thread, from y = 0 down to `length`

    /// The thread itself is never quite straight.
    static func threadRest(_ y: Double) -> Double { 0.5 * (noise(y / 40, 1) - 0.5) }

    /// Plucked by the voice: fixed at both ends.
    static func plucked(_ y: Double, length: Double, level: Double, time: Double) -> Double {
        let u = clamp(y / max(1, length))
        let swing = sin(time * 9.2) + 0.4 * sin(Double.pi * 2 * u) * sin(time * 15)
        return (0.35 + 0.9 * level) * sin(Double.pi * u) * swing
    }

    /// Nobody pulls: it hangs in waves. Made for a block of about 490 points;
    /// a longer one gets more waves, not longer ones.
    static func slack(_ y: Double, length: Double) -> Double {
        let u = y / 487
        let fromTop = ease(y / max(1, length) * 3.2)
        return 6.4 * fromTop * (sin(u * 15.5) * 0.72 + sin(u * 9.1 + 1.2) * 0.38)
    }

    static func threadWidth(_ y: Double, _ width: Double) -> Double { width * (0.92 + 0.2 * noise(y / 17, 5)) }

    /// Height of the line under the header at x (0 to `width`), from its rest.
    static func headLine(_ x: Double, width: Double, level: Double, time: Double) -> Double {
        let e = sin(Double.pi * x / max(1, width))
        let wave = level * 2.3 * sin(x * 0.047 - time * 7)
        let calm = 0.35 * sin(x * 0.02 + time * 0.8)
        return e * (wave + calm) + 0.5 * (noise(x / 23, 4) - 0.5)
    }

    /// How far each of three beads has gone along its thread, 0 to 1: one after
    /// the other there, one after the other back.
    static func listening(_ bead: Int, time: Double) -> Double {
        let u = (time / 0.62).truncatingRemainder(dividingBy: 7)
        let i = Double(bead)
        return ease(u - (2 - i)) - ease(u - 3.5 - i)
    }

    /// Where a bead of the countdown lies, 0 (left, waiting) to 1 (gone to the right).
    static func counted(_ bead: Int, left: Double, total: Int) -> Double {
        ease((Double(total) - left - Double(bead)) * 1.7)
    }

    // MARK: Curves

    /// Points along a soft curve through `p`, about `step` apart.
    static func curve(_ p: [[Double]], step: Double) -> [[Double]] {
        guard p.count > 1 else { return p }
        var out: [[Double]] = []
        for i in 0..<(p.count - 1) {
            let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
            let length = hypot(c[0] - b[0], c[1] - b[1])
            let n = max(2, Int((length / step).rounded(.up)))
            for k in 0..<n {
                let t = Double(k) / Double(n)
                var r: [Double] = []
                for m in 0..<b.count { r.append(through(a[m], b[m], c[m], d[m], t)) }
                out.append(r)
            }
        }
        out.append(p[p.count - 1])
        return out
    }

    private static func through(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ t: Double) -> Double {
        let t2 = t * t, t3 = t2 * t
        let one = (c - a) * t
        let two = (2 * a - 5 * b + 4 * c - d) * t2
        let three = (3 * b - a - 3 * c + d) * t3
        return 0.5 * (2 * b + one + two + three)
    }
}

// MARK: - The loom: a rug is woven, 33 rows, and 33 beads count along

/// Where everything lies for the room there is, in points of the design.
struct InkLoomPlan {
    static let rows = 33
    /// Length of the rug for its width.
    static let rugShape = 495.0 / 300.0
    static let branchPoints: [[Double]] = [[428, 86, 17], [372, 92, 15.5], [312, 97, 14.5], [250, 96, 13.5], [190, 97, 12],
                                     [140, 96, 11], [98, 100, 9], [70, 106, 7.4], [44, 108, 5], [18, 116, 3]]

    let rugWidth: Double
    let rugLeft: Double
    let rugTop: Double
    let threads: Int
    /// The string of beads is moved up by this and made smaller around its tassel.
    let beadsDown: Double
    let beadsScale: Double

    /// `height`: the room from the top of the screen, for a screen 402 wide.
    init(height: Double, largest: Double = 250) {
        let roomy = height >= 575
        let top: Double = height >= 452 ? 150 : 128
        let fits = (height - top - 18) / Self.rugShape
        let width = min(largest, max(90, fits))
        rugWidth = width
        rugTop = top
        rugLeft = (roomy && width > 200 ? 380 : 370) - width
        threads = 2 * Int((width / 8).rounded())
        let bottom = top + width * Self.rugShape
        beadsDown = bottom - 562.5
        beadsScale = min(1, max(0.5, (bottom - 130) / 236))
    }

    var rugHeight: Double { rugWidth * Self.rugShape }
    var rugBottom: Double { rugTop + rugHeight }
    var row: Double { rugHeight / Double(Self.rows) }

    /// x of a warp thread.
    func thread(_ i: Int) -> Double { rugLeft + 2 + (rugWidth - 4) * Double(i) / Double(threads) }

    /// Middle and thickness of the branch at x.
    static func branch(at x: Double) -> (y: Double, thick: Double) {
        var best = points[0]
        for p in points where abs(p[0] - x) < abs(best[0] - x) { best = p }
        return (best[1], best[2])
    }

    private static let points = InkThreadMath.curve(branchPoints, step: 1)
}

/// The weft right now: how many rows are beaten in, and where the shuttle is.
struct InkWeft {
    let done: Int
    /// 0 to 1 within the row that is being woven.
    let part: Double
    let fromLeft: Bool
    /// How far the shuttle is, 0 to 1.
    let shuttle: Double
    /// The row is beaten against the others, 0 to 1.
    let beat: Double

    /// `progress` 0 to 1.
    init(progress: Double) {
        let p = InkThreadMath.clamp(progress) * Double(InkLoomPlan.rows)
        let whole = min(InkLoomPlan.rows, Int(p))
        done = whole
        part = whole >= InkLoomPlan.rows ? 0 : p - Double(whole)
        fromLeft = whole % 2 == 0
        shuttle = InkThreadMath.ease(part / 0.8)
        beat = InkThreadMath.ease((part - 0.78) / 0.22)
    }
}

/// The string of 33 beads beside the loom, with a red divider after 11 and after 22.
struct InkBeadString {
    struct Bead {
        let at: InkSpot
        let turn: Double
    }

    let beads: [Bead]
    let dividers: [Bead]
    let thread: [InkSpot]
    /// Radius of a bead.
    let radius: Double

    static let loom = InkBeadString(path: [[74, 500], [62, 484], [51, 462], [46, 436], [50, 408], [47, 380], [52, 352], [66, 333],
                                           [84, 332], [97, 348], [99, 374], [94, 402], [98, 430], [97, 458], [88, 482], [78, 499]],
                                    divider: 5, free: 8, end: 7)

    init(path: [[Double]], divider: Double, free: Double, end: Double) {
        let k = InkThreadMath.curve(path, step: 0.7)
        var length: [Double] = [0]
        for i in 1..<k.count { length.append(length[i - 1] + hypot(k[i][0] - k[i - 1][0], k[i][1] - k[i - 1][1])) }
        let all = length[length.count - 1]
        func place(_ d: Double) -> Bead {
            let found = length.firstIndex { $0 >= d } ?? (k.count - 1)
            let i = max(1, found)
            let a = k[max(0, i - 4)], b = k[min(k.count - 1, i + 4)]
            return Bead(at: InkSpot(k[i][0], k[i][1]), turn: atan2(b[1] - a[1], b[0] - a[0]))
        }
        let size = (all - 2 * divider - free - 2 * end) / 33
        var d = end
        var beads: [Bead] = [], dividers: [Bead] = []
        for i in 0..<33 {
            if i == 11 || i == 22 {
                dividers.append(place(d + divider / 2))
                d += divider
            }
            beads.append(place(d + size / 2))
            d += size
        }
        self.beads = beads
        self.dividers = dividers
        thread = (0...90).map { place(all * Double($0) / 90).at }
        radius = size / 2 - 0.15
    }
}

// MARK: - The rows of the mosque, from above

/// Your rug is red; from it the red runs to all the others, stitch by stitch.
struct InkRows {
    struct Rug {
        let x: Double
        let y: Double
        let turn: Double
        let mirrored: Bool
        let mine: Bool
    }

    static let rugWidth = 152.0
    static let middle = InkSpot(226, 332)
    /// Lowest fringe of the front row.
    static let bottom = 471.0
    static let period = 12.0

    static let rugs: [Rug] = {
        let wide = rugWidth + 13, high = rugWidth * 1.65 + 36
        var out: [Rug] = []
        var dice = InkDice(5)
        for j in [-1, 0] {
            for i in -2...2 {
                let x = middle.x + Double(i) * wide + (dice.next() - 0.5) * 5
                let y = middle.y + Double(j) * high + (dice.next() - 0.5) * (j == 0 ? 0 : 7)
                let turn = (dice.next() - 0.5) * 0.034
                out.append(Rug(x: x, y: y, turn: turn, mirrored: (i + j) & 1 != 0, mine: i == 0 && j == 0))
            }
        }
        return out
    }()

    // Cells of 3 by 2 points, one stitch each, over 402 by 510 points from y = -30.
    static let columns = 134
    static let lines = 255
    static let cellsTop = -30.0
    static let cellsHeight = 510.0

    private struct Cell {
        let way: Double
        let late: Double
    }

    private static let cells: [Cell] = {
        var dice = InkDice(99)
        var out: [Cell] = []
        out.reserveCapacity(columns * lines)
        for j in 0..<lines {
            for i in 0..<columns {
                let x = (Double(i) + 0.5) * 3 - middle.x
                let y = ((Double(j) + 0.5) * 2 - (middle.y - cellsTop)) * 0.86
                let rough = 26 * (InkThreadMath.noise(Double(i) / 9, Double(j) / 9) - 0.5)
                let grain = InkThreadMath.noise(Double(i) / 2.5, Double(j) * 1.3 + 7)
                out.append(Cell(way: hypot(x, y) + rough, late: 0.04 + 0.95 * (0.6 * dice.next() + 0.4 * grain)))
            }
        }
        return out
    }()

    /// 255 where a stitch is red now. `moment` 0 to 1 within a period. Nil: none is.
    static func red(_ moment: Double) -> [UInt8]? {
        guard moment >= 0, moment < 0.86 else { return nil }
        let front = 30 + moment / 0.86 * 500
        return cells.map { cell -> UInt8 in
            let behind = front - cell.way
            guard behind > 0, behind < 165 else { return 0 }
            let rise = min(1, behind / 55)
            let fall = 1 - InkThreadMath.ease((behind - 50) / 115)
            return rise * fall * (0.94 - cell.way / 640) > cell.late ? 255 : 0
        }
    }
}

// MARK: - A single leaf

/// One leaf comes loose and falls: 14 seconds from leaf to leaf.
struct InkFall {
    static let period = 14.0
    let x: Double
    let y: Double
    let turn: Double
    /// Seen from the edge it is narrower.
    let squash: Double
    let opacity: Double

    init(time: Double) {
        let u = time.truncatingRemainder(dividingBy: Self.period)
        let f = InkThreadMath.clamp((u - 0.6) / 8)
        let a = f * Double.pi * 2 * 1.6
        let sideways = 54 * sin(a) * min(1, f * 3)
        x = 196 + sideways - 50 * f
        let lift = 16 * cos(a * 2) * min(1, f * 4) * (1 - f)
        y = 180 + f * 330 - lift
        turn = 2.5 + 0.7 * cos(a) * (1 - f * 0.3)
        squash = 0.86 + 0.24 * sin(a * 2)
        let comes = InkThreadMath.clamp(u / 0.6), goes = 1 - InkThreadMath.clamp((u - 12.6) / 1.2)
        opacity = min(comes, goes)
    }
}

// MARK: - The bead on a thread that sets a value

struct InkSlide {
    let low: Double
    let high: Double
    let step: Double?

    /// Part of the way, 0 to 1.
    func part(of value: Double) -> Double {
        guard high > low else { return 0 }
        return InkThreadMath.clamp((value - low) / (high - low))
    }

    func value(at part: Double) -> Double {
        let raw = low + (high - low) * InkThreadMath.clamp(part)
        guard let step, step > 0 else { return raw }
        let steps = ((raw - low) / step).rounded()
        return min(high, low + steps * step)
    }

    /// One step for VoiceOver; a tenth of the way without steps.
    func moved(_ value: Double, up: Bool) -> Double {
        let size = step ?? (high - low) / 10
        return min(high, max(low, value + (up ? size : -size)))
    }
}
