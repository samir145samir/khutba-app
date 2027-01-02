import KhutbaCore
import SwiftUI
import UIKit

/// Connects this phone with the TV in the mosque. One thing on each page: open
/// the address there, type in the code from there, done. After that the TV
/// shows only text from connected phones.
struct TVLinkSheet: View {
    private enum Page { case address, code, done, connected }

    @EnvironmentObject private var session: LiveSession
    @Environment(\.dismiss) private var dismiss
    @State private var page: Page = PairedTV.isPaired ? .connected : .address
    @State private var url: URL?
    @State private var problem: LocalizedStringKey?
    /// Counts the taps for two seconds, then the button says "Copy" again.
    @State private var copied = 0

    var body: some View {
        Group {
            switch page {
            case .address: address
            case .code: TVCodePage(back: { page = .address }, done: { page = .done })
            case .done:
                connected("Connected to the TV", session.wantsToHost
                          ? "The text now appears on the TV."
                          : "Tap “Translate” when the khutbah begins. The text then appears on the TV.") {
                    Button("Done") { dismiss() }.buttonStyle(InkButton(.main))
                }
            case .connected:
                connected("This phone is connected", "The TV shows only text from connected phones.") {
                    Button("Connect another TV") { page = .address }.buttonStyle(InkButton(.quiet))
                }
                .safeAreaInset(edge: .top, spacing: 0) { InkTopBar(back: { dismiss() }) }
            }
        }
        // Even larger, the address and the field for the code would only be
        // found by scrolling.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .tint(InkColor.ink)
        .background(InkColor.paper.ignoresSafeArea())
        .inkWithoutBar()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: 1. The address

    private var address: some View {
        InkSubpage(back: { if PairedTV.isPaired { page = .connected } else { dismiss() } }) {
            TVStepTitle(step: "Step 1 of 2", title: "Open this address on the TV",
                        text: "In the TV's browser, or on a laptop with a projector.")
            VStack(alignment: .leading, spacing: 0) {
                if let url {
                    // The place to break the line: after the name of the server.
                    Text(verbatim: server(url) + "\n" + url.path())
                        .ink(InkRole(size: 31, weight: 560, line: 1.2, style: .title1))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityLabel(Text(verbatim: server(url) + url.path()))
                } else if let problem {
                    Text(problem).fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await load() } }.buttonStyle(InkWords())
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 74)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tv-address")
            .padding(.top, 34)
            .padding(.bottom, 14)
            InkColor.ink.frame(height: 1.5).accessibilityHidden(true)
            if let url {
                HStack {
                    ShareLink(item: url) { Text("Share") }
                    Spacer()
                    Button(copied > 0 ? "Copied" : "Copy") {
                        UIPasteboard.general.url = url
                        copied += 1
                        AccessibilityNotification.Announcement(String(localized: "Copied")).post()
                    }
                    .task(id: copied) {
                        guard copied > 0 else { return }
                        try? await Task.sleep(for: .seconds(2))
                        if !Task.isCancelled { copied = 0 }
                    }
                }
                .buttonStyle(InkWords())
                .padding(.top, 6)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Enter code") { page = .code }
                .buttonStyle(InkButton(.main))
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(InkColor.paper.ignoresSafeArea(edges: .bottom))
        }
        .task { if url == nil { await load() } }
    }

    private func server(_ url: URL) -> String { (url.host() ?? "") + (url.port.map { ":\($0)" } ?? "") }

    private func load() async {
        problem = nil
        do { url = try await session.screenAddress() }
        catch LiveSession.ScreenError.noPosition {
            problem = "Your phone does not know exactly where it is. Turn on location and try again in the mosque."
        } catch { problem = "Could not reach the server. Check your internet connection." }
    }

    // MARK: 3. Connected

    private func connected<B: View>(_ title: LocalizedStringKey, _ text: LocalizedStringKey, @ViewBuilder button: @escaping () -> B) -> some View {
        InkPage(title: title) { InkPicture(.knotted) } details: { Text(text) } buttons: { button() }
    }
}

private struct TVStepTitle: View {
    let step: LocalizedStringKey, title: LocalizedStringKey, text: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(step).ink(.small).foregroundStyle(InkColor.quiet)
            Text(title).ink(.title)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
            Text(text).foregroundStyle(InkColor.quiet).padding(.top, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 2. The code from the TV. The keyboard is open from the start, and the sixth
/// digit sends it.
private struct TVCodePage: View {
    let back: () -> Void, done: () -> Void
    @EnvironmentObject private var session: LiveSession
    @State private var code = ""
    @State private var message: LocalizedStringKey?
    @State private var busy = false

    init(back: @escaping () -> Void, done: @escaping () -> Void) {
        self.back = back
        self.done = done
    }

    var body: some View {
        ScrollViewReader { page in
            InkSubpage(back: back) {
                TVStepTitle(step: "Step 2 of 2", title: "Enter the code that the TV shows",
                            text: "Six digits. Then your phone connects by itself.")
                VStack(alignment: .leading, spacing: 18) {
                    cells
                        .opacity(busy ? 0.4 : 1)
                        .overlay { CodeDigits(code: $code) }
                        .overlay { if busy { ProgressView() } }
                    Text(message ?? "No code on the TV? Load the page there again.")
                        .foregroundStyle(message == nil ? InkColor.quiet : InkColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .id("code")
                .padding(.top, 34)
            }
            .scrollBounceBehavior(.basedOnSize)
            // With very large text the field would lie behind the keyboard.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                withAnimation { page.scrollTo("code", anchor: .bottom) }
            }
            .onChange(of: code) {
                if !code.isEmpty { message = nil }
                if code.count == 6 { connect() }
            }
        }
    }

    /// Six places with a line under each; the red one is next. The field above
    /// them is what VoiceOver and the keyboard see.
    private var cells: some View {
        let digits = Array(code)
        return HStack(spacing: 10) {
            ForEach(0..<6, id: \.self) { i in
                Text(verbatim: i < digits.count ? String(digits[i]) : " ")
                    .ink(InkRole(size: 40, weight: 560, line: 1.1, style: .largeTitle))
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .overlay(alignment: .bottom) {
                        (i == digits.count ? InkColor.red : InkColor.ink).frame(height: i == digits.count ? 3 : 1.5)
                    }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func connect() {
        guard !busy else { return }
        busy = true
        Task {
            do {
                switch try await session.pairWithTV(code: code) {
                case .paired:
                    AccessibilityNotification.Announcement(String(localized: "Connected to the TV")).post()
                    done()
                    return
                case .wrongCode: message = "This code is wrong or too old. Check the TV and try again."
                case .tooMany: message = "Too many attempts. Please try again later."
                }
            } catch { message = "Could not reach the server. Check your internet connection." }
            code = ""
            busy = false
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

/// Takes the six digits; the page draws them (TVCodePage.cells), so its own text
/// and cursor are invisible. A field of UIKit: it opens the keyboard by itself, which
/// @FocusState does not do in this sheet, and nothing rewrites what is typed.
private struct CodeDigits: UIViewRepresentable {
    @Binding var code: String

    final class Field: UITextField {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            open(after: 0)
        }

        /// The only thing to do on this page is typing: while it is there, the
        /// keyboard stays, also when something else has taken the focus away.
        func open(after delay: TimeInterval) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.window != nil, !self.isFirstResponder else { return }
                _ = self.becomeFirstResponder()
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var code: Binding<String>
        init(_ code: Binding<String>) { self.code = code }

        /// Arabic keyboards type ٠١٢: the server wants 012.
        static func digits(_ s: String) -> String {
            s.compactMap { $0.wholeNumberValue }.filter { (0...9).contains($0) }.map(String.init).joined()
        }

        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString new: String) -> Bool {
            let next = ((field.text ?? "") as NSString).replacingCharacters(in: range, with: new)
            return Self.digits(next).count <= 6
        }

        func textFieldDidEndEditing(_ field: UITextField) { (field as? Field)?.open(after: 0.3) }

        @objc func changed(_ field: UITextField) { code.wrappedValue = Self.digits(field.text ?? "") }
    }

    func makeCoordinator() -> Coordinator { Coordinator($code) }

    func makeUIView(context: Context) -> Field {
        let f = Field()
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        f.textColor = .clear
        f.tintColor = .clear
        f.textAlignment = .center
        f.keyboardType = .numberPad
        f.textContentType = .oneTimeCode
        f.semanticContentAttribute = .forceLeftToRight
        f.accessibilityIdentifier = "pair-code"
        f.accessibilityLabel = String(localized: "Code from the TV")
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return f
    }

    func updateUIView(_ f: Field, context: Context) {
        context.coordinator.code = $code
        if code.isEmpty, f.text?.isEmpty == false { f.text = "" }   // a new try
    }
}
