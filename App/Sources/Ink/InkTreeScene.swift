import Foundation

/// A corner on the sheet of stamps. The layout is also in the shader (InkTreeShader).
struct InkTreeVertex {
    var x: Float
    var y: Float
    var u: Float
    var v: Float
    /// Colour of the ink and its strength: red lowest, strength highest byte.
    var color: UInt32
}

/// The line of the branch.
struct InkTreeBranch {
    let line: [Double]
    let width: [Double]

    func height(_ x: Double) -> Double { Self.at(line, x) }
    func thick(_ x: Double) -> Double { Self.at(width, x) }

    private static func at(_ f: [Double], _ x: Double) -> Double {
        let i: Double = InkTreeMath.clamp(x + 20, 0, 350)
        let a = Int(i)
        return InkTreeMath.mix(f[a], f[a + 1], i - Double(a))
    }
}

/// The voice as wind: how strong it is, so many points away from the trunk.
struct InkTreeWind {
    private var strength = [Double](repeating: 0, count: 128)

    mutating func blow(_ t: Double, _ voice: (Double) -> Double) {
        for i in 0..<128 {
            var sum = 0.0
            for j in 0..<6 {
                sum += voice(t - Double(i) * 0.04 - Double(j) * 0.13) * Double(6 - j)
            }
            strength[i] = sum / 21
        }
    }

    func at(_ far: Double) -> Double {
        let d: Double = InkTreeMath.clamp(far / 8, 0, 126.9)
        let i = Int(d)
        return InkTreeMath.mix(strength[i], strength[i + 1], d - Double(i))
    }
}

/// Lays out one picture as triangles. Points of a 402 x 874 screen, y down.
///
/// Draw `stamps` up to `behindRug`, then the rug behind, then up to `beforeRug`,
/// then the rug in front, then the rest. Later lies on top; only the rug needs depth.
final class InkTreeScene {
    enum Motif { case tree, branch }

    struct Stamp {
        var u0 = 0.0, v0 = 0.0, u1 = 0.0, v1 = 0.0
        var w = 0.0, h = 0.0, ax = 0.0, ay = 0.0
    }

    private struct Hanging {
        let stamp: Stamp
        let x, y, angle, size, seen, phase: Double
    }

    private struct Twig {
        let px, py, far, phase: Double
        let free, front: Bool
        let wood: Stamp
        let under: Int
        let leaves: [Hanging]
        let olives: [Hanging]
    }

    private struct Spot {
        let x, y, z: Double
        init(_ a: [Double]) { x = a[0]; y = a[1]; z = a[2] }
        init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    }

    private struct Bead {
        let index: Int
        let at, from, to: Spot
    }

    private struct Line {
        var x, y, half: Double
        init(_ x: Double, _ y: Double, _ width: Double) { self.x = x; self.y = y; half = width / 2 }
    }

    private struct Crease {
        var row: Int
        var column: Int
        var line: [Line]
    }

    let motif: Motif
    let night: Bool
    let front: InkTreeRug
    let behind: InkTreeRug
    private(set) var stamps = ContiguousArray<InkTreeVertex>()
    private(set) var behindRug = 0
    private(set) var beforeRug = 0
    /// How far down the trunk has to reach (on short screens the picture is smaller).
    var ground = 874.0

    private let data: InkTreeData.Scene
    private let noise = InkTreeNoise()
    private let branch: InkTreeBranch
    private var wind = InkTreeWind()
    private var twigs: [Twig] = []
    private var beads: [[Bead]] = []
    private var threads: [[[Spot]]] = [[], []]
    private var beadStamps: [Stamp] = []
    private var beadWet: [Stamp] = []
    private var trunk = Stamp()
    private var limb = Stamp()
    private var imam = Stamp()
    private var imamWet = Stamp()
    private var tassel = Stamp()
    private var disc = Stamp()
    private var full = Stamp()

    private let ink: UInt32
    private let paper: UInt32
    private let red: UInt32
    private let edge: UInt32
    /// Left of this x the branch gives way.
    private static let trunkAt = 318.0
    private static let tasbihAt = 58.0
    private static let tau = Double.pi * 2

    init(_ all: InkTreeData, motif: Motif, night: Bool) {
        self.motif = motif
        self.night = night
        data = all.scene
        branch = InkTreeBranch(line: all.scene.line, width: all.scene.thick)
        front = InkTreeRug(front: true, branch: branch, noise: noise)
        behind = InkTreeRug(front: false, branch: branch, noise: noise)
        ink = Self.rgb(night ? 0xEBE6DC : 0x171514)
        paper = Self.rgb(night ? 0x0D0B0B : 0xF5F4F2)
        red = Self.rgb(night ? 0xD8475A : 0xA81C34)
        edge = Self.rgb(night ? 0x090607 : 0x171312)
        stamps.reserveCapacity(24_000)
        unpack(night ? all.night : all.day)
    }

    private func unpack(_ sheet: InkTreeData.Sheet) {
        let w: Double = sheet.size[0]
        let h: Double = sheet.size[1]
        func stamp(_ name: String) -> Stamp {
            guard let a = sheet.at[name], a.count == 8 else { return Stamp() }
            return Stamp(u0: a[0] / w, v0: a[1] / h, u1: (a[0] + a[2]) / w, v1: (a[1] + a[3]) / h,
                         w: a[4], h: a[5], ax: a[6], ay: a[7])
        }
        func hanging(_ i: InkTreeData.Hanging) -> Hanging {
            Hanging(stamp: stamp(i.s), x: i.v[0], y: i.v[1], angle: i.v[2], size: i.v[3], seen: i.v[4], phase: i.v[5])
        }
        for t in motif == .tree ? data.twigs : data.waitTwigs {
            // The wood turns around the place where it grows.
            var wood = stamp(t.wood)
            wood.ax += t.px
            wood.ay += t.py
            twigs.append(Twig(px: t.px, py: t.py, far: t.far, phase: t.phase, free: t.free, front: t.front, wood: wood,
                              under: t.under, leaves: t.leaves.map(hanging), olives: t.olives.map(hanging)))
        }
        disc = stamp("disc")
        full = stamp("full")
        trunk = stamp("trunk")
        limb = stamp(motif == .tree ? "branch" : "wait")
        imam = stamp("imam0")
        imamWet = stamp("imam1")
        tassel = stamp("tassel")
        beadStamps = (0..<11).map { stamp("a\($0)") }
        beadWet = (0..<11).map { stamp("b\($0)") }

        let back = data.beads.filter { $0.back }.sorted { $0.at[1] > $1.at[1] }
        let near = data.beads.filter { !$0.back }.sorted { a, b in
            a.at[2] == b.at[2] ? a.at[1] < b.at[1] : a.at[2] < b.at[2]
        }
        beads = [near, back].map { list in
            list.map { Bead(index: $0.s, at: Spot($0.at), from: Spot($0.from), to: Spot($0.to)) }
        }
        var before: Bool?
        for p in data.thread {
            let side: Int = p.back ? 1 : 0
            if p.back != before { threads[side].append([]) }
            threads[side][threads[side].count - 1].append(Spot(p.at))
            before = p.back
        }
    }

    // MARK: One picture

    /// `voice` is how loud it was at a time, 0 to 1.
    func lay(out t: Double, voice: (Double) -> Double) {
        stamps.removeAll(keepingCapacity: true)
        wind.blow(t, voice)
        if motif == .tree { layTree(t) } else { layBranch(t) }
    }

    private func layTree(_ t: Double) {
        let push: Double = wind.at(120) * 3.4 * sin(t * 1.3) + 0.9 * sin(t * 0.6)
        let spring: (Double) -> Double = { x in
            x >= Self.trunkAt ? 0 : pow((Self.trunkAt - x) / Self.trunkAt, 1.5) * push
        }
        for twig in twigs where !twig.front { lay(twig, t, spring) }

        front.move(t, wind: wind, branch: branch, spring: spring)
        behind.move(t, wind: wind, branch: branch, spring: spring)
        let covered: [Double] = front.coveredTo()
        let fringeBehind: UInt32 = Self.rgb(night ? 0x8B837B : 0x5B5657)
        layFringes(behind, t, fringeBehind) { x, y, _ in
            x > covered[Int(InkTreeMath.clamp(y / 4, 0, 199))]
        }
        behindRug = stamps.count

        layBackEdge()
        layTasbih(t, spring, back: true)
        layLimb(x: -26, y: 166, to: Self.trunkAt + 1, spring)
        layTrunk()
        layFringes(front, t, ink) { x, y, z in self.front.sees(x, y, z) }
        layThickness()
        beforeRug = stamps.count

        layCreases()
        layTasbih(t, spring, back: false)
        layTassel(t, spring)
        for twig in twigs where twig.front { lay(twig, t, spring) }
    }

    private func layBranch(_ t: Double) {
        let push: Double = wind.at(120) * 4.2 * sin(t * 1.3) + sin(t * 0.6)
        let spring: (Double) -> Double = { x in pow(InkTreeMath.clamp((402 - x) / 402), 1.5) * push }
        for twig in twigs where !twig.front { lay(twig, t, spring) }
        layLimb(x: -16, y: 190, to: 404, spring)
        for twig in twigs where twig.front { lay(twig, t, spring) }
        behindRug = stamps.count
        beforeRug = stamps.count
    }

    // MARK: Wood and leaves

    private func lay(_ twig: Twig, _ t: Double, _ spring: (Double) -> Double) {
        let v: Double = twig.free ? 0 : spring(twig.px)
        let g0: Double = wind.at(twig.far + 30)
        let turn: Double = g0 * 0.045 * sin(t * 0.95 + twig.phase) + 0.008 * sin(t * 0.5 + twig.phase)
        let ca: Double = cos(turn)
        let sa: Double = sin(turn)

        func hang(_ b: Hanging, _ angle: Double, _ seen: Double) {
            let dx: Double = b.x - twig.px
            let dy: Double = b.y - twig.py
            place(b.stamp, x: twig.px + dx * ca - dy * sa, y: twig.py + v + dx * sa + dy * ca,
                  angle: angle + turn, size: b.size, seen: seen, ink)
        }
        func leaf(_ b: Hanging) {
            let r: Double = hypot(b.x - twig.px, b.y - twig.py)
            let g: Double = wind.at(twig.far + r * 1.5)
            let flutter: Double = 0.2 * sin(t * 1.35 - r * 0.02 + b.phase * 0.35) + 0.09 * sin(b.phase)
            let angle: Double = b.angle + g * flutter + 0.022 * sin(t * 0.6 + b.phase)
            hang(b, angle, b.seen * (1 + 0.12 * g * sin(t * 1.7 + b.phase)))
        }
        for b in twig.leaves.prefix(twig.under) { leaf(b) }
        place(twig.wood, x: twig.px, y: twig.py + v, angle: turn, size: 1, seen: 1, ink)
        for o in twig.olives {
            // Olives hang down, however the twig turns.
            let swing: Double = g0 * 0.2 * sin(t * 1.5 + o.phase) + 0.015 * sin(t * 0.8 + o.phase)
            hang(o, o.angle - turn + swing, 1)
        }
        for b in twig.leaves.dropFirst(twig.under) { leaf(b) }
    }

    private func layLimb(x x0: Double, y y0: Double, to end: Double, _ spring: (Double) -> Double) {
        let steps = 48
        let wide: Double = min(end - x0, limb.w)
        func corner(_ k: Int, _ low: Bool) -> InkTreeVertex {
            let far: Double = wide * Double(k) / Double(steps)
            return vertex(x0 + far, y0 + spring(x0 + far) + (low ? limb.h : 0),
                          InkTreeMath.mix(limb.u0, limb.u1, far / limb.w), low ? limb.v1 : limb.v0, ink)
        }
        for k in 0..<steps {
            quad(corner(k, false), corner(k + 1, false), corner(k, true), corner(k + 1, true))
        }
    }

    /// The trunk lies on its side on the sheet. Its foot is drawn out down to the ground.
    private func layTrunk() {
        let knee = 600.0
        let stretch: Double = max(1, (ground - knee) / (874 - knee))
        let down: [Double] = [0, knee + 4, trunk.w]
        func corner(_ k: Int, _ right: Bool) -> InkTreeVertex {
            let y: Double = k == 2 ? knee + (trunk.w - 4 - knee) * stretch : down[k] - 4
            return vertex(260 + (right ? trunk.h : 0), y,
                          InkTreeMath.mix(trunk.u0, trunk.u1, down[k] / trunk.w), right ? trunk.v1 : trunk.v0, ink)
        }
        for k in 0..<2 {
            quad(corner(k, false), corner(k, true), corner(k + 1, false), corner(k + 1, true))
        }
    }

    // MARK: The rug's edges

    private func layFringes(_ rug: InkTreeRug, _ t: Double, _ color: UInt32, _ shown: (Double, Double, Double) -> Bool) {
        let g: Double = wind.at(360)
        let first: Int = rug.rows * (InkTreeRug.columns + 1)
        let short: Double = rug.front ? 1 : 0.6
        for f in data.fringes {
            let u: Double = f[0] * Double(InkTreeRug.columns)
            let i: Int = first + Int(u)
            let k: Double = u - u.rounded(.down)
            let x: Double = InkTreeMath.mix(rug.x(i), rug.x(i + 1), k)
            let y: Double = InkTreeMath.mix(rug.y(i), rug.y(i + 1), k) + 2
            let z: Double = InkTreeMath.mix(rug.z(i), rug.z(i + 1), k)
            if !shown(x, y - 4, z) { continue }
            let lag: Double = g * 0.42 * sin(t * 1.1 - 4.3 + f[0] * 1.2) + 0.05 * sin(t * 0.55 - 2.6) + f[2]
            for n in 0..<4 {
                let b: Double = f[3 + n]
                let m: Double = Double(n) - 1.5
                let a1: Double = Double.pi / 2 - lag * 0.6 + m * 0.1 + b * 0.1
                let a2: Double = Double.pi / 2 - lag * 1.7 + m * 0.07 + b * 0.28
                let l: Double = f[1] * (0.9 + b * 0.25) * short * 0.5
                let x1: Double = x + cos(a1) * l
                let y1: Double = y + sin(a1) * l
                let x2: Double = x1 + cos(a2) * l
                let y2: Double = y1 + sin(a2) * l
                hair(x, y, x1, y1, x2, y2, 0.85 + b * 0.4, color)
            }
            dot(x, y + 2.6, 1.7, 2.1, 0, color)
        }
    }

    /// A thin curved stroke that ends in a point.
    private func hair(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double,
                      _ w: Double, _ color: UInt32) {
        func side(_ s: Double, _ f: Double) -> InkTreeVertex {
            let a: Double = (1 - f) * (1 - f)
            let b: Double = 2 * f * (1 - f)
            let c: Double = f * f
            return solid(a * (x0 + s * w) + b * (x1 + s * w) + c * (x2 + s * 0.2), a * y0 + b * y1 + c * y2, color)
        }
        var l = side(-1, 0)
        var r = side(1, 0)
        for k in 1...4 {
            let f: Double = Double(k) / 4
            let l2 = side(-1, f)
            let r2 = side(1, f)
            quad(l, r, l2, r2)
            l = l2
            r = r2
        }
    }

    private func layBackEdge() {
        var line: [Line] = []
        for j in InkTreeRug.onBranch...behind.rows {
            let o: Int = j * (InkTreeRug.columns + 1) + InkTreeRug.columns
            let k: Double = Double(line.count)
            line.append(Line(behind.x(o), behind.y(o), 1.5 * (0.6 + 0.8 * noise.at(k / 3, 5))))
        }
        ribbon(line, edge)
    }

    /// The thickness of the wool at the open right side.
    private func layThickness() {
        let color: UInt32 = Self.rgb(night ? 0x3A2C2B : 0xAAA5A2)
        var line: [Line] = []
        var last: (InkTreeVertex, InkTreeVertex)?
        for j in 2...front.rows {
            let o: Int = j * (InkTreeRug.columns + 1) + InkTreeRug.columns
            let top: Bool = j < 3
            let d: Double = (top ? 0.8 : 2.1) * (0.9 + 0.25 * noise.at(Double(j) / 4, 3))
            let x: Double = front.x(o)
            let y: Double = front.y(o)
            let outer: Double = y - (top ? -0.3 : 0.4)
            let pair = (solid(x - 0.6, y, color), solid(x + d, outer, color))
            if let last { quad(last.0, last.1, pair.0, pair.1) }
            last = pair
            let k: Double = Double(line.count)
            line.append(Line(x + d, outer, (top ? 0.4 : 1) * (0.6 + 0.7 * noise.at(k / 3, 9))))
        }
        ribbon(line, edge)
    }

    /// Ink lines where the wool turns away from us, at the left side and on top.
    private func layCreases() {
        let n1: Int = InkTreeRug.columns + 1
        let rug: InkTreeRug = front
        var all: [Crease] = []
        for j in (InkTreeRug.onBranch + 1)...rug.rows {
            for i in 1..<InkTreeRug.columns {
                let o: Int = j * n1 + i
                let x: Double = rug.x(o)
                let a: Double = x - rug.x(o - 1)
                let b: Double = rug.x(o + 1) - x
                if (a > 0) == (b > 0) { continue }
                let z: Double = rug.z(o)
                if z < (a > 0 ? rug.z(o + 1) : rug.z(o - 1)) { continue }
                var deep = 0.0
                for k in 1..<9 {
                    if i + k > InkTreeRug.columns || i - k < 0 { break }
                    deep = max(deep, a > 0 ? x - rug.x(o + k) : rug.x(o - k) - x)
                }
                let y: Double = rug.y(o)
                if !rug.sees(x, y, z) { continue }
                let point = Line(x, y, 2 * min(1, deep / 5))
                if let n = all.firstIndex(where: { $0.row == j - 1 && abs($0.column - i) < 4 }) {
                    all[n].row = j
                    all[n].column = i
                    all[n].line.append(point)
                } else {
                    all.append(Crease(row: j, column: i, line: [point]))
                }
            }
        }
        let bold: Double = night ? 2.6 : 2.2
        for n in all.indices {
            var line: [Line] = all[n].line
            let count: Int = line.count
            if count < 3 { continue }
            for i in 0..<count {
                let f: Double = Double(i) / Double(count - 1)
                let swell: Double = pow(sin(Double.pi * (0.08 + 0.84 * f)), 0.6)
                let dry: Double = 0.65 + 0.7 * noise.at(Double(i) / 3, Double(n * 3 + 1))
                line[i].half *= bold / 2 * swell * dry
            }
            ribbon(line, edge)
        }

        var left: [Line] = []
        for j in 0...rug.rows where rug.sees(rug.x(j * n1), rug.y(j * n1), rug.z(j * n1)) {
            let dry: Double = 0.6 + 0.8 * noise.at(Double(left.count) / 3, 2)
            left.append(Line(rug.x(j * n1), rug.y(j * n1), 1.7 * dry))
        }
        ribbon(left, night ? Self.rgb(0x4A1A20) : edge)

        var top: [Line] = []
        for i in 0..<n1 {
            var best: Int = i
            for j in 1..<6 where rug.y(j * n1 + i) < rug.y(best) { best = j * n1 + i }
            let dry: Double = 0.5 + 0.9 * noise.at(Double(i) / 4, 7)
            top.append(Line(rug.x(best), rug.y(best) + 0.2, 1.4 * dry))
        }
        ribbon(top, edge)
    }

    // MARK: The tasbih

    private func spot(_ p: Spot, _ t: Double, _ spring: (Double) -> Double) -> (x: Double, y: Double) {
        let g: Double = wind.at(400)
        let u: Double = max(0, p.y)
        var th = 0.0
        if p.z < 0 {
            th = g * 0.11 * sin(t * 1.15 + 1.5) + 0.014 * sin(t * 0.7 + 1)
        } else {
            th = swing(t)
        }
        let shake: Double = g * 1.1 * sin(t * 1.7 - u * 0.05) * min(1, u / 40)
        let x: Double = Self.tasbihAt + p.x - p.z * 0.62 + u * th + shake + (p.z < 0 ? u * 0.05 : 0)
        let hang: Double = branch.height(Self.tasbihAt) + spring(Self.tasbihAt)
        return (x, hang + p.y + p.z * InkTreeRug.down - u * th * th * 0.5)
    }

    private func swing(_ t: Double) -> Double {
        wind.at(400) * 0.15 * sin(t * 1.15 + 0.4) + 0.016 * sin(t * 0.7)
    }

    private func layTasbih(_ t: Double, _ spring: (Double) -> Double, back: Bool) {
        let side: Int = back ? 1 : 0
        let threadColor: UInt32 = back ? Self.rgb(night ? 0x7B746C : 0x8E8A88) : ink
        for thread in threads[side] {
            ribbon(thread.map { p in
                let o = spot(p, t, spring)
                return Line(o.x, o.y, 0.9)
            }, threadColor)
        }
        let size: Double = data.radius / data.stampRadius
        let pale: Double = back ? (night ? 0.5 : 0.52) : 1
        for b in beads[side] {
            let o = spot(b.at, t, spring)
            if b.index < 0 {
                if back && b.at.y < 0 { continue }
                let from = spot(b.from, t, spring)
                let to = spot(b.to, t, spring)
                let angle: Double = atan2(to.y - from.y, to.x - from.x)
                bar(o.x, o.y, 3, 7.8, angle, paper)
                dot(o.x, o.y, 1.05, 3.3, angle, Self.faded(red, back ? 0.55 : 1))
                continue
            }
            if back { dot(o.x, o.y, data.radius + 0.5, data.radius + 0.5, 0, paper) }
            place(beadStamps[b.index], x: o.x, y: o.y, angle: 0, size: size, seen: 1, Self.faded(ink, pale))
            // The voice runs through the beads and wets them.
            let wet: Double = wetness(wind.at(410 + max(0, b.at.y) * 2.2)) * pale
            if wet >= 0.03 {
                place(beadWet[b.index], x: o.x, y: o.y, angle: 0, size: size, seen: 1, Self.faded(ink, wet))
            }
        }
    }

    private func wetness(_ g: Double) -> Double { InkTreeMath.smooth(InkTreeMath.clamp((g - 0.1) * 1.9)) }

    private func layTassel(_ t: Double, _ spring: (Double) -> Double) {
        let g: Double = wind.at(400)
        let o = spot(Spot(0, data.low, data.high), t, spring)
        let angle: Double = -swing(t) * 1.25 + 0.03
        let s = 0.215
        let left: Double = o.x - sin(angle) * 58 * s - tassel.ax * s * 1.05
        let top: Double = o.y + cos(angle) * 58 * s - tassel.ay * s
        let rows = 14
        func corner(_ k: Int, _ right: Bool) -> InkTreeVertex {
            let e: Double = Double(k) / Double(rows)
            let blown: Double = g * 7 * sin(t * 1.2 - e * 1.5) + 0.8 * sin(t * 0.6 - e) - angle * 28
            let x: Double = left + pow(e, 1.5) * blown + (right ? tassel.w * s * 1.05 : 0)
            return vertex(x, top + e * tassel.h * s * 1.05, right ? tassel.u1 : tassel.u0,
                          InkTreeMath.mix(tassel.v0, tassel.v1, e), red)
        }
        for k in 0..<rows {
            quad(corner(k, false), corner(k, true), corner(k + 1, false), corner(k + 1, true))
        }
        place(imam, x: o.x, y: o.y, angle: angle, size: s, seen: 1, ink)
        let wet: Double = wetness(g)
        if wet >= 0.02 { place(imamWet, x: o.x, y: o.y, angle: angle, size: s, seen: 1, Self.faded(ink, wet)) }
    }

    // MARK: Triangles

    private func vertex(_ x: Double, _ y: Double, _ u: Double, _ v: Double, _ color: UInt32) -> InkTreeVertex {
        InkTreeVertex(x: Float(x), y: Float(y), u: Float(u), v: Float(v), color: color)
    }

    /// A point of a plain area.
    private func solid(_ x: Double, _ y: Double, _ color: UInt32) -> InkTreeVertex {
        vertex(x, y, (full.u0 + full.u1) / 2, (full.v0 + full.v1) / 2, color)
    }

    private func quad(_ a: InkTreeVertex, _ b: InkTreeVertex, _ c: InkTreeVertex, _ d: InkTreeVertex) {
        stamps.append(a)
        stamps.append(b)
        stamps.append(c)
        stamps.append(b)
        stamps.append(d)
        stamps.append(c)
    }

    /// Puts a stamp with its anchor at x, y. `seen` narrows it across (a leaf seen from the side).
    private func place(_ s: Stamp, x: Double, y: Double, angle: Double, size: Double, seen: Double, _ color: UInt32) {
        let c: Double = cos(angle) * size
        let n: Double = sin(angle) * size
        func corner(_ right: Bool, _ low: Bool) -> InkTreeVertex {
            let lx: Double = right ? s.w - s.ax : -s.ax
            let ly: Double = (low ? s.h - s.ay : -s.ay) * seen
            return vertex(x + c * lx - n * ly, y + n * lx + c * ly, right ? s.u1 : s.u0, low ? s.v1 : s.v0, color)
        }
        quad(corner(false, false), corner(true, false), corner(false, true), corner(true, true))
    }

    private func dot(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ angle: Double, _ color: UInt32) {
        place(disc, x: x, y: y, angle: angle, size: rx, seen: ry / rx, color)
    }

    private func bar(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ angle: Double, _ color: UInt32) {
        let c: Double = cos(angle)
        let n: Double = sin(angle)
        func corner(_ lx: Double, _ ly: Double) -> InkTreeVertex {
            solid(x + c * lx - n * ly, y + n * lx + c * ly, color)
        }
        quad(corner(-w / 2, -h / 2), corner(w / 2, -h / 2), corner(-w / 2, h / 2), corner(w / 2, h / 2))
    }

    /// A brush line of changing width, rounded between the points.
    private func ribbon(_ p: [Line], _ color: UInt32) {
        let n: Int = p.count
        if n < 3 { return }
        var sides: [(ax: Double, ay: Double, bx: Double, by: Double)] = []
        sides.reserveCapacity(n)
        for i in 0..<n {
            let a: Line = p[max(0, i - 1)]
            let b: Line = p[min(n - 1, i + 1)]
            let l: Double = hypot(b.x - a.x, b.y - a.y)
            let k: Double = l > 0 ? p[i].half / l : 0
            let ox: Double = -(b.y - a.y) * k
            let oy: Double = (b.x - a.x) * k
            sides.append((ax: p[i].x + ox, ay: p[i].y + oy, bx: p[i].x - ox, by: p[i].y - oy))
        }
        var start = sides[0]
        var l = solid(start.ax, start.ay, color)
        var r = solid(start.bx, start.by, color)
        func to(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double) {
            let l2 = solid(ax, ay, color)
            let r2 = solid(bx, by, color)
            quad(l, r, l2, r2)
            l = l2
            r = r2
        }
        for i in 1..<(n - 1) {
            let c = sides[i]
            let d = sides[i + 1]
            let end = (ax: (c.ax + d.ax) / 2, ay: (c.ay + d.ay) / 2, bx: (c.bx + d.bx) / 2, by: (c.by + d.by) / 2)
            to((start.ax + 2 * c.ax + end.ax) / 4, (start.ay + 2 * c.ay + end.ay) / 4,
               (start.bx + 2 * c.bx + end.bx) / 4, (start.by + 2 * c.by + end.by) / 4)
            to(end.ax, end.ay, end.bx, end.by)
            start = end
        }
        let e = sides[n - 1]
        to(e.ax, e.ay, e.bx, e.by)
    }

    // MARK: Colour

    private static func rgb(_ hex: UInt32) -> UInt32 {
        0xFF00_0000 | (hex & 0xFF) << 16 | (hex & 0xFF00) | (hex >> 16) & 0xFF
    }

    private static func faded(_ color: UInt32, _ strength: Double) -> UInt32 {
        let a = UInt32(InkTreeMath.clamp(strength) * 255 + 0.5)
        return color & 0x00FF_FFFF | a << 24
    }
}
