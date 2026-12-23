import SwiftUI

// MARK: - The picture: phones in a mosque

/// One phone (green) listens, the text travels to every phone in the mosque.
/// `outside` shows your own phone standing outside, without a connection.
struct MosqueScene: View {
    var outside = false
    /// False: the phone in the middle hears nothing, no text travels.
    var listening = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let box = CGSize(width: 240, height: 172)
    /// Points are drawn in a 240 × 172 box; the drawings started at (20, 30).
    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x - 20, y: y - 30) }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            let t = reduceMotion ? 1.3 : tl.date.timeIntervalSinceReferenceDate
            ZStack {
                building
                if outside { outsideScene(t) } else if listening { sharingScene(t) } else { silentScene }
            }
            .frame(width: Self.box.width, height: Self.box.height)
        }
        .accessibilityHidden(true)
    }

    // MARK: Building

    private var building: some View {
        let right: CGFloat = outside ? 204 : 244
        let dome: (CGFloat, CGFloat, CGFloat) = outside ? (70, 120, 170) : (84, 140, 196)
        return ZStack {
            Path { path in
                path.move(to: p(36, 196)); path.addLine(to: p(36, 118))
                path.addLine(to: p(right, 118)); path.addLine(to: p(right, 196))
                path.move(to: p(dome.0, 118))
                path.addQuadCurve(to: p(dome.1, outside ? 42 : 40), control: p(dome.0, 52))
                path.addQuadCurve(to: p(dome.2, 118), control: p(dome.2, 52))
                path.move(to: p(24, 196)); path.addLine(to: p(256, 196))
            }
            .stroke(Theme.hairline, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
    }

    // MARK: Inside: one listens, all read

    private func sharingScene(_ t: Double) -> some View {
        let readers: [CGFloat] = [70, 105, 175, 210]
        return ZStack {
            ForEach(Array(readers.enumerated()), id: \.offset) { i, x in
                let phase = cycle(t, period: 3.2, delay: Double(i) * 0.25)
                arc(from: p(140, 140), to: p(x, 140), lift: abs(x - 140) > 50 ? 28 : 18)
                    .trim(from: 0, to: arcProgress(phase))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .opacity(phase > 0.85 ? (1 - phase) / 0.15 : 1)
                phone(at: p(x, 158), filled: false)
                textLines(at: p(x, 158)).opacity(textOpacity(phase))
            }
            let ring = cycle(t, period: 2.4, delay: 0)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(Theme.accent, lineWidth: 1.5)
                .frame(width: 18, height: 30)
                .scaleEffect(1 + ring * 1.4)
                .opacity(0.6 * (1 - ring))
                .position(p(140, 158))
            phone(at: p(140, 158), filled: true)
        }
    }

    private var silentScene: some View {
        ForEach([CGFloat(70), 105, 140, 175, 210], id: \.self) { x in phone(at: p(x, 158), filled: false) }
    }

    // MARK: Outside: no location, no connection

    private func outsideScene(_ t: Double) -> some View {
        let blink = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 2 * .pi / 2.4))
        return ZStack {
            ForEach([CGFloat(70), 170], id: \.self) { x in
                arc(from: p(120, 140), to: p(x, 140), lift: 22)
                    .stroke(Theme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                phone(at: p(x, 158), filled: false)
                textLines(at: p(x, 158)).opacity(0.6)
            }
            phone(at: p(120, 158), filled: true).opacity(0.7)
            arc(from: p(178, 130), to: p(228, 136), lift: 21)
                .stroke(Theme.tertiary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(Theme.secondary, lineWidth: 1.2)
                .frame(width: 18, height: 30)
                .position(p(230, 158))
            ZStack {
                Circle().fill(Theme.card)
                Circle().stroke(Theme.secondary, lineWidth: 1)
                Image(systemName: "xmark").font(.system(size: 7, weight: .bold)).foregroundStyle(Theme.secondary)
            }
            .frame(width: 16, height: 16)
            .position(p(230, 128))
            .opacity(blink)
        }
    }

    // MARK: Pieces

    private func phone(at c: CGPoint, filled: Bool) -> some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(filled ? Theme.accent : Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(filled ? .clear : Theme.tertiary, lineWidth: 1))
            .frame(width: 18, height: 30)
            .position(c)
    }

    private func textLines(at c: CGPoint) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Capsule().frame(width: 10, height: 1.8)
            Capsule().frame(width: 7, height: 1.8)
        }
        .foregroundStyle(Theme.text)
        .frame(width: 10, alignment: .leading)
        .position(x: c.x, y: c.y - 3.5)
    }

    private func arc(from a: CGPoint, to b: CGPoint, lift: CGFloat) -> Path {
        Path { path in
            path.move(to: a)
            path.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - lift))
        }
    }

    /// 0…1 through one round of the animation.
    private func cycle(_ t: Double, period: Double, delay: Double) -> Double {
        let x = (t - delay).truncatingRemainder(dividingBy: period) / period
        return x < 0 ? x + 1 : x
    }

    private func arcProgress(_ f: Double) -> Double {
        if f < 0.1 { return 0 }
        if f < 0.4 { return (f - 0.1) / 0.3 }
        return 1
    }

    private func textOpacity(_ f: Double) -> Double {
        if f < 0.15 { return 0 }
        if f < 0.35 { return (f - 0.15) / 0.2 }
        if f < 0.85 { return 1 }
        return (1 - f) / 0.15
    }
}

// MARK: - Before the iOS question

/// Shown before the iOS location question. One button only, and it always
/// leads to the question (Apple's rule); it never suggests an answer.
struct LocationPrimerView: View {
    let onContinue: () -> Void

    var body: some View {
        GuideScreen(title: "One phone listens.\nEveryone in the mosque reads along.", button: "Continue", action: onContinue) {
            MosqueScene()
        } details: {
            Text("Your location shows the app which mosque you are in, so it can open the right khutbah.")
            Text("Only while you use the app. It goes to our server and to Apple Maps, and we show it to nobody.")
            Link(destination: WebPages.privacy) { Text("Privacy policy").underline() }
                .foregroundStyle(Theme.text)
                .frame(minHeight: 44)
        }
    }
}

// MARK: - Location turned off

/// Without the location the code on the mosque's TV leads to the khutbah;
/// settings and the archive stay open.
struct LocationOffView: View {
    let openSettings: () -> Void
    let enterCode: () -> Void
    let settings: () -> Void

    var body: some View {
        GuideScreen(title: "Location is off.", button: "Enter the code from the TV", action: enterCode,
                    second: "Turn on location in Settings", secondAction: openSettings) {
            MosqueScene(outside: true)
        } details: {
            Text("The app cannot find your mosque by itself. If the mosque shows the khutbah on a TV, enter the code from the screen.")
        }
        .overlay(alignment: .topTrailing) {
            Button(action: settings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 36, height: 36)
                    .glassCircle()
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Settings"))
            .padding(.trailing, 14)
            .padding(.top, 6)
        }
    }
}

extension View {
    /// Liquid Glass capsule on iOS 26, a thin material before.
    @ViewBuilder func glassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(Glass.regular.interactive(), in: Capsule())
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 0.5))
        }
    }
}
