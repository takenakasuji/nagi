import AppKit
import SwiftUI

/// Every colour the app draws with, named by role, light and dark together.
///
/// This stands in for an asset catalog: compiling one needs `actool`, which only
/// ships with a full Xcode, and this project builds with the Command Line Tools
/// alone. The effect is the same — each value is a single dynamic `NSColor` that
/// AppKit re-resolves when the appearance changes, so views never ask which
/// appearance they are in and never write a hex value.
@MainActor
enum Palette {
    static let windowBackground = dynamic(light: 0xF6F6F3, dark: 0x232322)
    /// Popover and settings group.
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x2E2E2C)

    static let textPrimary = dynamic(light: 0x1F1F1D, dark: 0xECEBE7)
    static let textBody = dynamic(light: 0x2A2A27, dark: 0xE4E3DF)
    /// Labels, icons, times.
    static let textSecondary = dynamic(light: 0x6B6A65, dark: 0xA8A7A1)
    /// Placeholders, Markdown punctuation, disabled controls.
    static let textFaint = dynamic(light: 0x6F6E69, dark: 0x8F8E88)

    static let accent = dynamic(light: 0x1F7A72, dark: 0x8FC7C0)
    static let onAccent = dynamic(light: 0xFFFFFF, dark: 0x10201E)
    /// Only ever on an icon; the message beside it keeps a text colour.
    static let warning = NSColor.systemOrange
    static let closeButton = dynamic(light: 0xFF5F57, dark: 0xFF5F57)
    static let toggleKnob = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF)
    /// The chosen segment of the appearance control.
    static let segmentSelection = overlay(light: (1, 1), dark: (1, 0.22))

    static let textSelection = overlay(light: (0, 0.12), dark: (1, 0.18))

    static let separator = ink(0.07)
    static let windowBorder = ink(0.10)
    static let popoverBorder = ink(0.12)
    static let tagBorder = ink(0.18)
    /// The filename field under the pointer or in use.
    static let field = overlay(light: (0, 0.06), dark: (1, 0.07))
    static let controlBorder = ink(0.12)
    static let groupBorder = ink(0.06)
    static let selection = ink(0.08)
    /// The stash button while its list is open.
    static let pressed = ink(0.09)
    static let codeSurface = ink(0.08)
    static let chip = ink(0.05)
    static let disabledFill = ink(0.07)
    static let badge = ink(0.12)
    static let keycap = ink(0.10)
    static let toggleOff = ink(0.18)

    private static func dynamic(light: Int, dark: Int) -> NSColor {
        NSColor(name: nil) { $0.isDark ? NSColor(rgb: dark) : NSColor(rgb: light) }
    }

    /// Black in light, white in dark, at the same strength.
    private static func ink(_ alpha: CGFloat) -> NSColor {
        overlay(light: (0, alpha), dark: (1, alpha))
    }

    private static func overlay(
        light: (white: CGFloat, alpha: CGFloat),
        dark: (white: CGFloat, alpha: CGFloat)
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            let tone = appearance.isDark ? dark : light
            return NSColor(srgbRed: tone.white, green: tone.white, blue: tone.white, alpha: tone.alpha)
        }
    }
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

private extension NSColor {
    convenience init(rgb: Int) {
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension NSColor {
    /// The same dynamic colour for SwiftUI.
    var ui: Color { Color(nsColor: self) }
}
