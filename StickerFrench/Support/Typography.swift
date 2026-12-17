import SwiftUI

/// Three voices, all Apple system fonts:
/// - display: New York (serif) for the sentence you're translating, like a page in a book;
/// - label: SF Mono, lowercase, for small UI labels and buttons;
/// - rounded: SF Pro Rounded for stickers and body text.
/// To go back to SF Pro Rounded everywhere, return `.rounded` from `display` and `label`.
extension Font {
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }

    static func label(_ style: Font.TextStyle, weight: Font.Weight = .medium) -> Font {
        .system(style, design: .monospaced, weight: weight)
    }

    /// Scales with Dynamic Type. For UI text.
    static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .rounded, weight: weight)
    }

    /// Fixed size. Stickers are physical objects, so they ignore Dynamic Type on purpose.
    static func roundedFixed(_ size: CGFloat, weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
