import Foundation

/// A tuft of the fringe: where it is tied, where it points, how long it is, how far it falls.
struct RugTuft {
    var at: RugPoint
    var turn: Double
    var length: Double
    var fall: Double

    /// Four threads and the knot. The shapes may lie over each other.
    func threads(_ chance: inout RugRandom) -> [[RugPoint]] {
        var all: [[RugPoint]] = []
        for n in 0..<4 {
            let a: Double = turn + (Double(n) - 1.5) * 0.12 + (chance.next() - 0.5) * 0.16
            let bend: Double = fall * (1 + (chance.next() - 0.5) * 0.3)
            let a2: Double = a + bend + (chance.next() - 0.5) * 0.22
            let half: Double = length * (0.85 + chance.next() * 0.3) * 0.5
            let b: Double = 0.75 + chance.next() * 0.45
            let nx: Double = -sin(a) * b
            let ny: Double = cos(a) * b
            let middle = RugPoint(at.x + cos(a) * half, at.y + sin(a) * half)
            let end = RugPoint(middle.x + cos(a2) * half, middle.y + sin(a2) * half)
            let first = RugPoint(at.x - nx, at.y - ny)
            let last = RugPoint(at.x + nx, at.y + ny)
            var p: [RugPoint] = [first]
            RugFiller.curve(&p, first, RugPoint(middle.x - nx, middle.y - ny), end)
            RugFiller.curve(&p, end, RugPoint(middle.x + nx, middle.y + ny), last)
            all.append(p)
        }
        let kx: Double = at.x + cos(turn) * 1.6
        let ky: Double = at.y + sin(turn) * 1.6
        var knot: [RugPoint] = []
        for j in 0..<12 {
            let a: Double = Double(j) / 12 * 2 * Double.pi
            knot.append(RugPoint(kx + cos(a) * 1.75, ky + sin(a) * 1.75))
        }
        all.append(knot)
        return all
    }
}

/// A drawn rug. y = 0 of the drawing is the base of the rug, downwards is positive.
struct RugPicture {
    let body: RugCanvas
    /// What it throws on the rug below.
    let shadow: RugCanvas
    /// Size in points, and where the top edge is.
    let width: Double
    let height: Double
    let top: Double
    let tufts: [RugTuft]

    /// Shadow and rug in one.
    func merged() -> RugCanvas {
        shadow.lay(body)
        return shadow
    }
}

/// Lines and places of one rug, in the coordinates of its picture.
struct RugOutline {
    let piece: RugPiece
    let left: Double
    /// Where the upper layer begins.
    let start: Double
    let folded: Bool
    let hang: Double
    /// Where the fold begins to show.
    let foldStart: Double
    private let seed: Double
    private let turned: Turned?

    /// The line over which a corner is turned.
    struct Turned {
        let a: RugPoint, b: RugPoint
        let dx: Double, dy: Double
        let sign: Double

        func side(_ x: Double, _ y: Double) -> Double { (x - a.x) * dy - (y - a.y) * dx }
        func isGone(_ x: Double, _ y: Double) -> Bool { side(x, y) * sign > 0 }
        func mirror(_ p: RugPoint) -> RugPoint {
            let f: Double = ((p.x - a.x) * dx + (p.y - a.y) * dy) / (dx * dx + dy * dy)
            return RugPoint(2 * (a.x + dx * f) - p.x, 2 * (a.y + dy * f) - p.y)
        }
    }
    var corner: Turned? { turned }

    init(_ piece: RugPiece) {
        let shape = piece.item.shape
        let start: Double = shape.left + shape.shift
        self.piece = piece
        self.start = start
        left = shape.left
        folded = shape.fold != nil
        hang = RugMath.clamp(piece.steep * 0.055, 0, 0.6)
        foldStart = start + (shape.fold != nil ? 22 : 0)
        seed = Double(piece.item.seed)
        if shape.corner > 0 {
            func y(_ a: [Double], _ x: Double) -> Double { piece.base - RugStack.at(a, x) }
            let ax: Double = start + shape.corner
            let bx: Double = start + 4
            let a = RugPoint(ax, y(piece.top, ax) + 1)
            let b = RugPoint(bx, y(piece.fold ?? piece.low, bx) - 3)
            let dx: Double = b.x - a.x
            let dy: Double = b.y - a.y
            let px: Double = shape.left - 20
            let py: Double = y(piece.top, ax) - 20
            let side: Double = (px - a.x) * dy - (py - a.y) * dx
            turned = Turned(a: a, b: b, dx: dx, dy: dy, sign: side < 0 ? -1 : 1)
        } else {
            turned = nil
        }
    }

    @inline(__always) func y(_ a: [Double], _ x: Double) -> Double { piece.base - RugStack.at(a, x) }
    func top(_ x: Double) -> Double { y(piece.top, x) }
    func low(_ x: Double) -> Double { y(piece.low, x) }

    /// The end of the rug at v (-1 top, 1 bottom), r = half its height there.
    func end(_ v: Double, _ r: Double) -> Double {
        let v2: Double = v * v
        let round: Double = folded ? 4 * v2 + 6 * v2 * v2 : 4.5 * v2
        let uneven: Double = (RugMath.noise(v * 2.2 + seed * 7, 0) - 0.5) * 4
        return start + round + v * r * hang + uneven
    }

    /// The dark joint beside a layer.
    func gap(_ x: Double, inside: Bool) -> Double {
        if inside { return 0.55 * RugMath.smooth(RugMath.clamp((x - foldStart) / 12)) }
        return 1.1 + 3 * exp(-max(0, x - start) / 13)
    }

    func topSide(_ x: Double) -> Double { RugStack.topSide * (0.92 + 0.16 * RugMath.noise(x / 50, seed + 3)) }

    /// Where the top side begins, e from 0 (front) to 1 (back).
    func topStart(_ e: Double) -> Double { start + 5 + e * 12 - sin(e * 3) * 1.5 }

    /// Whether the rug is there.
    func covers(_ x: Double, _ y: Double) -> Bool {
        let a: Double = top(x)
        let b: Double = low(x)
        if y > b { return false }
        if y >= a {
            let r: Double = (b - a) / 2
            let v: Double = (y - (a + b) / 2) / r
            let gone: Bool = turned?.isGone(x, y) ?? false
            return x >= end(v, r) + (gone ? 8 : 0)
        }
        let e: Double = (a - y) / topSide(x)
        return e <= 1 && x >= topStart(e)
    }

    /// Top edge and height of the picture, whole points.
    var box: (top: Double, height: Double) {
        var high: Double = -1e9
        var deep: Double = 1e9
        for j in max(0, Int(left - RugStack.x0) - 4)..<RugStack.count {
            high = max(high, piece.top[j] - piece.base)
            deep = min(deep, piece.low[j] - piece.base)
        }
        let top: Double = (high + RugStack.topSide + 8).rounded(.up)
        let height: Double = (high - deep + RugStack.topSide + 38).rounded(.up)
        return (-top, height)
    }

    /// The front as a plain shape, for the time before the picture is there.
    func front() -> [RugPoint] {
        var p: [RugPoint] = []
        for x in stride(from: left + 7, through: RugStack.right, by: 7) { p.append(RugPoint(x, top(x))) }
        for x in stride(from: RugStack.right, through: left + 7, by: -7) { p.append(RugPoint(x, low(x))) }
        let x: Double = left + 8
        let a: Double = top(x)
        let b: Double = low(x)
        let r: Double = (b - a) / 2
        for v in [0.7, 0.3, 0, -0.3, -0.7] { p.append(RugPoint(end(v, r), (a + b) / 2 + v * r)) }
        return p
    }
}

/// Draws one folded rug.
final class RugPainter {
    /// Points per unit of the pattern.
    static let size: Double = 0.92

    private let piece: RugPiece
    private let shape: RugShape
    private let line: RugOutline
    private let seed: Double
    private let q: Double
    private let night: Bool
    private let cloth: RugCloth
    private let palette: [UInt32]
    private let ink: RugColour
    private let thread: RugColour
    private var chance: RugRandom
    private let oy: Double
    private let width: Int
    private let height: Int
    private let body: RugCanvas
    private let front: RugCanvas

    static func draw(_ piece: RugPiece, scale: Double, night: Bool, fringe: Bool = true) -> RugPicture {
        RugPainter(piece, scale: scale, night: night).picture(fringe: fringe)
    }

    private init(_ piece: RugPiece, scale: Double, night: Bool) {
        let outline = RugOutline(piece)
        let box = outline.box
        let w = Int(((RugStack.right - RugStack.x0) * scale).rounded(.up))
        let h = Int((box.height * scale).rounded(.up))
        self.piece = piece
        self.night = night
        q = scale
        shape = piece.item.shape
        line = outline
        seed = Double(piece.item.seed)
        cloth = RugCloth(piece.item.name, scale: scale, size: RugPainter.size, night: night)
        palette = RugInk.palette(night)
        ink = RugInk.outline(night)
        thread = RugInk.fringe(night)
        chance = RugRandom(piece.item.seed * 131 + 17)
        oy = box.top
        width = w
        height = h
        body = RugCanvas(width: w, height: h)
        front = RugCanvas(width: w, height: h)
    }

    private func picture(fringe: Bool) -> RugPicture {
        let layers: [[Double]] = piece.fold.map { [piece.top, $0, piece.low] } ?? [piece.top, piece.low]
        let part: Double = shape.fold ?? 1
        let down: Double = line.folded && part < 0.5 ? -1 : 1
        // How much of the pattern goes around the edge of each layer.
        var around: [Double] = []
        for n in 0..<(layers.count - 1) {
            let r: Double = (line.y(layers[n + 1], 110) - line.y(layers[n], 110)) / 2
            around.append(min(26, r) * 0.86 / Self.size * Double.pi / 2)
        }
        var middle: [Double] = [70]
        if line.folded {
            middle = down > 0
                ? [5 + 2 * around[1] + around[0], 5 + around[1]]
                : [5 + around[0], 5 + 2 * around[0] + around[1]]
        }
        for n in 0..<(layers.count - 1) {
            paintLayer(layers[n], layers[n + 1], n, n == layers.count - 2, middle[n], line.folded ? -down : 1)
        }
        let tufts = makeTufts()
        paintTop(line.folded ? middle[0] + down * around[0] : middle[0] - around[0],
                 line.folded ? (down > 0 ? 148 : 38) : 2)
        paintJoint()
        body.lay(front)
        for (n, l) in makeLines(layers).enumerated() where l.points.count > 1 {
            fill([stroke(l.points, n, l.width, l.soft)], ink)
        }
        if let t = line.corner {
            let x: Double = line.start + 2
            let tip = t.mirror(RugPoint(x, line.top(x) + 2))
            paintFlap(tip, t.b, t.a, back: true, piece.item.seed)
        } else if let d = shape.drop {
            let ax: Double = line.left + d.at
            let bx: Double = ax + d.length
            let a = RugPoint(ax, line.top(ax) + 0.5)
            let b = RugPoint(bx, line.top(bx) + 0.5)
            let deep: Double = d.length * (d.tip * (1 - d.tip)).squareRoot()
            let tip = RugPoint(ax + d.length * d.tip, RugMath.mix(a.y, b.y, d.tip) + deep)
            paintFlap(tip, a, b, back: false, piece.item.seed + 20)
        }
        let shadow = paintShadow()
        if fringe {
            for (j, tuft) in tufts.enumerated() {
                var c = RugRandom(Self.seed(ofTuft: j, piece))
                fill(tuft.threads(&c), thread)
            }
        }
        return RugPicture(body: body, shadow: shadow, width: Double(width) / q, height: Double(height) / q, top: oy, tufts: tufts)
    }

    /// Each tuft has its own chance, so it can swing without flickering.
    static func seed(ofTuft j: Int, _ piece: RugPiece) -> Int { j * 977 + piece.item.seed * 61 + 3 }

    private func fill(_ paths: [[RugPoint]], _ c: RugColour, _ strength: Double = 1) {
        body.fill(paths, c, strength, scale: q, ox: RugStack.x0, oy: oy)
    }

    // MARK: The front

    private func paintLayer(_ upper: [Double], _ lower: [Double], _ n: Int, _ isLast: Bool, _ middle: Double, _ turn: Double) {
        let size = Self.size
        let long = RugWeaver.long
        let number = Double(n)
        let from = max(0, Int(((line.start - 12 - RugStack.x0) * q).rounded(.down)))
        for px in from..<width {
            let x: Double = (Double(px) + 0.5) / q + RugStack.x0
            let a: Double = line.y(upper, x) + line.gap(x, inside: n > 0)
            let b: Double = line.y(lower, x) - line.gap(x, inside: !isLast)
            let m: Double = (a + b) / 2
            let r: Double = (b - a) / 2
            if r < 2 { continue }
            let g0: Double = line.top(x)
            let g1: Double = line.low(x)
            let half: Double = (g1 - g0) / 2
            let near: Double = RugMath.smooth(RugMath.clamp((x - line.foldStart + 9) / 20))
            let first = max(0, Int(((a - oy) * q - 0.5).rounded(.up)))
            let last: Double = (b - oy) * q - 0.5
            var py = first
            while Double(py) < last, py < height {
                defer { py += 1 }
                let y: Double = (Double(py) + 0.5) / q + oy
                let v: Double = (y - m) / r
                let gone: Bool = n == 0 && (line.corner?.isGone(x, y) ?? false)
                let whole: Double = RugMath.clamp((y - (g0 + g1) / 2) / half, -1, 1)
                let end: Double = line.end(line.folded ? whole : v, line.folded ? half : r) + (gone ? 8 : 0)
                if x < end { continue }
                let light: Double = line.folded ? RugMath.mix(whole, v, near) : v
                let angle: Double = asin(RugMath.clamp(v, -1, 1))
                let u: Double = (gone ? 112 : middle) + turn * angle * min(r, 26) * 0.86 / size
                let crease: Double = (RugMath.noise(x / 30 + seed * 3, v * 1.2 + number * 7) - 0.5) * 0.5
                let below: Double = pow(RugMath.clamp((light + 0.25) / 1.25), 2.1)
                let above: Double = pow(RugMath.clamp((-light - 0.72) / 0.28), 2)
                let edge: Double = 0.5 * exp(-(x - end) / 5) * (light > 0 ? 1 : 0.3)
                var s: Double = -0.3 + 1.25 * below + 0.8 * above
                s += crease * 0.55 + edge
                if gone { s += 0.95 }
                let along: Double = (long - (x - end) / size) * size * q
                front.set(py * width + px, cloth.colour(u * size * q, along, s, palette))
            }
        }
    }

    private func makeTufts() -> [RugTuft] {
        let x: Double = line.start + 7
        let a: Double = line.top(x)
        let b: Double = line.low(x)
        let r: Double = (b - a) / 2 - 3
        let m: Double = (a + b) / 2
        let n = max(3, Int(RugMath.round(r / 2.7)))
        let droop: Double = atan(RugMath.clamp(piece.steep * 0.1, 0, 0.8))
        var all: [RugTuft] = []
        for j in 0...n {
            let v: Double = -0.9 + 1.8 * Double(j) / Double(n)
            let turn: Double = Double.pi - 0.12 - 0.3 * v - droop * 0.9 + (chance.next() - 0.5) * 0.35
            let length: Double = 10 + chance.next() * 8
            let fall: Double = -0.55 - chance.next() * 0.65
            let in8: Double = line.corner != nil && v < 0 ? -8 * v : 0
            let at = RugPoint(line.end(v, r) + 0.5 + in8, m + v * r)
            all.append(RugTuft(at: at, turn: turn, length: length, fall: fall))
        }
        return all
    }

    /// The top side, seen very flat.
    private func paintTop(_ u0: Double, _ u1: Double) {
        let size = Self.size
        for px in 0..<width {
            let x: Double = (Double(px) + 0.5) / q + RugStack.x0
            if x < line.left { continue }
            let b: Double = line.top(x) + line.gap(x, inside: false) + 1.2
            let h: Double = line.topSide(x)
            var py = max(0, Int(((b - h - oy) * q).rounded(.up)))
            while Double(py) < (b - oy) * q, py < height {
                defer { py += 1 }
                let e: Double = (b - (Double(py) + 0.5) / q - oy) / h
                let end: Double = line.topStart(e)
                if x < end { continue }
                let u: Double = max(1, RugMath.mix(u0, u1, e)) * size * q
                let along: Double = (RugWeaver.long - (x - end) / size) * size * q
                let crease: Double = (RugMath.noise(x / 26, e * 2) - 0.5) * 0.5
                let s: Double = -0.3 + 0.6 * RugMath.clamp(1 - e * 6) + 0.2 * e + crease
                front.set(py * width + px, cloth.colour(u, along, s, palette))
            }
        }
    }

    // MARK: Lines

    private struct Line {
        var points: [RugPoint]
        var width: Double = 1
        /// Begins thin.
        var soft = false
    }

    private func makeLines(_ layers: [[Double]]) -> [Line] {
        let right = RugStack.right
        let start = line.start
        var upper: [RugPoint] = []
        var lower: [RugPoint] = []
        var x: Double = (start + 4).rounded(.up)
        while x <= right {
            upper.append(RugPoint(x, line.top(x) + line.gap(x, inside: false)))
            lower.append(RugPoint(x, line.low(x) - line.gap(x, inside: false)))
            x += 3
        }
        var all: [Line] = [Line(points: upper), Line(points: lower)]
        if let fold = piece.fold {
            var p: [RugPoint] = []
            x = line.foldStart
            while x <= right {
                p.append(RugPoint(x, line.y(fold, x)))
                x += 3
            }
            all.append(Line(points: p, width: 1.25, soft: true))
        }
        var back: [RugPoint] = []
        x = start + 17
        while x <= right {
            back.append(RugPoint(x, line.top(x) + line.gap(x, inside: false) + 1.2 - line.topSide(x)))
            x += 3
        }
        all.append(Line(points: back))
        let end: [RugPoint] = [
            RugPoint(start + 5, line.top(start + 5) + 3),
            RugPoint(start + 10.5, line.top(start + 10) - 6),
            RugPoint(start + 17, back.first?.y ?? 0)
        ]
        all.append(Line(points: end))
        return all
    }

    /// A line whose pressure changes.
    private func stroke(_ p: [RugPoint], _ n: Int, _ thick: Double, _ soft: Bool) -> [RugPoint] {
        var one: [RugPoint] = []
        var other: [RugPoint] = []
        let row: Double = Double(n) * 3 + seed
        for j in p.indices {
            let c = p[j]
            let next = j + 1 < p.count ? p[j + 1] : c
            let before = j > 0 ? p[j - 1] : c
            let begin: Double = soft ? RugMath.smooth(RugMath.clamp((Double(j) + 0.5) / 5)) : 1
            let e: Double = (0.5 + 1.5 * RugMath.noise(Double(j) / 4, row)) / 2 * thick * begin
            let length: Double = hypot(next.x - before.x, next.y - before.y)
            let l: Double = length == 0 ? 1 : length
            let nx: Double = -(next.y - before.y) / l * e
            let ny: Double = (next.x - before.x) / l * e
            one.append(RugPoint(c.x + nx, c.y + ny))
            other.append(RugPoint(c.x - nx, c.y - ny))
        }
        return one + other.reversed()
    }

    /// Dark ground behind the layers, so that nothing shines through.
    private func paintJoint() {
        var p: [RugPoint] = []
        let right: Double = RugStack.right + 3
        var x: Double = line.left + 9
        while x <= right {
            p.append(RugPoint(x, line.top(x) + 2))
            x += 3
        }
        let tall: Double = line.low(line.left + 9) - line.top(line.left + 9)
        let end: Double = line.left + (line.folded ? 12 : 9) + tall / 2 * line.hang
        x = right
        while x >= end {
            p.append(RugPoint(x, line.low(x) + 1.3))
            x -= 3
        }
        fill([p], ink)
    }

    // MARK: A corner that hangs or is turned over

    /// tip: the corner of the rug, a: on the side of the fringe, b: on the long side.
    private func paintFlap(_ tip: RugPoint, _ a: RugPoint, _ b: RugPoint, back: Bool, _ number: Int) {
        let se = Double(number)
        let la: Double = hypot(a.x - tip.x, a.y - tip.y)
        let lb: Double = hypot(b.x - tip.x, b.y - tip.y)
        let ea = RugPoint((a.x - tip.x) / la, (a.y - tip.y) / la)
        let eb = RugPoint((b.x - tip.x) / lb, (b.y - tip.y) / lb)
        let det: Double = ea.x * eb.y - ea.y * eb.x
        let size = Self.size
        let flap = RugCanvas(width: width, height: height)

        // The edges are slightly bent.
        func bendA(_ r: Double) -> Double {
            1.6 * sin(r / lb * Double.pi) + (RugMath.noise(r / 9, se) - 0.5) * 1.4
        }
        func bendB(_ s: Double) -> Double {
            1.8 * sin(s / la * Double.pi) + (RugMath.noise(s / 9, se + 5) - 0.5) * 1.4
        }

        let x0: Double = min(a.x, b.x, tip.x) - 5
        let x1: Double = max(a.x, b.x, tip.x) + 5
        let y0: Double = min(a.y, b.y, tip.y) - 4
        let y1: Double = max(a.y, b.y, tip.y) + 5
        let firstX = max(0, Int(((x0 - RugStack.x0) * q).rounded(.down)))
        let endX = min(width, Int(((x1 - RugStack.x0) * q).rounded(.up)))
        let firstY = max(0, Int(((y0 - oy) * q).rounded(.down)))
        let endY = min(height, Int(((y1 - oy) * q).rounded(.up)))
        let bare: [Double] = night ? [178, 168, 158] : [233, 229, 222]
        guard firstX < endX, firstY < endY else { return }
        for py in firstY..<endY {
            for px in firstX..<endX {
                let x: Double = (Double(px) + 0.5) / q + RugStack.x0
                let y: Double = (Double(py) + 0.5) / q + oy
                let dx: Double = x - tip.x
                let dy: Double = y - tip.y
                let s: Double = (dx * eb.y - dy * eb.x) / det
                let r: Double = (ea.x * dy - ea.y * dx) / det
                let u: Double = s + bendA(RugMath.clamp(r, 0, lb))
                let v: Double = r + bendB(RugMath.clamp(s, 0, la))
                if u < 0 || v < 0 { continue }
                let from: Double = line.top(x)
                let rest: Double = s / la + r / lb
                let outside: Bool = back ? (rest > 1) : (y < from + 0.6)
                if outside { continue }
                let d: Double = back ? (1 - rest) * min(la, lb) : y - from
                let f: Double = RugMath.noise(u / 15 + se, v / 40) - 0.5
                let near: Double = 0.75 * exp(-d / 3.5) * (back ? 0.9 : 0.55)
                let rim: Double = 0.35 * RugMath.smooth(RugMath.clamp(1 - min(u, v) / 5))
                let dark: Double = -0.25 + near + f * 0.9 + rim
                let c = cloth.colour(u * q, (RugWeaver.long * size - v) * q, dark, palette)
                let i = py * width + px
                if !back {
                    flap.set(i, c)
                    continue
                }
                // The back: the same colours, but only as single threads.
                let weft: Double = RugMath.clamp(0.5 + 1.2 * cos(v * 2 * Double.pi / 2.6)) * 0.62
                let much: Double = weft * (0.55 + 0.6 * RugMath.noise(u / 3, v / 1.3 + se))
                let dim: Double = 1 - 0.3 * Self.backShadow(dark + f * 0.4)
                var mixed: UInt32 = 0
                for m in 0..<3 {
                    let own = Double((c >> UInt32(m * 8)) & 255)
                    let value: Double = RugMath.mix(bare[m], own, much) * dim
                    mixed |= UInt32(value) << UInt32(m * 8)
                }
                flap.set(i, mixed)
            }
        }

        let casts: [(Double, Double)] = [(4.2, 0.26), (2.2, 0.5)]
        for (o, strength) in casts {
            let first = RugPoint(a.x + o * 0.4, a.y + 1)
            let end = RugPoint(tip.x + o * 0.5, tip.y + o * 1.25)
            let last = RugPoint(b.x + o * 0.6, b.y + 1)
            let c1 = RugPoint((a.x + tip.x) / 2 + o * 0.2, (a.y + tip.y) / 2 + o * 1.3)
            let c2 = RugPoint((b.x + tip.x) / 2 + o, (b.y + tip.y) / 2 + o * 1.5)
            var p: [RugPoint] = [first]
            RugFiller.curve(&p, first, c1, end, 8)
            RugFiller.curve(&p, end, c2, last, 8)
            fill([p], night ? RugColour(0, 0, 0) : ink, night ? strength + 0.14 : strength)
        }

        let w: Double = atan2(-eb.y, -eb.x)
        var d: Double = Double.pi / 2 - w
        while d > Double.pi { d -= 2 * Double.pi }
        while d < -Double.pi { d += 2 * Double.pi }
        let n = Int(RugMath.round(la / 3.3))
        var tufts: [RugTuft] = []
        for j in 0...n {
            let s: Double = la * (0.03 + 0.94 * Double(j) / Double(n))
            let o: Double = -bendB(s)
            let at = RugPoint(tip.x + ea.x * s + eb.x * o, tip.y + ea.y * s + eb.y * o)
            let turn: Double = w + d * 0.3 + (chance.next() - 0.5) * 0.25
            let length: Double = 8 + chance.next() * 5
            let fall: Double = d * 0.5 + (chance.next() - 0.5) * 0.3
            tufts.append(RugTuft(at: at, turn: turn, length: length, fall: fall))
        }
        for tuft in tufts { fill(tuft.threads(&chance), thread) }

        body.lay(flap)
        var edgeA: [RugPoint] = []
        var edgeB: [RugPoint] = []
        for j in 0...12 {
            let s: Double = la * Double(j) / 12
            let r: Double = lb * Double(j) / 12
            let o: Double = -bendB(s)
            let p: Double = -bendA(r)
            edgeA.append(RugPoint(tip.x + ea.x * s + eb.x * o, tip.y + ea.y * s + eb.y * o))
            edgeB.append(RugPoint(tip.x + eb.x * r + ea.x * p, tip.y + eb.y * r + ea.y * p))
        }
        fill([stroke(edgeA, 41, 1, false)], ink)
        fill([stroke(edgeB, 43, 1.3, false)], ink)
    }

    private static func backShadow(_ s: Double) -> Double {
        let a: Double = RugMath.smooth(RugMath.clamp((s - 0.05) / 0.25))
        let b: Double = RugMath.smooth(RugMath.clamp((s - 0.5) / 0.2))
        return (a + b) * 0.5
    }

    // MARK: Shadow on the rug below

    private func paintShadow() -> RugCanvas {
        let canvas = RugCanvas(width: width, height: height)
        guard let below = piece.under else { return canvas }
        let other = RugOutline(below)
        let deeper: Double = below.base - piece.base
        let from: Double = max(line.left + 3, below.item.shape.left + 7)
        let right = RugStack.right
        let casts: [(Double, Double)] = [(6.5, 0.2), (3.4, 0.42)]
        for (o, strength) in casts {
            var p: [RugPoint] = [RugPoint(from - 4, line.y(piece.ground, from) - 1)]
            var x: Double = from
            while x <= right {
                let y: Double = max(line.low(x), line.y(piece.ground, x))
                p.append(RugPoint(x, y + o * (0.8 + 0.5 * RugMath.noise(x / 17, seed))))
                x += 3
            }
            p.append(RugPoint(right, line.low(right) - 6))
            x = right
            while x >= from {
                p.append(RugPoint(x, line.low(x) - 5))
                x -= 4
            }
            let colour = night ? RugColour(0, 0, 0) : ink
            let much: Double = night ? strength + 0.2 : strength
            RugFiller.fill([p], scale: q, ox: RugStack.x0, oy: oy, width: width, height: height) { i, a in
                let px: Double = (Double(i % width) + 0.5) / q + RugStack.x0
                let py: Double = (Double(i / width) + 0.5) / q + oy
                // below.base is lower: the same place counted from the other rug.
                if other.covers(px, py + deeper) { canvas.lay(i, colour, a * much) }
            }
        }
        return canvas
    }
}

/// The rug of an open khutbah, spread out at the top of the page.
enum RugSpread {
    /// Size of the picture in the draft.
    static let width: Double = 402
    static let height: Double = 330
    /// Where its four corners lie.
    private static let corners = [RugPoint(214, -200), RugPoint(520, -196), RugPoint(452, 300), RugPoint(84, 236)]

    /// A flat surface seen at an angle.
    struct Slant {
        private let m: [Double]
        private let back: [Double]

        init(_ c: [RugPoint]) {
            let a = c[0], b = c[1], d = c[3], e = c[2]
            let dx1: Double = b.x - e.x
            let dx2: Double = d.x - e.x
            let sx: Double = a.x - b.x + e.x - d.x
            let dy1: Double = b.y - e.y
            let dy2: Double = d.y - e.y
            let sy: Double = a.y - b.y + e.y - d.y
            let det: Double = dx1 * dy2 - dx2 * dy1
            let g: Double = (sx * dy2 - dx2 * sy) / det
            let h: Double = (dx1 * sy - sx * dy1) / det
            let m0: Double = b.x - a.x + g * b.x
            let m1: Double = d.x - a.x + h * d.x
            let m3: Double = b.y - a.y + g * b.y
            let m4: Double = d.y - a.y + h * d.y
            m = [m0, m1, a.x, m3, m4, a.y, g, h]
            back = [
                m4 - a.y * h, a.x * h - m1, m1 * a.y - a.x * m4,
                a.y * g - m3, m0 - a.x * g, a.x * m3 - m0 * a.y,
                m3 * h - m4 * g, m1 * g - m0 * h, m0 * m4 - m1 * m3
            ]
        }

        func place(_ u: Double, _ v: Double) -> RugPoint {
            let k: Double = m[6] * u + m[7] * v + 1
            return RugPoint((m[0] * u + m[1] * v + m[2]) / k, (m[3] * u + m[4] * v + m[5]) / k)
        }
        func find(_ x: Double, _ y: Double) -> (u: Double, v: Double) {
            let k: Double = back[6] * x + back[7] * y + back[8]
            return ((back[0] * x + back[1] * y + back[2]) / k, (back[3] * x + back[4] * y + back[5]) / k)
        }
    }

    private static func sideEdge(_ v: Double) -> Double { (RugMath.noise(v * 9, 3) - 0.5) * 0.008 }
    private static func lowEdge(_ u: Double) -> Double { (RugMath.noise(u * 7, 8) - 0.5) * 0.007 }

    static func draw(_ name: String, scale q: Double, night: Bool) -> RugCanvas {
        let cloth = RugCloth(name, scale: q, size: 2.3, night: night, fine: true)
        let slant = Slant(corners)
        let w = Int((width * q).rounded(.up))
        let h = Int((height * q).rounded(.up))
        let canvas = RugCanvas(width: w, height: h)
        let palette = RugInk.palette(night)
        var chance = RugRandom(12)
        for i in 0...46 {
            let u: Double = 0.006 + 0.988 * Double(i) / 46
            let p = slant.place(u, 1 + lowEdge(u))
            let p2 = slant.place(u, 1.05)
            let turn: Double = atan2(p2.y - p.y, p2.x - p.x) + (chance.next() - 0.5) * 0.35
            let length: Double = 15 + chance.next() * 6
            let fall: Double = (chance.next() - 0.5) * 0.7
            let tuft = RugTuft(at: p, turn: turn, length: length, fall: fall)
            canvas.fill(tuft.threads(&chance), RugInk.fringe(night), scale: q, ox: 0, oy: 0)
        }
        let cw = Double(cloth.width)
        let ch = Double(cloth.height)
        for py in 0..<h {
            for px in 0..<w {
                let at = slant.find((Double(px) + 0.5) / q, (Double(py) + 0.5) / q)
                let u = at.u, v = at.v
                if v < 0 || v > 1 + lowEdge(u) || u < sideEdge(v) || u > 1 + sideEdge(v + 4) { continue }
                let wave: Double = RugMath.noise(u * 2.1 + v * 1.3, v * 2.6 + 4)
                let hill: Double = 0.9 * RugMath.smooth(RugMath.clamp((wave - 0.58) / 0.3))
                let rim: Double = 0.4 * RugMath.smooth(RugMath.clamp((v - 0.985) / 0.015))
                canvas.set(py * w + px, cloth.colour(u * cw, v * ch, -0.25 + hill + rim, palette))
            }
        }
        if !night { drawEdges(canvas, slant, q) }
        return canvas
    }

    /// The thickness of the cloth at two of its edges, with a pen.
    private static func drawEdges(_ canvas: RugCanvas, _ slant: Slant, _ q: Double) {
        let grain = RugMath.grain
        let w = canvas.width
        let ink = RugInk.outline(false)
        for n in 1...2 {
            var points: [RugPoint] = []
            var widths: [Double] = []
            for i in 0...40 {
                let f: Double = Double(i) / 40
                points.append(n == 1 ? slant.place(f, 1 + lowEdge(f)) : slant.place(sideEdge(f), f))
                widths.append(1 + 1.6 * RugMath.noise(Double(i) / 3, Double(n)))
            }
            let line = pen(points, widths, Double(n))
            RugFiller.fill([line], scale: q, ox: 0, oy: 0, width: w, height: canvas.height) { i, a in
                let x: Double = Double(i % w) * 2 / q
                let y: Double = Double(i / w) * 2 / q
                let g = Double(grain[RugMath.grainIndex(x, y)])
                canvas.lay(i, ink, a * (1 - 0.2 * g))
            }
        }
    }

    /// A soft curve through points, as an outline with changing pressure.
    private static func pen(_ p: [RugPoint], _ thick: [Double], _ number: Double) -> [RugPoint] {
        func between(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ t: Double) -> Double {
            let one: Double = (c - a) * t
            let two: Double = (2 * a - 5 * b + 4 * c - d) * t * t
            let three: Double = (3 * b - a - 3 * c + d) * t * t * t
            return 0.5 * (2 * b + one + two + three)
        }
        var line: [RugPoint] = []
        var width: [Double] = []
        for i in 0..<(p.count - 1) {
            let i0 = max(0, i - 1)
            let i3 = min(p.count - 1, i + 2)
            let a = p[i0], b = p[i], c = p[i + 1], d = p[i3]
            let n = max(2, Int((hypot(c.x - b.x, c.y - b.y) / 1.5).rounded(.up)))
            for k in 0..<n {
                let t: Double = Double(k) / Double(n)
                line.append(RugPoint(between(a.x, b.x, c.x, d.x, t), between(a.y, b.y, c.y, d.y, t)))
                width.append(max(0.2, between(thick[i0], thick[i], thick[i + 1], thick[i3], t)))
            }
        }
        line.append(p[p.count - 1])
        width.append(thick[thick.count - 1])
        var one: [RugPoint] = []
        var other: [RugPoint] = []
        for i in line.indices {
            let e = line[min(line.count - 1, i + 1)]
            let f = line[max(0, i - 1)]
            let length: Double = hypot(e.x - f.x, e.y - f.y)
            let l: Double = length == 0 ? 1 : length
            let w: Double = width[i] / 2 * (0.8 + 0.4 * RugMath.noise(Double(i) / 5, number * 9))
            let nx: Double = -(e.y - f.y) / l * w
            let ny: Double = (e.x - f.x) / l * w
            one.append(RugPoint(line[i].x + nx, line[i].y + ny))
            other.append(RugPoint(line[i].x - nx, line[i].y - ny))
        }
        return one + other.reversed()
    }
}
