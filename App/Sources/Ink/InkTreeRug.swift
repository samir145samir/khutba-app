import Foundation

/// The prayer rug over the branch: a net of points, moved for each picture.
/// One net hangs in front, a shorter one behind.
final class InkTreeRug {
    static let columns = 44
    /// So many rows lie on the branch, the others hang free.
    static let onBranch = 7
    static let width = 300.0
    static let length = 495.0
    /// Where the rug bends over the branch, from its upper edge.
    static let fold = 150.0
    static let middle = 201.0
    static let squeeze = 0.7
    // Seen from slightly above and slightly from the right.
    static let side = 0.42
    static let down = 0.36
    static let flat = 0.93
    private static let fall = InkTreeRug.length - InkTreeRug.fold

    let front: Bool
    let rows: Int
    let points: Int
    /// x, y, z, shade for each point.
    let moved: UnsafeMutablePointer<Float>
    /// Place in the pattern for each point, 0 to 1.
    private(set) var pattern: [Float] = []
    private(set) var triangles: [UInt16] = []

    private var along: [Double] = []
    private var deep: [Double] = []
    private var turn: [Double] = []
    private var loose: [Double] = []
    private var across: [Double] = []
    private var angle: [Double] = []
    private var round: [Double] = []
    private var rowHeight: [Double] = []
    private var rowTop: [Float] = []
    private var rowLow: [Float] = []

    init(front: Bool, branch: InkTreeBranch, noise: InkTreeNoise) {
        self.front = front
        rows = front ? 40 : 18
        let n1: Int = Self.columns + 1
        points = n1 * (rows + 1)
        moved = UnsafeMutablePointer<Float>.allocate(capacity: points * 4)
        moved.initialize(repeating: 0, count: points * 4)
        rowTop = [Float](repeating: 0, count: rows)
        rowLow = [Float](repeating: 0, count: rows)
        lay(branch, noise)
        weave()
    }

    deinit { moved.deallocate() }

    func x(_ o: Int) -> Double { Double(moved[o * 4]) }
    func y(_ o: Int) -> Double { Double(moved[o * 4 + 1]) }
    func z(_ o: Int) -> Double { Double(moved[o * 4 + 2]) }

    private func lay(_ branch: InkTreeBranch, _ noise: InkTreeNoise) {
        let lastOn: Double = Double(Self.onBranch)
        let hang: Double = front ? Self.fall : Self.fold
        for j in 0...rows {
            var sum = 0.0
            for i in 0...Self.columns {
                let s: Double = (Double(i) / Double(Self.columns) - 0.5) * Self.width
                let r: Double = branch.thick(Self.middle + s * Self.squeeze) / 2 + 1.3
                let quarter: Double = r * Double.pi / 2
                var th = 9.0
                var h = 0.0
                if j <= Self.onBranch {
                    th = InkTreeMath.mix(front ? -0.62 : 0.3, Double.pi / 2, Double(j) / lastOn)
                    h = th * r
                } else {
                    let f: Double = (Double(j) - lastOn) / (Double(rows) - lastOn)
                    h = quarter + (hang - quarter) * pow(f, 1.22)
                }
                let e: Double = InkTreeMath.smooth(InkTreeMath.clamp(h / 255))
                let free: Double = InkTreeMath.smooth(InkTreeMath.clamp((h - quarter * 0.8) / 46))
                sum += h
                let wild: Double = 0.55 + 0.95 * noise.at(s / 82 + (front ? 40 : 63), h / 300 + 3 + (h < 0 ? 1 : 0))
                let calmEdge: Double = 1 - 0.62 * InkTreeMath.smooth(InkTreeMath.clamp((abs(s) - 92) / 50))
                let wave1: Double = 1.15 * sin(s * 0.019 + (front ? 0.5 : 2.2))
                let wave2: Double = 0.4 * sin(s * 0.047 + 1)
                let wave3: Double = h * 0.0036 * sin(s * 0.013 + 0.7)
                round.append(r)
                angle.append(th)
                along.append(h)
                loose.append(e)
                deep.append(free * (2.8 + 12.8 * e) * wild * calmEdge)
                turn.append(s * 0.068 + wave1 + wave2 + wave3 + (front ? -0.6 : 2.6))
                across.append(s * (Self.squeeze - 0.03 * e))
                // Half a pixel of the sheet (3 per point): the design counts from the middle of the first one.
                let half: Double = 0.5 / 3
                let place: Double = InkTreeMath.clamp(Self.fold + (front ? h : -h), 0, Self.length)
                pattern.append(Float((Double(i) / Double(Self.columns) * Self.width + half) / Self.width))
                pattern.append(Float((place + half) / Self.length))
            }
            rowHeight.append(max(0, sum / Double(Self.columns + 1)))
        }
    }

    private func weave() {
        let n1: Int = Self.columns + 1
        // Of the piece behind only the right end is ever seen.
        let firstRow: Int = front ? 0 : Self.onBranch - 1
        let firstColumn: Int = front ? 0 : 26
        for j in firstRow..<rows {
            for i in firstColumn..<Self.columns {
                let a = UInt16(j * n1 + i)
                let c: UInt16 = a + UInt16(n1)
                triangles.append(contentsOf: [a, a + 1, c, a + 1, c + 1, c])
            }
        }
    }

    /// Hangs the net for the moment t. `spring` is how far the branch is bent at x.
    func move(_ t: Double, wind: InkTreeWind, branch: InkTreeBranch, spring: (Double) -> Double) {
        let n1: Int = Self.columns + 1
        let much: Double = front ? 1 : 0.8
        let ph: Double = front ? 0 : 0.8
        let zs: Double = front ? 1 : -1
        for j in 0...rows {
            let h0: Double = rowHeight[j]
            let e: Double = h0 / Self.fall
            let g: Double = wind.at(e * 330 + 20)
            let g2: Double = wind.at(e * 330 + 60)
            let sway1: Double = g * 30 * sin(t * 1.1 - e * 3.2 + ph) + g * 7
            let sway2: Double = 2.8 * sin(t * 0.55 - e * 2 + ph)
            let sway: Double = much * pow(e, 1.25) * (sway1 + sway2)
            let roll1: Double = g * 1.25 * sin(t * 1.1 - e * 3.4 + ph)
            let roll2: Double = 0.3 * sin(t * 0.37 + ph - e) + g * 0.5
            let roll: Double = (roll1 + roll2) * InkTreeMath.smooth(InkTreeMath.clamp(h0 / 120))
            let puff: Double = 1 + g * 0.28 * sin(t * 1.5 - e * 4)
            let wide1: Double = g2 * 0.075 * sin(t * 0.95 - e * 2.4 + 1 + ph)
            let wide: Double = 1 + much * e * (wide1 + 0.006 * sin(t * 0.5))
            let hanging: Bool = j > Self.onBranch
            let run: Double = hanging ? g * e * 9 * much : 0
            for i in 0..<n1 {
                let o: Int = j * n1 + i
                let a: Double = deep[o] * puff
                let s: Double = across[o]
                let q: Double = s * 0.026 - t * 1.35 + e * 4.2 + ph
                let p: Double = turn[o] + roll
                let c: Double = cos(p)
                let r: Double = round[o]
                let th: Double = angle[o]
                let free: Double = along[o] - r * Double.pi / 2
                let free2: Double = along[o] - r * 1.57
                let yy: Double = hanging ? free : -r * cos(th) * Self.flat
                let z: Double = zs * (hanging ? r : r * sin(th))
                let bx: Double = Self.middle + s

                var px: Double = Self.middle + s * wide - z * Self.side + a * sin(p)
                if hanging {
                    px += -free2 * 0.03 + sway + run * sin(q) * 0.5
                    if !front {
                        let edge: Double = 1 - Double(i) / Double(Self.columns)
                        px += 6.5 * edge * InkTreeMath.smooth(InkTreeMath.clamp(free2 / 45))
                    }
                }
                var py: Double = branch.height(bx - z * Self.side) + spring(bx) + yy + z * Self.down
                py += loose[o] * 9 * c + e * g * 4 * sin(t * 1.05 - bx * 0.017 + ph)
                py += run * 0.35 * cos(q)
                var pz = 0.0
                if hanging {
                    pz = a * cos(p + 0.55) + run * cos(q) + 30
                } else {
                    pz = z * Self.flat + r * cos(th) * Self.down + (front ? 0 : -40)
                }

                // Shade: the valleys, and the bend: light on top, dark under the branch.
                let valley1: Double = 1.06 * sin(p + 0.12) - 0.2 * c + 0.06
                let valley2: Double = (0.42 + 0.58 * loose[o]) * InkTreeMath.clamp(a / 7, 0, 1.3)
                let valley: Double = valley1 * valley2 - 0.35 * run / 9 * cos(q - 0.6)
                var shade = 0.0
                if !front {
                    shade = 0.72 + 0.35 * valley + 0.6 * exp(-max(0, along[o] - r * 2.3) / 15)
                } else if hanging {
                    shade = valley + 0.66 * exp(-free2 / 13)
                } else if th < 0.15 {
                    shade = valley + 0.62 * (0.15 - th)
                } else {
                    shade = valley + 0.66 * InkTreeMath.smooth(InkTreeMath.clamp((th - 0.45) / 1.1))
                }
                moved[o * 4] = Float(px)
                moved[o * 4 + 1] = Float(py)
                moved[o * 4 + 2] = Float(pz)
                moved[o * 4 + 3] = Float(shade)
            }
        }
        if front { measureRows() }
    }

    private func measureRows() {
        let n1: Int = Self.columns + 1
        for j in 0..<rows {
            var top: Float = 1e9
            var low: Float = -1e9
            for o in (j * n1)..<((j + 2) * n1) {
                let v: Float = moved[o * 4 + 1]
                if v < top { top = v }
                if v > low { low = v }
            }
            rowTop[j] = top
            rowLow[j] = low
        }
    }

    /// Nothing of the rug lies in front of this point.
    func sees(_ x: Double, _ y: Double, _ z: Double) -> Bool {
        let n1: Int = Self.columns + 1
        let px = Float(x)
        let py = Float(y)
        let limit = Float(z + 2)
        for j in 0..<rows where rowTop[j] <= py && py <= rowLow[j] {
            for i in 0..<Self.columns {
                let a: Int = (j * n1 + i) * 4
                let b: Int = a + 4
                let c: Int = a + n1 * 4
                let d: Int = c + 4
                let ax: Float = moved[a]
                let bx: Float = moved[b]
                let cx: Float = moved[c]
                let dx: Float = moved[d]
                if ax < px && bx < px && cx < px && dx < px { continue }
                if ax > px && bx > px && cx > px && dx > px { continue }
                if covers(a, b, c, px, py, limit) || covers(b, d, c, px, py, limit) { return false }
            }
        }
        return true
    }

    private func covers(_ a: Int, _ b: Int, _ c: Int, _ x: Float, _ y: Float, _ limit: Float) -> Bool {
        let bx: Float = moved[b] - moved[a]
        let by: Float = moved[b + 1] - moved[a + 1]
        let cx: Float = moved[c] - moved[a]
        let cy: Float = moved[c + 1] - moved[a + 1]
        let area: Float = bx * cy - cx * by
        if abs(area) < 0.002 { return false }
        let ex: Float = x - moved[a]
        let ey: Float = y - moved[a + 1]
        let u: Float = (ex * cy - cx * ey) / area
        let v: Float = (bx * ey - ex * by) / area
        if u < 0 || v < 0 || u + v > 1 { return false }
        let z: Float = moved[a + 2] + u * (moved[b + 2] - moved[a + 2]) + v * (moved[c + 2] - moved[a + 2])
        return z > limit
    }

    /// The right edge of the part that surely covers, for each 4 points of height.
    func coveredTo() -> [Double] {
        let n1: Int = Self.columns + 1
        var edge = [Double](repeating: -1e9, count: 200)
        for j in Self.onBranch..<rows {
            var right = -1e9
            var top = 1e9
            var low = -1e9
            for o in (j * n1)..<((j + 1) * n1) {
                right = max(right, x(o))
                top = min(top, y(o))
                low = max(low, y(o))
            }
            right -= 12
            let first: Int = max(0, Int(top / 4))
            let last: Int = min(199, Int(low / 4))
            if first > last { continue }
            for k in first...last {
                edge[k] = edge[k] < -1e8 ? right : min(edge[k], right)
            }
        }
        return edge
    }
}
