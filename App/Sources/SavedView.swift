import KhutbaCore
import SwiftUI

/// After the khutbah: it is saved, one of its verses, and the summary, which
/// fills in by itself. Nobody has to wait for it.
struct SavedView: View {
    let finished: LiveSession.Finished
    let done: () -> Void
    /// The prayer had not begun after all: the same khutbah goes on.
    let goOn: () -> Void
    let read: (String) -> Void
    @ObservedObject private var store = ManuscriptStore.shared
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none
    @Environment(\.dynamicTypeSize) private var typeSize
    private var agreed: Bool { agreedLevel >= SendConsent.textOnly }

    var body: some View {
        ScrollView {
            if let id = finished.manuscript, let m = store.manuscript(id) {
                VStack(alignment: .leading, spacing: 0) {
                    head(m)
                    let v = Self.verses(of: m)
                    if !v.isEmpty { verse(v, lang: m.lang ?? "en").padding(.top, 24) }
                    Group {
                        if m.isWaiting { WaitingNote(id: m.id) }
                        else { summary(m).animation(.easeOut(duration: 0.4), value: m.summary) }
                    }
                    .padding(.top, 34)
                    rows(m).padding(.top, 28)
                }
                .ink(.body)
                .foregroundStyle(InkColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .inkPaperBehindClock()
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .background(InkColor.paper.ignoresSafeArea())
        .task {
            // Only after the consent before the first recording does text go out by itself.
            if agreed, let id = finished.manuscript { store.startSummary(id) }
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            Button(action: done) { Text("Done") }
                .buttonStyle(InkButton(.main))
            if finished.reason == .prayer {
                Button(action: goOn) { Text("Keep translating") }
                    .buttonStyle(InkButton(.quiet))
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 12)
        .inkAboveEdge()
        .overlay(alignment: .top) { InkLine() }
        .background(InkColor.paper.ignoresSafeArea(edges: .bottom))
    }

    // MARK: Saved, where and when

    private func head(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // The rug is folded, the khutbah lies in the archive.
            Image("InkRugFolded")
                .resizable()
                .aspectRatio(346 / 224, contentMode: .fit)
                .frame(maxWidth: typeSize.isAccessibilitySize ? 200 : 346)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
            Text("Saved").ink(.title)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 16)
            VStack(alignment: .leading, spacing: 0) {
                if let p = m.whereabouts { Text(verbatim: p) }
                Text(m.date, format: .dateTime.weekday(.wide).day().month(.wide))
            }
            .foregroundStyle(InkColor.quiet)
            .padding(.top, 8)
            if let why = reasonText(finished.reason) {
                Text(why).padding(.top, 14)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: A verse of this khutbah

    /// Verses said in almost every khutbah come last.
    static func verses(of m: Manuscript) -> [QuranVerse] {
        let usual: Set<String> = ["3:102", "4:1", "33:70", "33:71", "16:90", "33:56"]
        // A passage stays together; of a long one only its first verse.
        let all = m.items.compactMap { item -> [QuranVerse]? in
            guard case .quran(_, let v) = item, let first = v.first else { return nil }
            if v.reduce(0, { $0 + $1.arabic.count }) <= 260 { return v }
            return first.arabic.count <= 260 ? [first] : nil
        }
        return all.first { !usual.contains($0[0].id) } ?? all.first ?? []
    }

    private func verse(_ v: [QuranVerse], lang: String) -> some View {
        let t = v.map { QuranIndex.shared.translation(of: $0, in: lang) }
        let right = t[0].isRequestedLanguage && Languages.target(lang).isRTL
        let place = v.count == 1 ? v[0].reference : "\(v[0].reference)–\(v[v.count - 1].ayah)"
        let source = t[0].isRequestedLanguage ? t[0].translator : "\(t[0].translator) · English"
        return VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: v.map(\.arabic).joined(separator: " ۝ "))
                .font(.custom("AmiriQuran-Regular", size: 27, relativeTo: .title))
                .lineSpacing(8)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
            if lang != "ar" {
                Text(verbatim: t.map(\.text).joined(separator: " "))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("\(place), recited in this khutbah")
                if lang != "ar" { Text(verbatim: source) }
            }
            .ink(.small)
            .foregroundStyle(InkColor.quiet)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The summary

    @ViewBuilder private func summary(_ m: Manuscript) -> some View {
        let right = Languages.target(m.lang ?? "en").isRTL
        if let s = m.summary {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: s.title).ink(.heading).accessibilityAddTraits(.isHeader)
                Text(verbatim: s.summary)
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(s.keyPoints, id: \.self) { p in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            InkListBead()
                            Text(verbatim: p)
                        }
                    }
                }
                .padding(.top, 7)
                Text("Summarised by an AI. It can make mistakes.")
                    .ink(.small).foregroundStyle(InkColor.quiet).padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            .transition(.opacity)
        } else if store.summarizing.contains(m.id) {
            VStack(alignment: .leading, spacing: 5) {
                Text("The summary is being written").ink(.strong)
                Text("You will also find it in the archive.").foregroundStyle(InkColor.quiet)
            }
        } else if m.segments.count < ManuscriptStore.enoughForSummary {
            Text("The khutbah was too short for a summary.").ink(.strong)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                if store.failed.contains(m.id) {
                    Text("The summary is still missing.").ink(.strong)
                    Text("Check your internet connection. The full text is saved.").foregroundStyle(InkColor.quiet)
                } else {
                    Text("A short summary with the main lessons of this khutbah.")
                    if !agreed { Text("For this the text goes to OpenAI in the USA.").foregroundStyle(InkColor.quiet) }
                }
                Button { store.startSummary(m.id, wait: false) } label: {
                    Text(store.failed.contains(m.id) ? "Try again" : "Create summary")
                }
                .buttonStyle(InkLink())
            }
        }
    }

    // MARK: Full text and figures

    private func rows(_ m: Manuscript) -> some View {
        let minutes = max(1, Int((m.updated.timeIntervalSince(m.date) / 60).rounded()))
        return VStack(spacing: 0) {
            InkLine()
            Button { read(m.id) } label: {
                InkRow(title: "Full text") { InkChevron() }
            }
            .buttonStyle(.plain)
            row("Duration", Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
            if finished.readers > 1 {
                row("Readers", String(localized: "\(finished.readers) phones"))
            }
        }
    }

    private func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        InkRow(title: name) {
            Text(verbatim: value).monospacedDigit().foregroundStyle(InkColor.quiet)
        }
        .accessibilityElement(children: .combine)
    }
}
