import KhutbaCore
import SwiftUI

/// After the khutbah: it is saved, one of its verses, and the summary, which
/// fills in by itself. Nobody has to wait for it.
struct SavedView: View {
    let finished: LiveSession.Finished
    let done: () -> Void
    let read: (String) -> Void
    @ObservedObject private var store = ManuscriptStore.shared
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none
    private var agreed: Bool { agreedLevel >= SendConsent.textOnly }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GlowLight(raised: true)
            ScrollView {
                if let id = finished.manuscript, let m = store.manuscript(id) {
                    VStack(alignment: .leading, spacing: 24) {
                        head(m)
                        let v = Self.verses(of: m)
                        if !v.isEmpty { verse(v, lang: m.lang ?? "en") }
                        summary(m).animation(.easeOut(duration: 0.4), value: m.summary)
                        rows(m)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Rectangle().fill(Theme.hairline).frame(height: 0.5)
                    Button(action: done) { Text("Done") }
                        .buttonStyle(MainButton())
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                }
                .background(Theme.background.ignoresSafeArea(edges: .bottom))
            }
        }
        .task {
            // Only after the consent before the first recording does text go out by itself.
            if agreed, let id = finished.manuscript { store.startSummary(id) }
        }
    }

    // MARK: Saved, where and when

    private func head(_ m: Manuscript) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark").font(.title.weight(.bold)).foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("Saved").font(.largeTitle.weight(.bold)).tracking(-0.4).foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 2) {
                if let p = m.place { Text(verbatim: p) }
                Text(m.date, format: .dateTime.weekday(.wide).day().month(.wide))
            }
            .font(.subheadline).foregroundStyle(Theme.secondary)
            if let why = reasonText(finished.reason) {
                Text(why).font(.body).foregroundStyle(Theme.text).padding(.top, 6)
            }
        }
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
        return VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: v.map(\.arabic).joined(separator: " ۝ "))
                .font(.custom("AmiriQuran-Regular", size: 27, relativeTo: .title))
                .lineSpacing(6)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
            if lang != "ar" {
                Text(verbatim: t.map(\.text).joined(separator: " "))
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            }
            Text("\(place), recited in this khutbah")
                .font(.subheadline).foregroundStyle(Theme.accent)
        }
        .foregroundStyle(Theme.text)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The summary

    @ViewBuilder private func summary(_ m: Manuscript) -> some View {
        let right = Languages.target(m.lang ?? "en").isRTL
        if let s = m.summary {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: s.title).font(.title2.weight(.bold)).tracking(-0.3)
                Text(verbatim: s.summary).font(.body)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(s.keyPoints, id: \.self) { p in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle().fill(Theme.secondary).frame(width: 5, height: 5).offset(y: -4)
                            Text(verbatim: p).font(.body)
                        }
                    }
                }
                .padding(.top, 4)
                Text("Summarised by an AI. It can make mistakes.")
                    .font(.footnote).foregroundStyle(Theme.secondary).padding(.top, 4)
            }
            .foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            .transition(.opacity)
        } else if store.summarizing.contains(m.id) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.regular)
                    Text("The summary is being written").font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                }
                Text("You will also find it in the archive.").foregroundStyle(Theme.secondary)
            }
        } else if m.segments.count < ManuscriptStore.enoughForSummary {
            Text("The khutbah was too short for a summary.").font(.body.weight(.semibold)).foregroundStyle(Theme.text)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if store.failed.contains(m.id) {
                    Text("The summary is still missing.").font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                    Text("Check your internet connection. The full text is saved.").foregroundStyle(Theme.secondary)
                } else {
                    Text("A short summary with the main lessons of this khutbah.").foregroundStyle(Theme.text)
                    if !agreed { Text("For this the text goes to OpenAI in the USA.").foregroundStyle(Theme.secondary) }
                }
                Button { store.startSummary(m.id, wait: false) } label: {
                    Text(store.failed.contains(m.id) ? "Try again" : "Create summary").underline()
                        .fontWeight(.semibold).foregroundStyle(Theme.text).frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: Full text and figures

    private func rows(_ m: Manuscript) -> some View {
        let minutes = max(1, Int((m.updated.timeIntervalSince(m.date) / 60).rounded()))
        return VStack(spacing: 0) {
            Button { read(m.id) } label: {
                HStack {
                    Text("Full text").foregroundStyle(Theme.text)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.tertiary)
                }
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            line
            row("Duration", Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
            if let s = finished.soundSent {
                line
                row("Sound sent", soundSent(s))
            }
            if finished.readers > 1 {
                line
                row("Readers", String(localized: "\(finished.readers) phones"))
            }
        }
        .overlay(alignment: .top) { line }
        .overlay(alignment: .bottom) { line }
    }

    /// Never "0 min": seconds below a minute, "None" only if nothing went out.
    private func soundSent(_ seconds: Double) -> String {
        if seconds <= 0 { return String(localized: "None") }
        if seconds < 60 { return Duration.seconds(max(1, Int(seconds.rounded()))).formatted(.units(allowed: [.seconds], width: .abbreviated)) }
        return Duration.seconds(Int((seconds / 60).rounded()) * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private var line: some View { Rectangle().fill(Theme.hairline).frame(height: 0.5) }

    private func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(Theme.text)
            Spacer()
            Text(verbatim: value).foregroundStyle(Theme.secondary).monospacedDigit()
        }
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
    }
}
