import CoreText
import SwiftUI

/// The bundled sticker fonts (all OFL or Apache licensed, see /Licenses).
/// Raw values are PostScript names.
enum StickerFont: String, CaseIterable {
    /// Puffy bubble letters.
    case modak = "Modak"
    /// Pixel font.
    case silkscreen = "Silkscreen-Bold"
    /// Marker handwriting.
    case permanentMarker = "PermanentMarker-Regular"
    /// Chunky grotesk.
    case archivoBlack = "ArchivoBlack-Regular"
    /// Chrome display caps.
    case bungee = "Bungee-Regular"
    /// Serif italic.
    case instrumentSerifItalic = "InstrumentSerif-Italic"

    /// Fixed size. Stickers are physical objects, so they ignore Dynamic Type on purpose.
    func fixed(_ size: CGFloat) -> Font {
        FontRegistry.registerBundledFonts()
        return .custom(rawValue, fixedSize: size)
    }

    /// Scales with Dynamic Type, for UI text.
    func scaled(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        FontRegistry.registerBundledFonts()
        return .custom(rawValue, size: size, relativeTo: style)
    }
}

/// Registers every font file in the app bundle with Core Text. Doing it at runtime means
/// no `UIAppFonts` Info.plist entry to keep in sync, and it works in SwiftUI previews too.
enum FontRegistry {
    private static let registration: Void = {
        guard let root = Bundle.main.resourceURL,
              let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        else { return }
        for case let url as URL in files where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    /// Safe to call any number of times; the work happens once.
    static func registerBundledFonts() {
        _ = registration
    }
}
