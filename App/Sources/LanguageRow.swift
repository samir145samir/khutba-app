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

    var body: some View {
        LabeledContent {
            HStack(spacing: 5) {
                Text(verbatim: name)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.medium))
            }
            .foregroundStyle(color)
        } label: {
            Text(verbatim: title).foregroundStyle(Theme.text)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 50)
        .accessibilityHidden(true)   // the button speaks for the row
        .overlay { LanguageMenu(title: title, name: name, languages: languages, selection: $selection) }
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
        return CGPoint(x: effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.minX : bounds.maxX, y: y)
    }
}
