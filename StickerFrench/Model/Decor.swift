import Foundation

/// Colors for decoration stickers (the view maps them to gradients).
enum DecorTint: Hashable, Sendable {
    case sunny
    case bubblegum
    case cobalt
    case mint
    case lavender
}

/// Faces for the blob characters.
enum BlobMood: Hashable, Sendable {
    /// Eyes closed, content.
    case calm
    /// A correct word.
    case happy
    /// A wrong word.
    case oops
    /// Sentence solved.
    case love
}

/// Café things as die-cut puffy stickers: the board's decorations. Each is an image in the
/// asset catalog (`Decor…`), generated in Magnific with the word stickers as the style
/// reference (pastel face, an outline of the same hue, a thin white rim) and cut out along
/// its rim. They replaced the stock star, heart and cup icons and the blob (the owner's call).
enum CafeArt: String, CaseIterable, Hashable, Sendable {
    case croissant, cafeCreme, sugarCube, macaron, baguette, painAuChocolat

    var assetName: String {
        switch self {
        case .croissant: "DecorCroissant"
        case .cafeCreme: "DecorCafeCreme"
        case .sugarCube: "DecorSugarCube"
        case .macaron: "DecorMacaron"
        case .baguette: "DecorBaguette"
        case .painAuChocolat: "DecorPainAuChocolat"
        }
    }

    /// Its size on the board, in points: the asset's own, rim to rim.
    var boardSize: CGSize {
        switch self {
        case .croissant: CGSize(width: 62, height: 52)
        case .cafeCreme: CGSize(width: 62, height: 52)
        case .sugarCube: CGSize(width: 49, height: 50)
        case .macaron: CGSize(width: 54, height: 50)
        case .baguette: CGSize(width: 64, height: 59)
        case .painAuChocolat: CGSize(width: 60, height: 50)
        }
    }

    /// The same art `width` points wide.
    func size(width: CGFloat) -> CGSize {
        CGSize(width: width, height: width * boardSize.height / boardSize.width)
    }
}

/// Non-interactive decoration, in the same die-cut style as the words. Falls into the pile
/// like a word, but is never draggable and is hidden from VoiceOver.
enum DecorKind: Hashable, Sendable {
    /// An SF Symbol cut out with a white border.
    case symbol(String, DecorTint)
    /// A little blob character.
    case blob(BlobMood, DecorTint)
    /// A café sticker (`CafeArt`).
    case art(CafeArt)

    var size: CGSize {
        switch self {
        case .symbol: CGSize(width: 56, height: 56)
        case .blob: CGSize(width: 54, height: 50)
        case .art(let art): art.boardSize
        }
    }
}

/// A decoration sticker on the board. It drops into the pile with the words.
struct DecorItem: Identifiable, Hashable, Sendable {
    /// Shared with its physics body.
    let id: String
    let kind: DecorKind
}
