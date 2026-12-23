import SwiftUI

/// A full screen in the voice of the app: picture, one sentence, one or two
/// lines, the button always at the bottom. Scrolls when the text is large.
struct GuideScreen<Picture: View, Details: View>: View {
    let title: LocalizedStringKey
    var button: LocalizedStringKey
    var action: () -> Void
    var second: LocalizedStringKey?
    var secondAction: () -> Void = {}
    @ViewBuilder var picture: () -> Picture
    @ViewBuilder var details: () -> Details

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                picture().frame(maxWidth: .infinity)
                Text(title)
                    .font(.title.weight(.semibold))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.text)
                    .padding(.top, 12)
                    .accessibilityAddTraits(.isHeader)
                details()
                    .font(.body)
                    .foregroundStyle(Theme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button(action: action) {
                    Text(button)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 52)
                        .glassCapsule()
                }
                .buttonStyle(PressScale())
                if let second {
                    Button(action: secondAction) {
                        Text(second).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 12)
            // Large text scrolls behind the buttons and must not shine through.
            .background(Theme.background.ignoresSafeArea(edges: .bottom))
        }
    }
}

// MARK: - Before the first khutbah: what happens with the sound

/// Asked once, before the microphone is ever used. Nothing is sent before.
struct ConsentView: View {
    let agree: () -> Void
    let readAlong: () -> Void

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GuideScreen(title: "Your phone is about to listen.", button: "Agree and translate", action: agree,
                        second: "Only read along", secondAction: readAlong) {
                SoundPathScene()
            } details: {
                Text("It sends the sound of the khutbah to our server. From there it goes to OpenAI in the USA, which writes and translates the text, and to Cloudflare, which checks the sound and steps in when OpenAI fails.")
                Text("We do not store the sound. Everyone in the mosque can read the text.")
                Text("Please ask the imam if he agrees.")
                Link(destination: WebPages.privacy) { Text("Privacy policy").underline() }
                    .foregroundStyle(Theme.text)
                    .frame(minHeight: 44)
            }
        }
    }
}

/// The way of the sound: phone, server, text on the phones.
struct SoundPathScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            let t = reduceMotion ? 0.9 : tl.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                let y = size.height / 2, left = CGPoint(x: 34, y: y), right = CGPoint(x: size.width - 34, y: y)
                let mid = CGPoint(x: size.width / 2, y: y)
                // The voice arrives as a wave and leaves as lines of text.
                let wave = 22
                for i in 0..<wave {
                    let x = left.x + 26 + CGFloat(i) * (mid.x - left.x - 52) / CGFloat(wave - 1)
                    let n = Double(i)
                    let swell: Double = 0.55 + 0.45 * sin(n * 0.37 + t)
                    let h = CGFloat(5 + 17 * abs(sin(n * 0.9 - t * 4)) * swell)
                    g.fill(Path(roundedRect: CGRect(x: x - 1.2, y: y - h / 2, width: 2.4, height: h), cornerRadius: 1.2),
                           with: .color(Theme.accent))
                }
                for i in 0..<3 {
                    let share: [CGFloat] = [1, 0.72, 0.88]
                    let w: CGFloat = (right.x - mid.x - 56) * share[i]
                    let step: Double = (t / 1.1 + 3 - Double(i)).truncatingRemainder(dividingBy: 4)
                    let grow = CGFloat(min(1, max(0, step)))
                    g.fill(Path(roundedRect: CGRect(x: mid.x + 28, y: y - 13 + CGFloat(i) * 11, width: w * grow, height: 3.4), cornerRadius: 1.7),
                           with: .color(Theme.text))
                }
                g.stroke(Path(ellipseIn: CGRect(x: mid.x - 15, y: y - 15, width: 30, height: 30)), with: .color(Theme.tertiary), lineWidth: 1.5)
                phone(g, at: left, filled: true)
                phone(g, at: right, filled: false)
            }
            .frame(width: 290, height: 120)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func phone(_ g: GraphicsContext, at c: CGPoint, filled: Bool) {
        let p = Path(roundedRect: CGRect(x: c.x - 15, y: c.y - 26, width: 30, height: 52), cornerRadius: 7)
        if filled { g.fill(p, with: .color(Theme.accent)) } else { g.stroke(p, with: .color(Theme.tertiary), lineWidth: 1.5) }
    }
}

// MARK: - The first seconds: nothing to read yet

/// Shown while the phone already listens and the first text is on its way.
/// Disappears by itself with the first sentence.
struct StartHints: View {
    let hide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            QuietScene().frame(maxWidth: .infinity)
            Text("I'm listening. The first text comes in a moment.")
                .font(.title2.weight(.semibold))
                .tracking(-0.3)
                .foregroundStyle(Theme.text)
                .padding(.top, 8)
            Text("Now turn on Do Not Disturb: swipe down from the top right corner, tap Focus, then Do Not Disturb.")
            Text("Then put the phone down with the screen up, towards a loudspeaker. You can lock it.")
            Button(action: hide) { Text("Don't show this again").font(.footnote).underline() }
                .foregroundStyle(Theme.secondary)
                .frame(minHeight: 44)
        }
        .font(.body)
        .foregroundStyle(Theme.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
        .padding(.top, 20)
    }
}

/// A phone, the swipe from the top right corner, and the moon that lights up.
struct QuietScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            let t = reduceMotion ? 2.6 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4)
            let pull = ease((t - 0.4) / 0.9)            // the finger goes down
            let on = t > 1.9 && t < 3.8                  // the moon is tapped
            let fade = t > 3.7 ? max(0, 1 - (t - 3.7) / 0.3) : 1
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.tertiary, lineWidth: 1.5)
                    .frame(width: 104, height: 168)
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.card)
                    .frame(width: 88, height: 20 + 100 * pull)
                    .frame(width: 88, height: 152, alignment: .top)
                    .opacity(pull * fade)
                Circle()
                    .fill(on ? Theme.accent : Theme.hairline)
                    .frame(width: 42, height: 42)
                    .overlay {
                        Image(systemName: "moon.fill").font(.system(size: 18))
                            .foregroundStyle(on ? Theme.onAccent : Theme.secondary)
                    }
                    .offset(y: -18)
                    .opacity((pull > 0.8 ? 1 : 0) * fade)
                Circle()
                    .stroke(Theme.accent, lineWidth: 2)
                    .frame(width: 20, height: 20)
                    .offset(x: 38, y: -72 + 86 * pull)
                    .opacity(t > 0.15 && t < 1.5 ? 1 : 0)
            }
            .frame(width: 130, height: 176)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
}

// MARK: - Microphone refused

struct MicOffView: View {
    let openSettings: () -> Void
    let readAlong: () -> Void

    var body: some View {
        GuideScreen(title: "The microphone is off.", button: "Open Settings", action: openSettings,
                    second: "Only read along", secondAction: readAlong) {
            MosqueScene(listening: false)
        } details: {
            Text("Without it your phone cannot listen to the imam. Turn it on in Settings under Open Khutbah.")
            Text("If someone else in the mosque translates, you can still read along.")
        }
    }
}

// MARK: - The code on the mosque's TV

struct CodeView: View {
    @EnvironmentObject private var session: LiveSession
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var message: LocalizedStringKey?
    @State private var busy = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter the code from the TV")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.text)
            Text("The screen in the mosque shows it next to the QR code: six letters and numbers.")
                .foregroundStyle(Theme.secondary)
            TextField(text: $code) { Text(verbatim: "A1B2C3") }
                .font(.system(size: 34, weight: .semibold, design: .monospaced))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .focused($focused)
                .submitLabel(.go)
                .onSubmit(open)
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .environment(\.layoutDirection, .leftToRight)
                .onChange(of: code) {
                    let clean = String(code.uppercased().filter { $0.isHexDigit }.prefix(6))
                    if clean != code { code = clean }
                    if clean.count == 6 { open() }
                }
            if let message { Text(message).foregroundStyle(Theme.text) }
            Spacer(minLength: 0)
            Button(action: open) {
                Group { if busy { ProgressView() } else { Text("Read along").font(.headline).foregroundStyle(Theme.text) } }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .glassCapsule()
            }
            .buttonStyle(PressScale())
            .disabled(code.count < 6 || busy)
        }
        .padding(24)
        .background(Theme.background)
        .presentationDetents([.medium, .large])
        .onAppear { focused = true }
    }

    private func open() {
        guard code.count == 6, !busy else { return }
        busy = true
        message = nil
        Task {
            do {
                if try await session.join(code: code) { dismiss() }
                else { message = "No khutbah is running with this code. Check it and try again." }
            } catch { message = "Could not reach the server. Check your internet connection." }
            busy = false
        }
    }
}

// MARK: - After the khutbah

/// Where the khutbah is now, and why the phone stopped listening.
struct FinishedCard: View {
    let finished: LiveSession.Finished
    let done: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            if let why { Text(why).foregroundStyle(Theme.secondary) }
            if let id = finished.manuscript {
                Text("The khutbah is in your archive.").foregroundStyle(Theme.text).fontWeight(.semibold)
                Button {
                    done()
                    Router.shared.open(manuscript: id)
                } label: { Text("Read it again").underline().frame(minHeight: 44) }
                    .foregroundStyle(Theme.text)
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
    }

    private var why: LocalizedStringKey? {
        switch finished.reason {
        case .silence: return "Nobody spoke for a long time, so your phone stopped listening."
        case .left: return "You left the mosque, so your phone stopped listening."
        case .tooLong: return "After two hours your phone stopped listening."
        case nil: return nil
        }
    }
}

/// Which tab is open; other screens can lead to a khutbah in the archive.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab: AppTab = UserDefaults.standard.string(forKey: "initialTab") == "library" ? .library : .live
    @Published var manuscript: String?

    func open(manuscript id: String) { manuscript = id; tab = .library }
}

enum WebPages {
    private static let base = URL(string: "https://openkhutbah.com")!
    static var privacy: URL { base.appendingPathComponent("privacy") }
    static var support: URL { base.appendingPathComponent("support") }
    static let mail = URL(string: "mailto:hallo@openkhutbah.com")!
}
