import SwiftUI
#if os(macOS)
import AppKit

enum Appearance: String, CaseIterable, Codable {
    case system, light, dark

    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var native: NSAppearance? {
        scheme.flatMap { NSAppearance(named: $0 == .dark ? .darkAqua : .aqua) }
    }
}

#else
import UIKit
#endif

/// Resolve against the drawing environment, including panels and the widget extension.
enum AtempoTheme {
    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
        #else
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
        #endif
    }

    static let paper = adaptive(light: 0xF7F4ED, dark: 0x100F0E)
    static let surface = adaptive(light: 0xEDE8DD, dark: 0x1C1B18)
    static let ink = adaptive(light: 0x25221D, dark: 0xF4F0E8)
    static let muted = adaptive(light: 0x615B51, dark: 0xBEB8AE)
    static let accent = adaptive(light: 0x705330, dark: 0xE2D5C0)
    static let onAccent = paper
    static let line = adaptive(light: 0xCEC6B8, dark: 0x44413C)
    static let focus = adaptive(light: 0x376551, dark: 0xABC7B3)
    static let violet = adaptive(light: 0x715780, dark: 0xBFB3C9)
    static let amber = adaptive(light: 0x924D26, dark: 0xD1A175)
    static let pink = adaptive(light: 0x974758, dark: 0xD49EA3)
    static let cyan = adaptive(light: 0x336578, dark: 0x96BAC7)
    static let rock = adaptive(light: 0x574739, dark: 0xFAEBD3)
    static let backpack = adaptive(light: 0xF3EADB, dark: 0x3B332B)
}
