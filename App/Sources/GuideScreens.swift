import KhutbaCore
import SwiftUI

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

    var body: some View {
        InkPage(title: title, readFirst: readFirst, picture: picture, details: details) {
            Button(action: action) { Text(button) }
                .buttonStyle(InkButton(.main))
                .disabled(!enabled)
            if let second {
                Button(action: secondAction) { Text(second) }.buttonStyle(InkButton(.second))
            }
        }
        .tint(InkColor.ink)   // links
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
        GuideScreen(title: "Your phone is about to listen.", button: "Agree and translate", action: agree,
                    second: "Not now", secondAction: notNow, readFirst: true) {
            InkPicture(.twig)
        } details: {
            Text(sendsSound ? "The sound goes through our server to OpenAI in the USA and to Cloudflare. They write and translate the text."
                 : "The sound stays on your phone. Only the text goes through our server to OpenAI in the USA to be translated.")
            Text(sendsSound ? "We do not store the sound. Everyone in the mosque can read the text." : "Everyone in the mosque can read the text.")
            (Text("Please ask the imam if he agrees.")
                + Text(verbatim: " ")
                + Text("[Privacy policy](https://openkhutbah.com/privacy)").underline())
                .foregroundStyle(InkColor.quiet)
        }
    }
}

// MARK: - Once: the download

/// Whoever wants to translate needs the speech recognition on the phone.
struct DownloadView: View {
    let close: () -> Void
    @ObservedObject private var speech = SpeechDownload.shared

    /// What was there before the download had to wait.
    @State private var loaded = 0.0

    var body: some View {
        GuideScreen(title: title, button: button, action: act, second: second, secondAction: secondAct) {
            InkLoom(stage: stage, largest: isLoading ? 250 : 172).inkPaleBehindClock()
        } details: {
            Text(words)
            if let line = speech.stateLine {
                line.monospacedDigit().foregroundStyle(InkColor.quiet)
            }
            if [.off, .tooOld].contains(speech.state) { OtherLanguageHint() }
        }
        .onChange(of: speech.state, initial: true) {
            if case .loading(let mb) = speech.state { loaded = Double(mb) / Double(max(1, speech.megabytes)) }
        }
    }

    private var isLoading: Bool {
        if case .loading = speech.state { return true }
        return false
    }

    private var stage: InkLoom.Stage {
        switch speech.state {
        case .loading(let mb): return .loading(Double(mb) / Double(max(1, speech.megabytes)))
        case .waitingForWiFi, .waitingForInternet: return .waiting(loaded)
        case .checking: return .checking
        case .ready: return .ready
        case .tooOld: return cannot ? .empty : .ready   // it was all there, only too slow
        default: return .empty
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

/// Below the words about the download, while nothing is loaded.
private struct OtherLanguageHint: View {
    var body: some View {
        Text("Is the khutbah in another language? Choose it in Settings.").foregroundStyle(InkColor.quiet)
    }
}

/// Asked once after the first start, over the start screen: may the phone load
/// its speech recognition? The size stands there before anything is loaded.
struct DownloadCard: View {
    let load: () -> Void
    let notNow: () -> Void

    var body: some View {
        GuideScreen(title: "Load the language models once", button: "Download", action: load,
                    second: "Not now", secondAction: notNow) {
            InkLoom(stage: .empty, largest: 172).inkPaleBehindClock()
        } details: {
            Text(SpeechDownload.shared.loadText)
            OtherLanguageHint()
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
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

/// The phone listens, but nobody has spoken yet. The branch above it is drawn by LiveView.
struct WaitingText: View {
    @State private var long = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(long ? "No khutbah heard yet." : "Your phone is listening.")
                .ink(.title)
            Text(long ? "Your phone keeps listening. The text comes as soon as the imam speaks."
                      : "The text comes as soon as the imam speaks.")
                .ink(.lead)
            Text("Put the phone down with the screen up, towards a loudspeaker. You can lock it.")
                .ink(InkRole(size: 17, weight: 400, line: 1.45))
                .foregroundStyle(InkColor.quiet)
                .padding(.top, 4)
        }
        .foregroundStyle(InkColor.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, 16)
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

    var body: some View {
        // Phones with a home button: Control Centre comes from below.
        let fromBelow = InkScreen.bottomEdge == 0
        InkSheet {
            Text("Turn on Do Not Disturb")
                .ink(.heading)
                .accessibilityAddTraits(.isHeader)
            Text("So no call disturbs. The translation is already running.")
                .padding(.top, 8)
            InkPhoneDrawing(fromBelow: fromBelow)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                .padding(.bottom, 12)
            // One after the other, in the time the hand needs on the real phone.
            InkClock(rate: 5, still: 3.5) { time in
                let t = time.truncatingRemainder(dividingBy: 10)
                VStack(alignment: .leading, spacing: 10) {
                    step(1, fromBelow ? "Swipe up from the bottom edge" : "Swipe down from the top right corner", active: t < 2.5)
                    step(2, "Tap Focus", active: t >= 2.5 && t < 4.3)
                    step(3, "Tap Do Not Disturb", active: t >= 4.3)
                }
            }
            Button(action: close) { Text("Go to the khutbah") }
                .buttonStyle(InkButton(.main))
                .padding(.top, 22)
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey, active: Bool) -> some View {
        // The bold line may need more room. It is always kept free, so the
        // button below does not move while someone wants to tap it.
        ZStack(alignment: .topLeading) {
            stepLine(n, text, role: .strong).hidden()
            stepLine(n, text, role: active ? .strong : .body)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stepLine(_ n: Int, _ text: LocalizedStringKey, role: InkRole) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(verbatim: "\(n)").monospacedDigit().ink(.strong).foregroundStyle(InkColor.red)
            Text(text).ink(role)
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
        InkSheet {
            Text("End the khutbah?")
                .ink(.title)
                .accessibilityAddTraits(.isHeader)
            Text(message).padding(.top, 14)
            Button(action: end) { Text("Yes, end it") }
                .buttonStyle(InkButton(.end))
                .padding(.top, 26)
            Button(action: stay) { Text("No, keep reading") }
                .buttonStyle(InkButton(.quiet))
                .padding(.top, 10)
        }
    }
}

/// The prayer begins: the khutbah ends by itself, unless somebody says no.
struct PrayerCard: View {
    let endsAt: Date
    let end: () -> Void
    let stay: () -> Void

    var body: some View {
        InkSheet {
            Text("The prayer begins")
                .ink(.title)
                .accessibilityAddTraits(.isHeader)
            TimelineView(.periodic(from: .now, by: 0.5)) { now in
                let left = max(1, Int(endsAt.timeIntervalSince(now.date).rounded(.up)))
                let words = left == 1 ? Text("The khutbah ends by itself in 1 second and is saved.")
                                      : Text("The khutbah ends by itself in \(left) seconds and is saved.")
                words.monospacedDigit()
            }
            .padding(.top, 14)
            InkPrayerBeads(endsAt: endsAt, total: Int(PrayerStart.countdown))
                .padding(.top, 18)
                .padding(.bottom, 20)
            Button(action: end) { Text("End now") }
                .buttonStyle(InkButton(.end))
            Button(action: stay) { Text("No, go on") }
                .buttonStyle(InkButton(.quiet))
                .padding(.top, 10)
        }
    }
}

// MARK: - Microphone refused

struct MicOffView: View {
    let openSettings: () -> Void
    let back: () -> Void

    var body: some View {
        GuideScreen(title: "The microphone is off.", button: "Open Settings", action: openSettings) {
            InkPicture(.rolled)
        } details: {
            Text("Without it your phone cannot hear the imam.")
            Text("If someone else in the mosque translates, the text appears here by itself.")
                .foregroundStyle(InkColor.quiet)
        }
        .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
            Button("Back", action: back)
                .buttonStyle(InkTopButton())
                .background(InkColor.paper)   // very large text scrolls below it
                .padding(.leading, 28)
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
        ScrollViewReader { reader in
            page
                // The six places must not lie behind the button and the keyboard.
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                    withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo("places", anchor: .bottom) }
                }
        }
        // Even larger, the places would only be found by scrolling.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Enter the code from the TV")
                    // A small phone has little room above the keyboard.
                    .ink(UIScreen.main.bounds.height < 700 ? .question : .title)
                    .accessibilityAddTraits(.isHeader)
                Text("The screen in the mosque shows it next to the QR code: six letters and numbers.")
                    .foregroundStyle(InkColor.quiet)
                    .padding(.top, 12)
                field.padding(.top, 16).padding(.bottom, 10).id("places")
                if let message {
                    Text(message).ink(.small).padding(.top, 12)
                }
            }
            .ink(.body)
            .foregroundStyle(InkColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 6)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            Button("Back") { dismiss() }
                .buttonStyle(InkTopButton())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.top, 14)
                .background(InkColor.paper)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: open) {
                if busy { ProgressView().tint(InkColor.onInk) } else { Text("Read along") }
            }
            .buttonStyle(InkButton(.main))
            .disabled(code.count < 6 || busy)
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(InkColor.paper)
        }
        .background(InkColor.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .onAppear { focused = true }
    }

    /// Six places to fill; the real field lies over them, unseen.
    private var field: some View {
        HStack(spacing: 10) {
            ForEach(0..<6, id: \.self) { place($0) }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .accessibilityHidden(true)
        .overlay {
            TextField(text: $code) { Text(verbatim: "A1B2C3").foregroundColor(.clear) }
                .font(.system(size: 34, design: .monospaced))
                .foregroundStyle(Color.clear)
                .tint(.clear)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .focused($focused)
                .submitLabel(.go)
                .onSubmit(open)
                .accessibilityLabel(Text("Enter the code from the TV"))
                .onChange(of: code) {
                    let clean = String(code.uppercased().filter { $0.isHexDigit }.prefix(6))
                    if clean != code { code = clean }
                    if clean.count == 6 { open() }
                }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func place(_ i: Int) -> some View {
        let typed = Array(code)
        let next = i == typed.count
        return Text(verbatim: i < typed.count ? String(typed[i]) : " ")
            .ink(InkRole(size: 44, weight: 540, tracking: -0.02, line: 1.2, style: .largeTitle, largest: 50))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: 66)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(next ? InkColor.red : i < typed.count ? InkColor.ink : InkColor.quiet)
                    .frame(height: next ? 3 : 1.5)
            }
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
    /// A page that needs the room hides Live, Archive, Settings.
    @Published var hidesMenu = false
    /// The same for the khutbah that is translated on this iPhone.
    @Published var liveHidesMenu = false
    /// Once after every start, not whenever the page comes back.
    var hasAsked = false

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
