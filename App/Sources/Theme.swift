import SwiftUI
import UIKit

/// Warm beige by day, night blue and gold by night.
enum Theme {
    static let background = dynamic(light: 0xF4EEE3, dark: 0x0C1726)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x14243A)
    static let quranCard = dynamic(light: 0xFBF5E8, dark: 0x1A2A40)
    static let text = dynamic(light: 0x1E2430, dark: 0xF1ECE2)
    static let secondary = dynamic(light: 0x6B6458, dark: 0x9AA6B8)
    static let gold = dynamic(light: 0xA9782C, dark: 0xD8AE5A)
    static let hairline = dynamic(light: 0xE6DCCB, dark: 0x22344E)
    static let live = dynamic(light: 0xC2402F, dark: 0xE2604E)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? uiColor(dark) : uiColor(light) })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
