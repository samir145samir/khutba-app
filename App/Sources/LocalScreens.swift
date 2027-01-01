#if !STORE
import KhutbaCore
import SwiftUI

// Only in builds for our own phones (LocalMode): the khutbah on the phone (LocalKhutbah) in the
// look of the app. Built from the same parts as LiveView, but without LiveSession,
// so nothing here knows a server. No moving pictures: the graphics chip translates.

struct LocalRoot: View {
    /// The simple screen that was measured first. Stays as a way back.
    @AppStorage("localPlain") private var plain = false
    @ObservedObject private var k = LocalKhutbah.shared
    @State private var tab = 0

    var body: some View {
        Group {
            if plain { LocalKhutbahView() } else {
                TabView(selection: $tab) {
                    LocalLiveView()
                        .tabItem { Label("Live", systemImage: "dot.radiowaves.left.and.right") }
                        .tag(0)
                    LocalArchive()
                        .tabItem { Label("Archive", systemImage: "books.vertical") }
                        .tag(1)
                }
                .tint(Theme.accent)
            }
        }
        .environment(\.readingLanguage, "de")
        .environment(\.locale, Locale(identifier: "de"))   // also on an iPhone set to English
        .onChange(of: k.state) { before, now in
            // Saved: there it can be shared.
            if before == .ending && now == .idle { tab = 1 }
        }
        .task { if LocalBench.asked { await LocalBench.run() } }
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
    @State private var showMenu = false
    @State private var askToEnd = false
    @State private var atEnd = true
    @State private var scrolledBack = false
    @State private var heights = RowHeights()
    @Environment(\.dynamicTypeSize) private var typeSize

    private var reading: Bool { k.state == .running || k.state == .ending }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GlowLight(raised: reading)
            if reading { readingScreen.transition(.opacity) } else { readyScreen.transition(.opacity) }
        }
        .animation(.spring(duration: 0.6), value: reading)
        .toolbar(reading ? .hidden : .visible, for: .tabBar)
        .overlay { endCard.allowsHitTesting(askToEnd) }
        .onChange(of: reading) { askToEnd = false; scrolledBack = false; atEnd = true }
    }

    // MARK: Before the khutbah

    private var readyScreen: some View {
        VStack(spacing: 0) {
            HStack {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                menuButton
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)

            GeometryReader { geo in
                ScrollView {
                    readyContent.frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .scrollClipDisabled(!typeSize.isAccessibilitySize)
            }
        }
    }

    private var readyContent: some View {
        let loading = k.state == .loading
        return VStack(spacing: 0) {
            Spacer(minLength: 12)
            Group {
                if loading { Text(verbatim: "Einen Moment, dein iPhone hört schon zu") } else { Text("Tap when the khutbah begins") }
            }
            .font(.title.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 28)

            Button { Task { await k.start() } } label: {
                VStack(spacing: 8) {
                    if loading { ProgressView().controlSize(.large) } else {
                        Image(systemName: "translate")
                            .font(.system(size: 34, weight: .regular))
                            .symbolRenderingMode(.hierarchical)
                        Text("Translate").font(.headline).lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, 12)
                    }
                }
                .foregroundStyle(Theme.text)
                .frame(width: 164, height: 164)
                .glassCircle(clear: true, interactive: true)
            }
            .buttonStyle(PressScale())
            .disabled(loading)
            .padding(.top, 36)

            Spacer(minLength: 12)
            Group {
                if case .failed(let why) = k.state { Text(verbatim: why).foregroundStyle(Theme.text) }
                else if loading { Text(verbatim: "Die Übersetzung wird geladen, das dauert bis zu 20 Sekunden. Was jetzt gesagt wird, geht nicht verloren.") }
                else { Text(verbatim: "Arabisch nach Deutsch, ganz auf diesem iPhone. Lass die App offen und den Bildschirm an." + (sound ? " Der Ton wird auf dem iPhone gespeichert." : "")) }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            Spacer(minLength: 12)
        }
    }

    private var menuButton: some View {
        Button { showMenu = true } label: {
            Image(systemName: "textformat.size")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
                .frame(width: 36, height: 36)
                .glassCircle()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: "Textgröße und Ansicht"))
        .popover(isPresented: $showMenu) {
            VStack(spacing: 0) {
                TextSizeSlider(scale: $textScale)
                Rectangle().fill(Theme.hairline).frame(height: 0.5)
                Toggle(isOn: $showArabic) { Text(verbatim: "Arabisch zeigen") }
                    .tint(Theme.accent)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 56)
                if !reading {
                    Rectangle().fill(Theme.hairline).frame(height: 0.5)
                    Toggle(isOn: $sound) { Text(verbatim: "Ton speichern") }
                        .tint(Theme.accent)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 56)
                }
                Rectangle().fill(Theme.hairline).frame(height: 0.5)
                Toggle(isOn: $words) { Text(verbatim: "Wort für Wort") }
                    .tint(Theme.accent)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 56)
                if !reading && k.state != .loading {
                Rectangle().fill(Theme.hairline).frame(height: 0.5)
                Button {
                    showMenu = false
                    // The menu has to be gone before the screen below it goes.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { LocalMode.shared.turn(false) }
                } label: {
                    HStack {
                        Text(verbatim: "Zur normalen Übersetzung")
                        Spacer()
                        Image(systemName: "wifi")
                    }
                    .padding(.horizontal, 20)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("localModeOff")
                }
            }
            .foregroundStyle(Theme.text)
            .frame(width: 290)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(Theme.sheet)
        }
    }

    // MARK: During the khutbah

    private var readingScreen: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(k.micPaused || k.state == .ending ? Theme.tertiary : Theme.accent).frame(width: 9, height: 9)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Khutbah").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Group {
                        if k.state == .ending { Text(verbatim: "Die letzten Sätze werden übersetzt") }
                        else if k.micPaused { Text("Microphone in use") }
                        else if k.keepsSound { Text(verbatim: "Hört zu, Ton wird gespeichert") }
                        else { Text("Listening…") }
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                menuButton
            }
            .padding(.leading, 18)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            Rectangle().fill(Theme.hairline).frame(height: 0.5)
            if let notice { NoticeCard(notice: notice).transition(.opacity) }
            transcript
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { endButton }
        .animation(.easeOut(duration: 0.25), value: notice)
    }

    private var notice: Notice? {
        if k.micPaused { return Notice(symbol: LiveSession.Problem.call.symbol, text: LiveSession.Problem.call.text(recording: true)) }
        if k.unclear {
            return Notice(symbol: "waveform", title: "Gerade nicht verstanden", text: "Leg das iPhone näher an einen Lautsprecher.")
        }
        if k.waiting > 2 { return Notice(symbol: "hourglass", text: "Your phone needs more time. The text comes later.") }
        return nil
    }

    private var endButton: some View {
        Button { withAnimation(.spring(duration: 0.4)) { askToEnd = true } } label: { Text("End khutbah").padding(.horizontal, 16) }
            .buttonStyle(MainButton(color: Theme.end))
            .disabled(k.state == .ending)
            .opacity(k.state == .ending ? 0.35 : 1)
            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: typeSize.isAccessibilitySize)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .background {
                LinearGradient(stops: [.init(color: Theme.background.opacity(0), location: 0),
                                       .init(color: Theme.background, location: 0.35)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
            }
    }

    @ViewBuilder private var endCard: some View {
        if askToEnd {
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.6).ignoresSafeArea()
                    .onTapGesture { stay() }
                    .accessibilityHidden(true)
                EndCard(message: "The translation stops on your phone. The text stays saved.",
                        end: { askToEnd = false; Task { await k.stop() } }, stay: stay)
                    .transition(.move(edge: .bottom))
            }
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
                    if k.record.lines.isEmpty && pending.isEmpty && k.writing == nil { waitingText }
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
                    if !pending.isEmpty { pendingRow }
                    Color.clear.frame(height: 24).id("bottom")
                        .onAppear { atEnd = true; scrolledBack = false }
                        .onDisappear { atEnd = false }
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .listRowSpacing(0)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .simultaneousGesture(DragGesture().onChanged { g in
                if g.translation.height > 24 { scrolledBack = true }
            })
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.screen = $0 }
            .onChange(of: k.writing) { if k.writing != nil, !scrolledBack || atEnd { showNewest(proxy, writing: true) } }
            .onChange(of: k.record.lines.count) { if !scrolledBack || atEnd { showNewest(proxy) } }
            .onChange(of: pending) { if atEnd && !scrolledBack { proxy.scrollTo("bottom", anchor: .bottom) } }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            .overlay(alignment: .bottom) {
                if scrolledBack && !atEnd {
                    Button {
                        scrolledBack = false
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    } label: {
                        Text("Back to the live text")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .glassCapsule()
                    }
                    .buttonStyle(PressScale())
                    .padding(.bottom, 14)
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: scrolledBack && !atEnd)
        }
    }

    /// Not WaitingText: that one says the phone can be locked. Here it cannot.
    private var waitingText: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your phone is listening.").font(.title.weight(.bold)).tracking(-0.3).foregroundStyle(Theme.text)
            Text(verbatim: "Der erste deutsche Text kommt nach etwa 45 Sekunden.").font(.title3).foregroundStyle(Theme.text)
            Text(verbatim: "Lege das iPhone mit dem Bildschirm nach oben hin, Richtung Lautsprecher. Sperre es nicht, sonst wartet die Übersetzung.")
                .foregroundStyle(Theme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 56)
    }

    /// PendingRow without the moving dots.
    private var pendingRow: some View {
        HStack(alignment: .top, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(0..<3) { i in Circle().fill(Theme.accent).frame(width: 6, height: 6).opacity(0.4 + 0.3 * Double(i)) }
            }
            .padding(.top, 6)
            Text(verbatim: pending)
                .font(.system(size: 16 * textScale))
                .foregroundStyle(Theme.tertiary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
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
    @ObservedObject private var k = LocalKhutbah.shared

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                if k.saved.isEmpty {
                    Text(verbatim: "Hier stehen deine gespeicherten Khutbahs.").foregroundStyle(Theme.secondary)
                } else {
                    List {
                        ForEach(k.saved, id: \.self) { url in
                            NavigationLink { LocalSavedView(url: url) } label: {
                                Text(verbatim: Self.title(url)).foregroundStyle(Theme.text).frame(minHeight: 44)
                            }
                            .listRowBackground(Theme.card)
                        }
                        .onDelete { rows in for url in rows.map({ k.saved[$0] }) { k.delete(url) } }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(Text("Archive"))
        }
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
    @ObservedObject private var k = LocalKhutbah.shared   // the sound becomes small or goes

    private var sound: URL? { k.packing ? nil : LocalKhutbah.sound(url) }

    var body: some View {
        let sound = self.sound
        return List {
            Group {
                if let record {
                    Text(verbatim: Self.summary(record)).font(.footnote).foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                    ForEach(record.lines) { line in section(line, sound) }
                    ForEach(LocalCards.rest(record)) { card($0, []) }
                    Text(verbatim: "Ende").font(.footnote).foregroundStyle(Theme.tertiary)
                        .frame(maxWidth: .infinity).padding(.vertical, 20)
                } else if unreadable {
                    Text(verbatim: "Diese Khutba lässt sich nicht lesen. Du kannst die Dateien trotzdem teilen.")
                        .foregroundStyle(Theme.text).padding(24)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if sound != nil { LocalPlayerBar() }
            else if k.packing { Text(verbatim: "Der Ton wird vorbereitet").font(.footnote).foregroundStyle(Theme.secondary).padding(12).frame(maxWidth: .infinity).background(Theme.card) }
        }
        .navigationTitle(Text(verbatim: LocalArchive.title(url, short: true)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if k.packing { ProgressView() } else {
                    ShareLink(items: LocalKhutbah.files(url)) { Image(systemName: "square.and.arrow.up") }
                }
            }
            if sound != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) { askSound = true } label: { Label { Text(verbatim: "Nur den Ton löschen") } icon: { Image(systemName: "trash") } }
                    } label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityLabel(Text(verbatim: "Mehr"))
                }
            }
        }
        .confirmationDialog(Text(verbatim: "Nur den Ton löschen? Der Text bleibt."), isPresented: $askSound, titleVisibility: .visible) {
            Button(role: .destructive) { LocalPlayer.shared.close(); k.deleteSound(url) } label: { Text(verbatim: "Ton löschen") }
        }
        .task(id: sound) { LocalPlayer.shared.open(sound) }
        .onDisappear { LocalPlayer.shared.pause() }
        .task {
            record = LocalKhutbah.read(url)
            unreadable = record == nil
        }
    }

    /// One text with its time. A tap on the time plays the sound from there.
    @ViewBuilder private func section(_ line: LocalRecord.Line, _ sound: URL?) -> some View {
        Button { LocalPlayer.shared.play(from: line.from) } label: {
            HStack(spacing: 6) {
                if sound != nil { Image(systemName: "play.fill").font(.caption2) }
                Text(verbatim: LocalPlayerBar.time(line.from)).font(.caption.monospacedDigit().weight(.semibold))
            }
            .foregroundStyle(sound == nil ? Theme.tertiary : Theme.accent)
            .padding(.horizontal, 18)
            .frame(minHeight: 44, alignment: .bottomLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(sound == nil)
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
#endif
