import CoreText
import SwiftUI
import UIKit

// MARK: - A bead on a thread

/// Sets a value: size of the text, loudness of the microphone, place in a
/// recording. `.accessibilityValue` comes from `says`.
struct InkBeadSlider: View {
    enum Look {
        /// A thin line with a small stroke at both ends.
        case line
        /// The part that is chosen is a woollen thread.
        case wool
    }

    let title: LocalizedStringKey
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var step: Double?
    var look: Look = .line
    /// The value in words for VoiceOver. Nil: per cent of the way.
    var says: ((Double) -> String)?
    /// The finger is lifted.
    var done: () -> Void = {}

    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.isEnabled) private var enabled
    @State private var held = false
    @State private var began: CGPoint?

    private static let edge = 20.0

    private var slide: InkSlide { InkSlide(low: range.lowerBound, high: range.upperBound, step: step) }

    var body: some View {
        GeometryReader { room in
            let width = Double(room.size.width)
            drawing(part: slide.part(of: value), width: width)
                .contentShape(Rectangle())
                .onTapGesture { place in
                    set(Double(place.x), width)
                    done()
                }
                .simultaneousGesture(drag(width))
        }
        .frame(height: 44)
        .environment(\.layoutDirection, .leftToRight)
        .opacity(enabled ? 1 : 0.4)
        .sensoryFeedback(.selection, trigger: step == nil ? 0 : value)
        .accessibilityElement()
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: spoken))
        .accessibilityAdjustableAction { way in
            switch way {
            case .increment: value = slide.moved(value, up: true)
            case .decrement: value = slide.moved(value, up: false)
            @unknown default: return
            }
            done()
        }
    }

    private var spoken: String {
        says?(value) ?? slide.part(of: value).formatted(.percent.precision(.fractionLength(0)))
    }

    /// Only sideways: a finger that scrolls the page over the bead changes nothing.
    private func drag(_ width: Double) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { move in
                // A new finger; the page may have taken the last one away without an end.
                if began != move.startLocation {
                    began = move.startLocation
                    held = abs(move.translation.width) >= abs(move.translation.height)
                }
                if held { set(Double(move.location.x), width) }
            }
            .onEnded { _ in
                if held { done() }
                held = false
                began = nil
            }
    }

    private func set(_ x: Double, _ width: Double) {
        guard width > 2 * Self.edge else { return }
        let part = (x - Self.edge) / (width - 2 * Self.edge)
        value = slide.value(at: direction == .rightToLeft ? 1 - part : part)
    }

    private func drawing(part: Double, width: Double) -> some View {
        let night = scheme == .dark, mirrored = direction == .rightToLeft, look = self.look
        return Canvas { g, size in
            let y = Double(size.height) / 2
            let bead = Self.edge + part * (width - 2 * Self.edge)
            var line = g
            if mirrored {
                line.translateBy(x: size.width, y: 0)
                line.scaleBy(x: -1, y: 1)
            }
            Self.rest(line, from: bead, to: width - 4, y: y, look: look)
            Self.chosen(line, to: bead, y: y, look: look)
            let knob = InkArt.drawn("InkPearlKnob", g, night: night)
            g.at(mirrored ? width - bead : bead, y).middle(knob, size: CGSize(width: 34, height: 34))
        }
    }

    private static func rest(_ g: GraphicsContext, from: Double, to: Double, y: Double, look: Look) {
        var path = Path()
        path.move(to: CGPoint(x: from, y: y))
        var x = from + 4
        while x < to {
            path.addLine(to: CGPoint(x: x, y: y + 0.9 * (InkThreadMath.noise(x / 22, 7) - 0.5)))
            x += 4
        }
        path.addLine(to: CGPoint(x: to, y: y))
        let color = look == .wool ? InkColor.headThread : InkColor.drawnInk
        g.stroke(path, with: .color(color), lineWidth: look == .wool ? 1.3 : 1.5)
        guard look == .line else { return }
        for end in [4.0, to] {
            var stop = Path()
            stop.move(to: CGPoint(x: end, y: y - 7))
            stop.addLine(to: CGPoint(x: end, y: y + 7))
            g.stroke(stop, with: .color(InkColor.drawnInk), style: StrokeStyle(lineWidth: 1.9, lineCap: .round))
        }
    }

    private static func chosen(_ g: GraphicsContext, to: Double, y: Double, look: Look) {
        switch look {
        case .wool:
            InkWool.draw(g.at(4, y, turn: -Double.pi / 2), length: to - 4, width: 3.4, color: InkColor.drawnRed) { _ in 0 }
        case .line:
            var path = Path()
            path.move(to: CGPoint(x: 4, y: y))
            path.addQuadCurve(to: CGPoint(x: to, y: y), control: CGPoint(x: 4 + (to - 4) * 0.4, y: y + 1))
            g.stroke(path, with: .color(InkColor.drawnRed), style: StrokeStyle(lineWidth: 2.7, lineCap: .round))
        }
    }
}

/// Small A, the thread with the bead, large A.
struct InkTextSizeSlider: View {
    @Binding var scale: Double
    var range: ClosedRange<Double> = 0.8...2.4
    var look: InkBeadSlider.Look = .wool

    var body: some View {
        HStack(spacing: 14) {
            Text(verbatim: "A").font(Font(InkFont.uiFont(.strong, size: 17) as CTFont)).accessibilityHidden(true)
            InkBeadSlider(title: "Text size", value: $scale, range: range, look: look)
            Text(verbatim: "A").font(Font(InkFont.uiFont(.strong, size: 30) as CTFont)).accessibilityHidden(true)
        }
        .foregroundStyle(InkColor.ink)
        .frame(minHeight: 76)
    }
}

// MARK: - The prayer begins: a bead for every second

/// The beads that are still waiting lie on the left; every second one goes to
/// the right. The red one is next. The words beside it tell the seconds, so
/// VoiceOver does not see the beads.
struct InkPrayerBeads: View {
    let endsAt: Date
    var total: Int = 20
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                TimelineView(.periodic(from: .now, by: 0.5)) { line in
                    beads(left: endsAt.timeIntervalSince(line.date).rounded(.up))
                }
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30)) { line in
                    beads(left: endsAt.timeIntervalSince(line.date))
                }
            }
        }
        .frame(height: 40)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func beads(left: Double) -> some View {
        let night = scheme == .dark, count = total
        let rest = min(Double(count), max(0.001, left))
        return Canvas { g, size in
            let width = Double(size.width), y = Double(size.height) / 2
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: width, y: y))
            g.stroke(line, with: .color(InkColor.drawnInk), lineWidth: 1.1)
            let step = min(13.5, width * 0.78 / Double(count))
            let way = width - Double(count) * step
            let side = step / 13.5 * 18.6
            let next = Int(Double(count) - rest)
            let red = InkArt.drawn("InkPearlRed", g, night: night)
            let stamps = (0..<6).map { InkArt.drawn("InkPearl\($0)", g, night: night) }
            for i in 0..<count {
                let gone = InkThreadMath.counted(i, left: rest, total: count)
                let x = step / 2 + Double(count - 1 - i) * step + gone * way
                g.at(x, y).middle(i == next ? red : stamps[(i * 5) % 6], size: CGSize(width: side, height: side))
            }
        }
    }
}

// MARK: - Choosing with the thread

/// A language to choose. The red thread is pulled under the chosen one, from the
/// left edge of the page to the right. `margin`: from the row to the edge of the page.
struct InkChoice: View {
    let title: String
    let chosen: Bool
    var margin: CGFloat = 30
    let choose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: choose) {
            Text(verbatim: title)
                .ink(chosen ? .chosen : .choice)
                .multilineTextAlignment(.leading)
                .foregroundStyle(chosen ? InkColor.ink : InkColor.quiet)
                .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            thread
                .frame(height: 44)
                .padding(.horizontal, -margin)
                .offset(y: 8)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .sensoryFeedback(.selection, trigger: chosen)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var thread: some View {
        ZStack {
            InkLoopThread().trim(from: 0, to: chosen ? 1 : 0)
                .stroke(InkColor.red, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            InkLoopThread().trim(from: 0, to: chosen ? 1 : 0)
                .stroke(InkColor.paper, style: StrokeStyle(lineWidth: 0.9, lineCap: .round, dash: [1.5, 4.2]))
                .opacity(0.75)
        }
        .animation(chosen && !reduceMotion ? .easeOut(duration: 0.7) : nil, value: chosen)
        .opacity(chosen ? 1 : 0)
    }
}

/// Runs across the page and makes a small loop near the right end.
struct InkLoopThread: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / 402
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y) }
        var path = Path()
        path.move(to: p(0, 21))
        path.addCurve(to: p(150, 29), control1: p(40, 27), control2: p(96, 30))
        path.addCurve(to: p(300, 29), control1: p(214, 28), control2: p(250, 32))
        path.addCurve(to: p(350, 12), control1: p(332, 27), control2: p(352, 20))
        path.addCurve(to: p(337, 15), control1: p(348, 5), control2: p(336, 7))
        path.addCurve(to: p(378, 25), control1: p(338, 25), control2: p(356, 30))
        return path
    }
}

/// A row of a list with one choice: a short red thread stands before the chosen one.
struct InkChoiceRow<Value: View>: View {
    let title: String
    let chosen: Bool
    let choose: () -> Void
    @ViewBuilder var value: () -> Value

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 14) {
                Text(verbatim: title).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                value()
            }
            .ink(chosen ? .strong : .body)
            .foregroundStyle(InkColor.ink)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .overlay(alignment: .leading) {
                if chosen { InkShortThread().padding(.leading, -14) }
            }
            .overlay(alignment: .bottom) { InkLine() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

extension InkChoiceRow where Value == EmptyView {
    init(_ title: String, chosen: Bool, choose: @escaping () -> Void) {
        self.init(title: title, chosen: chosen, choose: choose) { EmptyView() }
    }
}

/// The red thread before the chosen row.
struct InkShortThread: View {
    var height: CGFloat = 38

    var body: some View {
        InkPen { rect, path in
            path.move(to: CGPoint(x: 3.2, y: 1))
            path.addCurve(to: CGPoint(x: 2.8, y: rect.height - 1),
                          control1: CGPoint(x: 2, y: rect.height * 0.3),
                          control2: CGPoint(x: 4.2, y: rect.height * 0.55))
        }
        .stroke(InkColor.red, style: StrokeStyle(lineWidth: 3, lineCap: .round))
        .frame(width: 6, height: height)
        .accessibilityHidden(true)
    }
}
