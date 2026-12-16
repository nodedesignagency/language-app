import Foundation

/// The six sticker materials. Every word on the board gets one; the rendering lives in `StickerView`.
enum StickerStyle: CaseIterable, Hashable, Sendable {
    /// Puffy bubble letters on a soft pink chip.
    case puffy
    /// Pixel font on a bold blue chip.
    case pixel
    /// Handwritten word on a yellow sticky note with a strip of tape.
    case stickyNote
    /// Chunky black type on a lime chip.
    case chunky
    /// Chrome / metallic sticker.
    case chrome
    /// Serif italic on a torn cream paper scrap.
    case paperScrap

    /// Phrases at least this long are set on two balanced lines, so wide words don't crowd the board.
    var wrapThreshold: Int {
        self == .stickyNote ? 8 : 11
    }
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
    /// Resting tilt on the board, in degrees.
    let homeTilt: Double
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

    /// The lines printed on the sticker.
    var lines: [String] { text.balancedLines(threshold: style.wrapThreshold) }
}

/// Ballistic fall for a decoy when the sentence is solved: a little hop, then gravity.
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

extension String {
    /// Splits a phrase into two lines of similar length once it reaches `threshold` characters.
    /// "s'il vous plaît" → ["s'il vous", "plaît"]. Single words are never split.
    func balancedLines(threshold: Int) -> [String] {
        let words = split(separator: " ").map(String.init)
        guard count >= threshold, words.count > 1 else { return [self] }

        var best = 1
        var bestDifference = Int.max
        for split in 1..<words.count {
            let left = words[..<split].joined(separator: " ").count
            let right = words[split...].joined(separator: " ").count
            let difference = abs(left - right)
            if difference < bestDifference {
                best = split
                bestDifference = difference
            }
        }
        return [
            words[..<best].joined(separator: " "),
            words[best...].joined(separator: " "),
        ]
    }
}
