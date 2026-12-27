import SwiftUI

/// Somebody reports a khutbah: from the text size menu while it runs, or from
/// the archive. The owner sees it in the dashboard and can take it down.
struct ReportView: View {
    /// The same words as REASONS in backend/src/directory.ts.
    enum Reason: String, CaseIterable, Identifiable {
        case wrong, abuse, consent, other
        var id: String { rawValue }
        var text: LocalizedStringKey {
            switch self {
            case .wrong: return "The translation is wrong"
            case .abuse: return "Not a khutbah, or offensive"
            case .consent: return "The mosque does not agree"
            case .other: return "Something else"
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
            VStack(alignment: .leading, spacing: 16) {
                if state == .sent { thanks } else { form }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .background(Theme.background)
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var form: some View {
        title("What is wrong?")
        VStack(spacing: 0) {
            ForEach(Reason.allCases) { r in
                Button { reason = r } label: {
                    HStack(spacing: 12) {
                        Text(r.text).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: reason == r ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(reason == r ? Theme.accent : Theme.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(reason == r ? .isSelected : [])
                if r != .other { Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 16) }
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        TextField("Message (optional)", text: $note, axis: .vertical)
            .lineLimit(3...6)
            .foregroundStyle(Theme.text)
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onChange(of: note) { if note.count > 500 { note = String(note.prefix(500)) } }
        Text("The last sentences are sent with it. Please write no names. We delete the report after 30 days.")
            .font(.footnote).foregroundStyle(Theme.secondary)
        if state == .failed {
            Text("Could not reach the server. Check your internet connection.").foregroundStyle(Theme.text)
        }
    }

    @ViewBuilder private var thanks: some View {
        title("Thank you.")
        Text("We will look at it and can take the khutbah down.").font(.title3).foregroundStyle(Theme.text)
        if hide != nil {
            Text("You can also hide it on your phone. Then the app no longer opens it by itself.").foregroundStyle(Theme.secondary)
        }
    }

    private func title(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.title2.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View {
        VStack(spacing: 4) {
            if state == .sent {
                Button { dismiss() } label: { Text("Done") }.buttonStyle(MainButton())
                if let hide { quiet("Hide this khutbah") { dismiss(); hide() } }
            } else {
                Button(action: send) {
                    if state == .sending { ProgressView().tint(.white) } else { Text("Send report") }
                }
                .buttonStyle(MainButton())
                .disabled(reason == nil || state == .sending)
                .opacity(reason == nil ? 0.4 : 1)
                quiet("Cancel") { dismiss() }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Theme.background.ignoresSafeArea(edges: .bottom))
    }

    private func quiet(_ text: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(text).foregroundStyle(Theme.text).frame(maxWidth: .infinity, minHeight: 48) }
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
