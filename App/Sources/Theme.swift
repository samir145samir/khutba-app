import SwiftUI
import UIKit

/// Ink on paper, by day and by night, with one red thread (InkColor). Red means
/// "now" or "chosen"; the button that really ends or deletes is red too.
enum Theme {
    static let background = dynamic(light: 0xF5F4F2, dark: 0x0D0B0B)
    /// Slightly lifted surface: Quran box, settings rows, search field.
    static let card = dynamic(light: 0xEBE8E3, dark: 0x1B1717)
    static let text = dynamic(light: 0x171514, dark: 0xF2EEEA)
    static let secondary = dynamic(light: 0x4F4A47, dark: 0xB8B2AD)
    /// The khutbah that is not new any more. Most people read a few sentences
    /// behind, so it is nearly as strong as the new text (10:1).
    static let read = dynamic(light: 0x2E2A28, dark: 0xD9D4CF)
    /// The line beside a block that is not new any more.
    static let quietLine = dynamic(light: 0x8A837E, dark: 0x7D756E)
    /// The quietest text. Still 4.5:1 on every surface (older eyes, dim screens).
    static let tertiary = dynamic(light: 0x625C58, dark: 0xA39C96)
    /// Text and symbols on the accent colour.
    static let onAccent = dynamic(light: 0xF5F4F2, dark: 0x171514)
    /// The circle on a notice, and the symbol in it.
    static let warning = dynamic(light: 0xEBE8E3, dark: 0x1B1717)
    static let warningSymbol = dynamic(light: 0x171514, dark: 0xF2EEEA)
    /// The row that is chosen.
    static let chosen = dynamic(light: 0xEBE8E3, dark: 0x1B1717)
    static let hairline = dynamic(light: 0xD9D5D0, dark: 0x322D2B)
    static let accent = dynamic(light: 0x171514, dark: 0xF2EEEA)
    /// Behind Quran verses.
    static let accentSoft = dynamic(light: 0xEBE8E3, dark: 0x1B1717)
    /// What is said right now, and what is chosen.
    static let live = dynamic(light: 0xA81C34, dark: 0xE0566A)
    /// Marks what was said of a longer hadith, like a soft yellow pen.
    static let mark = dynamic(light: 0xF7E39A, dark: 0x5F5B30)
    static let markedText = dynamic(light: 0x171514, dark: 0xFFF6D8)
    static let markSwatch = dynamic(light: 0xF0D36B, dark: 0x8F8340)
    static let markText = dynamic(light: 0x4F4A47, dark: 0xD9D4CF)
    /// The main button, with `onAccent` text.
    static let button = dynamic(light: 0x171514, dark: 0xF2EEEA)
    /// Ends the khutbah, with white text.
    static let end = dynamic(light: 0xA81C34, dark: 0xA81C34)
    /// Cards that lie over the page, and the quiet button on them.
    static let sheet = dynamic(light: 0xF5F4F2, dark: 0x191515)
    /// A small button in a row, with ink (4.5:1).
    static let smallButton = dynamic(light: 0xEBE8E3, dark: 0x2E2826)
    static let quietButton = dynamic(light: 0xEBE8E3, dark: 0x2E2826)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? uiColor(dark) : uiColor(light) })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
