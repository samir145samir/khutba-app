import SwiftUI
import UIKit
import KhutbaCore

struct LiveView: View {
    @EnvironmentObject private var session: LiveSession
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    @State private var reading = UserDefaults.standard.bool(forKey: "autoRead")
    @State private var showSettings = false
    @State private var showTV = false

    /// The text is shown once someone chose to read or record.
    private var showTranscript: Bool { reading || session.wantsToHost || session.isDemo }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if showTranscript { readingScreen.transition(.opacity) } else { readyScreen.transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.25), value: showTranscript)
        .sheet(isPresented: $showTV) {
            if let links = session.shareLinks { TVLinkSheet(url: links.tv, code: links.code) }
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            Task { await session.restart() }
        }) { SettingsView() }
    }

    // MARK: Before the khutbah: one big button

    private var readyScreen: some View {
        VStack(spacing: 0) {
            HStack {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                settingsButton
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            Spacer()
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    if readyIsLive { Circle().fill(Theme.accent).frame(width: 8, height: 8) }
                    Text(readyStatus)
                }
                .font(.subheadline)
                .foregroundStyle(readyIsLive ? Theme.accent : Theme.secondary)
                Text(readyTitle)
                    .font(.title.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 28)

            bigButton.padding(.top, 36)

            Button { showSettings = true } label: {
                Text("\(Languages.target(targetLang).name) · ")
                    .foregroundStyle(Theme.secondary)
                + Text("Change").foregroundStyle(Theme.accent)
            }
            .font(.subheadline)
            .padding(.top, 24)

            if let err = session.errorMessage {
                Text(err)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 14)
            }
            Spacer()
            Spacer()
        }
    }

    private var readyIsLive: Bool { session.status == .live || session.status == .waiting }

    private var readyStatus: String {
        if session.locationDenied { return String(localized: "Location is turned off") }
        switch session.status {
        case .live, .waiting:
            if let place = session.placeName { return String(localized: "\(place) is live") }
            return String(localized: "A khutbah is live here")
        case .noSession: return String(localized: "No khutbah here yet")
        default: return String(localized: "Looking for the khutbah near you")
        }
    }

    private var readyTitle: String {
        if session.locationDenied { return String(localized: "Allow location to find your mosque") }
        switch session.status {
        case .live: return String(localized: "The khutbah is running")
        case .waiting: return String(localized: "The khutbah is about to start")
        case .noSession: return String(localized: "Is the khutbah starting?")
        default: return String(localized: "One moment…")
        }
    }

    @ViewBuilder private var bigButton: some View {
        if session.locationDenied {
            circle(icon: "location.fill", label: String(localized: "Allow")) {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        } else {
            switch session.status {
            case .live, .waiting:
                circle(icon: "captions.bubble.fill", label: String(localized: "Read along")) {
                    reading = true
                }
            case .noSession:
                circle(icon: "mic.fill", label: String(localized: "Record")) {
                    reading = true
                    Task { await session.startRecording() }
                }
            default:
                ZStack {
                    Circle().fill(Theme.accent.opacity(0.18))
                    ProgressView().tint(Theme.accent)
                }
                .frame(width: 168, height: 168)
            }
        }
    }

    private func circle(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 34, weight: .medium))
                Text(label).font(.headline)
            }
            .foregroundStyle(.white)
            .frame(width: 168, height: 168)
            .background(Theme.accent, in: Circle())
        }
        .buttonStyle(PressScale())
    }

    private var settingsButton: some View {
        Button { showSettings = true } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 36, height: 36)
                .background(Theme.card, in: Circle())
        }
        .accessibilityLabel(Text("Settings"))
    }

    // MARK: During the khutbah

    private var readingScreen: some View {
        VStack(spacing: 0) {
            readingHeader
            if let code = session.testCode { testRunBar(code).padding(.horizontal, 16).padding(.bottom, 6) }
            Rectangle().fill(Theme.hairline).frame(height: 0.5)
            transcript
            if session.wantsToHost {
                recordingBar
            }
        }
    }

    private var readingHeader: some View {
        HStack(spacing: 8) {
            Circle().fill(session.status == .live ? Theme.accent : Theme.tertiary).frame(width: 8, height: 8)
            Text(session.isDemo ? String(localized: "Demo") : (session.placeName ?? String(localized: "Live")))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            if session.listeners > 1 {
                Label("\(session.listeners)", systemImage: "person.2")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            if let links = session.shareLinks {
                Menu {
                    ShareLink(item: links.reader) { Label("Share live link", systemImage: "link") }
                        .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedLink) })
                    Button { showTV = true; Analytics.track(.tvLink) } label: {
                        Label("Show on a TV screen", systemImage: "tv")
                    }
                    if !session.items.isEmpty {
                        ShareLink(item: session.exportText) { Label("Share text so far", systemImage: "text.alignleft") }
                            .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedText) })
                    }
                } label: { headerIcon("square.and.arrow.up") }
            }
            if !session.wantsToHost {
                Button { reading = false } label: { headerIcon("xmark") }
                    .accessibilityLabel(Text("Close"))
            } else {
                Button { showSettings = true } label: { headerIcon("gearshape") }
                    .accessibilityLabel(Text("Settings"))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private func headerIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.secondary)
            .frame(width: 34, height: 34)
            .background(Theme.card, in: Circle())
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if session.items.isEmpty {
                        (session.wantsToHost ? Text("Listening… the text appears as soon as the imam speaks.")
                                             : Text("The text appears here as soon as the imam speaks."))
                            .font(.callout)
                            .foregroundStyle(Theme.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 120)
                            .padding(.horizontal, 32)
                    }
                    ForEach(Array(session.items.enumerated()), id: \.element.id) { index, item in
                        ItemCard(item: item, showArabic: showArabic, scale: textScale,
                                 current: index == session.items.count - 1)
                            .environment(\.readingLanguage, Languages.currentTarget)
                            .id(item.id)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if session.status == .live {
                        PendingRow(arabic: session.pendingArabic, finishing: false)
                    }
                    if let err = session.errorMessage {
                        Text(err).font(.footnote).foregroundStyle(Theme.secondary).padding(18)
                    }
                    Color.clear.frame(height: 24).id("bottom")
                }
                .animation(.easeOut(duration: 0.3), value: session.items.count)
            }
            .onChange(of: session.items.count) {
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    /// Shown on the phone that records (or stands by as backup).
    private var recordingBar: some View {
        HStack(spacing: 12) {
            LevelBars(level: session.level)
            VStack(alignment: .leading, spacing: 1) {
                (session.isHost ? Text("Your phone is recording") : Text("Backup phone"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                (session.isHost ? Text("for everyone in the mosque") : Text("takes over if the other phone stops"))
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            Button(action: session.stopRecording) {
                Text("Stop")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Theme.stop.opacity(0.14), in: Capsule())
                    .foregroundStyle(Theme.stop)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Theme.card)
    }

    /// Test run: code for the live view on the laptop, and the recording.
    private func testRunBar(_ code: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "testtube.2")
            Text("Test run \(code)").font(.caption.weight(.semibold))
            Text("openkhutbah.com/admin/test/\(code)").font(.caption2).foregroundStyle(Theme.secondary).lineLimit(1)
            Spacer()
            if let rec = TestRun.lastRecording, !session.wantsToHost {
                ShareLink(item: rec) { Image(systemName: "square.and.arrow.up") }
            }
        }
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Cards

struct ReadingLanguageKey: EnvironmentKey {
    static let defaultValue = "en"
}

extension EnvironmentValues {
    /// Language the translation is shown in (decides text direction and
    /// which verified Quran translation is used).
    var readingLanguage: String {
        get { self[ReadingLanguageKey.self] }
        set { self[ReadingLanguageKey.self] = newValue }
    }
}

/// True when the text is written in Arabic script (Arabic, Urdu, Persian...).
func isArabicScript(_ text: String) -> Bool {
    text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
}

/// One line of the khutbah: original above, translation below.
/// The newest line is marked with a green bar; Quran verses sit in a soft box.
struct ItemCard: View {
    let item: TranscriptItem
    let showArabic: Bool
    let scale: Double
    var current: Bool = false
    @Environment(\.readingLanguage) private var lang

    private var rtl: Bool { Languages.target(lang).isRTL }

    var body: some View {
        switch item {
        case .speech(_, let ar, let en):
            VStack(alignment: .leading, spacing: 4) {
                if showArabic { original(ar, size: current ? 19 : 16, color: current ? Theme.secondary : Theme.tertiary) }
                translated(en, size: current ? 19 : 15,
                           weight: current ? .semibold : .regular,
                           color: current ? Theme.text : Theme.secondary)
            }
            .padding(.vertical, 12)
            .padding(.leading, current ? 15 : 18)
            .padding(.trailing, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                if current { Rectangle().fill(Theme.accent).frame(width: 3) }
            }
            .overlay(alignment: .bottom) {
                if !current { Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.horizontal, 18) }
            }
        case .quran(_, let verses):
            let first = QuranIndex.shared.translation(of: verses[0], in: lang)
            quranBox(title: verses.count == 1 ? verses[0].reference : rangeTitle(verses),
                     label: first.translator) {
                ForEach(verses) { v in
                    let t = QuranIndex.shared.translation(of: v, in: lang)
                    VStack(alignment: .leading, spacing: 4) {
                        original(v.arabic, size: 22, color: Theme.text)
                        translated("\(t.text) (\(v.ayah))", size: 15, weight: .regular, color: Theme.secondary,
                                   rtl: t.isRequestedLanguage ? rtl : false)
                    }
                }
            }
        case .unverifiedQuran(_, let ar, let en):
            quranBox(title: String(localized: "Quran recitation"), label: String(localized: "AI translation")) {
                original(ar, size: 22, color: Theme.text)
                translated(en, size: 15, weight: .regular, color: Theme.secondary)
            }
        }
    }

    private func translated(_ text: String, size: CGFloat, weight: Font.Weight, color: Color, rtl: Bool? = nil) -> some View {
        let right = rtl ?? self.rtl
        return Text(text)
            .font(.system(size: size * scale, weight: weight))
            .foregroundStyle(color)
            .lineSpacing(2)
            .multilineTextAlignment(right ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func rangeTitle(_ vs: [QuranVerse]) -> String {
        guard let f = vs.first, let l = vs.last else { return "" }
        return f.surah == l.surah ? "\(f.surahName) \(f.surah):\(f.ayah)–\(l.ayah)" : f.reference
    }

    /// The words as spoken (Arabic script right to left, other scripts left to right).
    private func original(_ text: String, size: CGFloat, color: Color) -> some View {
        let right = isArabicScript(text)
        return Text(text)
            .font(.system(size: size * scale))
            .foregroundStyle(color)
            .lineSpacing(4)
            .multilineTextAlignment(right ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func quranBox<C: View>(title: String, label: String,
                                   @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "book.closed")
                Text("Quran · \(title)").font(.caption.weight(.semibold))
                Spacer()
                Text(label).lineLimit(1).font(.caption2).foregroundStyle(Theme.tertiary)
            }
            .foregroundStyle(Theme.accent)
            content()
        }
        .padding(14)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct PendingRow: View {
    let arabic: String
    let finishing: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TypingDots()
            Text(arabic.isEmpty ? "Listening…" : arabic)
                .font(.callout)
                .foregroundStyle(Theme.tertiary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: arabic.isEmpty ? .leading : .trailing)
                .multilineTextAlignment(arabic.isEmpty ? .leading : .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }
}

struct TypingDots: View {
    @State private var phase = 0.0
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 6, height: 6)
                    .opacity(0.3 + 0.7 * abs(sin(phase + Double(i) * 0.6)))
            }
        }
        .padding(.top, 6)
        .onAppear {
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = .pi }
        }
    }
}

struct LevelBars: View {
    let level: Float
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<5) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Float(i) / 5 < level ? Theme.accent : Theme.hairline)
                    .frame(width: 4, height: CGFloat(6 + i * 4))
            }
        }
        .animation(.easeOut(duration: 0.12), value: level)
        .accessibilityHidden(true)
    }
}

/// How to put the live translation on a TV or projector in the mosque.
struct TVLinkSheet: View {
    let url: URL
    let code: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Show on a TV screen", systemImage: "tv").font(.title3.weight(.semibold))
            Text("Open this address in the browser of a smart TV, laptop or tablet connected to a projector. It shows the translation in large text, with a code people can scan to read on their own phone.")
                .font(.callout).foregroundStyle(Theme.secondary)
            Text(url.absoluteString)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack {
                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                Spacer()
                Button { UIPasteboard.general.url = url } label: { Label("Copy", systemImage: "doc.on.doc") }
            }
            .font(.headline)
            .tint(Theme.accent)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
