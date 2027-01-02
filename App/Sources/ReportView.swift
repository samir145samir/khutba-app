import SwiftUI

/// Somebody reports a khutbah: from the text size menu while it runs, or from
/// the archive. The owner sees it in the dashboard and can take it down.
struct ReportView: View {
    /// The same words as REASONS in backend/src/directory.ts.
    enum Reason: String, CaseIterable, Identifiable {
        case wrong, abuse, consent, other
        var id: String { rawValue }
        var text: String {
            switch self {
            case .wrong: return String(localized: "The translation is wrong")
            case .abuse: return String(localized: "Not a khutbah, or offensive")
            case .consent: return String(localized: "The mosque does not agree")
            case .other: return String(localized: "Something else")
            }
        }
    }

    let session: String
    let lang: String
    /// The last sentences, in case the server has already forgotten them.
    let sentences: [String]
    /// Only while reading along: the khutbah goes away on this phone.
    var hide: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var reason: Reason?
    @State private var note = ""
    @State private var state = Sending.open
    private enum Sending { case open, sending, sent, failed }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if state == .sent { thanks } else { form }
            }
            .ink(.body)
            .foregroundStyle(InkColor.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.top, 36)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .background(InkColor.paper.ignoresSafeArea())
        .tint(InkColor.red)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var form: some View {
        title("What is wrong?")
        InkLine().padding(.top, 28)
        ForEach(Reason.allCases) { r in
            InkChoiceRow(r.text, chosen: reason == r) { reason = r }
        }
        TextField("Message (optional)", text: $note, prompt: Text("Message (optional)").foregroundColor(InkColor.quiet), axis: .vertical)
            .lineLimit(2...6)
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) { Rectangle().fill(InkColor.ink).frame(height: 1.5) }
            .padding(.top, 36)
            .onChange(of: note) { if note.count > 500 { note = String(note.prefix(500)) } }
        Text("The last sentences are sent with it. Please write no names. We delete the report after 30 days.")
            .ink(.small).foregroundStyle(InkColor.quiet)
            .padding(.top, 16)
        if state == .failed {
            Text("Could not reach the server. Check your internet connection.")
                .ink(InkRole(size: 17, weight: 400, line: 1.35))
                .padding(.top, 14)
        }
    }

    @ViewBuilder private var thanks: some View {
        title("Thank you.")
        Text("We will look at it and can take the khutbah down.").ink(.lead).padding(.top, 16)
        if hide != nil {
            Text("You can also hide it on your phone. Then the app no longer opens it by itself.")
                .foregroundStyle(InkColor.quiet)
                .padding(.top, 16)
        }
    }

    private func title(_ t: LocalizedStringKey) -> some View {
        Text(t).ink(.title).accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View {
        VStack(spacing: 8) {
            if state == .sent {
                Button { dismiss() } label: { Text("Done") }.buttonStyle(InkButton(.main))
                if let hide { quiet("Hide this khutbah") { dismiss(); hide() } }
            } else {
                Button(action: send) {
                    if state == .sending { ProgressView().tint(InkColor.onInk) } else { Text("Send report") }
                }
                .buttonStyle(InkButton(.main))
                .disabled(reason == nil || state == .sending)
                quiet("Cancel") { dismiss() }
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 10)
        .inkAboveEdge()
        .background(InkColor.paper.ignoresSafeArea(edges: .bottom))
    }

    private func quiet(_ text: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(text) }.buttonStyle(InkButton(.second))
    }

    private func send() {
        guard let reason, state != .sending else { return }
        state = .sending
        Task {
            let ok = await Directory.report(ServerConfig.current(), session: session, reason: reason.rawValue, note: note, lang: lang, text: sentences)
            state = ok ? .sent : .failed
            if ok { AccessibilityNotification.Announcement(String(localized: "Thank you.")).post() }
        }
    }
}
