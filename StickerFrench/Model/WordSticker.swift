import Foundation

/// The six sticker colorways: puffy pastel SF Pro Rounded letters with a saturated outline of
/// the same hue and a thin white rim. The colors live in `StickerView`.
enum StickerStyle: CaseIterable, Hashable, Sendable {
    case pink
    case lavender
    case sky
    case mint
    case peach
    case butter
}

/// A word sticker on the board, with everything about it that doesn't depend on screen geometry.
struct WordSticker: Identifiable, Hashable, Sendable {
    enum Role: Hashable, Sendable {
        /// A correct word; `slot` is its index in the sentence.
        case target(slot: Int)
        /// A wrong word, with the "why" line for the hint pill.
        case decoy(reason: String)
    }

    let id: String
    let text: String
    let role: Role
    let style: StickerStyle
    /// Small tilt once placed in the tray, in degrees, so the finished sentence still looks hand-stuck.
    let slotTilt: Double
    /// Per-sticker seed for details such as torn edges and tape angle.
    let variant: UInt64

    var slot: Int? {
        if case .target(let slot) = role { return slot }
        return nil
    }

    var reason: String? {
        if case .decoy(let reason) = role { return reason }
        return nil
    }

    var isTarget: Bool { slot != nil }
}

/// Ballistic fall for a decoy or decoration when the sentence is solved: a little hop, then
/// gravity, straight off the bottom of the screen. No collisions: the pile is breaking up.
struct FallParams: Equatable, Sendable {
    /// Seconds after the fall starts before this sticker lets go (the stagger).
    var delay: Double
    /// Horizontal drift, points per second.
    var vx: Double
    /// Initial vertical speed, points per second. Negative means a hop upward.
    var vy: Double
    /// Spin, degrees per second.
    var spin: Double

    static let gravity: Double = 2600
    /// Past this many seconds every decoy is well below the screen, so time stops advancing.
    static let maxDuration: Double = 1.8

    func displacement(at time: Double) -> (dx: Double, dy: Double, spin: Double) {
        let t = max(0, min(time, Self.maxDuration) - delay)
        return (vx * t, vy * t + 0.5 * Self.gravity * t * t, spin * t)
    }
}

