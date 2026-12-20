import SwiftUI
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
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    // MARK: Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if session.items.isEmpty && session.state == .idle {
                        EmptyStateView()
                    }
                    ForEach(session.items) { item in
                        ItemCard(item: item, showArabic: showArabic, scale: textScale)
                            .id(item.id)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if session.state != .idle {
                        PendingRow(arabic: session.pendingArabic, finishing: session.state == .finishing)
                            .id("pending")
                    }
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
                withAnimation { proxy.scrollTo("pending", anchor: .bottom) }
            }
        }
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                if session.state == .listening {
                    Circle().fill(Theme.live).frame(width: 8, height: 8)
                    Text(session.isDemo ? "Demo" : "Listening")
                        .font(.subheadline.weight(.semibold))
                    Text(timeString(session.elapsed))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.secondary)
                } else if session.state == .finishing {
                    ProgressView().controlSize(.small)
                    Text("Finishing translation…").font(.subheadline)
                } else {
                    Text("Tap to start when the khutbah begins")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .foregroundStyle(Theme.text)

            Button(action: session.toggle) {
                ZStack {
                    Circle()
                        .stroke(Theme.gold.opacity(0.35), lineWidth: 6)
                        .scaleEffect(1 + CGFloat(session.level) * 0.35)
                        .animation(.easeOut(duration: 0.12), value: session.level)
                    Circle()
                        .fill(session.state == .listening ? Theme.live : Theme.gold)
                    Image(systemName: session.state == .listening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 76, height: 76)
            }
            .buttonStyle(.plain)
            .disabled(session.state == .finishing)
            .accessibilityLabel(session.state == .listening ? "Stop" : "Start listening")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(
            Theme.background
                .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                .ignoresSafeArea()
        )
    }

    private func timeString(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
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
            Text("Place your phone where it can hear the imam. The Arabic is translated into English sentence by sentence, and Quran verses appear with their verified translation.")
                .font(.callout)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .padding(.top, 90)
    }
}
