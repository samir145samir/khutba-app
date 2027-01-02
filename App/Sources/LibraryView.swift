import SwiftUI
import KhutbaCore

/// All khutbahs followed on this phone: a stack of prayer rugs, the newest on top.
struct LibraryView: View {
    /// LocalArchive lies over this page, which then draws and sends nothing.
    var isReplaced = false
    @ObservedObject private var store = ManuscriptStore.shared
    @ObservedObject private var router = Router.shared
    /// Says what a khutbah waits for.
    @ObservedObject private var late = LateTranslation.shared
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

    private var entries: [RugEntry] {
        shown.map { m in
            RugEntry(id: m.id, title: m.title, day: m.date.formatted(.dateTime.day().month(.twoDigits)),
                     place: m.whereabouts, waiting: m.isWaiting ? Late.waitingText(id: m.id) : nil)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            RugStackView(entries: isReplaced ? [] : entries, isEmpty: isReplaced || store.all.isEmpty, query: $query, deleted: store.lastDeleted?.id,
                         onOpen: { path = [$0] },
                         onDelete: { id in if let m = store.manuscript(id) { store.delete(m) } },
                         onUndo: store.undoDelete)
                .inkRoomForMenu()
                .background(InkColor.paper.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: String.self) { ManuscriptView(id: $0) }
                .onChange(of: router.manuscript, initial: true) {
                    if let id = router.manuscript { path = [id]; router.manuscript = nil }
                }
                .onAppear {
                    nameNewest()
                    if UserDefaults.standard.bool(forKey: "openFirstManuscript"), let first = store.all.first {
                        path = [first.id]
                    }
                }
        }
        .onChange(of: router.tab) { nameNewest() }
        .onChange(of: path, initial: true) { hideMenu() }
        .onChange(of: router.tab) { hideMenu() }
        .accessibilityHidden(isReplaced)
    }

    private func nameNewest() {
        // Only after the consent does text go out by itself.
        if !isReplaced, router.tab == .library, agreedLevel >= SendConsent.textOnly { store.nameNewest() }
    }

    /// An open khutbah has the whole screen.
    private func hideMenu() {
        if !isReplaced, router.tab == .library { router.hidesMenu = !path.isEmpty }
    }
}

/// The verses are looked up once, not with every tap on the page.
@MainActor
private final class MadeText {
    private var segments: [TranslatedSegment]?
    private var made: [TranscriptItem] = []
    private var textOf: [Int] = []
    private var text = ""

    func items(_ m: Manuscript) -> [TranscriptItem] {
        if segments != m.segments {
            segments = m.segments
            made = m.items
        }
        return made
    }

    func text(_ m: Manuscript) -> String {
        let key = [m.segments.hashValue, m.summary?.hashValue ?? 0]
        if textOf != key {
            textOf = key
            text = ManuscriptExport.text(m)
        }
        return text
    }
}

/// The title, the summary and the question below it have left the screen.
private struct PastHead: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct PastRug: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// One khutbah: its rug, the AI summary, then the full manuscript. Share as PDF or text.
struct ManuscriptView: View {
    let id: String
    @ObservedObject private var store = ManuscriptStore.shared
    @Environment(\.dismiss) private var dismiss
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
    @State private var showShare = false
    /// The text runs below "Back" and "Share": they get paper behind them.
    @State private var isPastRug = false

    /// The page above the text as it was when the reader scrolled past it:
    /// a summary that comes later must not push the text away.
    @State private var held: Manuscript?
    @State private var headHeight: CGFloat = .infinity
    @State private var made = MadeText()

    private static let margin: CGFloat = 28

    var body: some View {
        Group {
            if let m = store.manuscript(id) { page(m) } else { gone }
        }
        .background(InkColor.paper.ignoresSafeArea())
        .inkWithoutBar()
    }

    private var gone: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkTopBar(back: { dismiss() })
            Text("This khutbah was deleted.").ink(.lead).foregroundStyle(InkColor.quiet)
                .padding(.horizontal, Self.margin)
                .padding(.top, 26)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func page(_ m: Manuscript) -> some View {
        ScrollViewReader { reader in
            scroll(m)
            #if DEBUG
                .task {
                    // For the screenshots of the build: the page opens at its end.
                    guard UserDefaults.standard.bool(forKey: "showEndOfPage") else { return }
                    for _ in 0..<4 {
                        try? await Task.sleep(for: .milliseconds(700))
                        reader.scrollTo("end", anchor: .bottom)
                    }
                }
            #endif
        }
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            InkTopBar(back: { dismiss() }) { Button("Share") { showShare = true } }
                .background { if isPastRug { InkColor.paper.ignoresSafeArea(edges: .top) } }
        }
        .inkDropMenu("Share", isPresented: $showShare) { waysToShare(m) }
        .sheet(isPresented: $showReport) {
            ReportView(session: m.session ?? "", lang: m.lang ?? "en", sentences: m.segments.suffix(6).map(\.english))
        }
        .task(id: m.summary) { if m.summary != nil { Analytics.track(.summaryViewed) } }
        .task(id: [m.summary?.hashValue ?? 0, m.segments.count]) {
            // Takes a moment: not while the page slides in.
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { pdfURL = ManuscriptExport.pdf(m) }
        }
        .task {
            // Summaries are made once the khutbah is over (or on request).
            let ended = Date().timeIntervalSince(m.updated) > 180
            let forced = UserDefaults.standard.bool(forKey: "openFirstManuscript")
            if (m.summary == nil || m.summaryIsOutdated) && (ended || forced), !m.isWaiting, agreed || forced, !busy,
               m.segments.count >= ManuscriptStore.enoughForSummary || forced { await summarize(asked: false) }
        }
    }

    private func scroll(_ m: Manuscript) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                OpenRugView(id: m.id, all: store.all.map(\.id))
                beginning(held ?? m)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
                    .padding(.horizontal, Self.margin)
                    .padding(.top, 6)
                ForEach(made.items(m)) { item in
                    ItemCard(item: item, showArabic: showArabic, scale: textScale)
                        .environment(\.readingLanguage, m.lang ?? "en")
                }
                ending(m).padding(.horizontal, Self.margin).id("end")
            }
            .padding(.bottom, 60)
            .background {
                GeometryReader { room in
                    Color.clear.preference(key: PastRug.self, value: room.frame(in: .named("khutbah")).minY < -room.size.width * 0.56)
                    Color.clear.preference(key: PastHead.self, value: room.frame(in: .named("khutbah")).minY < -OpenRugView.height(room.size.width) - headHeight - 6)
                }
            }
        }
        .coordinateSpace(name: "khutbah")
        .onPreferenceChange(PastRug.self) { past in
            MainActor.assumeIsolated { isPastRug = past }
        }
        .onPreferenceChange(PastHead.self) { past in
            MainActor.assumeIsolated { held = past ? store.manuscript(id) : nil }
        }
    }

    @ViewBuilder private func waysToShare(_ m: Manuscript) -> some View {
        if let pdfURL {
            ShareLink(item: pdfURL) { Text("Share as PDF") }
                .buttonStyle(InkDropStep())
                .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedPDF); showShare = false })
        }
        ShareLink(item: made.text(m)) { Text("Share as text") }
            .buttonStyle(InkDropStep())
            .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedText); showShare = false })
        Button("Copy text") {
            UIPasteboard.general.string = made.text(m)
            showShare = false
        }
        .buttonStyle(InkDropStep(line: false))
    }

    // MARK: Above the text

    private func beginning(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(m)
            if m.isWaiting {
                WaitingNote(id: m.id)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 30)
            } else {
                summary(m).padding(.top, 34)
            }
            if m.segments.count >= 5 { feedback(m).padding(.top, 28) }
            heading("Full text").padding(.top, 34).padding(.bottom, 10)
        }
        .foregroundStyle(InkColor.ink)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).ink(.heading).foregroundStyle(InkColor.ink).accessibilityAddTraits(.isHeader)
    }

    private func header(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: m.title)
                .ink(InkRole.title.sized(36), system: isArabicScript(m.title))
                .foregroundStyle(InkColor.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 10)
            Text(m.date.formatted(date: .long, time: .shortened))
            if let place = m.whereabouts { Text(verbatim: place) }
        }
        .ink(InkRole(size: 17, weight: 400, line: 1.3))
        .foregroundStyle(InkColor.quiet)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var busy: Bool {
        summarizing || store.summarizing.contains(id)
            || held != nil && held?.summary == nil && store.manuscript(id)?.summary != nil
    }

    private func summary(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("AI summary").ink(.smallStrong).accessibilityAddTraits(.isHeader)
            if busy {
                Text("The summary is being written").ink(.body).foregroundStyle(InkColor.quiet)
                    .padding(.top, 10)
                InkRunningLine().padding(.top, 14)
            }
            if let s = m.summary {
                written(s, m)
                if m.summaryIsOutdated && !busy {
                    Button("Update summary") { Task { await summarize() } }.buttonStyle(InkWords())
                        .padding(.top, 4)
                }
            } else if !busy, m.segments.count < ManuscriptStore.enoughForSummary {
                Text("The khutbah was too short for a summary.").ink(.body).foregroundStyle(InkColor.quiet)
                    .padding(.top, 8)
            } else if !busy {
                Text("A short summary with the main lessons of this khutbah.")
                    .ink(.body).foregroundStyle(InkColor.quiet)
                    .padding(.top, 8)
                if !agreed {
                    Text("For this the text goes to OpenAI in the USA.")
                        .ink(.small).foregroundStyle(InkColor.quiet)
                        .padding(.top, 10)
                }
                Button {
                    Task { await summarize() }
                } label: {
                    Text("Create summary")
                }
                .buttonStyle(InkButton())
                .padding(.top, 20)
            }
            if let summaryError {
                Text(summaryError).ink(.body).padding(.top, 14)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func written(_ s: KhutbaSummary, _ m: Manuscript) -> some View {
        let right = Languages.target(m.lang ?? "en").isRTL
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: s.summary)
                .ink(InkRole(size: CGFloat(20 * textScale), weight: 400), system: right)
                .padding(.top, 8)
                .padding(.bottom, 16)
            if !s.keyPoints.isEmpty { InkLine() }
            ForEach(s.keyPoints, id: \.self) { p in
                Text(verbatim: p)
                    .ink(InkRole(size: CGFloat(18 * textScale), weight: 400, line: 1.35), system: right)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .bottom) { InkLine() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    /// One tap: was the translation good? Helps measure quality without reading anyone's text.
    @ViewBuilder private func feedback(_ m: Manuscript) -> some View {
        let quiet = InkRole(size: 17, weight: 400, line: 1.35)
        if let r = m.rating {
            Text(r > 0 ? "Thanks for your feedback" : "Thanks, we will keep improving")
                .ink(quiet).foregroundStyle(InkColor.quiet)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text("How was the translation?").ink(quiet).foregroundStyle(InkColor.quiet)
                HStack(spacing: 34) {
                    Button("Good") { store.rate(m.id, good: true) }
                    Button("Not good") { store.rate(m.id, good: false) }
                }
                .buttonStyle(InkWords())
            }
        }
    }

    // MARK: Below the text

    private func ending(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let waiting = m.waiting, m.isWaiting { untranslated(waiting) }
            InkHint("Khutbah translations are made by AI and can contain mistakes. Quran verses: verified translations from QuranEnc.")
                .padding(.top, 32)
            if m.session != nil {
                Button { showReport = true } label: {
                    InkRow("Report khutbah").overlay(alignment: .top) { InkLine() }
                }
                .buttonStyle(.plain)
                .padding(.top, 22)
            }
        }
    }

    /// The words of the imam, until their translation is there.
    @ViewBuilder private func untranslated(_ pieces: [WrittenPiece]) -> some View {
        heading("Not translated yet").padding(.top, 34)
        ForEach(pieces.filter { !$0.text.isEmpty }) { p in
            let right = isArabicScript(p.text)
            Text(verbatim: p.text)
                .font(.system(size: 20 * textScale * unit))
                .lineSpacing(8 * textScale * unit)
                .foregroundStyle(InkColor.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
                .padding(.top, 16)
        }
    }

    private func summarize(asked: Bool = true) async {
        guard !summarizing else { return }
        summarizing = true
        summaryError = nil
        do { try await store.summarize(id) } catch { if asked { summaryError = String(localized: "The summary could not be created. Try again later.") } }
        summarizing = false
    }
}
