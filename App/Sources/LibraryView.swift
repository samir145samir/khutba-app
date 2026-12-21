import SwiftUI
import KhutbaCore

/// All saved khutbahs on this phone.
struct LibraryView: View {
    @ObservedObject private var store = ManuscriptStore.shared
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background.ignoresSafeArea()
                if store.all.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "books.vertical").font(.system(size: 40)).foregroundStyle(Theme.gold)
                        Text("No khutbahs yet").font(.system(.title3, design: .serif).weight(.semibold))
                        Text("Every khutbah you follow is saved here automatically, with an AI summary, ready to read again or share.")
                            .font(.callout).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                    }
                    .padding(32)
                } else {
                    List {
                        ForEach(store.all) { m in
                            NavigationLink(value: m.id) { row(m) }
                                .listRowBackground(Theme.card)
                        }
                        .onDelete { idx in idx.map { store.all[$0] }.forEach(store.delete) }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Khutbahs")
            .navigationDestination(for: String.self) { ManuscriptView(id: $0) }
            .tint(Theme.gold)
            .onAppear {
                if UserDefaults.standard.bool(forKey: "openFirstManuscript"), let first = store.all.first {
                    path = [first.id]
                }
            }
        }
    }

    private func row(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(m.title).font(.headline).foregroundStyle(Theme.text)
            Text([m.date.formatted(date: .abbreviated, time: .shortened), m.place].compactMap { $0 }.joined(separator: " · "))
                .font(.caption).foregroundStyle(Theme.secondary)
            if let s = m.summary?.summary {
                Text(s).font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// One khutbah: AI summary on top, full manuscript below, share as PDF or text.
struct ManuscriptView: View {
    let id: String
    @ObservedObject private var store = ManuscriptStore.shared
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @State private var summarizing = false
    @State private var summaryError: String?
    @State private var pdfURL: URL?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let m = store.manuscript(id) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        header(m)
                        summaryCard(m)
                        if m.segments.count >= 5 { feedback(m) }
                        Text("Manuscript")
                            .font(.system(.title3, design: .serif).weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .padding(.top, 6)
                        ForEach(m.items) { item in
                            ItemCard(item: item, showArabic: showArabic, scale: textScale)
                                .environment(\.readingLanguage, m.lang ?? "en")
                        }
                        Text("Khutbah translations are made by AI and can contain mistakes. Quran verses: verified translations from QuranEnc.")
                            .font(.caption2).foregroundStyle(Theme.secondary).padding(.top, 8)
                    }
                    .padding(16)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if let pdfURL {
                                ShareLink(item: pdfURL) { Label("Share as PDF", systemImage: "doc.richtext") }
                                    .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedPDF) })
                            }
                            ShareLink(item: ManuscriptExport.text(m)) { Label("Share as text", systemImage: "text.alignleft") }
                                .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedText) })
                            if let report = ServerConfig.current().baseURL?.appendingPathComponent("r/\(m.id)") {
                                Link(destination: report) { Label("Mosque report", systemImage: "chart.bar") }
                                    .simultaneousGesture(TapGesture().onEnded { Analytics.track(.mosqueReport) })
                            }
                            Button {
                                UIPasteboard.general.string = ManuscriptExport.text(m)
                            } label: { Label("Copy text", systemImage: "doc.on.doc") }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
                .task(id: m.summary) {
                    pdfURL = ManuscriptExport.pdf(m)
                    if m.summary != nil { Analytics.track(.summaryViewed) }
                }
                .task {
                    // Summaries are made once the khutbah is over (or on request).
                    let ended = Date().timeIntervalSince(m.updated) > 180
                    let forced = UserDefaults.standard.bool(forKey: "openFirstManuscript")
                    if (m.summary == nil || m.summaryIsOutdated) && (ended || forced) { await summarize() }
                }
            } else {
                Text("This khutbah was deleted.").foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Khutbah")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func header(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(m.title)
                .font(.system(.title, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.text)
            Text([m.date.formatted(date: .long, time: .shortened), m.place].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(Theme.secondary)
        }
    }

    @ViewBuilder private func summaryCard(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("AI summary", systemImage: "sparkles").font(.footnote.weight(.semibold)).foregroundStyle(Theme.gold)
                Spacer()
                if summarizing { ProgressView().controlSize(.small) }
            }
            if let s = m.summary {
                Text(s.summary).font(.system(size: 17 * textScale)).foregroundStyle(Theme.text)
                ForEach(s.keyPoints, id: \.self) { p in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(Theme.gold).frame(width: 6, height: 6).padding(.top, 7)
                        Text(p).font(.system(size: 16 * textScale)).foregroundStyle(Theme.text)
                    }
                }
                if m.summaryIsOutdated && !summarizing {
                    Button("Update summary") { Task { await summarize() } }.font(.footnote)
                }
            } else if !summarizing {
                Text("A short summary with the main lessons of this khutbah.")
                    .font(.callout).foregroundStyle(Theme.secondary)
                Button {
                    Task { await summarize() }
                } label: {
                    Label("Create summary", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Theme.gold, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            if let summaryError {
                Text(summaryError).font(.caption).foregroundStyle(Theme.live)
            }
        }
        .padding(16)
        .background(Theme.quranCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.gold.opacity(0.4)))
    }

    /// One tap: was the translation good? Helps measure quality without reading anyone's text.
    @ViewBuilder private func feedback(_ m: Manuscript) -> some View {
        HStack(spacing: 14) {
            if let r = m.rating {
                Label(r > 0 ? "Thanks for your feedback" : "Thanks, we will keep improving",
                      systemImage: r > 0 ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            } else {
                Text("How was the translation?").font(.footnote).foregroundStyle(Theme.secondary)
                Spacer()
                Button { store.rate(m.id, good: true) } label: { Image(systemName: "hand.thumbsup") }
                    .accessibilityLabel(Text("Good"))
                Button { store.rate(m.id, good: false) } label: { Image(systemName: "hand.thumbsdown") }
                    .accessibilityLabel(Text("Not good"))
            }
        }
        .font(.title3)
        .tint(Theme.gold)
        .padding(.horizontal, 4)
    }

    private func summarize() async {
        guard !summarizing else { return }
        summarizing = true
        summaryError = nil
        do { try await store.summarize(id) } catch { summaryError = String(localized: "The summary could not be created. Try again later.") }
        summarizing = false
    }
}
