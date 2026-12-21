import SwiftUI
import UIKit
import KhutbaCore

struct LiveView: View {
    @EnvironmentObject private var session: LiveSession
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @State private var showSettings = false
    @State private var showTV = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.background.ignoresSafeArea()
                transcript
                controls
            }
            .navigationTitle("Open Khutbah")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let links = session.shareLinks {
                        Menu {
                            ShareLink(item: links.reader) {
                                Label("Share live link", systemImage: "link")
                            }
                            .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedLink) })
                            Button { showTV = true; Analytics.track(.tvLink) } label: {
                                Label("Show on a TV screen", systemImage: "tv")
                            }
                            if !session.items.isEmpty {
                                ShareLink(item: session.exportText) {
                                    Label("Share text so far", systemImage: "text.alignleft")
                                }
                                .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedText) })
                            }
                            if let report = session.mosqueReportURL {
                                Link(destination: report) {
                                    Label("Mosque report", systemImage: "chart.bar")
                                }
                                .simultaneousGesture(TapGesture().onEnded { Analytics.track(.mosqueReport) })
                            }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .tint(Theme.gold)
            .sheet(isPresented: $showTV) {
                if let links = session.shareLinks { TVLinkSheet(url: links.tv, code: links.code) }
            }
            .sheet(isPresented: $showSettings, onDismiss: {
                Task { await session.restart() }
            }) { SettingsView() }
        }
    }

    // MARK: Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if session.items.isEmpty && session.pendingArabic.isEmpty {
                        EmptyStateView()
                    }
                    ForEach(session.items) { item in
                        ItemCard(item: item, showArabic: showArabic, scale: textScale)
                            .environment(\.readingLanguage, Languages.currentTarget)
                            .id(item.id)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if session.status == .live {
                        PendingRow(arabic: session.pendingArabic, finishing: false)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                    if let err = session.errorMessage {
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(Theme.live)
                            .padding(.horizontal)
                    }
                    Color.clear.frame(height: 150)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .animation(.easeOut(duration: 0.3), value: session.items.count)
            }
            .onChange(of: session.items.count) {
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
    }

    // MARK: Status bar with the one button: start / stop recording

    private var controls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                statusDot
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle).font(.subheadline.weight(.semibold))
                    Text(statusDetail).font(.caption).foregroundStyle(Theme.secondary)
                }
                Spacer()
                if session.isHost {
                    LevelBars(level: session.level)
                }
            }
            .foregroundStyle(Theme.text)

            if let code = session.testCode {
                testRunBar(code)
            }
            if !session.isDemo {
                recordButton
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(
            Theme.background
                .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                .ignoresSafeArea()
        )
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
        .foregroundStyle(Theme.gold)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder private var recordButton: some View {
        if session.locationDenied {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                Label("Allow location in Settings", systemImage: "location")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.hairline))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.text)
        } else if session.wantsToHost {
            Button(action: session.stopRecording) {
                Label("Stop recording", systemImage: "stop.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.live, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        } else {
            Button {
                Task { await session.startRecording() }
            } label: {
                Label("Start recording", systemImage: "mic.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.gold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(session.status == .locating)
        }
    }

    @ViewBuilder private var statusDot: some View {
        switch session.status {
        case .connecting, .locating: ProgressView().controlSize(.small)
        case .noSession: Circle().fill(Theme.secondary).frame(width: 10, height: 10)
        case .live: Circle().fill(Theme.live).frame(width: 10, height: 10)
        case .waiting: Circle().fill(Theme.gold).frame(width: 10, height: 10)
        case .idle: Circle().fill(Theme.secondary).frame(width: 10, height: 10)
        }
    }

    private var statusTitle: String {
        if session.isDemo { return String(localized: "Demo") }
        switch session.status {
        case .idle: return String(localized: "Offline")
        case .locating: return String(localized: "Finding the khutbah near you…")
        case .noSession: return String(localized: "No live khutbah here yet")
        case .connecting: return String(localized: "Connecting…")
        case .waiting: return String(localized: "Waiting for the khutbah")
        case .live: return String(localized: "Live translation")
        }
    }

    private var statusDetail: String {
        if session.isDemo { return String(localized: "Sample khutbah, no microphone") }
        if session.isHost { return String(localized: "Your phone is recording for everyone here") }
        if session.wantsToHost { return String(localized: "Another phone is already recording · you take over if it stops") }
        if session.status == .noSession { return String(localized: "Tap Start recording when the khutbah begins") }
        if session.listeners > 1 { return String(localized: "\(session.listeners) people reading") }
        return String(localized: "Translations appear here automatically")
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

struct ItemCard: View {
    let item: TranscriptItem
    let showArabic: Bool
    let scale: Double
    @Environment(\.readingLanguage) private var lang

    private var rtl: Bool { Languages.target(lang).isRTL }

    var body: some View {
        switch item {
        case .speech(_, let ar, let en):
            card {
                translated(en, size: 19)
                if showArabic { original(ar) }
            }
        case .quran(_, let verses):
            let first = QuranIndex.shared.translation(of: verses[0], in: lang)
            quranCard(title: verses.count == 1 ? verses[0].reference : rangeTitle(verses),
                      label: first.translator) {
                ForEach(verses) { v in
                    let t = QuranIndex.shared.translation(of: v, in: lang)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(v.arabic)
                            .font(.system(size: 22 * scale))
                            .foregroundStyle(Theme.text)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .environment(\.layoutDirection, .rightToLeft)
                        translated("\(t.text) (\(v.ayah))", size: 18, serif: true,
                                   rtl: t.isRequestedLanguage ? rtl : false)
                    }
                }
            }
        case .unverifiedQuran(_, let ar, let en):
            quranCard(title: "Quran recitation", label: "AI translation") {
                translated(en, size: 18, serif: true)
                if showArabic { original(ar) }
            }
        }
    }

    private func translated(_ text: String, size: CGFloat, serif: Bool = false, rtl: Bool? = nil) -> some View {
        let right = rtl ?? self.rtl
        return Text(text)
            .font(.system(size: size * scale, design: serif ? .serif : .default))
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(right ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func rangeTitle(_ vs: [QuranVerse]) -> String {
        guard let f = vs.first, let l = vs.last else { return "" }
        return f.surah == l.surah ? "\(f.surahName) \(f.surah):\(f.ayah)–\(l.ayah)" : f.reference
    }

    /// The words as spoken (Arabic script right to left, other scripts left to right).
    private func original(_ text: String) -> some View {
        let right = isArabicScript(text)
        return Text(text)
            .font(.system(size: 16 * scale))
            .foregroundStyle(Theme.secondary)
            .multilineTextAlignment(right ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.hairline))
    }

    private func quranCard<C: View>(title: String, label: String,
                                    @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "book.closed.fill")
                Text(title).font(.footnote.weight(.semibold))
                Spacer()
                Text(label)
                    .lineLimit(1)
                    .font(.caption2)
                    .foregroundStyle(Theme.secondary)
            }
            .foregroundStyle(Theme.gold)
            content()
        }
        .padding(16)
        .background(Theme.quranCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(Theme.gold.opacity(0.55), lineWidth: 1.2))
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
                .foregroundStyle(Theme.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: arabic.isEmpty ? .leading : .trailing)
                .multilineTextAlignment(arabic.isEmpty ? .leading : .trailing)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
    }
}

struct TypingDots: View {
    @State private var phase = 0.0
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(Theme.gold)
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

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "text.bubble")
                .font(.system(size: 40))
                .foregroundStyle(Theme.gold)
            Text("Understand every khutbah")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.text)
            Text("In the mosque, the live translation appears here by itself when someone is recording. If nobody is, tap Start recording. Quran verses appear with their verified translation.")
                .font(.callout)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .padding(.top, 90)
    }
}

struct LevelBars: View {
    let level: Float
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<5) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Float(i) / 5 < level ? Theme.gold : Theme.hairline)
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
            .tint(Theme.gold)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
