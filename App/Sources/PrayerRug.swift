import SwiftUI

/// The download, drawn like the map of the mosque: a phone on a prayer rug,
/// seen from above. The prayer beads around it fill up as the download comes in.
struct PrayerRug: View {
    /// How much is loaded, 0 to 1. Nil: nothing yet, the beads only show what will happen.
    var loaded: Double?
    /// Ends in the page, like the map.
    var fades = false
    /// The phone rings instead of loading: no beads (NoticesCard).
    var bell = false
    /// A new version of the app: an arrow up, no beads (UpdateScreen).
    var update = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    /// A string of prayer beads has 33 (Subhanallah, Alhamdulillah, Allahu akbar, 33 times each).
    static let beads = 33

    private static let size = CGSize(width: 378, height: 226)
    private static let middle = CGPoint(x: 189, y: 128)

    var body: some View {
        ZStack {
            Canvas { g, size in
                var g = g
                Self.place(&g, in: size)
                drawRugs(g)
            }
            if bell || update {
                Canvas { g, size in
                    var g = g
                    Self.place(&g, in: size)
                    drawPhone(g)
                }
            } else if let loaded {
                beadsAndPhone(lit: loaded * Double(Self.beads))
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tl in
                    beadsAndPhone(lit: reduceMotion ? 21 : Self.preview(tl.date.timeIntervalSince(start)))
                }
            }
        }
        .overlay(alignment: .bottom) {
            if fades {
                LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .bottom)
                    .frame(height: 80)
            }
        }
        .clipped()
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// Bead after bead for five seconds, full for two, then from the start.
    private static func preview(_ t: Double) -> Double {
        min(1, t.truncatingRemainder(dividingBy: 7) / 5) * Double(beads)
    }

    private func beadsAndPhone(lit: Double) -> some View {
        Canvas { g, size in
            var g = g
            Self.place(&g, in: size)
            drawBeads(g, lit: lit)
            drawPhone(g)
        }
    }

    /// Fills the space like a photo, turned like the map.
    private static func place(_ g: inout GraphicsContext, in space: CGSize) {
        let k = max(space.width / size.width, space.height / size.height)
        g.translateBy(x: space.width / 2, y: space.height / 2)
        g.scaleBy(x: k, y: k)
        g.rotate(by: .degrees(-9))
        g.translateBy(x: -size.width / 2, y: -size.height / 2)
    }

    // MARK: The rugs, side by side as in the mosque

    private func drawRugs(_ g: GraphicsContext) {
        g.fill(Path(CGRect(x: -400, y: -400, width: 1200, height: 1100)), with: .color(MosqueMap.Palette.ground))
        rug(g, x: 29, mine: false)
        rug(g, x: 349, mine: false)
        g.fill(Path(ellipseIn: CGRect(x: 19, y: -42, width: 340, height: 340)),
               with: .radialGradient(Gradient(colors: [Theme.glow.opacity(0.5), Theme.glow.opacity(0)]),
                                     center: Self.middle, startRadius: 0, endRadius: 170))
        rug(g, x: 189, mine: true)
    }

    private func rug(_ g: GraphicsContext, x: CGFloat, mine: Bool) {
        var g = g
        g.translateBy(x: x, y: 0)
        g.opacity = mine ? 1 : 0.55
        let edge = Path(roundedRect: CGRect(x: -72, y: -2, width: 144, height: 500), cornerRadius: 3)
        if mine {
            var shadow = g
            shadow.addFilter(.shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 5))
            shadow.fill(edge, with: .color(MosqueMap.Palette.hall))
        } else {
            g.fill(edge, with: .color(MosqueMap.Palette.hall))
        }
        g.stroke(edge, with: .color(MosqueMap.Palette.hallWall), lineWidth: mine ? 3.5 : 2)
        g.stroke(Path(CGRect(x: -64, y: 6, width: 128, height: 480)), with: .color(MosqueMap.Palette.rows), lineWidth: 2)
        g.fill(Self.niche, with: .color(MosqueMap.Palette.rows.opacity(0.45)))
        g.stroke(Self.niche, with: .color(MosqueMap.Palette.hallWall.opacity(0.7)), lineWidth: 2)
    }

    /// The pointed arch woven into the rug.
    private static let niche = Path {
        $0.move(to: CGPoint(x: -55, y: 480))
        $0.addLine(to: CGPoint(x: -55, y: 72))
        $0.addQuadCurve(to: CGPoint(x: -28, y: 36), control: CGPoint(x: -55, y: 46))
        $0.addQuadCurve(to: CGPoint(x: 0, y: 14), control: CGPoint(x: -8, y: 28))
        $0.addQuadCurve(to: CGPoint(x: 28, y: 36), control: CGPoint(x: 8, y: 28))
        $0.addQuadCurve(to: CGPoint(x: 55, y: 72), control: CGPoint(x: 55, y: 46))
        $0.addLine(to: CGPoint(x: 55, y: 480))
    }

    // MARK: The beads

    private func drawBeads(_ g: GraphicsContext, lit: Double) {
        let ring = CGRect(x: Self.middle.x - 53, y: Self.middle.y - 53, width: 106, height: 106)
        g.stroke(Path(ellipseIn: ring), with: .color(MosqueMap.Palette.wall), lineWidth: 1.5)
        for i in 0..<Self.beads {
            // From the tassel at the bottom, clockwise.
            let angle = Double.pi / 2 + (Double(i) + 0.5) * 2 * Double.pi / Double(Self.beads)
            let x = Self.middle.x + 53 * CGFloat(cos(angle)), y = Self.middle.y + 53 * CGFloat(sin(angle))
            let bead = Path(ellipseIn: CGRect(x: x - 4.3, y: y - 4.3, width: 8.6, height: 8.6))
            g.fill(bead, with: .color(MosqueMap.Palette.roof))
            g.stroke(bead, with: .color(MosqueMap.Palette.wall), lineWidth: 1)
            let on = min(1, max(0, lit - Double(i)))
            if on > 0 { g.fill(bead, with: .color(Theme.accent.opacity(on))) }
        }
        // The long bead that closes the string, with its tassel.
        let x = Self.middle.x, y = Self.middle.y + 55
        g.fill(Path(roundedRect: CGRect(x: x - 3.5, y: y, width: 7, height: 13), cornerRadius: 3.5), with: .color(Theme.accent))
        for (from, to) in [(CGFloat(-3), CGFloat(-5)), (0, 0), (3, 5)] {
            g.stroke(Path { $0.move(to: CGPoint(x: x + from, y: y + 14)); $0.addLine(to: CGPoint(x: x + to, y: y + 26)) },
                     with: .color(Theme.accent), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
    }

    // MARK: The phone

    private func drawPhone(_ g: GraphicsContext) {
        var g = g
        g.translateBy(x: Self.middle.x, y: Self.middle.y)
        g.rotate(by: .degrees(5))
        let body = Path(roundedRect: CGRect(x: -18, y: -34, width: 36, height: 68), cornerRadius: 8.6)
        g.fill(body, with: .color(Color(white: 0.045)))
        g.stroke(body, with: .color(Color(white: 0.56)), lineWidth: 1.8)
        if bell { drawBell(g); return }
        let sign = Path {
            if update {
                $0.move(to: CGPoint(x: 0, y: 14)); $0.addLine(to: CGPoint(x: 0, y: -14))
                $0.addLines([CGPoint(x: -9, y: -5), CGPoint(x: 0, y: -14), CGPoint(x: 9, y: -5)])
            } else if loaded == 1 {
                $0.addLines([CGPoint(x: -9, y: 0), CGPoint(x: -3, y: 7), CGPoint(x: 9, y: -7)])
            } else {
                $0.move(to: CGPoint(x: 0, y: -17)); $0.addLine(to: CGPoint(x: 0, y: 5))
                $0.addLines([CGPoint(x: -8, y: -2.6), CGPoint(x: 0, y: 5.4), CGPoint(x: 8, y: -2.6)])
                $0.move(to: CGPoint(x: -10, y: 15)); $0.addLine(to: CGPoint(x: 10, y: 15))
            }
        }
        g.stroke(sign, with: .color(Color(red: 0.19, green: 0.82, blue: 0.35)),
                 style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
    }

    private func drawBell(_ g: GraphicsContext) {
        let green = Color(red: 0.19, green: 0.82, blue: 0.35)
        g.fill(Path {
            $0.move(to: CGPoint(x: 0, y: -13))
            $0.addCurve(to: CGPoint(x: -8, y: -4), control1: CGPoint(x: -5.5, y: -13), control2: CGPoint(x: -8, y: -9))
            $0.addCurve(to: CGPoint(x: -12, y: 6.5), control1: CGPoint(x: -8, y: 2.5), control2: CGPoint(x: -10.5, y: 4))
            $0.addLine(to: CGPoint(x: 12, y: 6.5))
            $0.addCurve(to: CGPoint(x: 8, y: -4), control1: CGPoint(x: 10.5, y: 4), control2: CGPoint(x: 8, y: 2.5))
            $0.addCurve(to: CGPoint(x: 0, y: -13), control1: CGPoint(x: 8, y: -9), control2: CGPoint(x: 5.5, y: -13))
            $0.closeSubpath()
            $0.addEllipse(in: CGRect(x: -3, y: 8, width: 6, height: 4))
        }, with: .color(green))
        // It rings: two arcs on each side.
        for (radius, strength) in [(CGFloat(34), 0.9), (44, 0.4)] {
            for middle in [0.0, 180.0] {
                g.stroke(Path { $0.addArc(center: .zero, radius: radius, startAngle: .degrees(middle - 34),
                                          endAngle: .degrees(middle + 34), clockwise: false) },
                         with: .color(Theme.accent.opacity(strength)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            }
        }
    }
}

/// Asked once after the first start, over the start screen: may the phone load
/// its speech recognition? The size stands there before anything is loaded.
struct DownloadCard: View {
    let load: () -> Void
    let notNow: () -> Void

    var body: some View {
        RugCard(title: "Load once to translate", text: "You need this to translate khutbahs. 473 MB, once.") {
            PrayerRug()
        } answers: {
            Button(action: load) { Text("Download").lineLimit(1).minimumScaleFactor(0.6) }
                .buttonStyle(MainButton())
            Button(action: notNow) { Text("Not now").lineLimit(1).minimumScaleFactor(0.6) }
                .buttonStyle(MainButton(color: Theme.quietButton, text: Theme.text))
        }
    }
}

/// A question that comes up from below: picture, one sentence, one or two lines, buttons.
struct RugCard<Picture: View, Answers: View>: View {
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    @ViewBuilder let picture: Picture
    @ViewBuilder let answers: Answers
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Very large text scrolls; the answers always stay in view below it.
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) { question; buttons }
            VStack(spacing: 0) {
                ScrollView { question }.scrollIndicatorsFlash(onAppear: true)   // there is more below
                buttons
            }
        }
        .foregroundStyle(Theme.text)
        .background(Theme.sheet)
        .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 0) {
            // At the largest sizes the words need the room: they must be seen at once.
            if typeSize < .accessibility3 {
                picture.frame(height: typeSize.isAccessibilitySize ? 150 : 226)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.title.weight(.bold))
                    .tracking(-0.3)
                    .accessibilityAddTraits(.isHeader)
                Text(text).font(.body)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 20)
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) { answers }
            // One line each, so that they leave room for the question.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
    }
}
