import SwiftUI
import KhutbaCore

/// All khutbahs followed on this phone: a plain list, newest first.
struct LibraryView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var store = ManuscriptStore.shared
    @ObservedObject private var router = Router.shared
    @State private var path: [String] = []
    @State private var query = ""
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none

    private var shown: [Manuscript] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return store.all }
        return store.all.filter {
            $0.title.localizedCaseInsensitiveContains(q)
                || ($0.summary?.summary.localizedCaseInsensitiveContains(q) ?? false)
                || ($0.whereabouts?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background.ignoresSafeArea()
                if store.all.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "books.vertical").font(.system(size: 36)).foregroundStyle(Theme.accent)
                        Text("No khutbahs yet").font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                        Text("Every khutbah you follow is saved here automatically, with an AI summary, ready to read again or share.")
                            .font(.callout).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                    }
                    .padding(32)
                } else {
                    List {
                        ForEach(shown) { m in
                            NavigationLink(value: m.id) { row(m) }
                                .listRowBackground(Theme.background)
                                .listRowSeparatorTint(Theme.hairline)
                        }
                        .onDelete { idx in idx.map { shown[$0] }.forEach(store.delete) }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .searchable(text: $query, prompt: Text("Search"))
                    .overlay {
                        if shown.isEmpty { Text("Nothing found").foregroundStyle(Theme.secondary) }
                    }
                }
            }
            .navigationTitle("Archive")
            .navigationDestination(for: String.self) { ManuscriptView(id: $0) }
            .tint(Theme.accent)
            .overlay(alignment: .bottom) { undoBar }
            .onChange(of: router.manuscript, initial: true) {
                if let id = router.manuscript { path = [id]; router.manuscript = nil }
            }
            .onAppear {
                // Only after the consent does text go out by itself.
                if agreedLevel >= SendConsent.textOnly { store.nameNewest() }
                if UserDefaults.standard.bool(forKey: "openFirstManuscript"), let first = store.all.first {
                    path = [first.id]
                }
            }
        }
    }

    /// A swipe deletes at once; this brings it back.
    @ViewBuilder private var undoBar: some View {
        if let m = store.lastDeleted {
            HStack {
                Text("Khutbah deleted").foregroundStyle(Theme.text)
                Spacer()
                Button { withAnimation { store.undoDelete() } } label: {
                    Text("Undo").fontWeight(.semibold).foregroundStyle(Theme.accent).frame(minWidth: 44, minHeight: 44)
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 18)
            .glassCapsule()
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .task(id: m.id) {
                try? await Task.sleep(for: .seconds(7))
                if !Task.isCancelled { withAnimation { store.forgetDeleted() } }
            }
        }
    }

    private func row(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(m.title).font(.headline).foregroundStyle(Theme.text).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Spacer(minLength: 8)
                Text(m.date.formatted(.dateTime.day().month(.twoDigits)))
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
            if let p = m.whereabouts {
                Text(verbatim: p).font(.subheadline).foregroundStyle(Theme.secondary).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            }
            if m.isWaiting { WaitingLabel(id: m.id).font(.subheadline).foregroundStyle(Theme.text) }
        }
        .padding(.vertical, 6)
    }
}

/// One khutbah: AI summary on top, full manuscript below, share as PDF or text.
struct ManuscriptView: View {
    let id: String
    @ObservedObject private var store = ManuscriptStore.shared
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    /// Agreed that text goes to the AI (asked before the first recording).
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none
    private var agreed: Bool { agreedLevel >= SendConsent.textOnly }
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1
    @State private var summarizing = false
    @State private var summaryError: String?
    @State private var pdfURL: URL?
    @State private var showReport = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let m = store.manuscript(id) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        header(m)
                        if m.isWaiting {
                            WaitingNote(id: m.id)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else {
                            summaryCard(m)
                        }
                        if m.segments.count >= 5 { feedback(m) }
                        Text("Full text")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .padding(.top, 6)
                        ForEach(m.items) { item in
                            ItemCard(item: item, showArabic: showArabic, scale: textScale)
                                .environment(\.readingLanguage, m.lang ?? "en")
                                .padding(.horizontal, -16)
                        }
                        if let waiting = m.waiting, m.isWaiting { untranslated(waiting) }
                        Text("Khutbah translations are made by AI and can contain mistakes. Quran verses: verified translations from QuranEnc.")
                            .font(.caption2).foregroundStyle(Theme.secondary).padding(.top, 8)
                        if m.session != nil {
                            Button { showReport = true } label: {
                                Text("Report khutbah").underline().font(.subheadline).foregroundStyle(Theme.text)
                                    .frame(minHeight: 44).contentShape(Rectangle())
                            }
                        }
                    }
                    .padding(16)
                }
                #if DEBUG
                .picturedFromTheEnd()
                #endif
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if let pdfURL {
                                ShareLink(item: pdfURL) { Label("Share as PDF", systemImage: "doc.richtext") }
                                    .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedPDF) })
                            }
                            ShareLink(item: ManuscriptExport.text(m)) { Label("Share as text", systemImage: "text.alignleft") }
                                .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedText) })
                            Button {
                                UIPasteboard.general.string = ManuscriptExport.text(m)
                            } label: { Label("Copy text", systemImage: "doc.on.doc") }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
                .sheet(isPresented: $showReport) {
                    ReportView(session: m.session ?? "", lang: m.lang ?? "en", sentences: m.segments.suffix(6).map(\.english))
                }
                .task(id: m.summary) {
                    pdfURL = ManuscriptExport.pdf(m)
                    if m.summary != nil { Analytics.track(.summaryViewed) }
                }
                .task {
                    // Summaries are made once the khutbah is over (or on request).
                    let ended = Date().timeIntervalSince(m.updated) > 180
                    let forced = UserDefaults.standard.bool(forKey: "openFirstManuscript")
                    if (m.summary == nil || m.summaryIsOutdated) && (ended || forced), !m.isWaiting, agreed || forced, !busy { await summarize() }
                }
            } else {
                Text("This khutbah was deleted.").foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Khutbah")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The words of the imam, until their translation is there.
    @ViewBuilder private func untranslated(_ pieces: [WrittenPiece]) -> some View {
        Text("Not translated yet")
            .font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
            .padding(.top, 6)
        ForEach(pieces.filter { !$0.text.isEmpty }) { p in
            let right = isArabicScript(p.text)
            Text(verbatim: p.text)
                .font(.system(size: 18 * textScale * unit))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
        }
    }

    private var busy: Bool { summarizing || store.summarizing.contains(id) }

    private func header(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(m.title)
                .font(.title.weight(.bold))
                .foregroundStyle(Theme.text)
            Text([m.date.formatted(date: .long, time: .shortened), m.whereabouts].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(Theme.secondary)
        }
    }

    @ViewBuilder private func summaryCard(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AI summary").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
            }
            if let s = m.summary {
                Text(s.summary).font(.system(size: 17 * textScale * unit)).foregroundStyle(Theme.text)
                    .environment(\.layoutDirection, Languages.target(m.lang ?? "en").isRTL ? .rightToLeft : .leftToRight)
                ForEach(s.keyPoints, id: \.self) { p in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6).padding(.top, 7)
                        Text(p).font(.system(size: 16 * textScale * unit)).foregroundStyle(Theme.text)
                    }
                }
                if m.summaryIsOutdated && !busy {
                    Button("Update summary") { Task { await summarize() } }.font(.footnote)
                }
            } else if !busy {
                Text("A short summary with the main lessons of this khutbah.")
                    .font(.callout).foregroundStyle(Theme.secondary)
                if !agreed {
                    Text("For this the text goes to OpenAI in the USA.")
                        .font(.footnote).foregroundStyle(Theme.secondary)
                }
                Button {
                    Task { await summarize() }
                } label: {
                    Text("Create summary")
                }
                .buttonStyle(MainButton())
            }
            if let summaryError {
                Text(summaryError).font(.caption).foregroundStyle(Theme.text)
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                Button { store.rate(m.id, good: true) } label: { Image(systemName: "hand.thumbsup").frame(width: 44, height: 44) }
                    .accessibilityLabel(Text("Good"))
                Button { store.rate(m.id, good: false) } label: { Image(systemName: "hand.thumbsdown").frame(width: 44, height: 44) }
                    .accessibilityLabel(Text("Not good"))
            }
        }
        .font(.title3)
        .tint(Theme.accent)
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
