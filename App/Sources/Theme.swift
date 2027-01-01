import SwiftUI
import UIKit

/// Sage by day, graphite by night, one green accent.
/// The accent marks only what matters: live, buttons, Quran verses.
enum Theme {
    static let background = dynamic(light: 0xE8EEEA, dark: 0x000000)
    /// Slightly lifted surface: Quran box, settings rows, search field.
    static let card = dynamic(light: 0xF4F7F5, dark: 0x1C1C1E)
    static let text = dynamic(light: 0x13201A, dark: 0xF2F2F7)
    static let secondary = dynamic(light: 0x4F6157, dark: 0xA6A6AD)
    /// The khutbah that is not new any more. Most people read a few sentences
    /// behind, so it is nearly as strong as the new text (10:1).
    static let read = dynamic(light: 0x2C3B33, dark: 0xD6D6DC)
    /// The line beside a block that is not new any more.
    static let quietLine = dynamic(light: 0xA9C3B4, dark: 0x2F5A40)
    /// The quietest text. Still 4.5:1 on every surface (older eyes, dim screens).
    static let tertiary = dynamic(light: 0x5C6F65, dark: 0x98989F)
    /// Text and symbols on the accent colour.
    static let onAccent = dynamic(light: 0xFFFFFF, dark: 0x000000)
    /// The circle on a notice, and the symbol in it.
    static let warning = dynamic(light: 0xF6E3B8, dark: 0x3D2F0B)
    static let warningSymbol = dynamic(light: 0x7A5200, dark: 0xF2C14E)
    /// The row that is chosen.
    static let chosen = dynamic(light: 0xDDEDE4, dark: 0x1E3327)
    static let hairline = dynamic(light: 0xD3DDD7, dark: 0x38383A)
    static let accent = dynamic(light: 0x0A7A4B, dark: 0x30D158)
    /// Soft accent tint behind Quran verses and the selected tab.
    static let accentSoft = dynamic(light: 0xF4F7F5, dark: 0x1E3327)
    static let live = accent
    /// Marks what was said of a longer hadith, like a soft yellow pen.
    static let mark = dynamic(light: 0xF9E7A8, dark: 0x5F5B30)
    static let markedText = dynamic(light: 0x13201A, dark: 0xFFF6D8)
    static let markSwatch = dynamic(light: 0xF0D36B, dark: 0x7F7539)
    static let markText = dynamic(light: 0x6B5300, dark: 0xF3E3A6)
    /// Deep green light behind the glass button (the app's signature).
    static let glow = dynamic(light: 0x7CC4A0, dark: 0x0F6B43)
    /// The main button, with white text.
    static let button = dynamic(light: 0x0A7A4B, dark: 0x0F6B43)
    /// Ends the khutbah, with white text.
    static let end = dynamic(light: 0xC4241B, dark: 0xD9281E)
    /// Cards that lie over the page, and the quiet button on them.
    static let sheet = dynamic(light: 0xF4F7F5, dark: 0x1C1C1E)
    /// A small button in a row, with green text (4.5:1).
    static let smallButton = dynamic(light: 0xE8EEEA, dark: 0x38383A)
    static let quietButton = dynamic(light: 0xDCE5E0, dark: 0x38383A)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? uiColor(dark) : uiColor(light) })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
