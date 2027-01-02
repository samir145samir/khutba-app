import SwiftUI
import UIKit

/// One khutbah in the archive.
struct RugEntry: Identifiable, Equatable {
    let id: String
    var title: String
    /// "25.12."
    var day: String
    var place: String?
    /// What it waits for: "Waiting for internet".
    var waiting: String?

    init(id: String, title: String, day: String, place: String? = nil, waiting: String? = nil) {
        self.id = id
        self.title = title
        self.day = day
        self.place = place
        self.waiting = waiting
    }

    var spoken: String { [title, day, place, waiting].compactMap { $0 }.joined(separator: ", ") }
}

private extension InkRole {
    static let rugTitle = InkRole(size: 18.5, weight: 620, tracking: -0.012, line: 1.22)
    static let rugPlace = InkRole(size: 16, weight: 400, line: 1.22, style: .callout)
    static let rugDelete = InkRole(size: 18, weight: 620, line: 1.2)
}

/// The archive: every khutbah is a folded prayer rug on a stack, the newest on
/// top. The page brings its own title and search field, so the caller hides the
/// navigation bar. With very large text it is a plain list.
@MainActor
struct RugStackView: View {
    /// Newest first, and only the hits while something is searched.
    let entries: [RugEntry]
    /// Nothing is saved at all.
    let isEmpty: Bool
    @Binding var query: String
    /// The id of the khutbah just deleted: shows "Undo" for seven seconds.
    var deleted: String?
    let onOpen: (String) -> Void
    let onDelete: (String) -> Void
    let onUndo: () -> Void
    /// The seven seconds are over.
    let onForget: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.legibilityWeight) private var legibility
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var desk = RugDesk()
    /// Which part of the stack is on the screen, in steps of 200 points.
    @State private var page = 0
    @State private var pulled: String?
    @State private var pull: CGFloat = 0
    @State private var arriving: String?
    @State private var fall: RugFall?

    /// The red field behind a rug that is pulled out.
    private static let field: CGFloat = 92

    private var isPlain: Bool { typeSize >= .xxxLarge }
    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }
    private var ids: [String] { entries.map(\.id) }

    var body: some View {
        GeometryReader { geo in
            if isEmpty {
                RugStackEmpty()
            } else if isPlain {
                plainList
            } else {
                stack(geo)
            }
        }
        .background(InkColor.paper.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let deleted {
                RugUndoBar(id: deleted, onUndo: { withAnimation(settling) { onUndo() } }, onForget: onForget)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
    }

    private var settling: Animation? { reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.12) }

    // MARK: The stack

    private func stack(_ geo: GeometryProxy) -> some View {
        let plan = desk.plan(entries, size: geo.size, typeSize: typeSize, bold: legibility == .bold,
                             searching: isSearching, undo: deleted != nil)
        return ScrollViewReader { reader in
            ScrollView {
                ZStack(alignment: .topLeading) {
                    Color.clear.frame(width: geo.size.width, height: plan.content).id("top")
                    header(plan)
                    if entries.isEmpty {
                        Text("Nothing found")
                            .ink(.lead)
                            .foregroundStyle(InkColor.quiet)
                            .environment(\.layoutDirection, direction)
                            .frame(width: max(0, geo.size.width - 56), alignment: direction == .rightToLeft ? .trailing : .leading)
                            .offset(x: 28, y: plan.stackTop + 31)
                    } else {
                        floorLine(plan)
                        TimelineView(.animation(minimumInterval: nil, paused: fall == nil)) { line in
                            rows(plan, fall.map { line.date.timeIntervalSince($0.start) })
                        }
                    }
                }
                .frame(width: geo.size.width, height: plan.content, alignment: .topLeading)
                .background(swipe(plan))
                .background(place)
                .accessibilityElement(children: .contain)
                .environment(\.layoutDirection, .leftToRight)
            }
            .coordinateSpace(name: "rugs")
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .onPreferenceChange(RugOffset.self) { y in MainActor.assumeIsolated { scrolled(-y) } }
            .overlay(alignment: .top) { fade(geo.safeAreaInsets.top, atTop: true) }
            .overlay(alignment: .bottom) { fade(geo.safeAreaInsets.bottom, atTop: false) }
            .task(id: ids) { await receive(plan, geo.size, reader) }
        }
    }

    private func header(_ plan: RugPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Archive")
                .ink(.title)
                .foregroundStyle(InkColor.ink)
                .frame(height: plan.titleHeight)
                .accessibilityAddTraits(.isHeader)
            InkSearchField(text: $query)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, 4)
        .environment(\.layoutDirection, direction)
        .frame(width: plan.width)
        .zIndex(1000)
        .accessibilitySortPriority(10000)
    }

    private func floorLine(_ plan: RugPlan) -> some View {
        Image("RugFloor")
            .renderingMode(.template)
            .resizable()
            .foregroundStyle(InkColor.drawnInk)
            .frame(width: plan.width, height: 16)
            .offset(y: plan.floor - 7)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func rows(_ plan: RugPlan, _ time: Double?) -> some View {
        let low: CGFloat = CGFloat(page) * 200 - 300
        let high: CGFloat = CGFloat(page) * 200 + plan.height + 500
        let shown: [RugPlan.Row] = plan.rows.filter { $0.top + $0.height > low && $0.top < high }
        let isNew = waitsForFall
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: plan.width, height: plan.content)
            ForEach(shown) { row in
                rowView(row, plan, time, hidden: row.index == 0 && isNew)
                    .offset(y: row.top)
                    // The upper rug lies on the lower one.
                    .zIndex(Double(plan.rows.count - row.index))
                    .accessibilitySortPriority(Double(plan.rows.count - row.index))
                    .transition(.opacity)
            }
        }
    }

    private func rowView(_ row: RugPlan.Row, _ plan: RugPlan, _ time: Double?, hidden: Bool) -> some View {
        let own: CGFloat = pulled == row.id ? pull : 0
        return RugRow(
            row: row, plan: plan, night: scheme == .dark, scale: displayScale, direction: direction,
            pull: own, field: Self.field,
            motion: motion(row, plan, time),
            falling: fall?.id == row.id ? fall : nil,
            hidden: hidden,
            onTap: { tapped(row.id) },
            onDelete: { remove(row.id) }
        )
    }

    private func fade(_ inset: CGFloat, atTop: Bool) -> some View {
        let clear = InkColor.paper.opacity(0)
        let soft: CGFloat = atTop ? 0 : 26
        return VStack(spacing: 0) {
            if atTop {
                LinearGradient(colors: [InkColor.paper, InkColor.paper, clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: inset)
            } else {
                LinearGradient(colors: [clear, InkColor.paper], startPoint: .top, endPoint: .bottom).frame(height: soft)
                InkColor.paper.frame(height: inset)
            }
        }
        .offset(y: atTop ? -inset : inset)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Scrolling

    private var place: some View {
        GeometryReader { g in
            Color.clear.preference(key: RugOffset.self, value: g.frame(in: .named("rugs")).minY)
        }
    }

    private func scrolled(_ y: CGFloat) {
        let now = max(0, Int(y / 200))
        if now != page { page = now }
        if pulled != nil, !desk.isSwiping, abs(y - desk.pulledAt) > 14 { close() }
        desk.offset = y
    }

    // MARK: A rug falls

    private var mayFall: Bool { !reduceMotion && !isSearching }

    /// The newest rug is not shown before it falls.
    private var waitsForFall: Bool {
        guard mayFall, fall == nil else { return false }
        return arriving != nil || RugBook.shared.awaits(ids)
    }

    private func receive(_ plan: RugPlan, _ size: CGSize, _ reader: ScrollViewProxy) async {
        if !isSearching { RugPictures.shared.remember(plan.rows.prefix(20).map(\.piece)) }
        guard mayFall else {
            if !isSearching { _ = RugBook.shared.arrival(ids) }
            return
        }
        guard let first = plan.rows.first, let id = RugBook.shared.arrival(ids), first.id == id else { return }
        arriving = id
        defer {
            arriving = nil
            fall = nil
        }
        if page > 0 { reader.scrollTo("top", anchor: .top) }
        let parts = await RugPictures.shared.parts(of: first.piece, scale: displayScale, night: scheme == .dark)
        // Ready for the moment after the landing.
        _ = await RugPictures.shared.picture(of: first.piece, scale: displayScale, night: scheme == .dark)
        guard let parts, !Task.isCancelled else { return }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let way: CGFloat = min(size.height, first.top + first.height) + 150
        let motion = RugFallPlan(distance: Double(way))
        fall = RugFall(id: id, parts: parts, plan: motion, start: Date())
        try? await Task.sleep(for: .seconds(motion.total))
    }

    private func motion(_ row: RugPlan.Row, _ plan: RugPlan, _ time: Double?) -> RugMotion {
        guard let time, let fall else { return RugMotion() }
        var m = RugMotion()
        m.time = time
        m.squash = fall.plan.squash(row.index, time)
        var sink: Double = 0
        for k in (row.index + 1)..<(row.index + 9) where k < plan.rows.count {
            sink += fall.plan.squash(k, time) * plan.rows[k].piece.item.shape.height
        }
        m.sink = sink
        return m
    }

    // MARK: Pulling a rug out

    private func swipe(_ plan: RugPlan) -> some View {
        RugSwipe(
            begins: { y, leftwards in
                guard let row = plan.rows.first(where: { y >= $0.top && y < $0.top + $0.height }) else { return false }
                if !leftwards && pulled != row.id { return false }
                desk.before = pulled == row.id ? pull : 0
                desk.pulledAt = desk.offset
                desk.isSwiping = true
                pull = desk.before
                pulled = row.id
                return true
            },
            moves: { x in pull = min(plan.width, max(0, desk.before - x)) },
            ends: { speed in
                desk.isSwiping = false
                desk.swiped = Date()
                if pull > plan.width * 0.55, let id = pulled {
                    remove(id)
                } else if pull > Self.field / 2 && speed < 300 || speed < -300 {
                    withAnimation(settling) { pull = Self.field }
                } else {
                    close()
                }
            }
        )
        .accessibilityHidden(true)
    }

    private func close() {
        withAnimation(settling) {
            pull = 0
            pulled = nil
        }
    }

    private func tapped(_ id: String) {
        if Date().timeIntervalSince(desk.swiped) < 0.35 { return }
        if pulled != nil { close() } else { onOpen(id) }
    }

    private func remove(_ id: String) {
        withAnimation(settling) {
            pull = 0
            pulled = nil
            onDelete(id)
        }
    }

    // MARK: Very large text

    private var plainList: some View {
        List {
            VStack(alignment: .leading, spacing: 8) {
                Text("Archive").ink(.title).foregroundStyle(InkColor.ink).accessibilityAddTraits(.isHeader)
                InkSearchField(text: $query)
            }
            .listRowSeparator(.hidden)
            .listRowBackground(InkColor.paper)
            .listRowInsets(EdgeInsets(top: 4, leading: 28, bottom: 16, trailing: 28))
            if entries.isEmpty {
                Text("Nothing found").ink(.lead).foregroundStyle(InkColor.quiet)
                    .listRowSeparator(.hidden)
                    .listRowBackground(InkColor.paper)
                    .listRowInsets(EdgeInsets(top: 16, leading: 28, bottom: 16, trailing: 28))
            }
            ForEach(entries) { entry in
                plainRow(entry)
                    .listRowBackground(InkColor.paper)
                    .listRowSeparatorTint(InkColor.line)
                    .listRowInsets(EdgeInsets(top: 14, leading: 28, bottom: 14, trailing: 28))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, deleted == nil ? 0 : 100, for: .scrollContent)
        .task(id: ids) { if !isSearching { _ = RugBook.shared.arrival(ids) } }
    }

    private func plainRow(_ entry: RugEntry) -> some View {
        Button { onOpen(entry.id) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: entry.title).ink(.rugTitle).foregroundStyle(InkColor.ink)
                Text(verbatim: [entry.day, entry.place].compactMap { $0 }.joined(separator: " "))
                    .ink(.rugPlace).foregroundStyle(InkColor.quiet)
                if let waiting = entry.waiting {
                    Text(verbatim: waiting).ink(.rugPlace).foregroundStyle(InkColor.ink)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { withAnimation { onDelete(entry.id) } } label: { Text("Delete") }
                .tint(InkColor.end)
        }
        .contextMenu {
            Button(role: .destructive) { withAnimation { onDelete(entry.id) } } label: { Text("Delete") }
        }
    }
}

// MARK: - Where everything lies

private struct RugOffset: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// The sizes of the page. y from the top of the scrolled content.
struct RugPlan {
    struct Row: Identifiable {
        let id: String
        let index: Int
        let entry: RugEntry
        let piece: RugPiece
        let lines: [String]
        let isRightToLeft: Bool
        let lineHeight: CGFloat
        /// From the top of this rug to the top of the next one: here a tap opens it.
        let top: CGFloat
        let height: CGFloat
        /// Top of the words, and the base of the rug, both from `top`.
        let words: CGFloat
        let base: CGFloat
    }
    let width: CGFloat
    let height: CGFloat
    let titleHeight: CGFloat
    let placeHeight: CGFloat
    let stackTop: CGFloat
    let floor: CGFloat
    let content: CGFloat
    /// Where x = 0 of a rug is, and the room for the words, which begin at 28.
    let rugX: CGFloat
    let wordWidth: CGFloat
    let rows: [Row]
}

/// Keeps what takes long to work out, and what is not worth a new drawing.
@MainActor
final class RugDesk {
    private var items: [RugItem] = []
    private var stack = RugStack([])
    private var broken: [String: [String]] = [:]

    // Of the swipe
    var offset: CGFloat = 0
    var pulledAt: CGFloat = 0
    var before: CGFloat = 0
    var isSwiping = false
    var swiped = Date.distantPast

    func plan(_ entries: [RugEntry], size: CGSize, typeSize: DynamicTypeSize, bold: Bool,
              searching: Bool, undo: Bool) -> RugPlan {
        let book = RugBook.shared
        book.learn(entries.map(\.id))
        let w: CGFloat = size.width
        // On a small phone less of the rug is seen, the words keep their size.
        let seen: CGFloat = min(196, 166 + (w - 402) / 2)
        let rugX: CGFloat = (w - seen).rounded()
        let wordWidth: CGFloat = max(80, rugX - 30)
        let titleSize: CGFloat = InkFont.size(.rugTitle, for: typeSize)
        let placeSize: CGFloat = InkFont.size(.rugPlace, for: typeSize)
        let placeHeight: CGFloat = (placeSize * 1.2).rounded(.up)

        var lines: [[String]] = []
        var turned: [Bool] = []
        var heights: [CGFloat] = []
        var lineHeights: [CGFloat] = []
        var new: [RugItem] = []
        for entry in entries {
            let isRight = Self.isRightToLeft(entry.title)
            let l = broken(entry.title, isRight, wordWidth, titleSize, bold)
            let lineHeight: CGFloat = titleSize * (isRight ? 1.4 : 1.162)
            let below: CGFloat = (placeHeight + 4) * (entry.waiting == nil ? 1 : 2)
            let h: CGFloat = CGFloat(l.count) * lineHeight + below
            lines.append(l)
            turned.append(isRight)
            lineHeights.append(lineHeight)
            heights.append(h)
            new.append(RugItem(name: book.name(entry.id), text: Double(h)))
        }
        if new != items {
            items = new
            stack = RugStack(new)
        }

        let titleHeight: CGFloat = (InkFont.size(.title, for: typeSize) * 1.06).rounded(.up)
        let stackTop: CGFloat = titleHeight + 97 + (searching ? 6 : 0)
        let tall = CGFloat(stack.height).rounded(.up)
        let rests: CGFloat = stackTop + tall
        // A low stack stands on the floor at the bottom of the screen.
        let floor: CGFloat = searching ? rests : max(rests, (size.height - 26).rounded(.down))
        let isLong = floor > size.height - 26
        let content: CGFloat = max(size.height, floor + (isLong || searching ? 38 : 26) + (undo && isLong ? 68 : 0))

        var rows: [RugPlan.Row] = []
        for (i, entry) in entries.enumerated() {
            let piece = stack.pieces[i]
            let top: CGFloat = (floor - CGFloat(piece.crown)).rounded()
            let next: CGFloat = i + 1 < entries.count ? (floor - CGFloat(stack.pieces[i + 1].crown)).rounded() : floor
            let middle: CGFloat = floor - CGFloat(stack.words[i])
            rows.append(RugPlan.Row(
                id: entry.id, index: i, entry: entry, piece: piece, lines: lines[i], isRightToLeft: turned[i],
                lineHeight: lineHeights[i], top: top, height: max(44, next - top),
                words: middle - heights[i] / 2 - top, base: floor - CGFloat(piece.base) - top
            ))
        }
        return RugPlan(width: w, height: size.height, titleHeight: titleHeight, placeHeight: placeHeight,
                       stackTop: stackTop, floor: floor, content: content, rugX: rugX, wordWidth: wordWidth, rows: rows)
    }

    private func broken(_ title: String, _ isRight: Bool, _ width: CGFloat, _ size: CGFloat, _ bold: Bool) -> [String] {
        let key = "\(width) \(size) \(bold) \(title)"
        if let known = broken[key] { return known }
        let role = InkRole.rugTitle
        let font = InkFont.uiFont(role, size: size, bold: bold, system: isRight)
        let own = InkFont.isOwn(system: isRight)
        let kern: CGFloat = own ? role.tracking * size : 0
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .kern: kern]
        let made = RugLines.make(title, width: Double(width), most: 3) { part in
            Double((part as NSString).size(withAttributes: attributes).width)
        }
        if broken.count > 600 { broken.removeAll() }
        broken[key] = made
        return made
    }

    /// Whether a title is written from right to left: its first letter decides.
    static func isRightToLeft(_ text: String) -> Bool {
        for c in text.unicodeScalars where c.properties.isAlphabetic {
            let v = c.value
            return (v >= 0x0590 && v <= 0x08FF) || (v >= 0xFB1D && v <= 0xFEFC)
        }
        return false
    }
}

// MARK: - One row

/// The rug that falls right now.
struct RugFall {
    let id: String
    let parts: RugParts
    let plan: RugFallPlan
    let start: Date
}

/// How a rug moves when one falls onto it.
struct RugMotion {
    var time: Double = 0
    var squash: Double = 0
    var sink: Double = 0
}

@MainActor
private struct RugRow: View {
    let row: RugPlan.Row
    let plan: RugPlan
    let night: Bool
    let scale: CGFloat
    let direction: LayoutDirection
    let pull: CGFloat
    let field: CGFloat
    let motion: RugMotion
    let falling: RugFall?
    let hidden: Bool
    let onTap: () -> Void
    let onDelete: () -> Void

    /// 0 in its place, 1 pulled out as far as the red field is wide.
    private var out: CGFloat { min(1, pull / field) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button(action: onTap) {
                ZStack(alignment: .topLeading) {
                    RugWords(row: row, plan: plan, direction: direction, out: out)
                        .opacity(wordsShown)
                    rug.allowsHitTesting(false).accessibilityHidden(true)
                }
                .frame(width: plan.width, height: row.height, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RugPress())
            .contextMenu {
                Button(role: .destructive, action: onDelete) { Text("Delete") }
            }
            .accessibilityLabel(Text(verbatim: row.entry.spoken))
            .accessibilityAction(named: Text("Delete")) { onDelete() }
            if pull > 1 { deleteField }
        }
        .frame(width: plan.width, height: row.height, alignment: .topLeading)
    }

    private var wordsShown: Double {
        if hidden { return 0 }
        guard let falling else { return 1 }
        let e: Double = motion.time - falling.plan.flight
        return RugMath.smooth(RugMath.clamp((e - 0.05) / 0.35))
    }

    @ViewBuilder private var rug: some View {
        if let falling {
            RugFalling(fall: falling, piece: row.piece, time: motion.time, squash: motion.squash, sink: motion.sink, night: night)
                .offset(x: plan.rugX + CGFloat(RugStack.x0), y: row.base)
        } else if !hidden {
            RugFace(piece: row.piece, night: night, scale: scale, squash: motion.squash, out: out)
                .offset(x: plan.rugX + CGFloat(RugStack.x0) - pull, y: row.base + CGFloat(motion.sink))
        }
    }

    /// In the place the rug has left.
    private var deleteField: some View {
        let shape = RugField(piece: row.piece, rugX: plan.rugX, base: row.base, from: plan.width - pull, to: plan.width + 4)
        let edge: Color = night ? Color(red: 9 / 255, green: 6 / 255, blue: 7 / 255) : InkColor.ink
        return Button(action: onDelete) {
            ZStack(alignment: .topLeading) {
                shape.fill(InkColor.end)
                shape.stroke(edge, lineWidth: 1.8)
                Text("Delete")
                    .ink(.rugDelete)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(width: max(pull, field), height: row.height)
                    .opacity(Double(out))
                    .offset(x: plan.width - pull)
            }
            .frame(width: plan.width, height: row.height, alignment: .topLeading)
            .contentShape(RugStrip(width: pull))
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }
}

/// The right part of a row.
private struct RugStrip: Shape {
    let width: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.maxX - width, y: rect.minY, width: width, height: rect.height))
    }
}

/// Only the words get lighter under the finger: a pale rug would show the one below it.
private struct RugPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.rugPressed, configuration.isPressed)
    }
}

private struct RugPressedKey: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    var rugPressed: Bool {
        get { self[RugPressedKey.self] }
        set { self[RugPressedKey.self] = newValue }
    }
}

private struct RugWords: View {
    let row: RugPlan.Row
    let plan: RugPlan
    let direction: LayoutDirection
    let out: CGFloat
    @Environment(\.rugPressed) private var pressed

    /// A rug that is pulled out leaves less room.
    private var room: CGFloat {
        let end: CGFloat = plan.rugX + CGFloat(row.piece.item.shape.left) - 18 - 92
        let narrow: CGFloat = min(plan.wordWidth, max(90, end - 16))
        return plan.wordWidth + (narrow - plan.wordWidth) * out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
            HStack(spacing: 5) {
                Text(verbatim: row.entry.day).fixedSize()
                if let place = row.entry.place { Text(verbatim: place).truncationMode(.tail) }
            }
            .ink(.rugPlace)
            .lineLimit(1)
            .foregroundStyle(InkColor.quiet)
            .frame(width: room + 8 * (1 - out), height: plan.placeHeight, alignment: .leading)
            .environment(\.layoutDirection, direction)
            if let waiting = row.entry.waiting {
                Text(verbatim: waiting)
                    .ink(.rugPlace)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(InkColor.ink)
                    .frame(width: room + 8 * (1 - out), height: plan.placeHeight, alignment: .leading)
                    .environment(\.layoutDirection, direction)
            }
        }
        .opacity(pressed ? 0.55 : 1)
        .offset(x: 28 - 16 * out, y: row.words)
    }

    /// Its lines are broken already. A title in Arabic stands at its own right edge.
    private var title: some View {
        let inside: HorizontalAlignment = row.isRightToLeft ? .trailing : .leading
        return VStack(alignment: inside, spacing: 0) {
            ForEach(Array(row.lines.enumerated()), id: \.offset) { item in
                Text(verbatim: item.element)
                    .ink(.rugTitle, system: row.isRightToLeft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .environment(\.layoutDirection, row.isRightToLeft ? .rightToLeft : .leftToRight)
                    .frame(height: row.lineHeight)
            }
        }
        .foregroundStyle(InkColor.ink)
        .frame(width: room, alignment: direction == .rightToLeft ? .trailing : .leading)
    }
}

/// A rug in the stack. Until its picture is there, its shape on paper.
@MainActor
private struct RugFace: View {
    let piece: RugPiece
    let night: Bool
    let scale: CGFloat
    let squash: Double
    let out: CGFloat
    /// Also shown while a new picture is drawn, when it lies a little differently.
    @State private var last: RugImage?
    /// Only the very first drawing takes long enough to show the bare shape.
    @State private var isSlow = false

    private var key: String { RugPictures.key(piece, scale: scale, night: night) }

    var body: some View {
        let picture: RugImage? = RugPictures.shared.ready(key) ?? last
        Group {
            if let picture {
                Image(uiImage: picture.image)
                    .resizable()
                    .frame(width: picture.width, height: picture.height)
                    .rugMoves(picture, piece, squash: squash, out: out)
            } else {
                ZStack {
                    RugFront(piece: piece).fill(InkColor.surface)
                    RugFront(piece: piece).stroke(InkColor.drawnInk, lineWidth: 1.2)
                }
                .frame(width: 212, height: 100)
                .opacity(isSlow ? 1 : 0)
                .task {
                    try? await Task.sleep(for: .milliseconds(350))
                    if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { isSlow = true } }
                }
            }
        }
        .task(id: key) {
            let made = await RugPictures.shared.picture(of: piece, scale: scale, night: night)
            if let made, !Task.isCancelled { last = made }
        }
    }
}

private extension View {
    /// Pressed together on its base, or turned a little while it is pulled out.
    func rugMoves(_ picture: RugImage, _ piece: RugPiece, squash: Double, out: CGFloat) -> some View {
        let x: CGFloat = 164 / picture.width
        let base: CGFloat = -picture.top / picture.height
        let middle: CGFloat = (CGFloat(piece.base - piece.middle) - picture.top) / picture.height
        return scaleEffect(x: CGFloat(1 + squash * 0.22), y: CGFloat(1 - squash), anchor: UnitPoint(x: x, y: base))
            .rotationEffect(.radians(-0.025 * Double(out)), anchor: UnitPoint(x: x, y: middle))
            .offset(y: picture.top)
    }
}

/// The plain shape of a rug.
private struct RugFront: Shape {
    let piece: RugPiece
    func path(in rect: CGRect) -> Path {
        let points: [CGPoint] = RugOutline(piece).front().map { CGPoint(x: $0.x - RugStack.x0, y: $0.y) }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// The red field, as high as the place the rug lay in.
private struct RugField: Shape {
    let piece: RugPiece
    let rugX: CGFloat
    let base: CGFloat
    var from: CGFloat
    let to: CGFloat

    var animatableData: CGFloat {
        get { from }
        set { from = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let line = RugOutline(piece)
        var points: [CGPoint] = []
        func height(_ x: CGFloat, top: Bool) -> CGFloat {
            let at = Double(x - rugX)
            return base + CGFloat(top ? line.top(at) + 1 : line.low(at) + 0.5)
        }
        var xs: [CGFloat] = Array(stride(from: from, to: to, by: 4))
        xs.append(to)
        for x in xs { points.append(CGPoint(x: x, y: height(x, top: true))) }
        for x in xs.reversed() { points.append(CGPoint(x: x, y: height(x, top: false))) }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// The newest rug on its way down, with a fringe that swings.
private struct RugFalling: View {
    let fall: RugFall
    let piece: RugPiece
    let time: Double
    let squash: Double
    let sink: Double
    let night: Bool

    var body: some View {
        let rug = fall.parts.body
        let after: Double = time - fall.plan.flight
        let way = fall.plan.above(time)
        let turn: Double = after < 0 ? piece.item.shape.tilt * -1.6 * (1 - way.part) : 0
        let x: CGFloat = (after < 0 ? 134 : 164) / rug.width
        let base: CGFloat = -rug.top / rug.height
        ZStack(alignment: .topLeading) {
            Image(uiImage: fall.parts.shadow.image)
                .resizable()
                .frame(width: rug.width, height: rug.height)
                .opacity(RugMath.clamp(after / 0.06))
            Image(uiImage: rug.image)
                .resizable()
                .frame(width: rug.width, height: rug.height)
            fringe(after).frame(width: rug.width, height: rug.height)
        }
        .scaleEffect(x: CGFloat(1 + squash * 0.22), y: CGFloat(1 - squash), anchor: UnitPoint(x: x, y: base))
        .rotationEffect(.radians(turn), anchor: UnitPoint(x: x, y: base))
        .offset(y: rug.top + CGFloat(after < 0 ? -way.height : sink))
    }

    private func fringe(_ after: Double) -> some View {
        let swing: Double = fall.plan.swing(time)
        let top = Double(fall.parts.body.top)
        let t: Double = max(0, after)
        return Canvas { g, _ in
            g.translateBy(x: CGFloat(-RugStack.x0), y: CGFloat(-top))
            let c = RugInk.fringe(night)
            let colour = Color(red: c.r / 255, green: c.g / 255, blue: c.b / 255)
            for (j, still) in fall.parts.tufts.enumerated() {
                let much: Double = 0.75 + 0.5 * RugMath.noise(Double(j) * 1.7, Double(piece.item.seed))
                let a: Double = swing * much * cos(t * 10.5 - Double(j) * 0.22)
                var tuft = still
                tuft.turn += a * 0.55
                tuft.fall += a * 0.9
                var chance = RugRandom(RugPainter.seed(ofTuft: j, piece))
                var path = Path()
                for thread in tuft.threads(&chance) {
                    path.addLines(thread.map { CGPoint(x: $0.x, y: $0.y) })
                    path.closeSubpath()
                }
                g.fill(path, with: .color(colour))
            }
        }
    }
}

// MARK: - Undo, and an empty archive

private struct RugUndoBar: View {
    let id: String
    let onUndo: () -> Void
    let onForget: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("Khutbah deleted").ink(.body)
            Spacer(minLength: 0)
            Button(action: onUndo) {
                Text("Undo")
                    .ink(InkRole(size: 18, weight: 640, line: 1.2))
                    .padding(.horizontal, 16)
                    .frame(minWidth: 44, minHeight: 50)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(InkColor.onInk)
        .padding(.leading, 20)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .frame(minHeight: 58)
        .background(InkColor.ink, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityElement(children: .contain)
        .task(id: id) {
            AccessibilityNotification.Announcement(String(localized: "Khutbah deleted")).post()
            try? await Task.sleep(for: .seconds(7))
            if !Task.isCancelled { withAnimation { onForget() } }
        }
    }
}

/// The branch from the first screen, and nothing hangs on it yet.
struct RugStackEmpty: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geo in
            let wide: CGFloat = geo.size.width
            let zoom: CGFloat = wide / 402
            ZStack(alignment: .topLeading) {
                if !typeSize.isAccessibilitySize { InkEmptyTree() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Archive").ink(.title).foregroundStyle(InkColor.ink)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 4)
                        Spacer(minLength: typeSize.isAccessibilitySize ? 24 : 250 * zoom)
                        Text("No khutbahs yet").ink(.question).foregroundStyle(InkColor.ink)
                        Text("Every khutbah you follow is saved here automatically, with an AI summary, ready to read again or share.")
                            .ink(.body).foregroundStyle(InkColor.quiet)
                            .padding(.top, 12)
                            .padding(.bottom, 90 * zoom)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(width: typeSize.isAccessibilitySize ? max(0, wide - 56) : 268 * zoom, alignment: .leading)
                    .frame(minHeight: geo.size.height)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 28)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }
}

// MARK: - The swipe

/// Watches for a finger that moves sideways. UIKit, because a drag of SwiftUI
/// inside a scroll view takes the scrolling away.
private struct RugSwipe: UIViewRepresentable {
    /// Where the finger is, and whether it goes to the left. False: not for us.
    let begins: (CGFloat, Bool) -> Bool
    let moves: (CGFloat) -> Void
    /// Speed in points per second, to the right.
    let ends: (CGFloat) -> Void

    func makeUIView(context: Context) -> Finder { Finder() }
    func updateUIView(_ view: Finder, context: Context) { view.swipe = self }

    final class Finder: UIView, UIGestureRecognizerDelegate {
        fileprivate var swipe: RugSwipe?
        private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(panned))

        override func didMoveToWindow() {
            super.didMoveToWindow()
            pan.view?.removeGestureRecognizer(pan)
            guard window != nil else { return }
            var around = superview
            while let view = around, !(view is UIScrollView) { around = view.superview }
            guard let scroll = around as? UIScrollView else { return }
            pan.delegate = self
            pan.maximumNumberOfTouches = 1
            scroll.addGestureRecognizer(pan)
            scroll.panGestureRecognizer.require(toFail: pan)
        }

        override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard recognizer === pan else { return super.gestureRecognizerShouldBegin(recognizer) }
            guard let swipe else { return false }
            let v = pan.velocity(in: self)
            guard abs(v.x) > abs(v.y) * 1.3 else { return false }
            return swipe.begins(pan.location(in: self).y, v.x < 0)
        }

        @objc private func panned() {
            switch pan.state {
            case .began, .changed: swipe?.moves(pan.translation(in: self).x)
            case .ended: swipe?.ends(pan.velocity(in: self).x)
            case .cancelled, .failed: swipe?.ends(0)
            default: break
            }
        }
    }
}
