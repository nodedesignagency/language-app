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

/// The entrance: a sticker drops in from above the screen, straight down onto its spot on the
/// board. Measured off the reference drop: it's already falling fast when it appears, gravity
/// takes it the rest of the way, and it lands with a small hop while its tilt springs back to
/// rest.
struct DropIn: Equatable, Sendable {
    /// Seconds after the drop starts before this sticker appears (the stagger).
    var delay: Double
    /// Points it falls, from where it appears above the screen down to its spot.
    var height: Double
    /// Degrees it's turned away from its resting tilt when it lands.
    var wobble: Double
    /// Degrees per second it turns while falling.
    var spin: Double

    /// Points per second squared. The reference drop measures about 1,400.
    static let gravity: Double = 1500
    /// It's already moving this fast when it appears, so it enters quickly instead of drifting in.
    static let entrySpeed: Double = 620
    /// Seconds from touchdown until it's still.
    static let landing: Double = 0.5

    var fallDuration: Double {
        let v = Self.entrySpeed, g = Self.gravity
        return (-v + (v * v + 2 * g * max(0, height)).squareRoot()) / g
    }

    var impactSpeed: Double { Self.entrySpeed + Self.gravity * fallDuration }

    /// Seconds after the drop starts when this sticker is at rest on its spot.
    var end: Double { delay + fallDuration + Self.landing }

    /// Where it is relative to its spot, `time` seconds after the drop started.
    func pose(at time: Double) -> DropPose {
        let t = time - delay
        guard t >= 0 else { return DropPose(isHidden: true, isResting: false) }

        let fall = fallDuration
        if t < fall {
            let fallen = Self.entrySpeed * t + 0.5 * Self.gravity * t * t
            return DropPose(dy: fallen - height, angle: wobble + spin * (t - fall), isResting: false)
        }

        let u = t - fall
        guard u < Self.landing else { return DropPose() }

        // A small hop off the paper, then a smaller one.
        let hop = min(9, 2 + impactSpeed * 0.005)
        var dy = 0.0
        if u < 0.15 {
            let p = u / 0.15
            dy = -hop * 4 * p * (1 - p)
        } else if u < 0.24 {
            let p = (u - 0.15) / 0.09
            dy = -hop * 0.25 * 4 * p * (1 - p)
        }

        // The tilt springs back to rest with a little overshoot.
        let omega = 2 * Double.pi / 0.34
        let zeta = 0.42
        let damped = omega * (1 - zeta * zeta).squareRoot()
        let decay = exp(-zeta * omega * u)
        let angle = wobble * decay * (cos(damped * u) + zeta * omega / damped * sin(damped * u))
        return DropPose(dy: dy, angle: angle, isResting: false)
    }
}

/// A dropping sticker's offset from its spot at one moment.
struct DropPose: Equatable, Sendable {
    /// Points, negative is above the spot.
    var dy: Double = 0
    /// Degrees added to its resting tilt.
    var angle: Double = 0
    /// Not dropped in yet: waiting above the screen.
    var isHidden = false
    /// Landed and still: it can be picked up.
    var isResting = true
}
