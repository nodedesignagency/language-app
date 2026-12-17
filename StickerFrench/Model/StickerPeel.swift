import Foundation

/// How far a word sticker is peeled off the sheet, and which corner lifts.
///
/// Press a sticker and the end nearest your finger lifts at a corner; pull it and the peel
/// deepens until the sticker comes free. It stays peeled while you carry it and smooths flat
/// again wherever it lands. The view draws it with `PeelFold`.
///
/// Word stickers are wide and short, so the fold line runs almost top to bottom, tilted a
/// little toward the corner under the finger: the flap folds back across the word, like a
/// label peeled from its end, instead of flipping up off the top of it.
struct StickerPeel: Equatable, Sendable {
    /// 0 is flat on the sheet, 1 is peeled as far as it goes while held. Springs may overshoot
    /// either way; `PeelFold` clamps.
    var amount: Double
    /// From the sticker's middle toward the corner that lifts, in sticker points. Any length.
    var dx: Double
    var dy: Double

    /// The right end, leaning toward the bottom corner: where a thumb catches a sticker.
    static let defaultDirection = direction(degrees: 8 + 16 * 0.35, right: true, down: true)
    static let flat = StickerPeel(amount: 0, dx: defaultDirection.dx, dy: defaultDirection.dy)

    /// Just pressed: the corner lifts.
    static let pressedAmount = 0.6
    /// Pulling this far (points) peels the sticker off completely.
    static let pullDistance: Double = 30

    /// How peeled a held sticker is after the finger has pulled `pulled` points.
    static func amount(pulled: Double) -> Double {
        pressedAmount + (1 - pressedAmount) * min(1, max(0, pulled) / pullDistance)
    }

    /// The end nearest the finger lifts, leaning toward the corner nearest it. `touch` is the
    /// finger's offset from the sticker's center in sticker points; `size` is the sticker's
    /// frame. Near the middle, the right end and the bottom corner. The lean stays between 8°
    /// and 24°, so the flap always lands back on the word.
    static func direction(touch: CGPoint, size: CGSize) -> (dx: Double, dy: Double) {
        guard size.width > 0, size.height > 0 else { return defaultDirection }
        let nx = max(-1, min(1, Double(touch.x) / (Double(size.width) / 2)))
        var ny = max(-1, min(1, Double(touch.y) / (Double(size.height) / 2)))
        if abs(ny) < 0.2 { ny = 0.35 }
        return direction(degrees: 8 + 16 * abs(ny), right: nx > -0.15, down: ny > 0)
    }

    private static func direction(degrees: Double, right: Bool, down: Bool) -> (dx: Double, dy: Double) {
        let angle = degrees * .pi / 180
        return (right ? cos(angle) : -cos(angle), down ? sin(angle) : -sin(angle))
    }
}

/// The fold line of a peel on a sticker of a given size, in the sticker's own points
/// (top-left origin, y down). Everything past the line, on the corner's side, is lifted and
/// folded back over the sticker, so its white backing shows.
struct PeelFold: Equatable, Sendable {
    /// Unit vector from the sticker's middle toward the lifted corner.
    let nx: Double
    let ny: Double
    /// Where the fold line crosses the axis through the center, measured from the center along
    /// (`nx`, `ny`). Points further out than this are peeled.
    let line: Double
    /// How far the peel reaches past the fold line: 0 when flat.
    let depth: Double

    /// The visible outline starts about this far inside the sticker's frame.
    static let inset: Double = 4
    /// How far into the word a held sticker peels, in points, past the `lead`.
    static let minDepth: Double = 9
    static let maxDepth: Double = 24
    /// The outline's rounded corner: the fold crosses this much before it reaches any letter.
    static let lead: Double = 5

    init(size: CGSize, peel: StickerPeel) {
        let width = Double(size.width), height = Double(size.height)
        var dx = peel.dx, dy = peel.dy
        var length = hypot(dx, dy)
        if !(length > 0.001) {
            (dx, dy) = StickerPeel.defaultDirection
            length = hypot(dx, dy)
        }
        nx = dx / length
        ny = dy / length

        // The sticker's extent along the peel direction, from its middle to its far corner.
        let reach = abs(nx) * max(0, width / 2 - Self.inset) + abs(ny) * max(0, height / 2 - Self.inset)
        // Held, about a seventh of the word lifts and folds back over the next seventh: enough
        // to read as peeled on a short word, never so much that a long one loses its ending.
        // The first few points only cross the round, empty corner of the outline.
        let held = Self.lead + min(Self.maxDepth, max(Self.minDepth, 0.15 * 2 * reach))
        depth = max(0, min(1.15, peel.amount)) * max(0, held)
        line = reach - depth
    }

    var isFlat: Bool { depth < 0.25 }

    /// Signed distance from the fold line, in points. Positive is on the peeled side.
    func distance(_ point: CGPoint, size: CGSize) -> Double {
        let x = Double(point.x) - Double(size.width) / 2
        let y = Double(point.y) - Double(size.height) / 2
        return x * nx + y * ny - line
    }

    /// Mirror image across the fold line: where a peeled point lands once folded back.
    func reflect(_ point: CGPoint, size: CGSize) -> CGPoint {
        let d = distance(point, size: size)
        return CGPoint(x: Double(point.x) - 2 * d * nx, y: Double(point.y) - 2 * d * ny)
    }

    /// The reflection as affine coefficients: x' = a·x + c·y + tx, y' = b·x + d·y + ty.
    func reflection(size: CGSize) -> (a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double) {
        // x' = x − 2·(n·(x − center) − line)·n
        let k = 2 * (line + nx * Double(size.width) / 2 + ny * Double(size.height) / 2)
        return (1 - 2 * nx * nx, -2 * nx * ny, -2 * nx * ny, 1 - 2 * ny * ny, k * nx, k * ny)
    }

    /// The point on the fold line closest to the center, and the point the peel reaches.
    func crease(size: CGSize) -> (start: CGPoint, end: CGPoint) {
        let cx = Double(size.width) / 2, cy = Double(size.height) / 2
        return (
            CGPoint(x: cx + nx * line, y: cy + ny * line),
            CGPoint(x: cx + nx * (line + max(depth, 1)), y: cy + ny * (line + max(depth, 1)))
        )
    }

    /// `rect`, grown by `margin`, cut by the fold line: the side still on the sheet, or the
    /// peeled side. Empty if nothing is left on that side.
    func polygon(in rect: CGRect, margin: Double, peeledSide: Bool) -> [CGPoint] {
        let r = rect.insetBy(dx: -margin, dy: -margin)
        let corners = [
            CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
            CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY),
        ]
        let size = rect.size
        let origin = rect.origin
        // Distance in the rect's own space, so the sticker's center is the rect's center.
        func side(_ p: CGPoint) -> Double {
            let d = distance(CGPoint(x: p.x - origin.x, y: p.y - origin.y), size: size)
            return peeledSide ? d : -d
        }
        // One pass of Sutherland–Hodgman: keep where side ≥ 0.
        var output: [CGPoint] = []
        for index in corners.indices {
            let current = corners[index]
            let next = corners[(index + 1) % corners.count]
            let a = side(current), b = side(next)
            if a >= 0 { output.append(current) }
            if (a >= 0) != (b >= 0) {
                let t = a / (a - b)
                output.append(CGPoint(
                    x: Double(current.x) + t * (Double(next.x) - Double(current.x)),
                    y: Double(current.y) + t * (Double(next.y) - Double(current.y))
                ))
            }
        }
        return output
    }
}
