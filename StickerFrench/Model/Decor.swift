import Foundation

/// Non-interactive scrapbook decoration. Never draggable, hidden from VoiceOver.
enum DecorKind: Hashable, Sendable {
    case star
    case heart
    case smiley
    case squiggle
    case sparkles
    case checker
    /// A hand-drawn arrow pointing up at the tray, with a scribbled label.
    case arrow(label: String)

    var size: CGSize {
        switch self {
        case .star: CGSize(width: 54, height: 54)
        case .heart: CGSize(width: 50, height: 46)
        case .smiley: CGSize(width: 40, height: 40)
        case .squiggle: CGSize(width: 74, height: 26)
        case .sparkles: CGSize(width: 34, height: 30)
        case .checker: CGSize(width: 96, height: 64)
        case .arrow: CGSize(width: 118, height: 58)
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

    var frame: CGRect {
        CGRect(
            x: center.x - kind.size.width / 2,
            y: center.y - kind.size.height / 2,
            width: kind.size.width,
            height: kind.size.height
        )
    }
}
