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

/// Non-interactive decoration, in the same die-cut style as the words. Falls into the pile
/// like a word, but is never draggable and is hidden from VoiceOver.
enum DecorKind: Hashable, Sendable {
    /// An SF Symbol cut out with a white border.
    case symbol(String, DecorTint)
    /// A little blob character.
    case blob(BlobMood, DecorTint)

    var size: CGSize {
        switch self {
        case .symbol: CGSize(width: 56, height: 56)
        case .blob: CGSize(width: 54, height: 50)
        }
    }
}

/// A decoration sticker on the board. It drops into the pile with the words.
struct DecorItem: Identifiable, Hashable, Sendable {
    /// Shared with its physics body.
    let id: String
    let kind: DecorKind
}
