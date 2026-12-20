import SwiftUI

/// Gemeinsame Marken-Farbtokens (aus dem Dark-Theme der Alt-App) –
/// identisch zu `BrandColors` in Flutter.
enum Brand {
    static let background = Color(hex: 0xFF05080F)
    static let card = Color(hex: 0xFF111827)
    static let cardAlt = Color(hex: 0xFF182236)
    static let accent = Color(hex: 0xFF3D6BFF)
    static let accentText = Color(hex: 0xFF7C9BFF)
    static let text = Color(hex: 0xFFF3F5FA)
    static let muted = Color(hex: 0xFF8D97AD)
    static let success = Color(hex: 0xFF2FD98E)
    static let warning = Color(hex: 0xFFF5B83D)
    static let error = Color(hex: 0xFFFF6B6B)
    static let info = Color(hex: 0xFF5AA8FF)

    static let radiusCard: CGFloat = 22
    static let radiusField: CGFloat = 14
    static let gap: CGFloat = 14
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
