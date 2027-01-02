#if !STORE
import KhutbaCore
import SwiftUI

// Only in builds for our own phones (LocalMode): the khutbah on the phone (LocalKhutbah) in the
// look of the app. Built from the same parts as LiveView, but without LiveSession,
// so nothing here knows a server. No moving pictures while it listens: the graphics
// chip translates.

/// Takes the place of LiveView. Archive and Settings stay where they are (RootTabs).
struct LocalLivePage: View {
    /// The simple screen that was measured first. Stays as a way back.
    @AppStorage("localPlain") private var plain = false
    @ObservedObject private var k = LocalKhutbah.shared
    @ObservedObject private var router = Router.shared

    /// A running khutbah has the whole screen.
    private var covers: Bool { plain || k.state == .running || k.state == .ending }

    var body: some View {
        Group { if plain { LocalKhutbahView() } else { LocalLiveView() } }
            .localLook()
            .onChange(of: covers, initial: true) { router.liveHidesMenu = covers }
            .onChange(of: k.state) { before, now in
                // Saved: there it can be shared.
                if before == .ending && now == .idle && !plain { router.tab = .library }
            }
            .task { if LocalBench.asked { await LocalBench.run() } }
    }
}

private extension View {
    func localLook() -> some View {
        tint(InkColor.ink)
            .environment(\.readingLanguage, "de")
            .environment(\.locale, Locale(identifier: "de"))   // also on an iPhone set to English
    }
}

/// The saved lines as the cards of the app show them.
enum LocalCards {
    private static let verses = Dictionary(QuranIndex.shared.verses.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    static func items(_ line: LocalRecord.Line) -> [TranscriptItem] {
        items(line.parts ?? [.init(arabic: line.arabic.joined(separator: " "), german: line.german)], of: line.id)
    }

    static func items(_ parts: [LocalRecord.Part], of line: Int) -> [TranscriptItem] {
        parts.enumerated().compactMap { i, part in
            if let n = part.hadith, let hadith = HadithCutter.shared.hadith(n) {
                return .hadith(id: id(line, i), hadith, arabic: part.arabic, said: (part.said ?? []).compactMap { $0.count == 2 && $0[0] < $0[1] ? $0[0]..<$0[1] : nil })
            }
            guard !part.verses.isEmpty else { return .speech(id: id(line, i), arabic: part.arabic, english: part.german) }
            let found = part.verses.compactMap { verses[$0] }
            return found.isEmpty ? nil : .quran(id: id(line, i), verses: found)
        }
    }

    /// Cards that show more than was said.
    static func partly(_ line: LocalRecord.Line) -> Set<UUID> {
        Set((line.parts ?? []).enumerated().compactMap { i, part in part.partly == true ? id(line.id, i) : nil })
    }
    static let note = "Ganzer Vers. Der Imam hat nur einen Teil davon gesagt."

    /// What was heard, but has no translation (the app was closed too early).
    static func rest(_ record: LocalRecord) -> [TranscriptItem] {
        let text = record.rest.filter { !$0.poor }.map(\.text).joined(separator: " ")
        return text.isEmpty ? [] : [.speech(id: id(record.lines.count, 255), arabic: text, english: "(nicht übersetzt)")]
    }

    /// Always the same for the same place, so the list keeps its rows.
    private static func id(_ line: Int, _ part: Int) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(line >> 8 & 255), UInt8(line & 255), 0, UInt8(part & 255)))
    }
}

struct LocalLiveView: View {
    @ObservedObject private var k = LocalKhutbah.shared
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("localWords") private var words = true
    @AppStorage("localSound") private var sound = true
    @ObservedObject private var updates = Updates.shared
    @State private var showMenu = false
    @State private var askToEnd = false
    @State private var place = ReadingPlace()
    @State private var heights = RowHeights()
    /// The words on the start screen: the tree stands above them.
    @State private var wordsHeight: CGFloat = 180
    @Environment(\.dynamicTypeSize) private var typeSize

    private var reading: Bool { k.state == .running || k.state == .ending }

    var body: some View {
        ZStack {
            InkColor.paper.ignoresSafeArea()
            if reading { readingScreen.transition(.opacity) } else { readyScreen.transition(.opacity) }
        }
        .animation(.spring(duration: 0.6), value: reading)
        .overlay { endCard.allowsHitTesting(askToEnd) }
        .onChange(of: reading) { askToEnd = false; showMenu = false; place.follow() }
        // Live, Archive, Settings lie above this page: not over the open menu.
        .onChange(of: showMenu) { Router.shared.liveHidesMenu = showMenu || reading }
        #if DEBUG
        .onAppear { if UserDefaults.standard.bool(forKey: "localStream") { k.stream() } }
        #endif
    }

    // MARK: Before the khutbah

    /// Very large text needs the room of the tree.
    private var large: Bool { typeSize.isAccessibilitySize }

    private var readyScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .ink(InkRole(size: 17, weight: 460, line: 1.1))
                    .foregroundStyle(InkColor.ink)
                    .padding(.vertical, 8)
                Spacer(minLength: 8)
                menuButton
            }
            .padding(.leading, 30)
            .padding(.trailing, 18)
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        readyContent
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            .padding(.bottom, InkScreen.aboveMenu)
            .accessibilityHidden(showMenu)
            .overlay(alignment: .top) { menu }
        }
        .background {
            if !large {
                // Still as soon as the models load: they need the graphics chip.
                OliveTreeView(textHeight: wordsHeight + InkScreen.aboveMenu + InkScreen.bottomEdge,
                              moving: k.state != .loading && !showMenu)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
    }

    private var readyContent: some View {
        let loading = k.state == .loading
        return VStack(alignment: .leading, spacing: 0) {
            if loading {
                Text(verbatim: "Einen Moment, dein iPhone hört schon zu")
                    .ink(.heading)
                    .foregroundStyle(InkColor.ink)
                    .accessibilityAddTraits(.isHeader)
                InkRunningLine().frame(maxWidth: 220).padding(.top, 18)
            } else {
                Button { Task { await k.start() } } label: {
                    Text("Translate")
                        .ink(.display)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .foregroundStyle(InkColor.ink)
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text("Tap when the khutbah begins")
                    .ink(.body)
                    .foregroundStyle(InkColor.ink)
                    .padding(.top, 6)
            }
            Group {
                if case .failed(let why) = k.state { Text(verbatim: why).foregroundStyle(InkColor.ink) }
                else if loading { Text(verbatim: "Die Übersetzung wird geladen, das dauert bis zu 20 Sekunden. Was jetzt gesagt wird, geht nicht verloren.") }
                else { Text(verbatim: "Arabisch nach Deutsch, ganz auf diesem iPhone. Lass die App offen und den Bildschirm an." + (sound ? " Der Ton wird auf dem iPhone gespeichert." : "")) }
            }
            .ink(.small)
            .foregroundStyle(InkColor.quiet)
            .padding(.top, 14)
            if k.state == .failed(LocalKhutbah.noMicrophone) {
                Button("Open Settings") { LocationGate.shared.openSettings() }.buttonStyle(InkLink())
            }
            if updates.banner && !loading { UpdateBanner().padding(.top, 20) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        // At the right stands the trunk.
        .frame(maxWidth: large ? .infinity : 302, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 30)
        .padding(.trailing, 28)
        .padding(.bottom, 26)
    }

    private var menuButton: some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { showMenu.toggle() } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(verbatim: "A").font(Font(InkFont.uiFont(.strong, size: 17) as CTFont))
                Text(verbatim: "A").font(Font(InkFont.uiFont(.strong, size: 25) as CTFont))
            }
            .foregroundStyle(InkColor.ink)
            .frame(width: 48, height: 48)
            .overlay(alignment: .bottom) {
                if showMenu { Rectangle().fill(InkColor.red).frame(width: 34, height: 2.5).padding(.bottom, 3) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Textgröße und Ansicht"))
        .accessibilityAddTraits(showMenu ? .isSelected : [])
    }

    /// Comes out below the header, as in LiveView; a tap beside it closes it.
    @ViewBuilder private var menu: some View {
        if showMenu {
            ZStack(alignment: .top) {
                InkColor.shade
                    .ignoresSafeArea(edges: .bottom)
                    .contentShape(Rectangle())
                    .onTapGesture { closeMenu() }
                    .accessibilityHidden(true)
                ViewThatFits(in: .vertical) {
                    menuRows
                    ScrollView { menuRows }
                }
                .background(InkColor.paper)
                .accessibilityElement(children: .contain)
                .accessibilityAction(.escape) { closeMenu() }
            }
            .transition(.opacity)
        }
    }

    private func closeMenu() { withAnimation(.easeOut(duration: 0.2)) { showMenu = false } }

    private var menuRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkTextSizeSlider(scale: $textScale, look: .line)
            InkLine()
            InkSwitchLine(verbatim: "Arabisch zeigen", isOn: $showArabic)
            if !reading { InkSwitchLine(verbatim: "Ton speichern", isOn: $sound) }
            InkSwitchLine(verbatim: "Wort für Wort", isOn: $words)
            if !reading && k.state != .loading {
                Button {
                    closeMenu()
                    LocalMode.shared.turn(false)
                } label: {
                    Text(verbatim: "Zur normalen Übersetzung")
                        .ink(.body)
                        .foregroundStyle(InkColor.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("localModeOff")
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 6)
    }

    // MARK: During the khutbah

    private var readingScreen: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Khutbah")
                        .ink(InkRole(size: 18, weight: 640, tracking: -0.01, line: 1.2))
                        .foregroundStyle(InkColor.ink)
                    Group {
                        if k.state == .ending { Text(verbatim: "Die letzten Sätze werden übersetzt") }
                        else if k.paused { Text("Paused") }
                        else if k.micPaused { Text("Microphone in use") }
                        else if k.keepsSound { Text(verbatim: "Hört zu, Ton wird gespeichert") }
                        else { Text("Listening…") }
                    }
                    .ink(InkRole(size: 16, weight: 400, line: 1.3, style: .callout))
                    .foregroundStyle(InkColor.quiet)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                menuButton
            }
            .padding(.leading, 28)
            .padding(.trailing, 18)
            .frame(minHeight: 56)
            // Red while it listens, as the dot was.
            (k.micPaused || k.paused || k.state == .ending ? InkColor.line : InkColor.red)
                .frame(height: 1.5)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                if let notice { NoticeCard(notice: notice).transition(.opacity) }
                transcript
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { endButton }
            .accessibilityHidden(showMenu)
            .overlay(alignment: .top) { menu }
        }
        .animation(.easeOut(duration: 0.25), value: notice)
    }

    private var notice: Notice? {
        if k.paused { return .paused }
        if k.micPaused { return Notice(symbol: LiveSession.Problem.call.symbol, text: LiveSession.Problem.call.text(recording: true)) }
        if k.unclear {
            return Notice(symbol: "waveform", title: "Gerade nicht verstanden", text: "Leg das iPhone näher an einen Lautsprecher.")
        }
        if k.waiting > 2 { return Notice(symbol: "hourglass", text: "Your phone needs more time. The text comes later.") }
        return nil
    }

    private var endButton: some View {
        KhutbaButtons(paused: k.state == .running ? k.paused : nil, toggle: { if k.paused { k.goOn() } else { k.hold() } },
                      end: { withAnimation(.spring(duration: 0.4)) { askToEnd = true } })
            .disabled(k.state == .ending)
            .opacity(k.state == .ending ? 0.35 : 1)
    }

    @ViewBuilder private var endCard: some View {
        if askToEnd {
            ZStack(alignment: .bottom) {
                InkColor.shade.ignoresSafeArea()
                    .onTapGesture { stay() }
                    .accessibilityHidden(true)
                EndCard(message: "The translation stops on your phone. The text stays saved.",
                        end: { askToEnd = false; Task { await k.stop() } }, stay: stay)
                    .transition(.move(edge: .bottom))
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .transition(.opacity)
        }
    }

    private func stay() { withAnimation(.spring(duration: 0.35)) { askToEnd = false } }

    /// Heard, but not translated yet.
    private var pending: String {
        k.record.rest.filter { $0.to > k.writing ?? -1 }.map { $0.poor ? "[…]" : $0.text }.joined(separator: " ")
    }

    private static func begin(_ line: Int) -> String { "block-\(line)" }

    private var rows: [TranscriptRow] {
        var out: [TranscriptRow] = []
        let newest = k.record.lines.last?.id
        for line in k.record.lines {
            let items = LocalCards.items(line)
            out.append(TranscriptRow(id: Self.begin(line.id), kind: .begin))
            for (i, item) in items.enumerated() {
                out.append(TranscriptRow(id: item.id.uuidString,
                                         kind: .item(item, BlockPlace(first: i == 0, last: i == items.count - 1, new: line.id == newest))))
            }
        }
        return out
    }

    /// As in LiveView: the block before moves up and stays readable.
    /// writing: the newest block is the one whose German is just coming.
    private func showNewest(_ proxy: ScrollViewProxy, writing: Bool = false) {
        let lines = k.record.lines, new = writing ? lines.count : lines.count - 1
        guard new > 0, heights.screen > 0 else {
            withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            return
        }
        let before = LocalCards.items(lines[new - 1]).reduce(CGFloat(0)) { $0 + (heights.of[$1.id.uuidString] ?? heights.screen) }
        let share = min(before / heights.screen, 0.35)   // higher than in LiveView: the text below still grows
        withAnimation(.easeInOut(duration: 0.6)) { proxy.scrollTo(Self.begin(new), anchor: UnitPoint(x: 0, y: share)) }
    }

    private var partly: Set<UUID> { k.record.lines.reduce(into: []) { $0.formUnion(LocalCards.partly($1)) } }

    private var transcript: some View {
        let partly = self.partly
        return ScrollViewReader { proxy in
            List {
                Group {
                    if k.record.lines.isEmpty && pending.isEmpty && k.writing == nil && !k.paused { waitingText }
                    ForEach(rows) { row in
                        switch row.kind {
                        case .begin:
                            Color.clear.frame(height: 0).accessibilityHidden(true)
                        case .item(let item, let place):
                            ItemCard(item: item, showArabic: showArabic, scale: textScale, place: place, note: partly.contains(item.id) ? LocalCards.note : nil)
                                .environment(\.readingLanguage, "de")
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.of[row.id] = $0 }
                                .transition(.opacity)
                        }
                    }
                    if k.writing != nil {
                        Color.clear.frame(height: 0).id(Self.begin(k.record.lines.count)).accessibilityHidden(true)
                        LocalWritingCards(line: k.record.lines.count, showArabic: showArabic, scale: textScale)
                    }
                    if !pending.isEmpty { PendingRow(arabic: pending, scale: textScale) }   // without a voice its beads stand still
                    Color.clear.frame(height: 24).id("bottom")
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .listRowSpacing(0)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .keepsReadingPlace(place) { showNewest(proxy, writing: k.writing != nil) }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.screen = $0 }
            .onChange(of: k.writing) { if k.writing != nil, place.mayFollow() { showNewest(proxy, writing: true) } }
            .onChange(of: k.record.lines.count) { if place.mayFollow() { showNewest(proxy) } }
            .onChange(of: pending) { if place.mayFollow() { proxy.scrollTo("bottom", anchor: .bottom) } }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            .overlay(alignment: .bottom) {
                BackToLiveText(place: place, covered: askToEnd || showMenu) {
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
        }
    }

    /// Not WaitingText: that one says the phone can be locked. Here it cannot.
    private var waitingText: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your phone is listening.").ink(.title).foregroundStyle(InkColor.ink)
            Text(verbatim: "Der erste deutsche Text kommt nach etwa 45 Sekunden.").ink(.lead).foregroundStyle(InkColor.ink)
            Text(verbatim: "Lege das iPhone mit dem Bildschirm nach oben hin, Richtung Lautsprecher. Sperre es nicht, sonst wartet die Übersetzung.")
                .ink(.body)
                .foregroundStyle(InkColor.quiet)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, 56)
    }
}

/// The block whose German is being written. Draws itself anew, not the whole list.
private struct LocalWritingCards: View {
    let line: Int
    let showArabic: Bool
    let scale: Double
    @ObservedObject private var writing = LocalWriting.shared

    var body: some View {
        let parts = writing.parts.map { $0.verses.isEmpty && $0.german.isEmpty ? LocalRecord.Part(arabic: $0.arabic, german: "…") : $0 }
        let items = LocalCards.items(parts, of: line)
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                ItemCard(item: item, showArabic: showArabic, scale: scale, place: BlockPlace(first: i == 0, last: i == items.count - 1, new: true),
                         note: note(item, parts))
            }
        }
        .environment(\.readingLanguage, "de")
    }

    private func note(_ item: TranscriptItem, _ parts: [LocalRecord.Part]) -> String? {
        guard case .quran(_, let verses) = item else { return nil }
        let ids = verses.map(\.id)
        return parts.contains { $0.partly == true && $0.verses == ids } ? LocalCards.note : nil
    }
}

// MARK: - Archive

struct LocalArchive: View {
    /// The khutbah that is open.
    @State private var path: [URL] = []
    @ObservedObject private var k = LocalKhutbah.shared
    @ObservedObject private var router = Router.shared

    var body: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Archive").ink(.title).foregroundStyle(InkColor.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 28)
                    .padding(.top, 4)
                    .padding(.bottom, 22)
                if k.saved.isEmpty {
                    Text(verbatim: "Hier stehen deine gespeicherten Khutbahs.")
                        .ink(.body)
                        .foregroundStyle(InkColor.quiet)
                        .padding(.horizontal, 28)
                    Spacer(minLength: 0)
                } else {
                    List {
                        ForEach(k.saved, id: \.self) { url in
                            Button { path = [url] } label: { row(url) }
                                .buttonStyle(.plain)
                                .listRowInsets(EdgeInsets(top: 0, leading: 28, bottom: 0, trailing: 28))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                        .onDelete { rows in for url in rows.map({ k.saved[$0] }) { k.delete(url) } }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .inkRoomForMenu()
            .background(InkColor.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: URL.self) { LocalSavedView(url: $0) }
        }
        .localLook()
        .onChange(of: path, initial: true) { hideMenu() }
        .onChange(of: router.tab) { hideMenu() }
    }

    private func hideMenu() {
        if router.tab == .library { router.hidesMenu = !path.isEmpty }
    }

    private func row(_ url: URL) -> some View {
        Text(verbatim: Self.title(url))
            .ink(.body)
            .foregroundStyle(InkColor.ink)
            .multilineTextAlignment(.leading)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .bottom) { InkLine() }
            .contentShape(Rectangle())
    }

    /// From "khutbah-2027-01-01-123000".
    static func title(_ url: URL, short: Bool = false) -> String {
        let read = DateFormatter()
        read.locale = Locale(identifier: "en_US_POSIX")
        read.dateFormat = "'khutbah-'yyyy-MM-dd-HHmmss"
        guard let date = read.date(from: url.deletingPathExtension().lastPathComponent) else { return url.lastPathComponent }
        return short ? date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "de"))) : date.formatted(date: .long, time: .shortened)
    }
}

struct LocalSavedView: View {
    let url: URL
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @State private var record: LocalRecord?
    @State private var unreadable = false
    @State private var askSound = false
    @State private var showMore = false
    @ObservedObject private var k = LocalKhutbah.shared   // the sound becomes small or goes
    @Environment(\.dismiss) private var dismiss

    private var sound: URL? { k.packing || k.isBusy ? nil : LocalKhutbah.sound(url) }

    var body: some View {
        let sound = self.sound
        return List {
            Group {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: LocalArchive.title(url, short: true))
                        .ink(.title)
                        .foregroundStyle(InkColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let record { Text(verbatim: Self.summary(record)).ink(.small).foregroundStyle(InkColor.quiet) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
                .padding(.top, 18)
                .padding(.bottom, 12)
                if let record {
                    ForEach(record.lines) { line in section(line, sound) }
                    ForEach(LocalCards.rest(record)) { card($0, []) }
                    Text(verbatim: "Ende").ink(.small).foregroundStyle(InkColor.quiet)
                        .frame(maxWidth: .infinity).padding(.vertical, 20)
                } else if unreadable {
                    Text(verbatim: "Diese Khutba lässt sich nicht lesen. Du kannst die Dateien trotzdem teilen.")
                        .ink(.body)
                        .foregroundStyle(InkColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 28)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            InkTopBar(back: { dismiss() }) {
                HStack(spacing: 16) {
                    if sound != nil { Button { showMore = true } label: { Text(verbatim: "Mehr") } }
                    if k.packing { ProgressView().frame(width: 44, height: 44) } else {
                        ShareLink(items: LocalKhutbah.files(url)) { Text("Share") }
                    }
                }
            }
            .background(InkColor.paper.ignoresSafeArea(edges: .top))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if sound != nil { LocalPlayerBar() }
            else if k.packing {
                Text(verbatim: "Der Ton wird vorbereitet")
                    .ink(.small)
                    .foregroundStyle(InkColor.quiet)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(InkColor.raised.ignoresSafeArea(edges: .bottom))
            }
        }
        .background(InkColor.paper.ignoresSafeArea())
        .inkWithoutBar()
        .overlay { more }
        .inkSheet(isPresented: $askSound) {
            InkQuestion(title: "Nur den Ton löschen?", text: "Der Text bleibt.", yes: "Ton löschen",
                        confirm: { askSound = false; LocalPlayer.shared.close(); k.deleteSound(url) },
                        cancel: { askSound = false })
        }
        .task(id: sound) { LocalPlayer.shared.open(sound) }
        .onDisappear { LocalPlayer.shared.pause() }
        .task {
            record = LocalKhutbah.read(url)
            unreadable = record == nil
        }
    }

    /// Opens below the words at the top.
    @ViewBuilder private var more: some View {
        if showMore {
            ZStack(alignment: .topTrailing) {
                InkColor.shade
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { showMore = false }
                    .accessibilityHidden(true)
                Button { showMore = false; askSound = true } label: { Text(verbatim: "Nur den Ton löschen") }
                    .buttonStyle(InkDropStep(line: false))
                    .frame(width: 270)
                    .background(InkColor.ink, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(.top, 48)
                    .padding(.trailing, 16)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(.escape) { showMore = false }
            }
        }
    }

    /// One text with its time.
    @ViewBuilder private func section(_ line: LocalRecord.Line, _ sound: URL?) -> some View {
        LocalTimeButton(from: line.from, until: record?.lines.first { $0.from > line.from }?.from ?? .infinity, hasSound: sound != nil)
        let partly = LocalCards.partly(line)
        ForEach(LocalCards.items(line)) { card($0, partly) }
    }

    private func card(_ item: TranscriptItem, _ partly: Set<UUID>) -> some View {
        ItemCard(item: item, showArabic: showArabic, scale: textScale, note: partly.contains(item.id) ? LocalCards.note : nil)
            .environment(\.readingLanguage, "de")
    }

    private static func summary(_ r: LocalRecord) -> String {
        let end = r.pieces.last?.to ?? 0
        return "\(r.lines.count) Abschnitte, " + LocalPlayerBar.time(end) + " Minuten"
    }
}

/// A tap on the time plays the sound from there. Red while it is heard. Draws
/// itself anew as the sound goes on, not the whole list.
private struct LocalTimeButton: View {
    let from: Double
    let until: Double
    let hasSound: Bool
    @ObservedObject private var player = LocalPlayer.shared

    private var color: Color {
        guard hasSound else { return InkColor.quiet }
        return player.playing && player.at >= from && player.at < until ? InkColor.red : InkColor.ink
    }

    var body: some View {
        Button { LocalPlayer.shared.play(from: from) } label: {
            HStack(spacing: 8) {
                if hasSound { InkPlaySign().scaleEffect(0.8) }
                Text(verbatim: LocalPlayerBar.time(from)).ink(.smallStrong).monospacedDigit()
            }
            .foregroundStyle(color)
            .padding(.horizontal, 28)
            .frame(minHeight: 44, alignment: .bottomLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!hasSound)
    }
}
#endif
