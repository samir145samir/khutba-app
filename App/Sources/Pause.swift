import SwiftUI

/// "Pause" during the khutbah: a break, or words in a language nobody needs here.
/// The microphone stays on, or iOS would put a locked phone's app to sleep. What
/// it hears is thrown away at once: not written down, not kept, not sent.
final class PauseGate: @unchecked Sendable {
    private let lock = NSLock()
    private var shut = false
    /// Read on the audio thread.
    var isShut: Bool {
        get { lock.lock(); defer { lock.unlock() }; return shut }
        set { lock.lock(); shut = newValue; lock.unlock() }
    }

    /// Nobody should forget that it is paused.
    static let reminder: TimeInterval = 5 * 60
}

/// At the bottom during the khutbah: pause or go on, and the only way out.
struct KhutbaButtons: View {
    /// Nil: this phone does not translate, there is nothing to pause.
    var paused: Bool?
    var toggle: () -> Void = {}
    let end: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(spacing: 10) {
            if let paused {
                Button(action: toggle) {
                    HStack(spacing: 10) {
                        if paused { InkPlaySign() } else { InkPauseSign() }
                        // Very large text needs the whole width for the other button.
                        if !large { Text(paused ? "Go on" : "Pause").lineLimit(1) }
                    }
                    .frame(minWidth: large ? 32 : 104)
                }
                .buttonStyle(FootButton(look: paused ? .filled : .quiet))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(Text(paused ? "Go on" : "Pause"))
            }
            Button(action: end) {
                Text("End khutbah")
                    .lineLimit(large ? nil : 1)
                    .minimumScaleFactor(large ? 1 : 0.7)
                    .frame(minWidth: paused == nil ? 180 : nil, maxWidth: paused == nil ? nil : .infinity)
            }
            .buttonStyle(FootButton(look: .outline))
            // Alone it is as wide as its words. Very large text wraps: on one line
            // it would be wider than a small phone and push the screen out at the sides.
            .fixedSize(horizontal: paused == nil && !large, vertical: large)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
        .padding(.top, 10)
        .inkAboveEdge()
        .background { InkColor.paper.ignoresSafeArea(edges: .bottom) }
        .animation(.easeOut(duration: 0.2), value: paused)
    }
}

/// All of one height, so nothing moves when "Pause" becomes "Go on".
private struct FootButton: ButtonStyle {
    enum Look { case quiet, filled, outline }
    let look: Look

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        configuration.label
            .ink(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(look == .filled ? InkColor.onInk : InkColor.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .background {
                switch look {
                case .quiet: shape.fill(InkColor.quietButton)
                case .filled: shape.fill(InkColor.ink)
                case .outline: shape.strokeBorder(InkColor.ink, lineWidth: 1.6)
                }
            }
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension Notice {
    static var paused: Notice {
        Notice(symbol: "pause.fill", title: "Paused", text: "Nothing is being translated right now. Tap “Go on” when the khutbah continues.")
    }
}
