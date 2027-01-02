import Foundation

/// How a rug was laid down.
struct RugShape: Equatable {
    /// A corner of the rug that hangs over the front.
    struct Drop: Equatable {
        /// Distance from the end, length of the edge, where its tip is (0 to 1).
        var at: Double, length: Double, tip: Double
    }
    /// Thickness of the folded rug.
    var height: Double
    /// Where its end is on the left.
    var left: Double
    /// Part of the upper layer. Nil: only one layer.
    var fold: Double?
    /// The layers never lie exactly on each other.
    var shift: Double
    var tilt: Double
    var drop: Drop?
    /// How wide the corner is that is turned over. 0: none.
    var corner: Double = 0

    init(height: Double, left: Double, fold: Double?, shift: Double, tilt: Double, drop: Drop? = nil, corner: Double = 0) {
        self.height = height
        self.left = left
        self.fold = fold
        self.shift = shift
        self.tilt = tilt
        self.drop = drop
        self.corner = corner
    }

    /// Everything comes from the name, so a khutbah keeps its rug.
    init(_ name: String) {
        var chance = RugRandom(RugMath.number(name + "/form"))
        for _ in 0..<3 { _ = chance.next() }
        var draws: [Double] = []
        for _ in 0..<11 { draws.append(chance.next()) }
        let single = draws[0] < 0.26
        let hangs = draws[7] < 0.24
        let turned = !single && !hangs && draws[7] < 0.44
        let much: Double = draws[1]
        let tall: Double
        if single {
            tall = 58 + (hangs ? 26 : 8) * much
        } else if hangs || turned {
            tall = 84 + 11 * much
        } else {
            tall = 72 + 22 * much
        }
        height = RugMath.round(tall)
        left = RugMath.round(28 + 32 * draws[3])
        fold = single ? nil : (draws[2] < 0.5 ? 0.38 : 0.5) + 0.16 * draws[2]
        shift = single ? 0 : RugMath.round(5 * draws[6] - 2)
        tilt = (draws[5] < 0.5 ? -1 : 1) * (0.03 + 0.04 * draws[4])
        if hangs {
            drop = Drop(at: RugMath.round(12 + 8 * draws[8]), length: RugMath.round(78 + 10 * draws[9]), tip: 0.34 + 0.07 * draws[10])
        }
        if turned { corner = RugMath.round(42 + 5 * draws[8]) }
    }

    /// A rug is never thinner than the words beside it.
    func holding(text: Double, name: String) -> RugShape {
        var s = self
        s.height = max(height, text + 12)
        // One thick layer would look like a cushion.
        if s.height > 92, fold == nil { s.fold = 0.42 + 0.0001 * Double(RugMath.number(name) % 1600) }
        return s
    }
}

/// What goes onto the stack.
struct RugItem: Equatable {
    /// Gives the pattern.
    var name: String
    /// Gives the small irregularities.
    var seed: Int
    var shape: RugShape
    /// Height of the words beside it.
    var text: Double

    init(name: String, seed: Int, shape: RugShape, text: Double) {
        self.name = name
        self.seed = seed
        self.shape = shape
        self.text = text
    }

    init(name: String, text: Double) {
        self.init(name: name, seed: RugMath.number(name) % 977,
                  shape: RugShape(name).holding(text: text, name: name), text: text)
    }
}

/// A rug where it lies. Heights are counted upwards from the floor.
final class RugPiece: @unchecked Sendable {
    let item: RugItem
    /// Top, lower side, and the line of the fold, for every point of the width.
    let top: [Double]
    let low: [Double]
    let fold: [Double]?
    /// Top of everything below it.
    let ground: [Double]
    let under: RugPiece?
    /// Its middle height where it rests. Its picture starts from here.
    let base: Double
    /// Middle of its front, for the words.
    let middle: Double
    /// How steeply the end hangs.
    let steep: Double
    /// Height of its top in the middle.
    let crown: Double

    init(item: RugItem, top: [Double], low: [Double], fold: [Double]?, ground: [Double], under: RugPiece?, base: Double) {
        self.item = item
        self.top = top
        self.low = low
        self.fold = fold
        self.ground = ground
        self.under = under
        self.base = base
        let l = item.shape.left
        middle = (RugStack.at(top, l + 34) + RugStack.at(low, l + 34)) / 2
        steep = RugStack.at(low, l + 10) - RugStack.at(low, l)
        crown = RugStack.at(top, 110)
    }

    /// The same text means the same picture. Small differences in how it lies do not count.
    private(set) lazy var key: String = {
        var number: UInt64 = 14_695_981_039_346_656_037
        func add(_ v: Double) {
            let whole = Int64(RugMath.round(v * 4))
            number ^= UInt64(bitPattern: whole)
            number = number &* 1_099_511_628_211
        }
        let s = item.shape
        let first = max(0, Int(s.left - RugStack.x0) - 4)
        for j in stride(from: first, to: RugStack.count, by: 4) { add(low[j] - base) }
        add(s.height * 8)
        add((s.fold ?? 1) * 1000)
        add(under?.item.shape.left ?? -99)
        return "\(RugMath.number(item.name))-\(item.name.utf16.count)-\(String(number, radix: 36))"
    }()
}

/// Lays rugs on each other, the oldest at the bottom. Each one bends over what is below it.
struct RugStack {
    /// From here to there a rug is drawn. 0 is where the picture begins beside the words.
    static let x0: Double = -14
    static let right: Double = 198
    static let count = 213
    /// Height of the top side that can be seen.
    static let topSide: Double = 15

    /// Newest first.
    let pieces: [RugPiece]
    /// Middle of the words of each, upwards from the floor.
    let words: [Double]
    var height: Double { pieces.first?.crown ?? 0 }

    @inline(__always) static func at(_ a: [Double], _ x: Double) -> Double {
        let f: Double = RugMath.clamp(x - x0, 0, Double(count) - 1.001)
        let i = Int(f)
        return a[i] + (a[i + 1] - a[i]) * (f - Double(i))
    }

    /// whole: every rug starts at a whole point, so that its picture can be used at any height.
    init(_ items: [RugItem], whole: Bool = true) {
        var ground = [Double](repeating: 0, count: Self.count)
        var under: RugPiece?
        var laid: [RugPiece] = []
        for item in items.reversed() {
            let piece = Self.lay(item, on: ground, under: under, whole: whole)
            let first = item.shape.left
            for j in 0..<Self.count where Double(j) + Self.x0 >= first { ground[j] = piece.top[j] }
            laid.append(piece)
            under = piece
        }
        pieces = laid.reversed()
        words = Self.place(pieces, whole: whole)
    }

    private static func lay(_ item: RugItem, on ground: [Double], under: RugPiece?, whole: Bool) -> RugPiece {
        let n = count
        let shape = item.shape
        let seed = Double(item.seed)
        var low = [Double](repeating: 0, count: n)
        var free = [Double](repeating: 0, count: n)
        // Where nothing carries it, the cloth sinks in a curve until it rests again.
        var slope: Double = 0
        low[n - 1] = ground[n - 1]
        for j in stride(from: n - 2, through: 0, by: -1) {
            slope = max(-0.78, slope - 0.024)
            var y: Double = low[j + 1] + slope
            if y <= ground[j] {
                slope = RugMath.clamp(ground[j] - low[j + 1], -0.3, 0.12)
                y = ground[j]
                free[j] = 0
            } else {
                free[j] = free[j + 1] + 1
            }
            low[j] = y
        }
        var base: Double = 0
        for x in 60..<170 { base += at(low, Double(x)) }
        base /= 110
        if whole {
            let d: Double = RugMath.round(base) - base
            for j in 0..<n { low[j] += d }
            base = RugMath.round(base)
        }
        let rests: [Double] = free.map { 0.62 * (1 - RugMath.smooth(RugMath.clamp(($0 - 2) / 18))) }
        var top = [Double](repeating: 0, count: n)
        for j in 0..<n {
            var sum: Double = 0
            for d in -14...14 { sum += rests[min(n - 1, max(0, j + d))] }
            let w: Double = sum / 29
            let x: Double = Double(j) + x0
            let d: Double = x - shape.left
            let level: Double = base + shape.height + shape.tilt * (x - 112)
            let wanted: Double = RugMath.mix(shape.height, level - low[j], w)
            let thick: Double = RugMath.clamp(wanted, shape.height * 0.8, shape.height * 1.18)
            let wave: Double = (RugMath.noise(x / 44 + seed * 9, seed * 3) - 0.5) * 5
            let away: Double = (d - 16) / 12
            let bulge: Double = 1.5 * exp(-away * away)
            var round: Double = 0
            if d < 8 {
                let c: Double = 8 - RugMath.clamp(d, 0, 8)
                round = (8 - max(0, 64 - c * c).squareRoot()) * 0.6
            }
            top[j] = low[j] + thick + wave + bulge - round
        }
        var fold: [Double]?
        if let part = shape.fold {
            var f = [Double](repeating: 0, count: n)
            for j in 0..<n {
                let wave: Double = (RugMath.noise(Double(j) / 34 + seed * 5, 40 + seed) - 0.5) * 4
                f[j] = RugMath.mix(top[j], low[j], part) + wave
            }
            fold = f
        }
        return RugPiece(item: item, top: top, low: low, fold: fold, ground: ground, under: under, base: base)
    }

    /// Words stand at the middle of their rug and never touch each other.
    private static func place(_ pieces: [RugPiece], whole: Bool) -> [Double] {
        guard !pieces.isEmpty else { return [] }
        var y: [Double] = pieces.map(\.middle)
        let h: [Double] = pieces.map(\.item.text)
        let n = y.count - 1
        for _ in 0..<60 {
            var moved = false
            for i in 0..<n {
                let gap: Double = (h[i] + h[i + 1]) / 2 + 14 - (y[i] - y[i + 1])
                if gap > 0 {
                    y[i] += gap / 2
                    y[i + 1] -= gap / 2
                    moved = true
                }
            }
            if !moved { break }
        }
        let floor: Double = h[n] / 2 + 13 - y[n]
        if floor > 0 { y[n] += floor }
        if whole {
            for i in stride(from: n - 1, through: 0, by: -1) {
                y[i] = max(y[i], y[i + 1] + (h[i] + h[i + 1]) / 2 + 12)
            }
        }
        return y
    }
}

// MARK: - A rug falls onto the stack

/// The newest rug falls, and the blow runs down through the stack.
struct RugFallPlan {
    /// How far it falls, in points.
    let distance: Double
    /// Seconds until it lands.
    let flight: Double
    /// After this nothing moves any more.
    var total: Double { flight + 1.4 }

    init(distance: Double) {
        self.distance = distance
        flight = (2 * distance / 4300).squareRoot()
    }

    /// Height above its place, and 0 to 1 how near the landing is. For the time before it lands.
    func above(_ t: Double) -> (height: Double, part: Double) {
        let f: Double = RugMath.clamp(t / flight)
        return (distance * (1 - f * f), f)
    }

    /// How much a rug is pressed together. rank: 0 for the one that fell, then downwards.
    func squash(_ rank: Int, _ t: Double) -> Double {
        let e: Double = t - flight
        if e <= 0 || e >= 1.3 { return 0 }
        let depth: Double = exp(-Double(rank) * 0.75)
        return 0.228 * depth * exp(-7 * e) * sin(15 * e)
    }

    /// How far the fringe swings, before and after the landing.
    func swing(_ t: Double) -> Double {
        let e: Double = t - flight
        return e < 0 ? 0.75 * RugMath.clamp(t / flight) : 0.75 * exp(-3.1 * e)
    }
}

// MARK: - Which rug belongs to which khutbah

/// A khutbah gets its rug from its id. When that looks too much like one of the
/// rugs below it, it gets the next one that comes from the same id. What is
/// chosen once never changes.
enum RugChoice {
    static func name(_ id: String, _ variant: Int) -> String { variant == 0 ? id : "\(id)#\(variant)" }

    private struct Look {
        let design: RugDesign
        let shape: RugShape
        init(_ name: String) {
            design = RugDesign(name)
            shape = RugShape(name)
        }
        /// Zigzag and arrows count as the same filling.
        var filling: Int { design.filling == 4 ? 3 : design.filling }
        var isLoose: Bool { shape.drop != nil || shape.corner > 0 }

        func difference(_ other: Look) -> Int {
            var d = 0
            if design.niche != other.design.niche { d += 3 }
            if design.border != other.design.border { d += 2 }
            if filling != other.filling { d += 2 }
            if design.borderForm != other.design.borderForm { d += 1 }
            if design.corners != other.design.corners { d += 1 }
            if abs(shape.left - other.shape.left) >= 6 { d += 1 }
            return d
        }
    }

    /// How different it must be from the one below it, the next one, and so on.
    private static let wanted = [6, 5, 3, 3]

    /// ids newest first. Returns all variants, also those that were known.
    static func choose(_ ids: [String], known: [String: Int]) -> [String: Int] {
        var all = known
        var below: [Look] = []
        for id in ids.reversed() {
            let look: Look
            if let v = all[id] {
                look = Look(name(id, v))
            } else {
                let (v, found) = best(id, below)
                all[id] = v
                look = found
            }
            below.insert(look, at: 0)
            if below.count > wanted.count { below.removeLast() }
        }
        return all
    }

    private static func best(_ id: String, _ below: [Look]) -> (Int, Look) {
        var least = Int.max
        var choice = (0, Look(id))
        for v in 0..<12 {
            let look = Look(name(id, v))
            var missing = 0
            for (k, other) in below.enumerated() {
                let f = wanted[k] - other.difference(look)
                if f > 0 { missing += f * (4 - k) }
                if other.filling == look.filling { missing += 4 - k }
            }
            if let next = below.first, next.isLoose, look.isLoose { missing += 6 }
            if missing < least {
                least = missing
                choice = (v, look)
            }
            if missing == 0 { break }
        }
        return choice
    }
}

// MARK: - Lines of a title

/// Breaks a title by hand: then its height is known before anything is drawn,
/// and its lines are about equally long.
enum RugLines {
    static func make(_ text: String, width: Double, most: Int, measure: (String) -> Double) -> [String] {
        struct Word {
            let text: String
            let width: Double
        }
        var words: [Word] = []
        let gap: Double = measure(" ")
        for part in text.split(whereSeparator: { $0.isWhitespace }) {
            var rest = String(part)
            var w: Double = measure(rest)
            // A word a little too long gets smaller letters, a longer one is cut.
            while w > width * 1.22, rest.count > 1 {
                var n = 1
                while n < rest.count, measure(String(rest.prefix(n + 1))) <= width { n += 1 }
                words.append(Word(text: String(rest.prefix(n)), width: width))
                rest = String(rest.dropFirst(n))
                w = measure(rest)
            }
            if !rest.isEmpty { words.append(Word(text: rest, width: min(w, width))) }
        }
        guard !words.isEmpty else { return [""] }

        func lines(_ limit: Double) -> [String] {
            var out: [String] = []
            var line = ""
            var x: Double = 0
            for w in words {
                if line.isEmpty {
                    line = w.text
                    x = w.width
                } else if x + gap + w.width <= limit {
                    line += " " + w.text
                    x += gap + w.width
                } else {
                    out.append(line)
                    line = w.text
                    x = w.width
                }
            }
            out.append(line)
            return out
        }

        let all = lines(width)
        if all.count > most {
            var last = all[most - 1]
            while !last.isEmpty, measure(last + "…") > width { last.removeLast() }
            last = last.trimmingCharacters(in: .whitespaces)
            return Array(all.prefix(most - 1)) + [last + "…"]
        }
        if all.count == 1 { return all }
        var a: Double = words.map(\.width).max() ?? width
        var b: Double = width
        for _ in 0..<7 {
            let m: Double = (a + b) / 2
            if lines(m).count <= all.count { b = m } else { a = m }
        }
        return lines(b)
    }
}
