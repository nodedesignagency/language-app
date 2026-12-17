import SwiftUI

extension Color {
    /// `Color(hex: 0x5E5AD6)`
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

/// Warm greige paper, ink, one periwinkle accent, pastel stickers.
enum Palette {
    // Page & surfaces
    static let page = Color(hex: 0xEEEAE3)
    static let pageDeep = Color(hex: 0xE8E3DA)
    static let surface = Color(hex: 0xFBFAF7)
    /// Soft fill for quiet controls (close button, counter, secondary button).
    static let control = Color(hex: 0xE2DDD3)

    // Ink
    static let ink = Color(hex: 0x1D1C22)
    static let inkSoft = Color(hex: 0x1D1C22, opacity: 0.56)
    static let inkFaint = Color(hex: 0x1D1C22, opacity: 0.2)

    // Accent (periwinkle). Text-safe on the page: 4.9:1.
    static let accent = Color(hex: 0x5B57D6)
    static let accentMid = Color(hex: 0xA6A3EE)
    static let accentSoft = Color(hex: 0xDCDAF7)

    // Feedback (tinted surfaces with dark text: all well above 4.5:1)
    static let success = Color(hex: 0x1E9E63)
    static let successSoft = Color(hex: 0xDDF3E7)
    static let successInk = Color(hex: 0x0F6A3F)
    static let error = Color(hex: 0xD9475A)
    static let errorSoft = Color(hex: 0xFBE3E4)
    static let errorInk = Color(hex: 0xA3202F)

    /// Warm shadow tone: shadows pick up the paper's warmth instead of going gray.
    static let shadow = Color(hex: 0x5A4C38)
}
