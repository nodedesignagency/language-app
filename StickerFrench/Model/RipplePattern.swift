import Foundation

/// The vibrant page, as data: wide wobbly ripples in two blues, stepped on a coarse pixel grid,
/// with one tangerine ribbon sweeping through them. Every edge dissolves into a few cells of
/// dot matrix, like a riso print where two inks meet.
///
/// The ripples spread from a point far off the bottom left, so on screen they read as broad
/// diagonal sweeps rather than a target. Their bands vary in width and their outlines wobble,
/// so nothing repeats. The ribbon is placed to cross the board below the feedback line and run
/// down into the pile: the way the words travel.
///
/// Pure maths and no drawing (`PageBackdrop` draws it), so it can be checked anywhere. The
/// same size always gives the same pattern; lengths scale with the width, cells don't.
struct RipplePattern: Equatable {
    enum Ink: UInt8, CaseIterable {
        case deep, light, ribbon
    }

    /// A cell drawn as a small square of another ink over its own: where two inks meet.
    struct Dot: Equatable {
        var column: Int
        var row: Int
        var ink: Ink
    }

    /// Side of one grid cell, in points. Fixed, so the grain is the same on every screen.
    static let cellSize: CGFloat = 6
    /// Side of a dot inside its cell, in points. Whole points, so dots stay crisp at 2x and 3x.
    static let dotSize: CGFloat = 4
    /// The design was drawn on a 393 pt wide screen; lengths scale from there.
    static let referenceWidth: CGFloat = 393

    let size: CGSize
    let columns: Int
    let rows: Int
    /// Each cell's own ink, row by row.
    let inks: [Ink]
    /// Dots of another ink on top of some cells.
    let dots: [Dot]

    init(size: CGSize) {
        self.size = size
        let cell = Self.cellSize
        let columns = max(0, Int((size.width / cell).rounded(.up)))
        let rows = max(0, Int((size.height / cell).rounded(.up)))
        self.columns = columns
        self.rows = rows

        var inks = [Ink](repeating: .deep, count: columns * rows)
        var dots: [Dot] = []
        let geometry = Geometry(size: size)

        for row in 0..<rows {
            for column in 0..<columns {
                let point = CGPoint(x: (CGFloat(column) + 0.5) * cell, y: (CGFloat(row) + 0.5) * cell)
                let threshold = Self.bayer[row % 4][column % 4]
                let look = geometry.look(at: point, threshold: threshold)
                inks[row * columns + column] = look.ink
                if let dot = look.dot {
                    dots.append(Dot(column: column, row: row, ink: dot))
                }
            }
        }
        self.inks = inks
        self.dots = dots
    }

    func ink(column: Int, row: Int) -> Ink {
        inks[row * columns + column]
    }

    /// 4 × 4 ordered dither thresholds, centred in (0, 1): dots thin out evenly across an edge.
    static let bayer: [[Double]] = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
        .map { row in row.map { ($0 + 0.5) / 16 } }
}

extension RipplePattern {
    /// The geometry, in points, scaled to the screen.
    struct Geometry {
        /// Where the ripples spread from: far off the bottom left, a fixed distance below the
        /// bottom edge, so the ribbon always runs into the pile whatever the screen's height.
        var center: CGPoint
        /// Points per reference point.
        var unit: Double
        /// Width of one band, before the irregularity.
        var band = 66.0
        /// How far the outlines wobble.
        var warp = 52.0
        /// How much band widths vary (in bands), and over what distance.
        var unevenness = 0.45
        var unevennessLength = 70.0
        /// Share of a band, at its inner edge, that breaks up into the band before it.
        var fade = 0.3
        /// The ribbon runs between these two ripple distances...
        var ribbonInner = 448.0
        var ribbonOuter = 506.0
        /// ...and breaks up over this much on either side.
        var ribbonFade = 14.0

        init(size: CGSize) {
            unit = Double(max(size.width, 1) / RipplePattern.referenceWidth)
            center = CGPoint(x: -0.35 * size.width, y: size.height + 128 * CGFloat(unit))
        }

        /// How far a point is from the centre, as the ripples count it: plain distance plus a
        /// slow wobble, both in reference points.
        func distance(at point: CGPoint) -> Double {
            let x = Double(point.x) / unit
            let y = Double(point.y) / unit
            let dx = x - Double(center.x) / unit
            let dy = y - Double(center.y) / unit
            return (dx * dx + dy * dy).squareRoot() + warp * Self.wobble(x: x, y: y)
        }

        /// A few long sine waves at odd angles: smooth, organic and the same every time.
        static func wobble(x: Double, y: Double) -> Double {
            let waves: [(frequency: Double, angle: Double, phase: Double, amplitude: Double)] = [
                (0.0105, 0.7, 1.3, 1.0),
                (0.0172, 2.1, 0.4, 0.6),
                (0.0071, 4.0, 2.7, 0.9),
                (0.029, 5.3, 4.1, 0.28),
            ]
            var sum = 0.0
            for wave in waves {
                sum += wave.amplitude * sin(wave.frequency * (x * cos(wave.angle) + y * sin(wave.angle)) + wave.phase)
            }
            return sum / 2
        }

        /// The cell's own ink, and the ink of a dot on it if it sits on an edge. `threshold`
        /// is the cell's ordered-dither threshold.
        func look(at point: CGPoint, threshold: Double) -> (ink: Ink, dot: Ink?) {
            let distance = distance(at: point)

            // Ripples: even bands deep, odd bands light. Each band's inner edge breaks up into
            // the band before it.
            let position = distance / band + unevenness * sin(distance / unevennessLength + 1.7)
            let index = Int(position.rounded(.down))
            let own: Ink = index.isMultiple(of: 2) ? .deep : .light
            let before: Ink = own == .deep ? .light : .deep
            let ripple = Self.edge(own, meeting: before, depth: (position - Double(index)) / fade, threshold: threshold)

            // The ribbon, over the ripples, breaking up the same way on both of its sides.
            if distance >= ribbonInner, distance < ribbonOuter {
                let fromEdge = min(distance - ribbonInner, ribbonOuter - distance)
                return Self.edge(.ribbon, meeting: ripple.ink, depth: fromEdge / ribbonFade, threshold: threshold)
            }
            let outside = distance < ribbonInner ? ribbonInner - distance : distance - ribbonOuter
            let nearRibbon = Self.edge(ripple.ink, meeting: .ribbon, depth: outside / ribbonFade, threshold: threshold)
            return nearRibbon.ink == .ribbon || nearRibbon.dot == .ribbon ? nearRibbon : ripple
        }

        /// How `own` breaks up where it meets `other`, `depth` of the way (0 to 1) in from the
        /// edge. First whole cells of `other` in a stepped dither that thins out, then single
        /// small specks of it: a quarter of the cells at most, so two specks never touch.
        static func edge(_ own: Ink, meeting other: Ink, depth: Double, threshold: Double) -> (ink: Ink, dot: Ink?) {
            guard own != other, depth >= 0, depth < 1 else { return (own, nil) }
            if depth < 0.5 {
                return (threshold > depth * 2 ? other : own, nil)
            }
            return (own, threshold > 0.5 + 0.5 * depth ? other : nil)
        }
    }
}
