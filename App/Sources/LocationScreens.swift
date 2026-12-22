import SwiftUI

// MARK: - The picture: phones in a mosque

/// One phone (green) listens, the text travels to every phone in the mosque.
/// `outside` shows your own phone standing outside, without a connection.
struct MosqueScene: View {
    var outside = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let box = CGSize(width: 240, height: 172)
    /// Points are drawn in a 240 × 172 box; the drawings started at (20, 30).
    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x - 20, y: y - 30) }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            let t = reduceMotion ? 1.3 : tl.date.timeIntervalSinceReferenceDate
            ZStack {
                building
                if outside { outsideScene(t) } else { sharingScene(t) }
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

// MARK: - Little preview of the iOS choice

/// A small, plainly drawn list of the iOS options with the right one marked.
/// Deliberately not a copy of the real alert.
struct ChoicePreview: View {
    let caption: LocalizedStringKey
    let options: [LocalizedStringKey]
    let pick: Int

    var body: some View {
        VStack(spacing: 8) {
            Text(caption).font(.caption).foregroundStyle(Theme.tertiary)
            VStack(spacing: 0) {
                ForEach(options.indices, id: \.self) { i in
                    HStack {
                        Text(options[i])
                            .font(.footnote.weight(i == pick ? .semibold : .regular))
                            .foregroundStyle(i == pick ? Theme.text : Theme.tertiary)
                        if i == pick {
                            Spacer(minLength: 6)
                            Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: i == pick ? .leading : .center)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .overlay {
                        if i == pick {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.accent, lineWidth: 1.5)
                        }
                    }
                }
            }
            .padding(4)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 28)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Before the iOS question

/// Shown before the iOS location question. One button only, and it always
/// leads to the question (Apple's rule for screens like this).
struct LocationPrimerView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MosqueScene().frame(maxWidth: .infinity)
            Text("One phone listens.\nEveryone in the mosque reads along.")
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 22)
            Text("For that the app needs your location. That's how it stays free.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            Text("Anonymous. Only while you use it. Never shared.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.accent)
                .padding(.top, 8)
            ChoicePreview(caption: "Your iPhone will ask next. Tap:",
                          options: ["Allow Once", "Allow While Using App", "Don't Allow"], pick: 1)
                .padding(.top, 24)
            Spacer(minLength: 20)
            Button(action: onContinue) {
                Text("Continue")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .glassCapsule()
            }
            .buttonStyle(PressScale())
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 20)
    }
}

// MARK: - Location turned off

/// The app does not work without the location. A tap anywhere opens the
/// app's page in Settings; coming back with it on shows Translate again.
struct LocationOffView: View {
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MosqueScene(outside: true).frame(maxWidth: .infinity)
            Text("Location is off.")
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(Theme.text)
                .padding(.top, 22)
            Text("Without it the app can't find your mosque.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            Text("Anonymous. Only while you use it. Never shared.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.accent)
                .padding(.top, 8)
            ChoicePreview(caption: "In Settings, under Location:",
                          options: ["Never", "Ask Next Time Or When I Share", "While Using the App"], pick: 2)
                .padding(.top, 22)
            Spacer(minLength: 20)
            Button(action: openSettings) {
                Text("Open Settings")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .glassCapsule()
            }
            .buttonStyle(PressScale())
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 12)
        .contentShape(Rectangle())
        .onTapGesture(perform: openSettings)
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
