import SwiftUI

/// SF Pro Rounded, everywhere.
extension Font {
    /// Scales with Dynamic Type. For UI text.
    static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .rounded, weight: weight)
    }

    /// Fixed size. Stickers are physical objects, so they ignore Dynamic Type on purpose.
    static func roundedFixed(_ size: CGFloat, weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
