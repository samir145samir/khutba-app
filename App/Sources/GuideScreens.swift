import KhutbaCore
import SwiftUI

/// The one button that leads on: filled, so nobody has to look for it.
struct MainButton: ButtonStyle {
    var color = Theme.button
    var text = Color.white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(text)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background { MainButtonShape(color: color) }
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Very large text needs several lines; the round ends of a capsule would
/// then cut into the words.
private struct MainButtonShape: View {
    let color: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            RoundedRectangle(cornerRadius: 36, style: .continuous).fill(color)
        } else {
            Capsule().fill(color)
        }
    }
}

/// A full screen in the voice of the app: the picture fills the top, one
/// sentence, one or two lines, the button always at the bottom.
struct GuideScreen<Picture: View, Details: View>: View {
    let title: LocalizedStringKey
    var button: LocalizedStringKey
    var action: () -> Void
    var second: LocalizedStringKey?
    var secondAction: () -> Void = {}
    /// For a question that must be read first: with very large text there is
    /// no empty picture, and the buttons come after the last sentence.
    var readFirst = false
    /// Something has to be chosen before.
    var enabled = true
    @ViewBuilder var picture: () -> Picture
    @ViewBuilder var details: () -> Details
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Very large text scrolls, with a smaller picture above it.
        if typeSize.isAccessibilitySize, readFirst {
            ScrollView {
                VStack(spacing: 0) {
                    words
                    buttons
                }
            }
        } else if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(spacing: 0) {
                    picture().frame(maxWidth: .infinity).frame(height: 220)
                    words
                }
            }
            .ignoresSafeArea(edges: .top)
            .safeAreaInset(edge: .bottom) { buttons.background(Theme.background.ignoresSafeArea(edges: .bottom)) }
        } else {
            VStack(spacing: 0) {
                picture().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(edges: .top)
                words.layoutPriority(1)
                buttons
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .tracking(-0.4)
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            details()
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }

    private var buttons: some View {
        VStack(spacing: 4) {
            Button(action: action) { Text(button) }.buttonStyle(MainButton())
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.4)
            if let second {
                Button(action: secondAction) {
                    Text(second).font(.body.weight(.medium)).foregroundStyle(Theme.text)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }
}

// MARK: - Before the first khutbah: what happens with the sound

/// Asked once, before the microphone is ever used. Nothing is sent before.
struct ConsentView: View {
    /// The phone does not write this language itself.
    let sendsSound: Bool
    let agree: () -> Void
    let notNow: () -> Void

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GlowLight(raised: true)
            GuideScreen(title: "Your phone is about to listen.", button: "Agree and translate", action: agree,
                        second: "Not now", secondAction: notNow, readFirst: true) {
                Color.clear
            } details: {
                Text(sendsSound ? "The sound goes through our server to OpenAI in the USA and to Cloudflare. They write and translate the text."
                     : "The sound stays on your phone. Only the text goes through our server to OpenAI in the USA to be translated.")
                    .font(.title3).foregroundStyle(Theme.text)
                Text(sendsSound ? "We do not store the sound. Everyone in the mosque can read the text." : "Everyone in the mosque can read the text.")
                    .font(.title3).foregroundStyle(Theme.text)
                Text("Please ask the imam if he agrees.").foregroundStyle(Theme.secondary)
                    + Text(verbatim: " ")
                    + Text("[Privacy policy](https://openkhutbah.com/privacy)").underline()
            }
            .tint(Theme.text)
        }
    }

}

// MARK: - Once: the download

/// Whoever wants to translate needs the speech recognition on the phone.
struct DownloadView: View {
    let close: () -> Void
    @ObservedObject private var speech = SpeechDownload.shared

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GlowLight(raised: true)
            GuideScreen(title: title, button: button, action: act, second: second, secondAction: secondAct) {
                if speech.state == .tooOld { Color.clear } else { PrayerRug(loaded: loaded, fades: true) }
            } details: {
                Text(words).font(.title3).foregroundStyle(Theme.text)
                if case .loading(let mb) = speech.state {
                    ProgressView(value: Double(min(mb, speech.megabytes)), total: Double(speech.megabytes)).tint(Theme.accent)
                }
                if let line = speech.stateLine {
                    line.monospacedDigit().foregroundStyle(Theme.secondary)
                }
                if [.off, .tooOld].contains(speech.state) {
                    Text("Is the khutbah in another language? Choose it in Settings.").foregroundStyle(Theme.secondary)
                }
            }
        }
    }

    /// For the prayer beads. Nil before the download has begun.
    private var loaded: Double? {
        switch speech.state {
        case .loading(let mb): return min(0.99, Double(mb) / Double(speech.megabytes))
        case .checking, .ready: return 1
        case .off: return nil
        default: return 0
        }
    }

    private var cannot: Bool { speech.state == .tooOld && speech.tooWeak }

    private var title: LocalizedStringKey {
        switch speech.state {
        case .loading: return "The download is running."
        case .waitingForWiFi: return "The download is waiting for Wi-Fi."
        case .waitingForInternet: return "The download is waiting for internet."
        case .checking: return "Your phone is being checked."
        case .ready: return "Your phone is ready."
        case .tooOld: return cannot ? "This iPhone can read along." : "Your phone was too slow."
        default: return "Load the language models once"
        }
    }

    private var words: LocalizedStringKey {
        switch speech.state {
        case .checking: return "Please keep the app open for a moment."
        case .loading, .waitingForWiFi, .waitingForInternet: return "You can close the app. Open it once more before the khutbah."
        case .ready: return "It writes the khutbah itself. The sound never leaves it."
        case .tooOld: return cannot ? "Writing khutbahs itself needs an iPhone 13 or later. When someone else in the mosque translates, the text appears here by itself."
                                  : "Close other apps and try again. Reading along always works."
        default: return speech.loadText
        }
    }

    private var button: LocalizedStringKey {
        switch speech.state {
        case .off, .noSpace: return "Download"
        case .failed: return "Try again"
        case .tooOld: return cannot ? "OK" : "Try again"
        default: return "OK"
        }
    }

    private func act() {
        switch speech.state {
        case .off, .noSpace: speech.turn(true)
        case .failed: speech.tryAgain()
        case .tooOld: if cannot { close() } else { speech.turn(true) }
        default: close()
        }
    }

    private var second: LocalizedStringKey? {
        switch speech.state {
        case .waitingForWiFi: return "Use mobile data"
        case .off, .noSpace, .failed: return "Not now"
        case .tooOld: return cannot ? nil : "Not now"
        default: return nil
        }
    }

    private func secondAct() { if speech.state == .waitingForWiFi { speech.useMobileData() } else { close() } }
}

extension SpeechDownload {
    var loadText: LocalizedStringKey { "You need them to translate khutbahs. \(megabytes) MB, once." }
    /// What the download does now, one sentence each.
    var stateLine: Text? {
        switch state {
        case .off, .tooOld, .ready: return nil
        case .loading(let mb): return Text("\(mb) of \(megabytes) MB")
        case .waitingForWiFi: return Text("Waiting for Wi-Fi (\(megabytes) MB)")
        case .waitingForInternet: return Text("Waiting for internet")
        case .checking: return Text("Checking…")
        case .noSpace(let bytes): return Text("Not enough space. Please free up \(bytes.formatted(.byteCount(style: .file))).")
        case .failed: return Text("The download did not work.")
        }
    }
}

// MARK: - The first seconds: nothing to read yet

/// The phone listens, but nobody has spoken yet.
struct WaitingText: View {
    @State private var long = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(long ? "No khutbah heard yet." : "Your phone is listening.")
                .font(.title.weight(.bold))
                .tracking(-0.3)
                .foregroundStyle(Theme.text)
            Text(long ? "Your phone keeps listening. The text comes as soon as the imam speaks."
                      : "The text comes as soon as the imam speaks.")
                .font(.title3)
                .foregroundStyle(Theme.text)
            Text("Put the phone down with the screen up, towards a loudspeaker. You can lock it.")
                .foregroundStyle(Theme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 56)
        .task {
            try? await Task.sleep(for: .seconds(180))
            if !Task.isCancelled { withAnimation { long = true } }
        }
    }
}

// MARK: - Do Not Disturb

/// Comes up when the phone has begun to listen, and is tapped away.
struct QuietCard: View {
    let close: () -> Void
    /// Phones with a home button: Control Centre comes from below.
    private let fromBelow = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
        .keyWindow?.safeAreaInsets.bottom ?? 34 == 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            let t = reduceMotion ? 3.5 : tl.date.timeIntervalSince(start).truncatingRemainder(dividingBy: 10)
            VStack(alignment: .leading, spacing: 0) {
                Text("Turn on Do Not Disturb")
                    .font(.title2.weight(.bold))
                    .tracking(-0.3)
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text("So no call disturbs. The translation is already running.")
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .padding(.top, 4)
                ControlCentreFilm(t: t, fromBelow: fromBelow)
                    .frame(height: 276)
                    .padding(.vertical, 14)
                VStack(alignment: .leading, spacing: 12) {
                    step(1, fromBelow ? "Swipe up from the bottom edge" : "Swipe down from the top right corner", active: t < 2.5)
                    step(2, "Tap Focus", active: t >= 2.5 && t < 4.3)
                    step(3, "Tap Do Not Disturb", active: t >= 4.3)
                }
                Button(action: close) { Text("Go to the khutbah") }
                    .buttonStyle(MainButton())
                    .padding(.top, 20)
            }
            .padding(20)
        }
        .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func step(_ n: Int, _ text: LocalizedStringKey, active: Bool) -> some View {
        // The bold line may need more room. It is always kept free, so the
        // button below does not move while someone wants to tap it.
        ZStack(alignment: .topLeading) {
            stepLine(n, text).fontWeight(.bold).hidden()
            stepLine(n, text).fontWeight(active ? .bold : .regular)
        }
        .font(.body)
        .foregroundStyle(Theme.text)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stepLine(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: "\(n)").monospacedDigit()
            Text(text)
        }
    }
}

/// What the hand does on the real phone, in ten seconds: open Control
/// Centre, tap Focus, tap Do Not Disturb. Always dark, like Apple's.
struct ControlCentreFilm: View {
    let t: Double
    let fromBelow: Bool

    private func ease(_ a: Double, _ b: Double) -> Double {
        let x = min(1, max(0, (t - a) / (b - a)))
        return x * x * (3 - 2 * x)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let open = ease(0.9, 2.0), list = ease(4.0, 4.5), on = t > 5.6
            let end = 1 - ease(9.6, 9.95)
            ZStack {
                Color.black
                page(w)
                ZStack {
                    Color(red: 0.094, green: 0.133, blue: 0.118)
                    controls.scaleEffect(1 - 0.1 * list).opacity(1 - list)
                    modes(on: on).scaleEffect(0.85 + 0.15 * list).opacity(list)
                }
                .offset(y: (fromBelow ? 1 : -1) * h * (1 - open))
                .opacity(end)
                hand(w, h)
            }
            .frame(width: w, height: h)
        }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: fromBelow ? 12 : 34, bottomLeadingRadius: fromBelow ? 34 : 12,
                                          bottomTrailingRadius: fromBelow ? 34 : 12, topTrailingRadius: fromBelow ? 12 : 34,
                                          style: .continuous))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// The khutbah behind it, only hinted at.
    private func page(_ w: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(Array([0.6, 0.92, 0.7, 0.52, 0.88, 0.4].enumerated()), id: \.offset) { _, k in
                Capsule().fill(Color(white: 0.2)).frame(width: (w - 60) * k, height: 9)
            }
        }
        .frame(width: w - 60, alignment: .leading)
    }

    private let tile = Color.white.opacity(0.17)

    private var controls: some View {
        HStack(spacing: 10) {
            VStack(spacing: 10) {
                VStack(spacing: 8) {
                    HStack(spacing: 8) { dot(nil, .white.opacity(0.2)); dot("antenna.radiowaves.left.and.right", .green) }
                    HStack(spacing: 8) { dot("wifi", .blue); dot(nil, .white.opacity(0.2)) }
                }
                .frame(width: 106, height: 106)
                .background(tile, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                HStack(spacing: 10) { Circle().fill(tile); Circle().fill(tile) }.frame(width: 106, height: 48)
                HStack(spacing: 8) {
                    Image(systemName: "moon.fill").font(.system(size: 17))
                    Text("Focus", comment: "The name Apple uses in Control Centre").font(.system(size: 15, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 8)
                .foregroundStyle(.white)
                .frame(width: 106, height: 48)
                .background(.white.opacity(t > 3.7 ? 0.45 : 0.17), in: Capsule())
            }
            VStack(spacing: 10) {
                VStack(spacing: 14) {
                    Capsule().fill(.white.opacity(0.35)).frame(width: 64, height: 7)
                    Capsule().fill(.white.opacity(0.35)).frame(width: 42, height: 7)
                }
                .frame(width: 106, height: 106)
                .background(tile, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                HStack(spacing: 10) { slider; slider }.frame(width: 106, height: 106)
            }
        }
    }

    private var slider: some View {
        ZStack(alignment: .bottom) { tile; Color.white.opacity(0.75).frame(height: 56) }
            .clipShape(Capsule())
    }

    private func dot(_ symbol: String?, _ color: Color) -> some View {
        Circle().fill(color).frame(width: 38, height: 38)
            .overlay { if let symbol { Image(systemName: symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(.white) } }
    }

    private func modes(on: Bool) -> some View {
        VStack(spacing: 12) {
            mode("moon.fill", "Do Not Disturb", on: on)
            mode("bed.double.fill", "Sleep", on: false)
        }
        .padding(.horizontal, 30)
    }

    private func mode(_ symbol: String, _ name: LocalizedStringKey, on: Bool) -> some View {
        HStack(spacing: 12) {
            Circle().fill(on ? Color.indigo : .white.opacity(0.18)).frame(width: 42, height: 42)
                .overlay { Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(.white) }
            Text(name).font(.system(size: 18, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 0)
        }
        .foregroundStyle(on ? .black : .white)
        .padding(.horizontal, 10)
        .frame(height: 62)
        .background(on ? .white : tile, in: Capsule())
    }

    /// The hand: from the corner, down, to Focus, to Do Not Disturb.
    private func hand(_ w: CGFloat, _ h: CGFloat) -> some View {
        let pull = ease(0.9, 2.0), toFocus = ease(2.3, 3.3), toMode = ease(4.6, 5.3)
        let from = fromBelow ? CGPoint(x: w / 2, y: h - 8) : CGPoint(x: w - 34, y: 14)
        let down = fromBelow ? CGPoint(x: w / 2, y: h - 160) : CGPoint(x: w - 34, y: 150)
        let focus = CGPoint(x: w / 2 - 48, y: h / 2 + 92), mode = CGPoint(x: w / 2 + 40, y: h / 2 - 28)
        func mix(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k) }
        let p = mix(mix(mix(from, down, pull), focus, toFocus), mode, toMode)
        let press = (t > 3.5 && t < 3.8) || (t > 5.45 && t < 5.75)
        let seen = min(ease(0.1, 0.5), 1 - ease(6.1, 6.6))
        return ZStack {
            Path { $0.move(to: from); $0.addLine(to: mix(from, down, pull)) }
                .stroke(.white.opacity(0.55 * (1 - ease(2.0, 2.5))), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .opacity(t > 0.9 ? 1 : 0)
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 34))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 5, y: 3)
                .scaleEffect(press ? 0.82 : 1, anchor: .topLeading)
                .position(x: p.x + 16, y: p.y + 20)
                .opacity(seen)
        }
    }
}

// MARK: - The end

/// Asks before the text goes away. The safe answer lies where the first tap
/// was, so tapping twice by mistake ends nothing.
struct EndCard: View {
    let message: LocalizedStringKey
    let end: () -> Void
    let stay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("End the khutbah?")
                .font(.title.weight(.bold))
                .tracking(-0.3)
                .accessibilityAddTraits(.isHeader)
            Text(message).font(.body).padding(.top, 8)
            Button(action: end) { Text("Yes, end it") }
                .buttonStyle(MainButton(color: Theme.end))
                .padding(.top, 20)
            Button(action: stay) { Text("No, keep reading") }
                .buttonStyle(MainButton(color: Theme.quietButton, text: Theme.text))
                .padding(.top, 10)
        }
        .foregroundStyle(Theme.text)
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// The prayer begins: the khutbah ends by itself, unless somebody says no.
struct PrayerCard: View {
    let endsAt: Date
    let end: () -> Void
    let stay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("The prayer begins")
                .font(.title.weight(.bold))
                .tracking(-0.3)
                .accessibilityAddTraits(.isHeader)
            TimelineView(.periodic(from: .now, by: 0.5)) { now in
                let left = max(1, Int(endsAt.timeIntervalSince(now.date).rounded(.up)))
                let words = left == 1 ? Text("The khutbah ends by itself in 1 second and is saved.")
                                      : Text("The khutbah ends by itself in \(left) seconds and is saved.")
                words
                    .font(.body)
                    .monospacedDigit()
            }
            .padding(.top, 8)
            Button(action: end) { Text("End now") }
                .buttonStyle(MainButton(color: Theme.end))
                .padding(.top, 20)
            Button(action: stay) { Text("No, go on") }
                .buttonStyle(MainButton(color: Theme.quietButton, text: Theme.text))
                .padding(.top, 10)
        }
        .foregroundStyle(Theme.text)
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

// MARK: - Microphone refused

struct MicOffView: View {
    let openSettings: () -> Void
    let back: () -> Void

    var body: some View {
        GuideScreen(title: "The microphone is off.", button: "Open Settings", action: openSettings,
                    second: "Back", secondAction: back) {
            MosqueMap(connected: false)
        } details: {
            Text("Without it your phone cannot hear the imam.")
                .font(.title3).foregroundStyle(Theme.text)
            Text("If someone else in the mosque translates, the text appears here by itself.")
                .foregroundStyle(Theme.secondary)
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
                if busy { ProgressView().tint(.white) } else { Text("Read along") }
            }
            .buttonStyle(MainButton())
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

/// Why the phone stopped listening.
func reasonText(_ reason: AutoStop.Reason?) -> LocalizedStringKey? {
    switch reason {
    case .silence: return "Nobody spoke for a long time, so your phone stopped listening."
    case .left: return "You left the mosque, so your phone stopped listening."
    case .tooLong: return "After 90 minutes your phone stopped listening."
    case .prayer: return "The prayer began, so your phone stopped listening."
    case nil: return nil
    }
}

/// Which tab is open; other screens can lead to a khutbah in the archive.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab: AppTab = UserDefaults.standard.string(forKey: "initialTab") == "library" ? .library : .live
    @Published var manuscript: String?
    /// Questions after the first start, one after the other. They lie over the tab bar too.
    enum Question { case language, download, notices, updates }
    @Published var question: Question?

    @MainActor static var nextQuestion: Question? {
        switch SpeechModel.ask {
        case .language: return .language
        case .download: return .download
        case nil: return Notices.shared.shouldAsk ? .notices : Push.shared.shouldAsk ? .updates : nil
        }
    }

    func open(manuscript id: String) { manuscript = id; tab = .library }
}

enum WebPages {
    private static let base = URL(string: "https://openkhutbah.com")!
    static var privacy: URL { base.appendingPathComponent("privacy") }
    static var support: URL { base.appendingPathComponent("support") }
    static let mail = URL(string: "mailto:info@openkhutbah.com")!
}

#if DEBUG
extension View {
    /// For the screenshots of the build: a long page opens at its end.
    @ViewBuilder func picturedFromTheEnd() -> some View {
        if UserDefaults.standard.bool(forKey: "showEndOfPage") { defaultScrollAnchor(.bottom) } else { self }
    }
}
#endif
