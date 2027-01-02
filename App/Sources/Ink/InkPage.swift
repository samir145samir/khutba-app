import SwiftUI
import UIKit

// MARK: - A whole page: picture, title, text, buttons at the bottom

/// The picture fills what is left above the words. On a small phone the picture
/// gets smaller first; words and buttons never do. When even that is not enough
/// (very large text) the page scrolls and the buttons stay at the bottom; at the
/// largest sizes the words need the room of the picture, to be seen at once.
struct InkPage<Picture: View, Details: View, Buttons: View>: View {
    let title: LocalizedStringKey
    /// For a question that must be read first: the buttons come after the last sentence.
    var readFirst = false
    @ViewBuilder var picture: () -> Picture
    @ViewBuilder var details: () -> Details
    @ViewBuilder var buttons: () -> Buttons
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                picture()
                    .frame(maxWidth: .infinity, minHeight: 110, idealHeight: 110, maxHeight: .infinity)
                    .ignoresSafeArea(edges: .top)
                words.layoutPriority(1)
                foot.layoutPriority(1)
            }
            if readFirst {
                ScrollView {
                    VStack(spacing: 0) {
                        words
                        foot
                    }
                }
                .scrollIndicatorsFlash(onAppear: true)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        if typeSize < .accessibility3 {
                            picture().frame(maxWidth: .infinity).frame(height: 190)
                        }
                        words
                    }
                }
                .scrollIndicatorsFlash(onAppear: true)   // there is more below
                .ignoresSafeArea(edges: typeSize < .accessibility3 ? .top : [])
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    foot.background(InkColor.paper.ignoresSafeArea(edges: .bottom))
                }
            }
        }
        .background(InkColor.paper.ignoresSafeArea())
        .geometryGroup()   // words and paper come in together
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .ink(.title)
                .foregroundStyle(InkColor.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            details()
        }
        .ink(.body)
        .foregroundStyle(InkColor.ink)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, 16)
    }

    private var foot: some View {
        VStack(spacing: 8) { buttons() }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .inkAboveEdge()
    }
}

private struct InkAboveEdge: ViewModifier {
    @State private var edge: CGFloat = 34

    func body(content: Content) -> some View {
        content
            // 48 above the edge of the screen where iOS keeps 34 for itself, 24 with a home button.
            .padding(.bottom, edge > 0 ? 14 : 24)
            .onAppear { edge = InkScreen.bottomEdge }
    }
}

enum InkScreen {
    /// The height of the clock and what surrounds it.
    @MainActor static var topEdge: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.keyWindow?.safeAreaInsets.top ?? 59
    }

    /// What iOS keeps free at the bottom: 0 on phones with a home button.
    @MainActor static var bottomEdge: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.keyWindow?.safeAreaInsets.bottom ?? 34
    }
}

extension View {
    /// The distance of the lowest button from the edge of the screen.
    func inkAboveEdge() -> some View { modifier(InkAboveEdge()) }
}

// MARK: - A sheet from below

/// Lies at the bottom of a dimmed page. Put into an overlay, or use `inkSheet`.
struct InkSheet<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            inside
            ScrollView { inside }.scrollIndicatorsFlash(onAppear: true)   // there is more below
        }
        // Question and answers are to be seen at once: here the text grows less.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .background(InkColor.sheet.ignoresSafeArea(edges: .bottom))
        .geometryGroup()   // words and paper come in together
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var inside: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .ink(.body)
            .foregroundStyle(InkColor.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.top, 30)
            .inkAboveEdge()
    }
}

private struct InkSheetOver<Inside: View>: ViewModifier {
    @Binding var shown: Bool
    let closes: Bool
    @ViewBuilder let inside: () -> Inside
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var slide: AnyTransition { reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .bottom) }

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(shown)
            .overlay {
                ZStack(alignment: .bottom) {
                    if shown {
                        InkColor.shade
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture { if closes { shown = false } }
                            .accessibilityHidden(true)
                            .transition(.opacity)
                        InkSheet(content: inside)
                            .accessibilityAction(.escape) { if closes { shown = false } }
                            .transition(slide)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .animation(.easeOut(duration: 0.28), value: shown)
            }
    }
}

extension View {
    /// `closes`: a tap beside the sheet closes it.
    func inkSheet<Inside: View>(isPresented: Binding<Bool>, closes: Bool = true,
                                @ViewBuilder content: @escaping () -> Inside) -> some View {
        modifier(InkSheetOver(shown: isPresented, closes: closes, inside: content))
    }
}

/// "Delete this khutbah?": a question, what happens then, the red answer, the way back.
struct InkQuestion: View {
    let title: LocalizedStringKey
    var text: LocalizedStringKey?
    let yes: LocalizedStringKey
    var no: LocalizedStringKey = "Cancel"
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        Text(title).ink(.question).accessibilityAddTraits(.isHeader)
        if let text {
            Text(text).foregroundStyle(InkColor.quiet).padding(.top, 12)
        }
        Button(action: confirm) { Text(yes) }
            .buttonStyle(InkButton(.end))
            .padding(.top, 26)
        Button(action: cancel) { Text(no) }
            .buttonStyle(InkButton(.second))
            .padding(.top, 8)
    }
}

// MARK: - Live, Archive, Settings

/// The menu at the bottom: three words, the chosen one strong. Lies over the
/// page; pages that scroll leave `room` free at their end.
struct InkMenu<Page: Hashable>: View {
    struct Item {
        let page: Page
        let title: LocalizedStringKey

        init(_ page: Page, _ title: LocalizedStringKey) { self.page = page; self.title = title }
    }

    let items: [Item]
    @Binding var chosen: Page
    /// Paper behind it, for pages that scroll below.
    var onPaper = false
    /// On a narrow phone the words stand closer, clear of the trunk.
    private var gap: CGFloat { UIScreen.main.bounds.width < 390 ? 11 : 14 }

    /// From the edge of the screen up to the top of the menu, and a little air.
    static var room: CGFloat { 122 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                button(items[i])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28 - gap)
        .padding(.bottom, InkScreen.bottomEdge > 0 ? 26 : 12)
        .background { if onPaper { InkColor.paper.ignoresSafeArea(edges: .bottom) } }
    }

    private func button(_ item: Item) -> some View {
        let on = item.page == chosen
        return Button { chosen = item.page } label: {
            Text(item.title)
                .ink(on ? .menuChosen : .menu)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(on ? InkColor.ink : InkColor.quiet)
                .padding(.horizontal, gap)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(item.title) }
    }
}
