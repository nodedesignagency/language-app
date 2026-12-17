import Foundation

/// Colors for decoration stickers (the view maps them to gradients).
enum DecorTint: Hashable, Sendable {
    case sunny
    case bubblegum
    case cobalt
    case mint
    case lavender
}

/// Faces for the blob characters: the mascot reacts with these, and one sits on the board.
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

/// Non-interactive decoration, in the same die-cut style as the words. Never draggable,
/// hidden from VoiceOver.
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

struct DecorPlacement: Identifiable, Hashable, Sendable {
    let id: Int
    let kind: DecorKind
    /// Center in the lesson coordinate space.
    let center: CGPoint
    /// Degrees.
    let tilt: Double
    /// Word stickers are laid out around obstacles instead of on top of them.
    let isObstacle: Bool

    /// Its key in the entrance drop, next to the word stickers' ids.
    var dropID: String { "decor\(id)" }

    var frame: CGRect {
        CGRect(
            x: center.x - kind.size.width / 2,
            y: center.y - kind.size.height / 2,
            width: kind.size.width,
            height: kind.size.height
        )
    }
}
