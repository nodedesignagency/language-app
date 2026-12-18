import SwiftUI

/// Every UI motion on the screen is a spring. Short responses and a little bounce keep it
/// snappy and toy-like rather than floaty. Things that fall use gravity instead: the stickers
/// raining into a pile run in `PhysicsWorld` (tuned in `PhysicsWorld.Tuning`), and the pile
/// falling away at the end in `FallParams`.
enum Motion {
    /// Sticker peels off the sheet on touch-down.
    static let lift = Animation.spring(response: 0.22, dampingFraction: 0.62)
    /// A corner peeling up under the finger, and peeling further as the finger pulls.
    static let peel = Animation.spring(response: 0.24, dampingFraction: 0.68)
    /// A peeled sticker smoothing flat again where it lands. No bounce: it's pressed down.
    static let layDown = Animation.spring(response: 0.36, dampingFraction: 0.84)
    /// Drag tilt relaxing back to zero when the finger stops.
    static let settle = Animation.spring(response: 0.26, dampingFraction: 0.78)
    /// Correct word gliding from the finger into its slot and settling, without a bounce. The
    /// tray settles and the sentence makes room on the same spring.
    static let dropIntoSlot = Animation.spring(response: 0.36, dampingFraction: 0.86)
    /// A sticker settling back to board size as it lets go, and the lesson changing.
    static let returnHome = Animation.spring(response: 0.42, dampingFraction: 0.66)
    /// Tray glow, lift and red flash.
    static let tray = Animation.spring(response: 0.26, dampingFraction: 0.62)
    /// Feedback line swapping messages, and Replay and Continue appearing.
    static let pill = Animation.spring(response: 0.32, dampingFraction: 0.74)
    /// The blob popping in beside a feedback message, a little bouncy.
    static let react = Animation.spring(response: 0.36, dampingFraction: 0.52)
    /// "Parfait !" slapping onto the screen.
    static let slap = Animation.spring(response: 0.42, dampingFraction: 0.5)
    /// The page turning to the success state and back: the exercise slides up off the screen and
    /// the receipt rises into its place as one strip. Smooth, settling without a visible bounce.
    static let pageTurn = Animation.spring(response: 0.62, dampingFraction: 0.88)
    /// Reduce Motion: a quick, critically damped snap. No overshoot, no travel.
    static let snap = Animation.spring(response: 0.2, dampingFraction: 1)
}

extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    /// The whole lesson screen. The pile, the slots, the tray and the board all live here.
    static var lesson: NamedCoordinateSpace { .named("lesson") }
    /// The tray card, measured from inside its lift transform.
    static var tray: NamedCoordinateSpace { .named("tray") }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }

    func isClose(to other: CGRect, tolerance: CGFloat = 0.5) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}
