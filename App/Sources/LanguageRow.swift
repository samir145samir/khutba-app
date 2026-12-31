import SwiftUI
import UIKit

/// A row with a language; a tap anywhere on it opens the menu to change it.
///
/// Not a Picker: SwiftUI builds the open menu of a Picker anew whenever the
/// screen around it is drawn (every megabyte of the download, every sentence
/// of the khutbah), and the list jumps back to its beginning. The menu of a
/// UIButton stays as it is until another language is chosen.
struct LanguageRow: View {
    let title: String
    let languages: [AppLanguage]
    @Binding var selection: String
    var color = Theme.accent
    var minHeight: CGFloat = 50
    /// Left and right of the text; part of the row, so it can be tapped too.
    static let margin: CGFloat = 20
    var leading: CGFloat = LanguageRow.margin
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Group {
            // Side by side there is no room for both at the largest text.
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) { label; value }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                LabeledContent { value } label: { label }
            }
        }
        .padding(.vertical, 8)
        .padding(.leading, leading)
        .padding(.trailing, Self.margin)
        .frame(minHeight: minHeight)
        .accessibilityHidden(true)   // the button speaks for the row
        .overlay { LanguageMenu(title: title, name: name, languages: languages, selection: $selection) }
    }

    private var label: some View { Text(verbatim: title).foregroundStyle(Theme.text) }

    private var value: some View {
        HStack(spacing: 5) {
            Text(verbatim: name).lineLimit(1).minimumScaleFactor(0.6)   // no word is split
            Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.medium))
        }
        .foregroundStyle(color)
    }

    private var name: String { languages.first { $0.code == selection }?.name ?? "" }
}

/// An invisible button over the row.
private struct LanguageMenu: UIViewRepresentable {
    let title: String
    let name: String
    let languages: [AppLanguage]
    @Binding var selection: String

    func makeUIView(context: Context) -> MenuButton {
        let button = MenuButton(type: .custom)
        button.showsMenuAsPrimaryAction = true
        button.preferredMenuElementOrder = .fixed   // also when the menu opens upwards
        return button
    }

    func updateUIView(_ button: MenuButton, context: Context) {
        button.choose = { selection = $0 }
        // A new menu would move an open one back to its beginning.
        guard button.shown != selection else { return }
        button.shown = selection
        button.accessibilityLabel = title
        button.accessibilityValue = name
        button.menu = UIMenu(options: .singleSelection, children: languages.map { language in
            UIAction(title: language.name, state: language.code == selection ? .on : .off) { [weak button] _ in
                button?.choose(language.code)
            }
        })
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MenuButton, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

private final class MenuButton: UIButton {
    var shown: String?
    var choose: (String) -> Void = { _ in }

    /// At the language, not in the middle of the row.
    override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
        let y = super.menuAttachmentPoint(for: configuration).y
        return CGPoint(x: effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.minX + LanguageRow.margin : bounds.maxX - LanguageRow.margin, y: y)
    }
}
