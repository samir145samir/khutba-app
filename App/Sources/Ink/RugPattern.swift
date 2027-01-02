import Foundation

/// A dye in a rug. By night ink is light and paper is dark.
enum RugDye { case paper, ink, red }

/// What a rug looks like. Comes only from its name, so it is always the same.
struct RugDesign: Equatable {
    /// Start of the small irregularities.
    let start: Int
    /// Edge, border, corners and niche.
    let edge: RugDye, border: RugDye, corners: RugDye, niche: RugDye
    /// Which drawing each part has.
    let nicheForm: Int, filling: Int, cornerForm: Int, borderForm: Int, teeth: Int, beads: Int

    private static let chords = ["SRWR", "SWRS", "SSWR", "RWSR", "SRWS", "RSWS",
                                 "SWRW", "RSRW", "SRSW", "SWSR", "RWRS", "SSRW"]

    init(_ name: String) {
        let number = RugMath.number(name)
        var chance = RugRandom(number)
        func pick(_ n: Int) -> Int {
            _ = chance.next()
            return Int(chance.next() * Double(n))
        }
        start = number % 977
        let chord: [RugDye] = Self.chords[pick(12)].map { c -> RugDye in
            switch c {
            case "S": return .ink
            case "R": return .red
            default: return .paper
            }
        }
        edge = chord[0]
        border = chord[1]
        corners = chord[2]
        niche = chord[3]
        nicheForm = pick(5)
        filling = pick(8)
        cornerForm = pick(6)
        borderForm = pick(6)
        teeth = pick(3)
        beads = pick(3)
    }
}

/// Where the dyes lie on the whole rug: red strokes across, red strokes along, ink.
struct RugMask {
    let width: Int
    let height: Int
    var dye: [UInt8]
}

/// Draws the pattern of a rug, 150 wide and 240 long, the niche at the top.
final class RugWeaver {
    static let wide: Double = 150
    static let long: Double = 240

    private typealias P = RugPoint

    /// One of the four sides: how far along it, how far from the edge.
    private struct Side {
        let length: Double
        let upright: Bool
        let at: (Double, Double) -> RugPoint
    }

    private struct Niche {
        let half: Double, shoulder: Double, tip: Double
        let steps: Int
        var neck = false
    }

    private let design: RugDesign
    private let scale: Double
    private let wobble: Double
    /// Small details that only show on the large rug.
    private let fine: Bool
    private var mask: RugMask
    private var count: Int

    private init(_ design: RugDesign, scale: Double, wobble: Double, fine: Bool) {
        self.design = design
        self.scale = scale
        self.wobble = wobble
        self.fine = fine
        count = design.start
        let w = Int((Self.wide * scale).rounded(.up))
        let h = Int((Self.long * scale).rounded(.up))
        mask = RugMask(width: w, height: h, dye: [UInt8](repeating: 0, count: w * h * 3))
    }

    static func weave(_ design: RugDesign, scale: Double, wobble: Double, fine: Bool) -> RugMask {
        let weaver = RugWeaver(design, scale: scale, wobble: wobble, fine: fine)
        weaver.draw()
        return weaver.mask
    }

    // MARK: Strokes and patches

    /// 0 no dye, 1 red across, 2 red along, 3 ink.
    private func code(_ d: RugDye, _ upright: Bool = false) -> Int {
        switch d {
        case .paper: return 0
        case .ink: return 3
        case .red: return upright ? 2 : 1
        }
    }

    private func paint(_ p: [RugPoint], _ c: Int) {
        let size = (mask.width, mask.height)
        RugFiller.fill([p], scale: scale, ox: 0, oy: 0, width: size.0, height: size.1) { i, a in
            for m in 0..<3 {
                let goal: Double = c == m + 1 ? 255 : 0
                let old = Double(mask.dye[i * 3 + m])
                mask.dye[i * 3 + m] = UInt8(old + (goal - old) * a + 0.5)
            }
        }
    }

    /// A patch whose edge is never quite straight.
    private func patch(_ p: [RugPoint], _ c: Int, _ rough: Double? = nil) {
        count += 1
        let r: Double = rough ?? wobble
        let n = Double(count) * 3.1
        var out: [RugPoint] = []
        for i in p.indices {
            let a = p[i]
            let b = p[i + 1 == p.count ? 0 : i + 1]
            let l: Double = hypot(b.x - a.x, b.y - a.y)
            let m = max(1, Int(RugMath.round(l / 3)))
            let e: Double = r * min(1, l / 6)
            for k in 0..<m {
                let f: Double = Double(k) / Double(m)
                let x: Double = RugMath.mix(a.x, b.x, f)
                let y: Double = RugMath.mix(a.y, b.y, f)
                let dx: Double = RugMath.noise(x / 4 + n, y / 4) - 0.5
                let dy: Double = RugMath.noise(x / 4 + n + 40, y / 4 + 9) - 0.5
                out.append(P(x + dx * 2 * e, y + dy * 2 * e))
            }
        }
        paint(out, c)
    }

    private func box(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ dye: Int, _ rough: Double? = nil) {
        patch([P(a, b), P(c, b), P(c, d), P(a, d)], dye, rough)
    }

    /// A stroke whose pressure changes.
    private func stroke(_ a: RugPoint, _ b: RugPoint, _ thick: Double, _ c: Int) {
        count += 1
        let n = Double(count)
        let length: Double = hypot(b.x - a.x, b.y - a.y)
        let l: Double = length == 0 ? 1 : length
        let m = max(2, Int((l / 4).rounded(.up)))
        let nx: Double = -(b.y - a.y) / l
        let ny: Double = (b.x - a.x) / l
        var one: [RugPoint] = []
        var other: [RugPoint] = []
        for i in 0...m {
            let f: Double = Double(i) / Double(m)
            let off: Double = (RugMath.noise(f * l / 16 + n * 7, 3) - 0.5) * wobble * 1.3
            let x: Double = RugMath.mix(a.x, b.x, f) + nx * off
            let y: Double = RugMath.mix(a.y, b.y, f) + ny * off
            let e: Double = thick / 2 * (0.72 + 0.56 * RugMath.noise(f * l / 7 + n * 5, 8))
            one.append(P(x + nx * e, y + ny * e))
            other.append(P(x - nx * e, y - ny * e))
        }
        paint(one + other.reversed(), c)
    }

    /// The right half of a stepped diamond around 0, then the left one.
    private func steps(_ s: Int, _ cx: Double, _ cy: Double) -> [RugPoint] {
        var o: [RugPoint] = []
        for i in -s..<s {
            let h = Double(i < 0 ? s + i + 1 : s - i)
            o.append(P(h * cx, Double(i) * cy))
            o.append(P(h * cx, Double(i + 1) * cy))
        }
        return o + o.map { P(-$0.x, -$0.y) }
    }

    private func stepped(_ x: Double, _ y: Double, _ s: Int, _ cx: Double, _ cy: Double, _ c: Int) {
        patch(steps(s, cx, cy).map { P(x + $0.x, y + $0.y) }, c, wobble * 0.5)
    }

    private func diamond(_ x: Double, _ y: Double, _ a: Double, _ b: Double, _ c: Int) {
        patch([P(x - a, y), P(x, y - b), P(x + a, y), P(x, y + b)], c, wobble * 0.5)
    }

    private func ring(_ d0: Double, _ d1: Double, _ d: RugDye) {
        let w = Self.wide, l = Self.long
        box(d0, d0, w - d0, d1, code(d), 0)
        box(d0, l - d1, w - d0, l - d0, code(d), 0)
        box(d0, d0, d1, l - d0, code(d, true), 0)
        box(w - d1, d0, w - d0, l - d0, code(d, true), 0)
    }

    private func frame(_ e: Double, _ t: Double) {
        let w = Self.wide, l = Self.long, h = t / 2
        let ink = code(.ink)
        stroke(P(e - h, e), P(w - e + h, e), t, ink)
        stroke(P(w - e, e), P(w - e, l - e), t, ink)
        stroke(P(w - e + h, l - e), P(e - h, l - e), t, ink)
        stroke(P(e, l - e), P(e, e), t, ink)
    }

    private static func against(_ d: RugDye) -> RugDye { d == .paper ? .ink : .paper }
    private static func second(_ d: RugDye) -> RugDye { d == .red ? .ink : .red }

    // MARK: The whole rug

    private func draw() {
        let w = Self.wide, l = Self.long
        let sides: [Side] = [
            Side(length: w, upright: false, at: { P($0, $1) }),
            Side(length: w, upright: false, at: { P(w - $0, l - $1) }),
            Side(length: l, upright: true, at: { P($1, l - $0) }),
            Side(length: l, upright: true, at: { P(w - $1, $0) })
        ]
        ring(0, 3.6, design.edge)
        for side in sides { drawTeeth(side) }
        ring(11.5, 28.5, design.border)
        frame(11, 1.4)
        frame(29, 1.4)
        for side in sides { drawBorder(side) }
        for side in sides { drawCorner(side) }
        for side in sides { drawBeads(side) }
        frame(35.2, 1.3)
        drawField()
        frame(35.6, 1.6)
    }

    private func drawTeeth(_ side: Side) {
        let f = side.at
        let e: Double = 4.6
        let m = Int(RugMath.round((side.length - 2 * e) / 6.2))
        let t: Double = (side.length - 2 * e) / Double(m)
        let c = code(design.edge == .ink ? .red : .ink, side.upright)
        for i in 0..<m {
            let a: Double = e + Double(i) * t
            switch design.teeth {
            case 0:
                patch([f(a + 0.3, 5), f(a + t - 0.3, 5), f(a + t / 2, 9.6)], c, 0.15)
            case 1:
                patch([f(a + 0.8, 5.6), f(a + t * 0.58, 5.6), f(a + t * 0.9, 8.9), f(a + t * 0.32, 8.9)], c, 0.15)
            default:
                if i % 2 == 0 {
                    let b: Double = a + t + 1.2
                    patch([f(a + 0.6, 5.7), f(b, 5.7), f(b, 8.7), f(a + 0.6, 8.7)], c, 0.2)
                }
            }
        }
    }

    private func drawBorder(_ side: Side) {
        let f = side.at
        let bm: Double = 20
        let g: Double = 8.5 - 1.2
        let c1 = code(Self.against(design.border), side.upright)
        let c2 = code(Self.second(design.border), side.upright)
        let ground = code(design.border, side.upright)
        let each: Double = design.borderForm == 5 ? 9 : (design.borderForm == 2 ? 12 : 17)
        let n = Int(RugMath.round((side.length - 2 * bm) / each))
        let t: Double = (side.length - 2 * bm) / Double(n)
        let hw: Double = t / 2

        func star(_ a: Double, _ r: Double, _ c: Int) {
            let st = max(3, Int(RugMath.round(r / 2)))
            let size: Double = r / Double(st)
            var o: [RugPoint] = []
            for i in -st..<st {
                let h: Double = Double(i < 0 ? st + i + 1 : st - i) * size
                o.append(P(h, Double(i) * size))
                o.append(P(h, Double(i + 1) * size))
            }
            o += o.map { P(-$0.x, -$0.y) }
            patch(o.map { f(a + $0.x, bm + $0.y) }, c, wobble * 0.4)
        }

        for i in 0..<n {
            let a: Double = bm + (Double(i) + 0.5) * t
            let odd = i % 2 == 1
            switch design.borderForm {
            case 0:
                star(a, g, c1)
                star(a, g * 0.66, c2)
                star(a, g * 0.3, c1)
                for s in [-1.0, 1.0] {
                    patch([f(a + hw - 3.4, bm + s * g), f(a + hw + 3.4, bm + s * g), f(a + hw, bm + s * (g - 4.2))], c1, 0.15)
                }
            case 1:
                let u: Double = g * 0.9
                let lines: [(Int, Double)] = [(c1, 4), (c2, 1.3)]
                for (c, k) in lines {
                    let h: Double = k / 2
                    let low: Double = bm + u
                    let high: Double = bm - u
                    patch([f(a - hw, low - h - 1), f(a, high - h + 1), f(a + hw, low - h - 1),
                           f(a + hw, low + h - 1), f(a, high + h + 1), f(a - hw, low + h - 1)], c, 0.15)
                }
                let y: Double = bm + g * 0.45
                patch([f(a - 3.4, y), f(a, y - 3.4), f(a + 3.4, y), f(a, y + 3.4)], c2, 0.1)
            case 2:
                patch([f(a - hw + 0.4, bm + g), f(a + hw - 0.4, bm + g), f(a, bm - g + 1.5)], c1, 0.2)
                patch([f(a - hw * 0.42, bm + g - 1.6), f(a + hw * 0.42, bm + g - 1.6), f(a, bm - g * 0.05)], c2, 0.15)
            case 3:
                let k: Double = hw * 0.42
                let halves: [(Double, Int)] = [(-hw * 0.5, c1), (hw * 0.5, c2)]
                for (o, c) in halves {
                    let m: Double = a + o
                    patch([f(m - k, bm - g), f(m, bm - g), f(m + k, bm), f(m, bm + g), f(m - k, bm + g), f(m, bm)], c, 0.2)
                }
            case 4:
                let x0: Double = a - hw + 0.9
                let x1: Double = a + hw - 0.9
                let y0: Double = bm - g + 0.4
                let y1: Double = bm + g - 0.4
                patch([f(x0, y0), f(x1, y0), f(x1, y1), f(x0, y1)], odd ? c1 : c2, 0.25)
                star(a, g * 0.78, ground)
                star(a, g * 0.42, odd ? c2 : c1)
            default:
                let h: Double = g * 0.5
                patch([f(a - hw - h + 0.4, bm + g), f(a - h, bm + g), f(a + h, bm - g), f(a - hw + h + 0.4, bm - g)], c1, 0.2)
                if odd {
                    let b: Double = a + hw * 0.6
                    patch([f(a + 0.5 - h, bm + g), f(b - h, bm + g), f(b + h, bm - g), f(a + 0.5 + h, bm - g)], c2, 0.2)
                }
            }
        }
    }

    private func drawCorner(_ side: Side) {
        let f = side.at
        patch([f(11.5, 11.5), f(28.5, 11.5), f(28.5, 28.5), f(11.5, 28.5)], 0, 0)
        let e: Double = 7
        let parts: [(Double, RugDye)] = [(e, .ink), (e * 0.62, .paper), (e * 0.34, .red)]
        for (r, d) in parts {
            patch([f(20 - r, 20), f(20, 20 - r), f(20 + r, 20), f(20, 20 + r)], code(d), 0.15)
        }
    }

    private func drawBeads(_ side: Side) {
        let f = side.at
        let e: Double = 31
        let m = Int(RugMath.round((side.length - 2 * e) / 4.4))
        let t: Double = (side.length - 2 * e) / Double(m)
        let ink = code(.ink)
        for i in 0...m {
            let a: Double = e + Double(i) * t
            switch design.beads {
            case 0:
                patch([f(a - 1.4, 30.4), f(a + 0.5, 30.4), f(a + 1.4, 33.6), f(a - 0.5, 33.6)], ink, 0.12)
            case 1:
                let c = i % 2 == 1 ? ink : code(.red, side.upright)
                patch([f(a - 1.1, 30.8), f(a + 1.1, 30.8), f(a + 1.1, 33.2), f(a - 1.1, 33.2)], c, 0.15)
            default:
                if i % 3 != 0 {
                    patch([f(a - 1.7, 31.1), f(a + 1.7, 31.1), f(a + 1.7, 32.9), f(a - 1.7, 32.9)], ink, 0.12)
                }
            }
        }
    }

    // MARK: The field with the niche

    private static let f0: Double = 36
    private static let f1: Double = 114
    private static let g1: Double = 204
    private static let mx: Double = 75

    private static func niche(_ form: Int) -> Niche {
        let fh: Double = 39
        switch form {
        case 0: return Niche(half: fh - 8, shoulder: 118, tip: 56, steps: 8)
        case 1: return Niche(half: fh - 7, shoulder: 92, tip: 58, steps: 5)
        case 2: return Niche(half: fh - 8, shoulder: 112, tip: 52, steps: 0)
        case 3: return Niche(half: fh - 7, shoulder: 108, tip: 52, steps: 6, neck: true)
        default: return Niche(half: fh - 11, shoulder: 106, tip: 60, steps: 6)
        }
    }

    /// The outline of the niche, `o` wider than it is.
    private func outline(_ n: Niche, _ o: Double) -> [RugPoint] {
        let hw: Double = n.half + o
        let sh: Double = n.shoulder - o * 0.5
        let tip: Double = n.tip - o * 1.35
        let st = Double(n.steps)
        var a: [RugPoint] = [P(hw, Self.g1)]
        if n.neck {
            a += [P(hw, sh + 4), P(hw - 9, sh + 4), P(hw - 9, sh - 10), P(hw - 4, sh - 10), P(hw - 4, sh - 15)]
            let k: Double = hw - 4
            let rise: Double = (sh - 15 - tip) / st
            for i in 1...n.steps {
                let x: Double = k * (1 - Double(i) / (st + 0.6))
                let y: Double = sh - 15 - Double(i - 1) * rise
                a += [P(x, y), P(x, y - rise)]
            }
        } else if n.steps == 0 {
            a += [P(hw, sh), P(1.2, tip)]
        } else {
            let rise: Double = (sh - tip) / (st + 1)
            for i in 0...n.steps {
                let x: Double = hw * (1 - Double(i) / (st + 0.55))
                let y: Double = sh - Double(i) * rise
                a += [P(x, y), P(x, y - rise)]
            }
        }
        let right = a.map { P(Self.mx + $0.x, $0.y) }
        let left = a.reversed().map { P(Self.mx - $0.x, $0.y) }
        return right + left
    }

    /// Half the width of the niche at a height.
    private func half(_ n: Niche, _ y: Double) -> Double {
        if y > n.shoulder { return n.half }
        if y < n.tip { return 0 }
        return n.half * (y - n.tip) / (n.shoulder - n.tip)
    }

    private func drawField() {
        let n = Self.niche(design.nicheForm)
        let ground = design.corners
        box(Self.f0, Self.f0, Self.f1, Self.g1, code(ground), 0.2)
        drawCorners(ground)
        let line: RugDye = ground == .ink ? .paper : .ink
        patch(outline(n, 6.2), code(ground), 0)
        patch(outline(n, 4.6), code(line, true), 0.3)
        patch(outline(n, 2.4), code(line == .ink ? .paper : .ink), 0.25)
        patch(outline(n, 0.6), code(design.niche, true), 0.35)
        drawFilling(n)
    }

    private func drawCorners(_ ground: RugDye) {
        let c1 = code(Self.against(ground))
        let c2 = code(Self.second(ground))
        let f0 = Self.f0, f1 = Self.f1, g1 = Self.g1
        let form = design.cornerForm
        if form == 2 {
            var y: Double = f0 + 5
            while y < g1 {
                stroke(P(f0, y), P(f1, y), 2.2, c1)
                y += 7
            }
            return
        }
        if form == 4 {
            var y: Double = f0 + 4
            while y < g1 + 4 {
                for i in 0..<10 {
                    let odd = i % 2 == 1
                    let a: Double = f0 + (f1 - f0) * Double(i) / 10
                    let b: Double = f0 + (f1 - f0) * Double(i + 1) / 10
                    stroke(P(a, y + (odd ? -3 : 2)), P(b, y + (odd ? 2 : -3)), 2, c1)
                }
                y += 9
            }
            return
        }
        let dx: Double = form == 0 ? 13 : 11
        for j in 0..<22 {
            let shift: Double = j % 2 == 1 ? 0.5 : 0
            let y: Double = f0 + 7 + Double(j * 8)
            for i in -1..<8 {
                let x: Double = Self.mx + (Double(i - 3) + shift) * dx
                if x < f0 + 4 || x > f1 - 4 || y > g1 - 3 { continue }
                let byRow = j % 2 == 1 ? c1 : c2
                switch form {
                case 0:
                    diamond(x, y, 4.6, 4.6, (i + j) % 2 != 0 ? c1 : c2)
                    diamond(x, y, 2, 2, code(ground))
                case 1:
                    box(x - 1.7, y - 1.7, x + 1.7, y + 1.7, (i + j) % 3 != 0 ? c1 : c2, 0.3)
                case 3:
                    patch([P(x - 4, y + 3), P(x + 4, y + 3), P(x, y - 3.6)], byRow, 0.2)
                default:
                    patch([P(x - 4.6, y + 2.4), P(x, y - 2.2), P(x + 4.6, y + 2.4),
                           P(x + 4.6, y + 4.8), P(x, y + 0.4), P(x - 4.6, y + 4.8)], byRow, 0.2)
                }
            }
        }
    }

    private func drawFilling(_ n: Niche) {
        let c1 = code(Self.against(design.niche), true)
        let c2 = code(Self.second(design.niche), true)
        let ground = code(design.niche, true)
        let mx = Self.mx, hw = n.half
        let bot: Double = Self.g1 - 5
        let top: Double = n.shoulder - 6
        switch design.filling {
        case 0:
            stroke(P(mx - hw + 5, bot), P(mx - hw + 5, n.shoulder + 6), 1.3, c1)
            stroke(P(mx + hw - 5, bot), P(mx + hw - 5, n.shoulder + 6), 1.3, c1)
            stroke(P(mx - hw + 5, bot), P(mx + hw - 5, bot), 1.3, c1)
            for i in 0..<3 { diamond(mx + Double(i - 1) * 12, bot - 8, 3.6, 3.6, c1) }
        case 1:
            let r: Double = min(hw - 7, 14)
            for i in 0..<3 {
                let y: Double = bot - r - 2 - Double(i) * (r * 2 + 2)
                if y - r < n.tip + 12 { break }
                stepped(mx, y, 5, r / 5, r / 5, c1)
                stepped(mx, y, 4, r / 6.2, r / 6.2, c2)
                stepped(mx, y, 3, r / 10, r / 10, c1)
            }
        case 2:
            drawTwig(n, bot, c1, c2)
        case 3:
            let t: Double = (hw - 3) * 2 / 6
            var y: Double = bot - 2
            var j = 0
            while y > top {
                for i in 0..<6 {
                    let odd = i % 2 == 1
                    let a: Double = mx - hw + 3 + Double(i) * t
                    stroke(P(a, y + (odd ? -5 : 0)), P(a + t, y + (odd ? 0 : -5)), 2.3, j % 2 == 1 ? c2 : c1)
                }
                y -= 9
                j += 1
            }
        case 4:
            var y: Double = bot - 3
            var j = 0
            while y > n.tip + 14 {
                let l: Double = max(0, half(n, y - 10) - 5)
                if l < 4 { break }
                let up: Double = l * 0.55
                patch([P(mx - l, y), P(mx, y - up), P(mx + l, y), P(mx + l, y + 3.6),
                       P(mx, y + 3.6 - up), P(mx - l, y + 3.6)], j % 2 == 1 ? c2 : c1, 0.25)
                y -= 11
                j += 1
            }
        case 5:
            for j in 0..<20 {
                let shift: Double = j % 2 == 1 ? 0.5 : 0
                let y: Double = bot - 4 - Double(j) * 6.6
                for i in -3...3 {
                    let x: Double = mx + (Double(i) + shift) * 11
                    let room: Double = min(half(n, y - 4), hw) - 5
                    if abs(x - mx) > room || y < n.tip + 12 { continue }
                    diamond(x, y, 4, 4, j % 4 < 2 ? c1 : c2)
                    if fine { diamond(x, y, 1.6, 1.6, ground) }
                }
            }
        case 6:
            let r: Double = hw - 5
            let tall: Double = r * 1.35
            let y: Double = (top + bot) / 2 + 4
            stepped(mx, y, 8, r / 8, tall / 8, c1)
            stepped(mx, y, 7, r / 9.6, tall / 9.6, ground)
            stepped(mx, y, 5, r / 8.4, tall / 8.4, c2)
            stepped(mx, y, 3, r / 9, r * 1.3 / 9, c1)
            for s in [-1.0, 1.0] { diamond(mx, y + s * (tall + 6), 3, 3.6, c1) }
        default:
            for i in -2...2 {
                let x: Double = mx + Double(i) * hw / 2.9
                let end: Double
                switch abs(i) {
                case 0: end = n.tip + 16
                case 1: end = n.tip + 32 + (n.shoulder - n.tip) * 0.35
                default: end = n.shoulder + 4
                }
                stroke(P(x, bot), P(x, end), 3.2, abs(i) == 1 ? c2 : c1)
            }
        }
    }

    /// An olive twig. Its leaves take turns, so it never looks like a fir or a candlestick.
    private func drawTwig(_ n: Niche, _ bot: Double, _ c1: Int, _ c2: Int) {
        let mx = Self.mx
        let end: Double = n.tip + 13
        func bend(_ y: Double) -> Double { mx + sin((bot - y) / (bot - end) * 5.2) * 1.7 }
        var y: Double = bot + 1
        while y > end {
            stroke(P(bend(y), y), P(bend(y - 6), max(end, y - 6)), y > bot - 40 ? 3 : 2.2, c1)
            y -= 6
        }
        let lengths: [Double] = [1, 0.84, 0.94, 0.78]
        for i in 0..<14 {
            let y: Double = bot - 7 - Double(i) * (bot - end - 16) / 13.5
            let s: Double = i % 2 == 1 ? 1 : -1
            let x0: Double = bend(y)
            let l: Double = min(half(n, y - 9) - 6, n.half - 6) * lengths[i % 4]
            if l < 4 { continue }
            let x2: Double = mx + s * l
            let y2: Double = y - l * 0.5
            stroke(P(x0, y), P(x2, y2), 1.3, c1)
            for u in [0.34, 0.62, 0.94] {
                let x: Double = RugMath.mix(x0, x2, u)
                let yb: Double = RugMath.mix(y, y2, u)
                let leaves: [Double] = u > 0.9 ? [-1] : [-1, 1]
                for o in leaves {
                    patch([P(x, yb), P(x + s * 2, yb + o * 3.4 - 1),
                           P(x + s * 7, yb + o * 5.4 - 2.4), P(x + s * 4.6, yb + o * 1.6 - 1.4)], c1, 0.1)
                }
            }
            if i % 3 == 1 {
                diamond(RugMath.mix(x0, x2, 0.5), RugMath.mix(y, y2, 0.5) + 4, 2.2, 2.6, c2)
            }
        }
        patch([P(mx - 2, end + 2), P(mx + 1, end - 7), P(mx + 3, end + 2)], c1, 0.1)
    }
}

/// The pattern in ink: the brush runs dry and the paper shows through.
struct RugCloth {
    let width: Int
    let height: Int
    /// Red and ink, 0 to 255, for every pixel.
    let dye: [UInt8]
    /// How wet the brush was, makes the shadow uneven.
    let wash: [Float]

    /// The rug of a name. scale: pixels per point, size: points per unit of the pattern.
    init(_ name: String, scale: Double, size: Double, night: Bool, fine: Bool = false) {
        let mask = RugWeaver.weave(RugDesign(name), scale: scale * size, wobble: 0.42 / max(0.6, size), fine: fine)
        self.init(mask, scale: scale, night: night, shift: RugMath.number(name) % 53)
    }

    init(_ mask: RugMask, scale q: Double, night: Bool, shift: Int) {
        let w = mask.width, h = mask.height
        let s = Double(shift)
        let step = 4
        let gw = (w + step - 1) / step + 2
        let gh = (h + step - 1) / step + 2
        // Bristles leave long streaks, so a coarse grid is enough along them.
        var along = [Float](repeating: 0, count: w * gh)
        var across = [Float](repeating: 0, count: gw * h)
        var pool = [Float](repeating: 0, count: gw * gh)
        for j in 0..<gh {
            let y: Double = Double(j * step) / q
            for x in 0..<w {
                let dx: Double = Double(x) / q
                let coarse: Double = (RugMath.noise(dx * 0.95 + 50 + s, y / 50) - 0.5) * 1.1
                let fine: Double = (RugMath.noise(dx * 2.6 + 90 + s, y / 85) - 0.5) * 0.6
                along[j * w + x] = Float(coarse + fine)
            }
        }
        for y in 0..<h {
            let dy: Double = Double(y) / q
            for i in 0..<gw {
                let x: Double = Double(i * step) / q
                let coarse: Double = (RugMath.noise(dy * 0.95 + 20 + s, x / 50) - 0.5) * 1.1
                let fine: Double = (RugMath.noise(dy * 2.6 + 70 + s, x / 85) - 0.5) * 0.6
                across[y * gw + i] = Float(coarse + fine)
            }
        }
        for j in 0..<gh {
            let y: Double = Double(j * step) / q
            for i in 0..<gw {
                let x: Double = Double(i * step) / q
                let wide: Double = (RugMath.noise(x / 34 + 5 + s, y / 34) - 0.5) * 0.36
                let small: Double = (RugMath.noise(x / 9 + 15, y / 9 + s) - 0.5) * 0.16
                pool[j * gw + i] = Float(wide + small)
            }
        }
        let bristle: Double = night ? 0.56 : 0.5
        let rough: Double = night ? 0.6 : 0.54
        let grain = RugMath.grain
        let g1 = Double((shift * 37) & 511)
        var dye = [UInt8](repeating: 0, count: w * h * 2)
        var wash = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            let rib: Double = 0.07 * cos(Double(y) / q * 2 * Double.pi / 2.5)
            let j = y / step
            let fy: Double = Double(y % step) / Double(step)
            let gy: Double = Double(y) / q * 2 + g1
            for x in 0..<w {
                let o = y * w + x
                let i = x / step
                let fx: Double = Double(x % step) / Double(step)
                let g = Double(grain[RugMath.grainIndex(Double(x) / q * 2 + g1, gy)])
                let p = j * gw + i
                let top: Double = RugMath.mix(Double(pool[p]), Double(pool[p + 1]), fx)
                let low: Double = RugMath.mix(Double(pool[p + gw]), Double(pool[p + gw + 1]), fx)
                let l: Double = RugMath.mix(top, low, fy)
                wash[o] = Float(l * 1.1 + (g - 0.5) * 0.3)
                let a = Int(mask.dye[o * 3])
                let b = Int(mask.dye[o * 3 + 1])
                let k = Int(mask.dye[o * 3 + 2])
                if a == 0 && b == 0 && k == 0 { continue }
                let bv: Double = RugMath.mix(Double(along[j * w + x]), Double(along[j * w + w + x]), fy)
                if a > 0 || b > 0 {
                    let bh: Double = RugMath.mix(Double(across[y * gw + i]), Double(across[y * gw + i + 1]), fx)
                    let much: Double = Double(a + b) / 255
                    let load: Double = 1.1 + l + (a > b ? bh : bv) * bristle + rib
                    let wet: Double = RugMath.clamp((much * load - g * rough - 0.12) / 0.3)
                    dye[o * 2] = UInt8(min(255, wet * (0.9 + 0.14 * (l + 0.5)) * 255))
                }
                if k > 0 {
                    let load: Double = 1.22 + l + bv * 0.35 + rib
                    let wet: Double = RugMath.clamp((Double(k) / 255 * load - g * rough - 0.12) / 0.3)
                    dye[o * 2 + 1] = UInt8(wet * 255)
                }
            }
        }
        width = w
        height = h
        self.dye = dye
        self.wash = wash
    }

    /// The colour at a place of the cloth (in pixels), s = how dark it lies. 0xBBGGRR.
    @inline(__always) func colour(_ x: Double, _ y: Double, _ s: Double, _ palette: [UInt32]) -> UInt32 {
        let u: Double = RugMath.clamp(x - 0.5, 0, Double(width) - 1.01)
        let v: Double = RugMath.clamp(y - 0.5, 0, Double(height) - 1.01)
        let a = Int(u), b = Int(v)
        let f: Double = u - Double(a)
        let g: Double = v - Double(b)
        let o = b * width + a
        let p = o * 2
        let n = p + width * 2
        let redTop: Double = Double(dye[p]) * (1 - f) + Double(dye[p + 2]) * f
        let redLow: Double = Double(dye[n]) * (1 - f) + Double(dye[n + 2]) * f
        let inkTop: Double = Double(dye[p + 1]) * (1 - f) + Double(dye[p + 3]) * f
        let inkLow: Double = Double(dye[n + 1]) * (1 - f) + Double(dye[n + 3]) * f
        let red = Int(redTop * (1 - g) + redLow * g)
        let ink = Int(inkTop * (1 - g) + inkLow * g)
        let dark = RugInk.step(s + Double(wash[o]))
        return palette[dark << 10 | (ink >> 3) << 5 | red >> 3]
    }
}

/// The colours of the drawn rugs.
enum RugInk {
    /// Outlines and joints: in both modes dark.
    static func outline(_ night: Bool) -> RugColour { night ? RugColour(9, 6, 7) : RugColour(23, 19, 18) }
    static func fringe(_ night: Bool) -> RugColour { night ? RugColour(235, 230, 220) : RugColour(23, 21, 20) }

    static func palette(_ night: Bool) -> [UInt32] { night ? dark : light }

    private static let light = make([253, 252, 249], [138, 136, 143], [178, 30, 52], [84, 9, 26], [24, 19, 20], [10, 6, 8])
    private static let dark = make([27, 20, 20], [7, 5, 5], [200, 54, 70], [74, 12, 24], [240, 234, 224], [124, 112, 106])

    /// 32 steps of shadow, of ink and of red.
    private static func make(_ paper: [Double], _ paperDark: [Double], _ red: [Double], _ redDark: [Double],
                             _ ink: [Double], _ inkDark: [Double]) -> [UInt32] {
        var all = [UInt32](repeating: 0, count: 32768)
        for s in 0..<32 {
            let e: Double = Double(s) / 31
            for k in 0..<32 {
                for r in 0..<32 {
                    var c: UInt32 = 0
                    for i in 0..<3 {
                        let p: Double = RugMath.mix(paper[i], paperDark[i], e)
                        let a: Double = RugMath.mix(p, RugMath.mix(red[i], redDark[i], e), Double(r) / 31)
                        let b: Double = RugMath.mix(a, RugMath.mix(ink[i], inkDark[i], e), Double(k) / 31)
                        c |= UInt32(b + 0.5) << UInt32(8 * i)
                    }
                    all[s << 10 | k << 5 | r] = c
                }
            }
        }
        return all
    }

    /// Three washes with soft edges, 0 to 31.
    static func step(_ s: Double) -> Int {
        let a: Double = RugMath.smooth(RugMath.clamp((s + 0.1) / 0.3))
        let b: Double = RugMath.smooth(RugMath.clamp((s - 0.4) / 0.2))
        let c: Double = RugMath.smooth(RugMath.clamp((s - 0.88) / 0.24))
        return Int(31 * RugMath.clamp(0.27 * a + 0.36 * b + 0.37 * c) + 0.5)
    }
}
