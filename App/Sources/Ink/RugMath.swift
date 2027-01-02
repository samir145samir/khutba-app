import Foundation

/// A point of a drawing, y downwards.
struct RugPoint: Equatable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// Chance that always comes out the same for the same start.
struct RugRandom {
    private var state: UInt32
    init(_ seed: Int) { state = UInt32(truncatingIfNeeded: seed) }
    mutating func next() -> Double {
        state = state &* 1_664_525 &+ 1_013_904_223
        return Double(state) / 4_294_967_296
    }
}

/// Noise, paper grain and small helpers of the ink drawings. Only Foundation,
/// so that the whole drawing can be checked without an iPhone.
enum RugMath {
    /// 4096 fixed numbers from 0 to 1. Never freed.
    private static let table: UnsafeMutablePointer<Float> = {
        let t = UnsafeMutablePointer<Float>.allocate(capacity: 4096)
        var s: UInt32 = 90210
        for i in 0..<4096 {
            s = s &* 1_664_525 &+ 1_013_904_223
            t[i] = Float(Double(s) / 4_294_967_296)
        }
        return t
    }()

    @inline(__always) static func hash(_ i: Int, _ j: Int) -> Double {
        Double(table[(i &* 157 &+ j &* 1201) & 4095])
    }
    @inline(__always) static func clamp(_ v: Double, _ a: Double = 0, _ b: Double = 1) -> Double {
        v < a ? a : (v > b ? b : v)
    }
    @inline(__always) static func mix(_ a: Double, _ b: Double, _ f: Double) -> Double { a + (b - a) * f }
    @inline(__always) static func smooth(_ f: Double) -> Double { f * f * (3 - 2 * f) }
    /// Rounds like the draft does: halves go up.
    @inline(__always) static func round(_ v: Double) -> Double { (v + 0.5).rounded(.down) }

    /// Soft noise from 0 to 1.
    static func noise(_ a: Double, _ b: Double) -> Double {
        let fa: Double = a.rounded(.down)
        let fb: Double = b.rounded(.down)
        let i = Int(fa)
        let j = Int(fb)
        let u: Double = smooth(a - fa)
        let v: Double = smooth(b - fb)
        let top: Double = mix(hash(i, j), hash(i + 1, j), u)
        let low: Double = mix(hash(i, j + 1), hash(i + 1, j + 1), u)
        return mix(top, low, v)
    }

    /// A lasting number for a text (FNV-1a).
    static func number(_ s: String) -> Int {
        var h: UInt32 = 2_166_136_261
        for c in s.utf16 {
            h ^= UInt32(c)
            h = h &* 16_777_619
        }
        return Int(h)
    }

    /// Paper grain, 512 x 512, every value from 0 to 1 equally often. Repeats without a seam.
    static let grain: [Float] = {
        let n = 512
        var a = [Float](repeating: 0, count: n * n)
        func wave(_ x: Double, _ y: Double, _ m: Int, _ o: Int) -> Double {
            let i = Int(x), j = Int(y)
            let u: Double = smooth(x - Double(i))
            let v: Double = smooth(y - Double(j))
            func g(_ p: Int, _ r: Int) -> Double { hash(p % m + o, r % m + o * 3) }
            let top: Double = mix(g(i, j), g(i + 1, j), u)
            let low: Double = mix(g(i, j + 1), g(i + 1, j + 1), u)
            return mix(top, low, v)
        }
        for y in 0..<n {
            for x in 0..<n {
                let dx = Double(x), dy = Double(y)
                let fine: Double = wave(dx / 2, dy / 2, 256, 0) * 0.45
                let middle: Double = wave(dx / 4, dy / 4, 128, 31) * 0.4
                let wide: Double = wave(dx / 16, dy / 16, 32, 77) * 0.3
                a[y * n + x] = Float(fine + middle + wide)
            }
        }
        func step(_ v: Float) -> Int {
            let s: Double = Double(v) / 1.15 * 1023
            return Int(clamp(s, 0, 1023))
        }
        var often = [Int](repeating: 0, count: 1024)
        for v in a { often[step(v)] += 1 }
        var share = [Float](repeating: 0, count: 1024)
        var sum = 0
        for i in 0..<1024 {
            sum += often[i]
            share[i] = Float(Double(sum) / Double(n * n))
        }
        for i in a.indices { a[i] = share[step(a[i])] }
        return a
    }()

    /// The grain at a place counted in half points.
    @inline(__always) static func grainIndex(_ x: Double, _ y: Double) -> Int {
        ((Int(y) & 511) << 9) + (Int(x) & 511)
    }
}

/// Pixels with colour and opacity (RGBA, colour already multiplied by opacity).
final class RugCanvas: @unchecked Sendable {
    let width: Int
    let height: Int
    private(set) var pixels: [UInt8]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
    }

    /// Lays a colour over a pixel.
    @inline(__always) func lay(_ i: Int, _ c: RugColour, _ a: Double) {
        let o = i * 4
        let k: Double = 1 - a
        pixels[o] = UInt8(c.r * a + Double(pixels[o]) * k + 0.5)
        pixels[o + 1] = UInt8(c.g * a + Double(pixels[o + 1]) * k + 0.5)
        pixels[o + 2] = UInt8(c.b * a + Double(pixels[o + 2]) * k + 0.5)
        pixels[o + 3] = UInt8(255 * a + Double(pixels[o + 3]) * k + 0.5)
    }

    /// A full pixel. The colour as in RugInk.palette: 0xBBGGRR.
    @inline(__always) func set(_ i: Int, _ c: UInt32) {
        let o = i * 4
        pixels[o] = UInt8(c & 255)
        pixels[o + 1] = UInt8((c >> 8) & 255)
        pixels[o + 2] = UInt8((c >> 16) & 255)
        pixels[o + 3] = 255
    }

    /// Lays another picture of the same size over this one.
    func lay(_ other: RugCanvas) {
        guard other.pixels.count == pixels.count else { return }
        for o in stride(from: 0, to: pixels.count, by: 4) {
            let a = Int(other.pixels[o + 3])
            if a == 0 { continue }
            for m in o..<(o + 4) {
                let under: Int = Int(pixels[m]) * (255 - a)
                let sum: Int = Int(other.pixels[m]) + (under + 127) / 255
                pixels[m] = UInt8(min(255, sum))
            }
        }
    }

    /// Fills shapes. ox, oy: the corner of the picture, scale: pixels per point.
    func fill(_ paths: [[RugPoint]], _ c: RugColour, _ strength: Double = 1, scale: Double, ox: Double, oy: Double) {
        RugFiller.fill(paths, scale: scale, ox: ox, oy: oy, width: width, height: height) { i, a in
            lay(i, c, a * strength)
        }
    }
}

struct RugColour {
    let r: Double, g: Double, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
}

/// Fills shapes with soft edges: four lines in every row of pixels, exact sideways.
/// Parts that turn the other way still count as filled (non-zero winding).
enum RugFiller {
    private struct Crossing {
        let line: Int
        let x: Double
        let turn: Int
    }
    static let lines = 4

    static func fill(_ paths: [[RugPoint]], scale: Double, ox: Double, oy: Double,
                     width: Int, height: Int, put: (Int, Double) -> Void) {
        var all: [Crossing] = []
        var left: Double = 1e9
        var right: Double = -1e9
        let perLine: Double = scale * Double(lines)
        for p in paths where p.count > 1 {
            for i in p.indices {
                let a = p[i]
                let b = p[i + 1 == p.count ? 0 : i + 1]
                var ax: Double = (a.x - ox) * scale
                var ay: Double = (a.y - oy) * perLine
                var bx: Double = (b.x - ox) * scale
                var by: Double = (b.y - oy) * perLine
                left = min(left, ax)
                right = max(right, ax)
                if ay == by { continue }
                var turn = 1
                if ay > by {
                    swap(&ax, &bx)
                    swap(&ay, &by)
                    turn = -1
                }
                let first = max(0, Int((ay - 0.5).rounded(.up)))
                let end = min(height * lines, Int((by - 0.5).rounded(.up)))
                if first >= end { continue }
                let slope: Double = (bx - ax) / (by - ay)
                for s in first..<end {
                    let down: Double = Double(s) + 0.5 - ay
                    all.append(Crossing(line: s, x: ax + down * slope, turn: turn))
                }
            }
        }
        guard !all.isEmpty else { return }
        all.sort { $0.line != $1.line ? $0.line < $1.line : $0.x < $1.x }
        let l = max(0, Int(left.rounded(.down)))
        let r = min(width - 1, Int(right.rounded(.down)))
        guard l <= r else { return }
        var row = [Double](repeating: 0, count: r - l + 2)
        var i = 0
        while i < all.count {
            let y = all[i].line / lines
            var lo = r + 1
            var hi = l - 1
            while i < all.count, all[i].line / lines == y {
                let line = all[i].line
                var winding = 0
                var from: Double = 0
                while i < all.count, all[i].line == line {
                    let before = winding
                    winding += all[i].turn
                    if before == 0, winding != 0 {
                        from = all[i].x
                    } else if before != 0, winding == 0 {
                        let a: Double = max(from, Double(l))
                        let b: Double = min(all[i].x, Double(r + 1))
                        if b > a {
                            let p = Int(a)
                            let q = min(r, Int(b))
                            lo = min(lo, p)
                            hi = max(hi, q)
                            if p == q {
                                row[p - l] += b - a
                            } else {
                                row[p - l] += Double(p + 1) - a
                                if p + 1 < q { for x in (p + 1)..<q { row[x - l] += 1 } }
                                row[q - l] += b - Double(q)
                            }
                        }
                    }
                    i += 1
                }
            }
            if lo <= hi {
                for x in lo...hi {
                    let v = row[x - l]
                    row[x - l] = 0
                    if v > 0 { put(y * width + x, min(1, v / Double(lines))) }
                }
            }
        }
    }

    /// Adds the curve from a to b that is pulled towards c.
    static func curve(_ path: inout [RugPoint], _ a: RugPoint, _ c: RugPoint, _ b: RugPoint, _ n: Int = 6) {
        for i in 1...n {
            let t: Double = Double(i) / Double(n)
            let u: Double = 1 - t
            let fa: Double = u * u
            let fc: Double = 2 * u * t
            let fb: Double = t * t
            path.append(RugPoint(fa * a.x + fc * c.x + fb * b.x, fa * a.y + fc * c.y + fb * b.y))
        }
    }
}
