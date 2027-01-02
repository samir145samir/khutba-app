import SwiftUI

/// While the speech recognition loads: the rug is woven row by row under the
/// branch, and 33 beads fill up beside it. Takes the room it gets; its top edge
/// belongs at the top edge of the screen, its width is the width of the screen.
struct InkLoom: View {
    enum Stage: Equatable {
        /// Nothing is loaded: only the warp hangs there.
        case empty
        /// 0 to 1.
        case loading(Double)
        /// The shuttle stands still where it was, 0 to 1.
        case waiting(Double)
        case checking
        case ready

        /// How much of the rug is there.
        var woven: Double {
            switch self {
            case .empty: return 0
            case .loading(let part), .waiting(let part): return min(0.999, max(0, part))
            case .checking, .ready: return 1
            }
        }
    }

    let stage: Stage
    /// Largest width of the rug: 250 while loading, 172 beside more text.
    var largest: Double = 250
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { room in
            let k = Double(room.size.width) / 402
            let plan = InkLoomPlan(height: Double(room.size.height) / max(0.1, k), largest: largest)
            InkLoomDrawing(progress: stage.woven, plan: plan, scale: k, night: scheme == .dark, bare: stage == .empty)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: stage)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// Is only drawn again while the progress changes.
private struct InkLoomDrawing: View, Animatable {
    var progress: Double
    let plan: InkLoomPlan
    let scale: Double
    let night: Bool
    let bare: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let weft = InkWeft(progress: progress)
        let painter = InkLoomPainter(plan: plan, weft: weft, night: night, bare: bare,
                                     beads: progress * Double(InkLoomPlan.rows))
        let scale = self.scale
        Canvas { g, _ in
            painter.draw(g.at(0, 0, scale: scale))
        }
    }
}

private struct InkLoomPainter {
    let plan: InkLoomPlan
    let weft: InkWeft
    let night: Bool
    let bare: Bool
    /// How many beads are full.
    let beads: Double

    private var left: Double { plan.rugLeft }
    private var width: Double { plan.rugWidth }
    private var bottom: Double { plan.rugBottom }
    /// Lower end of the warp; nothing holds it down yet when the rug is not begun.
    private var hem: Double { bare ? bottom - 34 : bottom }
    /// Upper edge of what is woven.
    private var edge: Double { bottom - Double(weft.done) * plan.row }

    func draw(_ g: GraphicsContext) {
        warp(g)
        fringe(g)
        if !bare {
            rug(g, from: left - 4, to: left + width + 4, top: edge, bottom: bottom + 4)
            if weft.done < InkLoomPlan.rows, weft.part > 0 { newRow(g) }
            turns(g)
            if weft.part > 0, weft.part < 0.86 { shuttle(g) }
        }
        branch(g)
        string(g)
    }

    // MARK: Warp, branch

    private func warp(_ g: GraphicsContext) {
        var dice = InkDice(63)
        let end = hem + 2
        for i in 0...plan.threads {
            let x = plan.thread(i)
            let at = InkLoomPlan.branch(at: x)
            let strong = (night ? 0.5 : 0.56) + 0.34 * dice.next()
            let thick = 0.55 + 0.45 * dice.next()
            let d = (dice.next() - 0.5) * 2.6
            var path = Path()
            path.move(to: CGPoint(x: x + d * 0.3, y: at.y + at.thick * 0.3))
            path.addCurve(to: CGPoint(x: x, y: end),
                          control1: CGPoint(x: x + d, y: at.y + 50),
                          control2: CGPoint(x: x - d * 0.6, y: plan.rugTop + 120))
            g.stroke(path, with: .color(InkColor.drawnInk.opacity(strong)), lineWidth: CGFloat(thick))
        }
    }

    private func branch(_ g: GraphicsContext) {
        g.draw(InkArt.drawn("InkLoomBranch", g, night: night), in: CGRect(x: 0, y: 22, width: 402, height: 168))
        // Each thread once around the branch.
        var around = Path()
        for i in 0...plan.threads {
            let x = plan.thread(i)
            let at = InkLoomPlan.branch(at: x)
            let half = at.thick / 2 + 0.7
            around.move(to: CGPoint(x: x - 0.8, y: at.y - half))
            around.addQuadCurve(to: CGPoint(x: x, y: at.y + half), control: CGPoint(x: x + 1.2, y: at.y))
        }
        g.stroke(around, with: .color(InkColor.paper), lineWidth: night ? 1.5 : 1.7)
        g.stroke(around, with: .color(InkColor.drawnInk), lineWidth: 0.75)
    }

    // MARK: The rug

    /// The picture holds 35 tufts for a rug 250 wide; a smaller rug has fewer, not smaller ones.
    private func fringe(_ g: GraphicsContext) {
        let tuft = 248.0 / 35
        let count = max(1, ((width - 2) / tuft).rounded())
        let stretch = (width - 2) / (count * tuft)
        var row = g.at(left + 1, hem - 3)
        row.scaleBy(x: CGFloat(stretch), y: 1)
        row.clip(to: Path(CGRect(x: -2, y: 0, width: count * tuft + 2, height: 26)))
        row.draw(InkArt.drawn("InkLoomFringe", g, night: night), in: CGRect(x: -11, y: 0, width: 270, height: 26))
    }

    /// A piece of the finished rug.
    private func rug(_ g: GraphicsContext, from: Double, to: Double, top: Double, bottom: Double) {
        guard to > from, bottom > top else { return }
        var piece = g
        piece.clip(to: Path(CGRect(x: from, y: top, width: to - from, height: bottom - top)))
        // The picture has 18 points of air around a rug 250 wide.
        let k = width / 250
        piece.draw(InkArt.drawn("InkLoomRug", g, night: night),
                   in: CGRect(x: left - 18 * k, y: plan.rugTop - 18 * k, width: 286 * k, height: 449 * k))
    }

    private var start: Double { weft.fromLeft ? left : left + width }
    private var head: Double { weft.fromLeft ? left + weft.shuttle * width : left + width - weft.shuttle * width }
    private var rowTop: Double { edge - plan.row * (0.35 + 0.65 * weft.beat) }

    /// The red weft lies in an arc until it is beaten in.
    private func weftY(_ u: Double) -> Double {
        let wide = min(1, abs(head - start) / 70)
        let arc = 26 * sin(Double.pi * InkThreadMath.clamp(weft.shuttle * 0.82 + 0.1)) * (1 - weft.beat) * wide
        let bow = arc * sin(Double.pi * u) * (0.7 + 0.3 * u)
        return rowTop - bow - 1 - 4 * u * (1 - weft.beat)
    }

    private func newRow(_ g: GraphicsContext) {
        rug(g, from: weft.fromLeft ? left - 4 : head, to: weft.fromLeft ? head : left + width + 4, top: rowTop, bottom: edge + 0.5)
        var red = Path()
        for i in 0...40 {
            let u = Double(i) / 40
            let point = CGPoint(x: InkThreadMath.mix(start, head, u), y: i == 0 ? rowTop : weftY(u))
            if i == 0 { red.move(to: point) } else { red.addLine(to: point) }
        }
        g.stroke(red, with: .color(InkColor.drawnRed), style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
        // Over and under the warp.
        var over = Path()
        let way = head - start
        for i in stride(from: 0, through: plan.threads, by: 2) where abs(way) > 1 {
            let x = plan.thread(i)
            let u = (x - start) / way
            guard u > 0.02, u < 0.98 else { continue }
            let y = weftY(u)
            over.move(to: CGPoint(x: x, y: y - 2.4))
            over.addLine(to: CGPoint(x: x, y: y + 2.4))
        }
        g.stroke(over, with: .color(InkColor.drawnInk), lineWidth: 0.9)
    }

    /// The red yarn turns around at both edges.
    private func turns(_ g: GraphicsContext) {
        var path = Path()
        for side in 0..<2 {
            let right = side == 0
            let x = right ? left + width + 0.4 : left - 0.4
            for i in stride(from: right ? 1 : 0, to: weft.done, by: 2) {
                let y = bottom - (Double(i) + 0.5) * plan.row
                let up = max(edge, y - 2 * plan.row + 1)
                let wide = 0.9 + 1.3 * InkThreadMath.noise(Double(i) * 3.3, 21)
                let d = right ? wide : -wide
                let lift = 3 + 4 * InkThreadMath.noise(Double(i) * 2.7, 33)
                path.move(to: CGPoint(x: x, y: y + 1))
                path.addCurve(to: CGPoint(x: x, y: up),
                              control1: CGPoint(x: x + d, y: y - lift),
                              control2: CGPoint(x: x + d * 0.8, y: up + 5))
            }
        }
        g.stroke(path, with: .color(InkColor.drawnRed), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }

    private func shuttle(_ g: GraphicsContext) {
        let side: Double = weft.fromLeft ? 1 : -1
        let s = g.at(head + side * 13, weftY(1), turn: -0.05 * side)
        s.fill(oval(19, 5.4), with: .color(InkColor.paper))
        var wood = Path()
        wood.move(to: CGPoint(x: -18, y: 0))
        wood.addQuadCurve(to: CGPoint(x: 4, y: -4.6), control: CGPoint(x: -8, y: -5.6))
        wood.addQuadCurve(to: CGPoint(x: 18, y: 0), control: CGPoint(x: 14, y: -3.6))
        wood.addQuadCurve(to: CGPoint(x: 2, y: 4.5), control: CGPoint(x: 12, y: 4.4))
        wood.addQuadCurve(to: CGPoint(x: -18, y: 0), control: CGPoint(x: -10, y: 4.6))
        s.fill(wood, with: .color(InkColor.drawnInk))
        s.fill(oval(9, 2.3), with: .color(InkColor.paper))
        var yarn = Path()
        for i in stride(from: -5.0, through: 5.0, by: 2.0) {
            yarn.move(to: CGPoint(x: i - 1, y: -1.8))
            yarn.addLine(to: CGPoint(x: i + 1, y: 1.8))
        }
        s.stroke(yarn, with: .color(InkColor.drawnRed), lineWidth: 1.3)
    }

    private func oval(_ a: Double, _ b: Double) -> Path {
        Path(ellipseIn: CGRect(x: -a, y: -b, width: 2 * a, height: 2 * b))
    }

    // MARK: 33 beads

    private func string(_ page: GraphicsContext) {
        // Made smaller around the lower end of the tassel.
        let s = plan.beadsScale
        let g = page.at(76 - 76 * s, (562.5 + plan.beadsDown) - 562.5 * s, scale: s)
        let all = InkBeadString.loom
        var thread = Path()
        thread.addLines(all.thread.map { CGPoint(x: $0.x, y: $0.y) })
        g.stroke(thread, with: .color(InkColor.drawnInk), lineWidth: 1.1)
        let r = all.radius
        let stamps = (0..<6).map { InkArt.drawn("InkBead\($0)", g, night: night) }
        for (i, bead) in all.beads.enumerated() {
            let b = g.at(bead.at.x, bead.at.y)
            b.fill(oval(r + 0.9, r + 0.9), with: .color(InkColor.paper))
            let full = InkThreadMath.ease(beads - Double(i))
            if full < 1 {
                var ring = b
                ring.opacity = 1 - full
                ring.stroke(oval(r - 0.6, r - 0.6), with: .color(InkColor.drawnInk), lineWidth: 1)
            }
            if full > 0.02 {
                var stamp = b
                stamp.opacity = full
                stamp.middle(stamps[(i * 5) % 6], size: CGSize(width: 2 * (r + 3), height: 2 * (r + 3)))
            }
        }
        for divider in all.dividers {
            let d = g.at(divider.at.x, divider.at.y, turn: divider.turn)
            d.fill(Path(CGRect(x: -2.6, y: -6, width: 5.2, height: 12)), with: .color(InkColor.paper))
            d.fill(oval(1.6, 5.2), with: .color(InkColor.drawnRed))
        }
        // The long bead and the tassel; in the picture the thread ends at (30, 10).
        g.draw(InkArt.drawn("InkTassel", g, night: night), in: CGRect(x: 76 - 30, y: 500 - 10, width: 60, height: 90))
    }
}
