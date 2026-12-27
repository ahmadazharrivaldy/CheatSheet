import SwiftUI
import AppKit

// MARK: - Appearance and accent color

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    /// nil follows the macOS appearance
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum Accent: String, CaseIterable, Identifiable {
    case blue, purple, pink, red, orange, green
    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue: return Color(nsColor: .systemBlue)
        case .purple: return Color(nsColor: .systemPurple)
        case .pink: return Color(nsColor: .systemPink)
        case .red: return Color(nsColor: .systemRed)
        case .orange: return Color(nsColor: .systemOrange)
        case .green: return Color(nsColor: .systemGreen)
        }
    }
}

extension Color {
    /// The accent color chosen in Settings (used instead of the macOS accent color)
    static var theme: Color { Settings.shared.accent.color }

    /// `dark` in dark mode, the darker `light` (0xRRGGBB) in light mode so text stays readable on white
    static func adaptive(light: Int, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua { return dark }
            return NSColor(srgbRed: CGFloat((light >> 16) & 0xFF) / 255,
                           green: CGFloat((light >> 8) & 0xFF) / 255,
                           blue: CGFloat(light & 0xFF) / 255, alpha: 1)
        })
    }
}
