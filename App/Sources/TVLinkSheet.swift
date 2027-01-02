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
                    Button("Done") { dismiss() }.buttonStyle(MainButton())
                }
            case .connected:
                connected("This phone is connected", "The TV shows only text from connected phones.") {
                    Button("Connect another TV") { page = .address }
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
            }
        }
        // Even larger, the address and the field for the code would only be
        // found by scrolling.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .tint(Theme.accent)
        .background(Theme.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: 1. The address

    private var address: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TVStepTitle(step: "Step 1 of 2", title: "Open this address on the TV",
                            text: "In the TV's browser, or on a laptop with a projector.")
                Group {
                    if let url {
                        Text(verbatim: "\(url.host() ?? "")\(url.port.map { ":\($0)" } ?? "")\(url.path())")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                    } else if let problem {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(problem).foregroundStyle(Theme.text)
                            Button("Try again") { Task { await load() } }
                                .fontWeight(.semibold)
                                .frame(minHeight: 44)
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("tv-address")
                .padding(.top, 14)
                if let url {
                    HStack {
                        ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                        Spacer()
                        Button {
                            UIPasteboard.general.url = url
                            copied += 1
                            AccessibilityNotification.Announcement(String(localized: "Copied")).post()
                        } label: {
                            Label(copied > 0 ? "Copied" : "Copy", systemImage: copied > 0 ? "checkmark" : "doc.on.doc")
                        }
                        .task(id: copied) {
                            guard copied > 0 else { return }
                            try? await Task.sleep(for: .seconds(2))
                            if !Task.isCancelled { copied = 0 }
                        }
                    }
                    .font(.headline)
                    .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("Enter code") { page = .code }
                .buttonStyle(MainButton())
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Theme.background)
        }
        .task { if url == nil { await load() } }
    }

    private func load() async {
        problem = nil
        do { url = try await session.screenAddress() }
        catch LiveSession.ScreenError.noPosition {
            problem = "Your phone does not know exactly where it is. Turn on location and try again in the mosque."
        } catch { problem = "Could not reach the server. Check your internet connection." }
    }

    // MARK: 3. Connected

    private func connected<B: View>(_ title: LocalizedStringKey, _ text: LocalizedStringKey, @ViewBuilder button: () -> B) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 88))
                        .foregroundStyle(Theme.accent)
                        .padding(.bottom, 16)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(text).foregroundStyle(Theme.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom) {
            button()
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Theme.background)
        }
    }
}

private struct TVStepTitle: View {
    let step: LocalizedStringKey, title: LocalizedStringKey, text: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(step)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.secondary)
            Text(title)
                .font(.title.weight(.semibold))
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 4)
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
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Button("Back", action: back)
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                    TVStepTitle(step: "Step 2 of 2", title: "Enter the code that the TV shows",
                                text: "Six digits. Then your phone connects by itself.")
                    VStack(alignment: .leading, spacing: 12) {
                        CodeDigits(code: $code)
                            .frame(maxWidth: .infinity, minHeight: 84)
                            .opacity(busy ? 0.4 : 1)
                            .overlay { if busy { ProgressView() } }
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        Text(message ?? "No code on the TV? Load the page there again.")
                            .foregroundStyle(message == nil ? Theme.secondary : Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .id("code")
                    .padding(.top, 14)
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 16)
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

/// Six digits, large. A field of UIKit: it opens the keyboard by itself, which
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
        f.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 44, weight: .semibold), maximumPointSize: 60)
        f.textColor = UIColor(Theme.text)
        f.tintColor = UIColor(Theme.accent)
        f.textAlignment = .center
        f.keyboardType = .numberPad
        f.textContentType = .oneTimeCode
        f.adjustsFontSizeToFitWidth = true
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
