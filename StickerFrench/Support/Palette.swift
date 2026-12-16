import SwiftUI

extension Color {
    /// `Color(hex: 0xFF8AB4)`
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

enum Palette {
    // Paper & ink
    static let paper = Color(hex: 0xF3EEE4)
    static let paperDot = Color(hex: 0x1B1A17, opacity: 0.09)
    static let paperGlow = Color(hex: 0xFFC9DE)
    static let ink = Color(hex: 0x17161A)

    // Sticker materials
    static let pinkChipTop = Color(hex: 0xFFD8E7)
    static let pinkChipBottom = Color(hex: 0xFFB2CD)
    static let pinkInkTop = Color(hex: 0xFF8AB4)
    static let pinkInkBottom = Color(hex: 0xE3155F)
    static let pinkExtrude = Color(hex: 0x9E0F3E)
    static let electricBlue = Color(hex: 0x1F2BFF)
    static let navy = Color(hex: 0x0A0F6B)
    static let noteTop = Color(hex: 0xFFE96B)
    static let noteBottom = Color(hex: 0xFFD83B)
    static let noteCurl = Color(hex: 0xE5BD1E)
    static let lime = Color(hex: 0xC9F53B)
    static let cream = Color(hex: 0xFBF4E1)
    static let creamInk = Color(hex: 0x3A2C22)
    static let ruledBlue = Color(hex: 0x7FA7E8, opacity: 0.38)
    static let marginRed = Color(hex: 0xF0857F, opacity: 0.55)
    static let starYellow = Color(hex: 0xFFD43B)
    static let starOrange = Color(hex: 0xFFB01F)
    static let heartPink = Color(hex: 0xFF5C93)
    static let heartRed = Color(hex: 0xE8174F)
    static let tapePink = Color(hex: 0xFFB8D4)
    static let tapeBlue = Color(hex: 0xBFE7FF)
    static let tapeMint = Color(hex: 0xC6F2D9)

    // Feedback (white text on `error` is 4.8:1; ink on `lime` is 14:1)
    static let error = Color(hex: 0xD92D3A)
    static let success = Color(hex: 0x1FA34A)
    static let accentTop = Color(hex: 0x4D68FF)
    static let accentBottom = Color(hex: 0x2236F2)
}
