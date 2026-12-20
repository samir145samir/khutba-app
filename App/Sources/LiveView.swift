import SwiftUI
import UIKit
import KhutbaCore

struct LiveView: View {
    @EnvironmentObject private var session: LiveSession
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.background.ignoresSafeArea()
                transcript
                controls
            }
            .navigationTitle("Khutba Live")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !session.items.isEmpty {
                        ShareLink(item: session.exportText) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .tint(Theme.gold)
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
        if session.isDemo { return "Demo" }
        switch session.status {
        case .idle: return "Offline"
        case .locating: return "Finding the khutbah near you…"
        case .noSession: return "No live khutbah here yet"
        case .connecting: return "Connecting…"
        case .waiting: return "Waiting for the khutbah"
        case .live: return "Live translation"
        }
    }

    private var statusDetail: String {
        if session.isDemo { return "Sample khutbah, no microphone" }
        if session.isHost { return "Your phone is recording for everyone here" }
        if session.wantsToHost { return "Another phone is already recording · you take over if it stops" }
        if session.status == .noSession { return "Tap Start recording when the khutbah begins" }
        if session.listeners > 1 { return "\(session.listeners) people reading" }
        return "Translations appear here automatically"
    }

}

// MARK: - Cards

struct ItemCard: View {
    let item: TranscriptItem
    let showArabic: Bool
    let scale: Double

    var body: some View {
        switch item {
        case .speech(_, let ar, let en):
            card {
                Text(en)
                    .font(.system(size: 19 * scale))
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if showArabic { arabic(ar) }
            }
        case .quran(_, let verses):
            quranCard(title: verses.count == 1 ? verses[0].reference : rangeTitle(verses),
                      verified: true) {
                ForEach(verses) { v in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(v.arabic)
                            .font(.system(size: 22 * scale))
                            .foregroundStyle(Theme.text)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .environment(\.layoutDirection, .rightToLeft)
                        Text("\(v.english) (\(v.ayah))")
                            .font(.system(size: 18 * scale, design: .serif))
                            .foregroundStyle(Theme.text)
                    }
                }
            }
        case .unverifiedQuran(_, let ar, let en):
            quranCard(title: "Quran recitation", verified: false) {
                Text(en)
                    .font(.system(size: 18 * scale, design: .serif))
                    .foregroundStyle(Theme.text)
                if showArabic { arabic(ar) }
            }
        }
    }

    private func rangeTitle(_ vs: [QuranVerse]) -> String {
        guard let f = vs.first, let l = vs.last else { return "" }
        return f.surah == l.surah ? "\(f.surahName) \(f.surah):\(f.ayah)–\(l.ayah)" : f.reference
    }

    private func arabic(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16 * scale))
            .foregroundStyle(Theme.secondary)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .environment(\.layoutDirection, .rightToLeft)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.hairline))
    }

    private func quranCard<C: View>(title: String, verified: Bool,
                                    @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "book.closed.fill")
                Text(title).font(.footnote.weight(.semibold))
                Spacer()
                Text(verified ? "Saheeh International" : "AI translation")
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
            Text("Open the app in the mosque and the translation starts by itself. The Arabic is translated into English sentence by sentence, and Quran verses appear with their verified translation.")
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
