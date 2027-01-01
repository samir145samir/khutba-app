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
                    HStack(spacing: 8) {
                        Image(systemName: paused ? "play.fill" : "pause.fill").accessibilityHidden(true)
                        // Very large text needs the whole width for the other button.
                        if !large { Text(paused ? "Go on" : "Pause").lineLimit(1) }
                    }
                }
                .buttonStyle(MainButton(color: paused ? Theme.button : Theme.quietButton, text: paused ? .white : Theme.text))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(Text(paused ? "Go on" : "Pause"))
            }
            Button(action: end) {
                Text("End khutbah")
                    .lineLimit(large ? nil : 1)
                    .minimumScaleFactor(large ? 1 : 0.7)
                    .padding(.horizontal, paused == nil ? 16 : 0)
            }
            .buttonStyle(MainButton(color: Theme.end))
            // Alone it is as wide as its words. Very large text wraps: on one line
            // it would be wider than a small phone and push the screen out at the sides.
            .fixedSize(horizontal: paused == nil && !large, vertical: large)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background {
            LinearGradient(stops: [.init(color: Theme.background.opacity(0), location: 0),
                                   .init(color: Theme.background, location: 0.35)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.2), value: paused)
    }
}

extension Notice {
    static var paused: Notice {
        Notice(symbol: "pause.fill", title: "Paused", text: "Nothing is being translated right now. Tap “Go on” when the khutbah continues.")
    }
}
