import SwiftUI
import UIKit

// MARK: - A page behind another page

/// "Back" stays at the top left while the page scrolls below it. The caller
/// shows it in a NavigationStack or as a cover; both end with `dismiss`.
struct InkSubpage<Content: View>: View {
    var title: Text?
    /// Nil: closes the page.
    var back: (() -> Void)?
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let title {
                    title
                        .ink(.title)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 22)
                }
                content()
            }
            .ink(.body)
            .foregroundStyle(InkColor.ink)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.top, 26)
            .padding(.bottom, 60)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            InkTopBar(back: leave).background(InkColor.paper.ignoresSafeArea(edges: .top))
        }
        .background(InkColor.paper.ignoresSafeArea())
        .inkWithoutBar()
    }

    private func leave() { if let back { back() } else { dismiss() } }
}

/// "Back" on one side and the steps of the page on the other, as words. Each
/// word stands on paper, so a picture can lie behind them.
struct InkTopBar<Steps: View>: View {
    let back: () -> Void
    @ViewBuilder var steps: () -> Steps

    var body: some View {
        HStack(spacing: 0) {
            Button("Back", action: back)
                .buttonStyle(InkTopButton())
                .padding(.horizontal, 12)
                .background(InkColor.paper, ignoresSafeAreaEdges: [])
            Spacer(minLength: 8)
            steps()
                .buttonStyle(InkTopButton())
                .padding(.horizontal, 12)
                .background(InkColor.paper, ignoresSafeAreaEdges: [])
        }
        .padding(.horizontal, 16)
    }
}

extension InkTopBar where Steps == EmptyView {
    init(back: @escaping () -> Void) { self.init(back: back) { EmptyView() } }
}

extension View {
    /// A page with its own "Back": without the bar of iOS, but a swipe from the
    /// edge still leads back.
    func inkWithoutBar() -> some View {
        toolbar(.hidden, for: .navigationBar).background(InkSwipeBack())
    }

    /// Keeps the lowest 122 points free for the menu (InkMenu.room), of which
    /// iOS keeps 34 by itself on phones without a home button.
    func inkRoomForMenu() -> some View { safeAreaPadding(.bottom, 88) }

    /// A picture at the top edge gets pale behind the clock.
    func inkPaleBehindClock() -> some View {
        overlay(alignment: .top) {
            LinearGradient(stops: [.init(color: InkColor.paper.opacity(0.94), location: 0), .init(color: InkColor.paper.opacity(0.86), location: 0.72),
                                   .init(color: InkColor.paper.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: InkScreen.topEdge + 10)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Text that scrolls does not run through the clock.
    func inkPaperBehindClock() -> some View {
        overlay(alignment: .top) {
            InkColor.paper.ignoresSafeArea(edges: .top).frame(height: 0).accessibilityHidden(true)
        }
    }
}

/// iOS switches the swipe off together with its bar.
private struct InkSwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Finder { Finder() }
    func updateUIViewController(_ finder: Finder, context: Context) {}

    final class Finder: UIViewController {
        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.delegate = Keeper.shared
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        }
    }

    /// On the first page there is nothing to go back to: a swipe there would freeze the app.
    private final class Keeper: NSObject, UIGestureRecognizerDelegate {
        static let shared = Keeper()

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pages = recognizer.view?.next as? UINavigationController else { return false }
            return pages.viewControllers.count > 1 && pages.transitionCoordinator == nil
        }
    }
}

// MARK: - Small parts of such pages

/// A quiet sentence below a group of rows.
struct InkHint: View {
    let text: Text

    init(_ text: LocalizedStringKey) { self.text = Text(text) }
    init(verbatim text: String) { self.text = Text(verbatim: text) }

    var body: some View {
        text
            .ink(.small)
            .foregroundStyle(InkColor.quiet)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
    }
}

/// A small step in the page, only strong words: "Copy", "Good", "Load".
struct InkWords: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .ink(InkRole(size: 18, weight: 600, line: 1.25))
                .foregroundStyle(InkColor.ink)
                .frame(minWidth: 44, minHeight: 50)
                .contentShape(Rectangle())
                .opacity(enabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
        }
    }
}

/// Something is on its way, nobody knows how long: a short red thread runs to and fro.
struct InkRunningLine: View {
    var height: CGFloat = 3

    var body: some View {
        InkClock(rate: 30, still: 0.8) { time in
            GeometryReader { room in
                let part = 0.5 - 0.5 * cos(time * Double.pi / 1.6)
                Capsule()
                    .fill(InkColor.red)
                    .frame(width: room.size.width * 0.38, height: height)
                    .offset(x: room.size.width * 0.62 * CGFloat(part))
            }
        }
        .frame(height: height)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - A few steps right below the word that was tapped

private struct InkDropMenu<Inside: View>: ViewModifier {
    let title: LocalizedStringKey
    /// From the right edge to the word, where more words stand beside it.
    let trailing: CGFloat
    @Binding var shown: Bool
    @ViewBuilder let inside: () -> Inside
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(shown)
            .overlay {
                ZStack(alignment: .topTrailing) {
                    if shown {
                        InkColor.shade
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture { shown = false }
                            .accessibilityHidden(true)
                        Button(title) { shown = false }
                            .buttonStyle(InkTopButton())
                            .padding(.horizontal, 12)
                            .background(InkColor.paper)
                            .padding(.trailing, trailing)
                            .accessibilityHidden(true)
                    }
                    // Stays when closed: a step such as "Share" still needs its button.
                    panel
                        .opacity(shown ? 1 : 0)
                        .allowsHitTesting(shown)
                        .accessibilityHidden(!shown)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .animation(.easeOut(duration: 0.15), value: shown)
            }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) { inside() }
            .frame(width: typeSize.isAccessibilitySize ? 330 : 240)
            .background(InkColor.ink, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .padding(.top, 48)
            .padding(.trailing, 16)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { shown = false }
    }
}

extension View {
    func inkDropMenu<Inside: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>, trailing: CGFloat = 16,
                                   @ViewBuilder content: @escaping () -> Inside) -> some View {
        modifier(InkDropMenu(title: title, trailing: trailing, shown: isPresented, inside: content))
    }
}

/// A row of such a menu: paper on ink.
struct InkDropStep: ButtonStyle {
    var line = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .ink(.second)
            .multilineTextAlignment(.leading)
            .foregroundStyle(InkColor.onInk)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .bottom) { if line { InkLine(color: InkColor.oldThread) } }
            .padding(.horizontal, 20)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
