import CoreText
import SwiftUI
import UIKit

// The look of the app: ink on paper, and one red thread. Red means "now" or
// "chosen"; only the button that really ends or deletes something is red too.

// MARK: - Colours

enum InkColor {
    static let paper = dynamic(0xF5F4F2, 0x0D0B0B)
    static let ink = dynamic(0x171514, 0xF2EEEA)
    /// Quieter text, still 4.5:1 on every surface.
    static let quiet = dynamic(0x4F4A47, 0xB8B2AD)
    static let red = dynamic(0xA81C34, 0xE0566A)
    static let line = dynamic(0xD9D5D0, 0x322D2B)
    static let surface = dynamic(0xEBE8E3, 0x1B1717)
    static let raised = dynamic(0xFBFAF8, 0x1F1A1A)
    /// A page that comes from below.
    static let sheet = dynamic(0xF5F4F2, 0x191515)
    /// The quiet button, on the page and on a sheet.
    static let quietButton = dynamic(0xEBE8E3, 0x2E2826)
    /// Text on ink.
    static let onInk = dynamic(0xF5F4F2, 0x171514)
    /// The red button, with white text, by day and by night.
    static let end = dynamic(0xA81C34, 0xA81C34)
    /// Over the page while a sheet is open.
    static let shade = Color(red: 8 / 255, green: 6 / 255, blue: 6 / 255).opacity(0.66)

    // In drawings
    static let drawnInk = dynamic(0x171514, 0xEBE6DC)
    static let drawnRed = dynamic(0xA81C34, 0xD8475A)
    /// A thread that is not new any more, and the line under the header.
    static let oldThread = dynamic(0x8A837E, 0x7D756E)
    static let headThread = dynamic(0x6D6662, 0x8D857C)

    // What was said of a longer hadith
    static let mark = dynamic(0xF7E39A, 0x5F5B30)
    static let markedText = dynamic(0x171514, 0xFFF6D8)
    static let markSwatch = dynamic(0xF0D36B, 0x8F8340)

    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? uiColor(dark) : uiColor(light) })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Type

/// One kind of text in the app. Sizes are the ones at the normal text size.
struct InkRole {
    let size: CGFloat
    let weight: CGFloat
    /// Part of the size.
    var tracking: CGFloat = 0
    /// Height of a line, part of the size.
    var line: CGFloat = 1.42
    var style: UIFont.TextStyle = .body
    /// Not larger than this, however large the text is set.
    var largest: CGFloat = .infinity
    /// Uses the font for titles, whose lines stand closer.
    var title = false

    // The largest sizes keep long words such as "Sprachmodelle" whole on a small phone.

    /// "Translate" on the first screen.
    static let display = InkRole(size: 50, weight: 540, tracking: -0.035, style: .largeTitle, largest: 74, title: true)
    static let title = InkRole(size: 38, weight: 540, tracking: -0.035, style: .largeTitle, largest: 46, title: true)
    static let heading = InkRole(size: 24, weight: 560, tracking: -0.02, style: .title2, largest: 44, title: true)
    /// A large heading, as in the question before something is deleted.
    static let question = InkRole(size: 30, weight: 540, tracking: -0.03, style: .title1, largest: 45, title: true)
    static let body = InkRole(size: 18, weight: 400)
    static let strong = InkRole(size: 18, weight: 620)
    static let lead = InkRole(size: 20, weight: 400, line: 1.35, style: .title3)
    static let small = InkRole(size: 16, weight: 400, line: 1.4, style: .callout)
    static let smallStrong = InkRole(size: 16, weight: 640, line: 1.3, style: .callout)
    static let note = InkRole(size: 15, weight: 400, line: 1.33, style: .subheadline)
    /// The newest sentence of the khutbah.
    static let live = InkRole(size: 20, weight: 520, tracking: -0.005, line: 1.35, style: .title3)
    static let mainButton = InkRole(size: 19, weight: 600, tracking: -0.01, line: 1.2, largest: 38)
    static let button = InkRole(size: 18, weight: 600, tracking: -0.01, line: 1.2, largest: 38)
    static let second = InkRole(size: 18, weight: 560, line: 1.2)
    static let choice = InkRole(size: 24, weight: 480, tracking: -0.015, line: 1.2, style: .title2)
    static let chosen = InkRole(size: 24, weight: 620, tracking: -0.015, line: 1.2, style: .title2)
    static let menu = InkRole(size: 19, weight: 400, line: 1.2, largest: 28)
    static let menuChosen = InkRole(size: 19, weight: 680, line: 1.2, largest: 28)

    func sized(_ size: CGFloat) -> InkRole {
        InkRole(size: size, weight: weight, tracking: tracking, line: line, style: style, largest: largest, title: title)
    }

    func weighted(_ weight: CGFloat) -> InkRole {
        InkRole(size: size, weight: weight, tracking: tracking, line: line, style: style, largest: largest, title: title)
    }
}

enum InkFont {
    /// Arabic has no letters in the app's font, and spacing would pull its
    /// letters apart: an app in Arabic uses the font of the phone.
    static let usesSystemFont: Bool = Bundle.main.preferredLocalizations.first?.hasPrefix("ar") ?? false

    private static let registered: Bool = {
        for name in ["InstrumentSans", "InkTitle"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return UIFont(name: "InstrumentSans-Regular", size: 12) != nil && UIFont(name: "InkTitle-Regular", size: 12) != nil
    }()

    private static let made = NSCache<NSString, UIFont>()

    /// Whether text of this kind is set in the app's font.
    static func isOwn(system: Bool = false) -> Bool { registered && !usesSystemFont && !system }

    /// The size for the text size the person has set.
    static func size(_ role: InkRole, for typeSize: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: category(typeSize))
        let scaled = UIFontMetrics(forTextStyle: role.style).scaledValue(for: role.size, compatibleWith: traits)
        return min(scaled, max(role.size, role.largest))
    }

    /// `size` is the final size, already fitted to the text size.
    static func uiFont(_ role: InkRole, size: CGFloat, bold: Bool = false, system: Bool = false) -> UIFont {
        let weight = min(700, role.weight + (bold ? 100 : 0))
        guard isOwn(system: system) else { return .systemFont(ofSize: size, weight: systemWeight(weight)) }
        let name = role.title ? "InkTitle-Regular" : "InstrumentSans-Regular"
        let key = "\(name) \(weight) \(size)" as NSString
        if let font = made.object(forKey: key) { return font }
        let axis = NSNumber(value: 0x77676874)   // "wght"
        let variation = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: name,
            variation: [axis: NSNumber(value: Double(weight))]
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        made.setObject(font, forKey: key)
        return font
    }

    private static func systemWeight(_ weight: CGFloat) -> UIFont.Weight {
        if weight < 450 { return .regular }
        if weight < 550 { return .medium }
        if weight < 650 { return .semibold }
        return .bold
    }

    private static func category(_ size: DynamicTypeSize) -> UIContentSizeCategory {
        switch size {
        case .xSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .xLarge: return .extraLarge
        case .xxLarge: return .extraExtraLarge
        case .xxxLarge: return .extraExtraExtraLarge
        case .accessibility1: return .accessibilityMedium
        case .accessibility2: return .accessibilityLarge
        case .accessibility3: return .accessibilityExtraLarge
        case .accessibility4: return .accessibilityExtraExtraLarge
        case .accessibility5: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }
}

private struct InkTextStyle: ViewModifier {
    let role: InkRole
    let system: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.legibilityWeight) private var legibility

    func body(content: Content) -> some View {
        let size = InkFont.size(role, for: typeSize)
        let font = InkFont.uiFont(role, size: size, bold: legibility == .bold, system: system)
        let own = InkFont.isOwn(system: system)
        // The font's own lines are 1.22 of its size high (titles: 1.06).
        let space: CGFloat = own && !role.title ? max(0, role.line - 1.22) * size : 0
        content
            .font(Font(font as CTFont))
            .tracking(own ? role.tracking * size : 0)
            .lineSpacing(space)
    }
}

extension View {
    /// Text in the look of the app, as large as the person has set.
    /// `system`: for text in a script of its own, such as the Arabic khutbah.
    func ink(_ role: InkRole, system: Bool = false) -> some View {
        modifier(InkTextStyle(role: role, system: system))
    }
}

// MARK: - Buttons

/// `.main`: filled with ink. `.end`: red, only to confirm an end. `.quiet`: on a
/// soft surface. `.outline`: an edge only. `.second`: words only.
struct InkButton: ButtonStyle {
    enum Kind { case main, end, quiet, outline, second }

    var kind: Kind = .main

    init(_ kind: Kind = .main) { self.kind = kind }

    func makeBody(configuration: Configuration) -> some View {
        InkButtonFace(kind: kind, pressed: configuration.isPressed, label: configuration.label)
    }
}

private struct InkButtonFace<Label: View>: View {
    let kind: InkButton.Kind
    let pressed: Bool
    let label: Label
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        label
            .ink(role)
            .multilineTextAlignment(.center)
            .foregroundStyle(text)
            .padding(.horizontal, kind == .second ? 8 : 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: height)
            .background { face }
            .contentShape(Rectangle())
            .opacity(enabled ? (pressed ? 0.72 : 1) : 0.4)
            .animation(.easeOut(duration: 0.15), value: pressed)
    }

    private var role: InkRole {
        switch kind {
        case .main, .end: return .mainButton
        case .quiet, .outline: return .button
        case .second: return .second
        }
    }

    private var height: CGFloat {
        switch kind {
        case .main, .end: return 58
        case .quiet, .outline: return 56
        case .second: return 50
        }
    }

    private var text: Color {
        switch kind {
        case .main: return InkColor.onInk
        case .end: return .white
        case .quiet, .outline, .second: return InkColor.ink
        }
    }

    @ViewBuilder private var face: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        switch kind {
        case .main: shape.fill(InkColor.ink)
        case .end: shape.fill(InkColor.end)
        case .quiet: shape.fill(InkColor.quietButton)
        case .outline: shape.strokeBorder(InkColor.ink, lineWidth: 1.6)
        case .second: Color.clear
        }
    }
}

/// Words with a line under them, for a small step beside the main one.
struct InkLink: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .underline()
            .ink(InkRole(size: 17, weight: 600, line: 1.3))
            .multilineTextAlignment(.leading)
            .foregroundStyle(InkColor.ink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// "Back" or "Share" at the top of a page: words, always in the same place.
struct InkTopButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .ink(.second)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(InkColor.ink)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - Rows, switch, search

struct InkLine: View {
    var color: Color = InkColor.line

    var body: some View {
        Rectangle().fill(color).frame(height: 1).accessibilityHidden(true)
    }
}

/// A row in a list, with a thin line below it. With large text the value moves
/// under the name.
struct InkRow<Value: View>: View {
    let title: LocalizedStringKey
    var line = true
    @ViewBuilder var value: () -> Value
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        content
            .ink(.body)
            .foregroundStyle(InkColor.ink)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .bottom) { if line { InkLine() } }
            .contentShape(Rectangle())
    }

    @ViewBuilder private var content: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                value()
            }
        } else {
            HStack(spacing: 16) {
                Text(title).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                value()
            }
        }
    }
}

extension InkRow where Value == EmptyView {
    init(_ title: LocalizedStringKey, line: Bool = true) {
        self.init(title: title, line: line) { EmptyView() }
    }
}

/// The name of a group of rows.
struct InkGroupTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .ink(InkRole(size: 17, weight: 640, line: 1.3))
            .foregroundStyle(InkColor.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 38)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Ink when on. `Toggle("Statistics", isOn: $on).toggleStyle(InkSwitch())`
struct InkSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkSwitchRow(isOn: configuration.$isOn, label: configuration.label)
    }
}

private struct InkSwitchRow<Label: View>: View {
    @Binding var isOn: Bool
    let label: Label
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 16) {
                label.ink(.body).multilineTextAlignment(.leading).foregroundStyle(InkColor.ink)
                Spacer(minLength: 0)
                track
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityRepresentation {
            Toggle(isOn: $isOn) { label }.toggleStyle(.switch)
        }
    }

    private var track: some View {
        Capsule().fill(back)
            .frame(width: 50, height: 30)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(knob).frame(width: 24, height: 24).padding(3)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isOn)
    }

    private var back: Color {
        if isOn { return InkColor.ink }
        return scheme == .dark ? InkColor.dynamic(0x4B4441, 0x4B4441) : InkColor.line
    }

    private var knob: Color {
        if isOn { return InkColor.paper }
        return scheme == .dark ? InkColor.dynamic(0xCFC8C2, 0xCFC8C2) : InkColor.raised
    }
}

/// A line to write on. While something is typed there is a cross to empty it.
struct InkSearchField: View {
    @Binding var text: String
    var prompt: LocalizedStringKey = "Search"
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) {
                TextField(prompt, text: $text, prompt: Text(prompt).foregroundColor(InkColor.quiet))
                    .focused($typing)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .foregroundStyle(InkColor.ink)
                    .tint(InkColor.red)
                    .frame(minHeight: 48)
                if !text.isEmpty {
                    Button { text = "" } label: {
                        InkCross().stroke(InkColor.ink, style: InkGlyph.pen)
                            .frame(width: 11, height: 11)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Delete"))
                }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(InkColor.ink).frame(height: 1.5) }
            if typing || !text.isEmpty {
                Button("Cancel") {
                    text = ""
                    typing = false
                }
                .buttonStyle(InkTopButton())
            }
        }
        .ink(.body)
    }
}

// MARK: - Signs, drawn with the same pen

enum InkGlyph {
    static let pen = StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
}

/// Leads on to a page. Turns with the direction of reading.
struct InkChevron: View {
    var body: some View {
        InkPen { rect, path in
            path.move(to: CGPoint(x: rect.width * 0.16, y: rect.height * 0.09))
            path.addLine(to: CGPoint(x: rect.width * 0.84, y: rect.height * 0.49))
            path.addLine(to: CGPoint(x: rect.width * 0.17, y: rect.height * 0.9))
        }
        .stroke(InkColor.ink, style: InkGlyph.pen)
        .frame(width: 10, height: 17)
        .flipsForRightToLeftLayoutDirection(true)
        .accessibilityHidden(true)
    }
}

/// Leads out of the app.
struct InkOut: View {
    var body: some View {
        InkPen { rect, path in
            path.move(to: CGPoint(x: rect.width * 0.16, y: rect.height * 0.84))
            path.addLine(to: CGPoint(x: rect.width * 0.82, y: rect.height * 0.18))
            path.move(to: CGPoint(x: rect.width * 0.31, y: rect.height * 0.16))
            path.addLine(to: CGPoint(x: rect.width * 0.83, y: rect.height * 0.16))
            path.addLine(to: CGPoint(x: rect.width * 0.83, y: rect.height * 0.69))
        }
        .stroke(InkColor.quiet, style: InkGlyph.pen)
        .frame(width: 15, height: 15)
        .flipsForRightToLeftLayoutDirection(true)
        .accessibilityHidden(true)
    }
}

struct InkCross: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return path
    }
}

/// Two strokes: pause. Takes the colour of the text around it.
struct InkPauseSign: View {
    var body: some View {
        InkPen { _, path in
            path.move(to: CGPoint(x: 3.1, y: 2.4))
            path.addLine(to: CGPoint(x: 2.9, y: 15.6))
            path.move(to: CGPoint(x: 10.9, y: 2.3))
            path.addLine(to: CGPoint(x: 11.1, y: 15.5))
        }
        .stroke(style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
        .frame(width: 14, height: 18)
        .accessibilityHidden(true)
    }
}

/// Goes on. Takes the colour of the text around it.
struct InkPlaySign: View {
    var body: some View {
        ZStack {
            triangle.fill()
            triangle.stroke(style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .frame(width: 15, height: 18)
        .accessibilityHidden(true)
    }

    private var triangle: InkPen {
        InkPen { _, path in
            path.move(to: CGPoint(x: 2.2, y: 2.1))
            path.addLine(to: CGPoint(x: 13, y: 9))
            path.addLine(to: CGPoint(x: 2.1, y: 16))
            path.closeSubpath()
        }
    }
}

/// A shape from a few lines of drawing.
struct InkPen: Shape {
    let draw: @Sendable (CGRect, inout Path) -> Void

    init(_ draw: @escaping @Sendable (CGRect, inout Path) -> Void) { self.draw = draw }

    /// Whoever draws says by itself what turns with the direction of reading.
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        draw(rect, &path)
        return path
    }
}
