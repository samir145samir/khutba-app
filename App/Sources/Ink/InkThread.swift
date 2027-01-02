import SwiftUI

// MARK: - Drawing a woollen thread

enum InkWool {
    /// Two strands twisted around each other, with fibres and open ends, from
    /// (0, 0) down to (0, length). `shift`: how far it is pushed aside at y.
    /// Draws into a layer of its own, because the gaps between the strands are cut out.
    static func draw(_ g: GraphicsContext, length: Double, width: Double, color: Color, shift: (Double) -> Double) {
        guard length > 4 else { return }
        func middle(_ y: Double) -> Double { InkThreadMath.threadRest(y) + shift(y) }
        let body = strand(length: length, width: width, middle: middle)
        let hairs = fibres(length: length, width: width, middle: middle)
        let ends = openEnds(length: length, middle: middle)
        let gaps = twist(length: length, width: width, middle: middle)
        let worn = scratches(length: length, width: width, middle: middle)
        g.drawLayer { layer in
            layer.fill(body, with: .color(color))
            layer.stroke(hairs, with: .color(color), style: StrokeStyle(lineWidth: 0.5, lineCap: .round))
            layer.stroke(ends, with: .color(color), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            layer.blendMode = .destinationOut
            layer.stroke(gaps, with: .color(.black.opacity(0.92)), style: StrokeStyle(lineWidth: max(1, width * 0.34), lineCap: .round))
            layer.stroke(worn, with: .color(.black.opacity(0.5)), style: StrokeStyle(lineWidth: 0.4, lineCap: .round))
        }
    }

    private static func strand(length: Double, width: Double, middle: (Double) -> Double) -> Path {
        var left: [CGPoint] = [], right: [CGPoint] = []
        var y = 0.0
        while y <= length {
            let half = InkThreadMath.threadWidth(y, width) / 2
            let x = middle(y)
            let a = 0.35 * (InkThreadMath.noise(y / 2.1, 3) - 0.5)
            let b = 0.35 * (InkThreadMath.noise(y / 2.1, 13) - 0.5)
            left.append(CGPoint(x: x - half - a, y: y))
            right.append(CGPoint(x: x + half + b, y: y))
            y += 1.5
        }
        var path = Path()
        path.addLines(left + right.reversed())
        path.closeSubpath()
        return path
    }

    private static func fibres(length: Double, width: Double, middle: (Double) -> Double) -> Path {
        var path = Path()
        var dice = InkDice(82)
        for _ in 0..<Int(length / 15) {
            let y = dice.next() * length
            let side: Double = dice.next() < 0.5 ? -1 : 1
            let r = dice.next()
            let long = 1.2 + 2.6 * r * r
            let x = middle(y)
            path.move(to: CGPoint(x: x + side * width * 0.35, y: y))
            path.addQuadCurve(to: CGPoint(x: x + side * (width * 0.5 + long * 0.75), y: y - long * 1.2),
                              control: CGPoint(x: x + side * (width * 0.5 + long * 0.5), y: y - long * 0.5))
        }
        return path
    }

    private static func openEnds(length: Double, middle: (Double) -> Double) -> Path {
        var path = Path()
        var dice = InkDice(77)
        for end in 0..<2 {
            let y = end == 0 ? 1 : length - 1
            let out: Double = end == 0 ? -1 : 1
            let x = middle(y)
            for i in 0..<4 {
                let k = (Double(i) - 1.5) * 0.9
                let far = CGPoint(x: x + k * (1.7 + dice.next()), y: y + out * (4.5 + 3 * dice.next()))
                path.move(to: CGPoint(x: x + k * 0.8, y: y))
                path.addQuadCurve(to: far, control: CGPoint(x: x + k * 1.1, y: y + out * 3))
            }
        }
        return path
    }

    private static func twist(length: Double, width: Double, middle: (Double) -> Double) -> Path {
        var path = Path()
        for i in 0..<max(0, Int((length - 2) / 5.4)) {
            let y = 1 + Double(i) * 5.4
            let high = 5.4 * (0.95 + 0.2 * InkThreadMath.noise(Double(i) * 1.7, 31))
            let x = middle(y + high * 0.5)
            path.move(to: CGPoint(x: x - width * 0.6, y: y + high * 0.93))
            path.addCurve(to: CGPoint(x: x + width * 0.6, y: y),
                          control1: CGPoint(x: x - width * 0.2, y: y + high * 0.66),
                          control2: CGPoint(x: x + width * 0.25, y: y + high * 0.26))
        }
        return path
    }

    private static func scratches(length: Double, width: Double, middle: (Double) -> Double) -> Path {
        var path = Path()
        var dice = InkDice(311)
        for _ in 0..<Int(length / 5) {
            let y = dice.next() * (length - 12)
            let side = (dice.next() - 0.5) * 0.8 * width
            let long = 3 + 8 * dice.next()
            path.move(to: CGPoint(x: middle(y) + side, y: y))
            path.addLine(to: CGPoint(x: middle(y + long) + side, y: y + long))
        }
        return path
    }
}

// MARK: - Beside the text

/// The red thread beside the newest block: as long as the block, plucked by the
/// voice. Paused, it goes slack. 26 points wide; put it at the very edge of the page,
/// so that the thread lies 13 points from it.
struct InkLiveThread: View {
    /// Loudness now, 0 to 1. Nil: nobody measures (another phone translates).
    var level: (() -> Double)?
    var paused = false
    @State private var trail = InkLevelTrail()

    var body: some View {
        InkClock(runs: !paused) { time in
            InkThreadLine(slack: paused ? 1 : 0, level: now(time), time: time)
                .animation(.easeOut(duration: 0.9), value: paused)
        }
        .frame(width: 26)
        .accessibilityHidden(true)
    }

    private func now(_ time: Double) -> Double {
        if paused { return 0 }
        guard let level else { return 0.5 * InkThreadMath.breath(time) }
        trail.add(level(), at: time)
        return trail.level(at: time)
    }
}

/// The thread itself; the pull goes over into slack when it is animated.
private struct InkThreadLine: View, Animatable {
    var slack: Double
    let level: Double
    let time: Double

    var animatableData: Double {
        get { slack }
        set { slack = newValue }
    }

    var body: some View {
        let slack = self.slack, level = self.level, time = self.time
        Canvas { g, size in
            let length = Double(size.height) - 16
            let middle = g.at(Double(size.width) / 2, 8)
            InkWool.draw(middle, length: length, width: 4.6, color: InkColor.drawnRed) { y in
                let pull = InkThreadMath.plucked(y, length: length, level: level, time: time)
                let loose = InkThreadMath.slack(y, length: length)
                return pull * (1 - slack) + loose * slack
            }
        }
    }
}

/// The thread beside a block that is not new any more.
struct InkOldThread: View {
    var body: some View {
        Canvas { g, size in
            InkWool.draw(g.at(Double(size.width) / 2, 6), length: Double(size.height) - 12, width: 3,
                         color: InkColor.oldThread) { _ in 0 }
        }
        .frame(width: 26)
        .accessibilityHidden(true)
    }
}

/// The line below the header, from edge to edge: the voice runs along it from the middle.
struct InkHeadThread: View {
    /// Loudness now, 0 to 1. Nil: nobody measures (another phone translates).
    var level: (() -> Double)?
    var paused = false
    @State private var trail = InkLevelTrail()

    var body: some View {
        InkClock(runs: !paused) { time in
            let quiet = paused
            Canvas { g, size in
                if let level, !quiet { trail.add(level(), at: time) }
                let width = Double(size.width), middle = Double(size.height) / 2
                var path = Path()
                var x = 0.0
                while x <= width + 3 {
                    var y = middle
                    if !quiet {
                        let before = time - abs(x - width / 2) * 0.0035
                        let loud = level == nil ? 0.5 * InkThreadMath.breath(before) : trail.level(at: before)
                        y += InkThreadMath.headLine(min(x, width), width: width, level: loud, time: time)
                    }
                    let point = CGPoint(x: x, y: y)
                    if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    x += 3
                }
                g.stroke(path, with: .color(InkColor.headThread), lineWidth: 1.25)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Three beads go along their thread and back while the phone listens.
struct InkListening: View {
    var paused = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        InkClock(rate: 24, still: 0, runs: !paused) { time in
            let night = scheme == .dark
            Canvas { g, size in
                let y = size.height / 2
                var line = Path()
                line.move(to: CGPoint(x: 2, y: y))
                line.addLine(to: CGPoint(x: 50, y: y))
                g.stroke(line, with: .color(InkColor.drawnInk), lineWidth: 1)
                for i in 0..<3 {
                    let bead = InkArt.drawn("InkPearl\(i)", g, night: night)
                    let x = 10 + Double(i) * 11.2 + InkThreadMath.listening(i, time: paused ? 0 : time) * 13
                    g.at(x, Double(y)).middle(bead, size: CGSize(width: 14.3, height: 14.3))
                }
            }
        }
        .frame(width: 54, height: 16)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
