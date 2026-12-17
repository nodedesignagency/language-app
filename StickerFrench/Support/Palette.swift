import SwiftUI

extension Color {
    /// `Color(hex: 0x2340E0)`
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Cream grid paper, one cobalt accent, candy-colored stickers.
enum Palette {
    // Paper
    static let paper = Color(hex: 0xF2EEE6)
    static let gridLine = Color(hex: 0xE3DDD2)
    static let card = Color.white

    // Ink
    static let cobalt = Color(hex: 0x2340E0)
    static let cobaltLight = Color(hex: 0x5A78FF)
    static let ink = Color(hex: 0x1B2052)
    static let inkSoft = Color(hex: 0x1B2052, opacity: 0.5)
    static let line = Color(hex: 0xCFC8BB)
    static let track = Color(hex: 0xE4DED4)

    // Feedback (tinted backgrounds with dark text: all well above 4.5:1)
    static let success = Color(hex: 0x1FA866)
    static let successBackground = Color(hex: 0xDDF6E8)
    static let successInk = Color(hex: 0x0D6136)
    static let error = Color(hex: 0xE5484D)
    static let errorBackground = Color(hex: 0xFFE3E0)
    static let errorInk = Color(hex: 0xA61B1B)

    // Shadows
    static let shadow = Color(hex: 0x3A3020)
}
