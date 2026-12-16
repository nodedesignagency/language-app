import SwiftUI

/// Rectangle with stepped, 8-bit corners.
struct PixelRect: Shape {
    var step: CGFloat = 4

    func path(in r: CGRect) -> Path {
        let s = step
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 2 * s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.minY + s))
        p.closeSubpath()
        return p
    }
}

/// A scrap of paper with torn left and right edges. Same seed, same tear.
struct TornPaper: Shape {
    var seed: UInt64

    func path(in r: CGRect) -> Path {
        var rng = SeededGenerator(seed: seed)
        var p = Path()

        // Top edge: a gentle wobble.
        p.move(to: CGPoint(x: r.minX + 2, y: r.minY + CGFloat(rng.double(in: 0...1.5))))
        var x = r.minX + 14
        while x < r.maxX - 4 {
            p.addLine(to: CGPoint(x: x, y: r.minY + CGFloat(rng.double(in: 0...1.5))))
            x += 14
        }
        // Right edge: torn.
        var y = r.minY
        while y < r.maxY {
            p.addLine(to: CGPoint(x: r.maxX - CGFloat(rng.double(in: 0...4)), y: y))
            y += 4.5
        }
        // Bottom edge: wobble.
        x = r.maxX - 4
        while x > r.minX + 4 {
            p.addLine(to: CGPoint(x: x, y: r.maxY - CGFloat(rng.double(in: 0...1.5))))
            x -= 14
        }
        // Left edge: torn.
        y = r.maxY
        while y > r.minY {
            p.addLine(to: CGPoint(x: r.minX + CGFloat(rng.double(in: 0...4)), y: y))
            y -= 4.5
        }
        p.closeSubpath()
        return p
    }
}

/// Faint notebook ruling plus a red margin line, for the paper scrap.
struct RuledLines: Shape {
    var spacing: CGFloat = 9

    func path(in r: CGRect) -> Path {
        var p = Path()
        var y = r.minY + spacing
        while y < r.maxY {
            p.move(to: CGPoint(x: r.minX, y: y))
            p.addLine(to: CGPoint(x: r.maxX, y: y))
            y += spacing
        }
        return p
    }
}

/// A strip of washi tape with zig-zag torn ends.
struct TapeShape: Shape {
    var teeth = 4
    var depth: CGFloat = 2.5

    func path(in r: CGRect) -> Path {
        let tooth = r.height / CGFloat(teeth)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        for i in 0..<teeth {
            let top = r.minY + tooth * CGFloat(i)
            p.addLine(to: CGPoint(x: r.maxX - depth, y: top + tooth / 2))
            p.addLine(to: CGPoint(x: r.maxX, y: top + tooth))
        }
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        for i in 0..<teeth {
            let bottom = r.maxY - tooth * CGFloat(i)
            p.addLine(to: CGPoint(x: r.minX + depth, y: bottom - tooth / 2))
            p.addLine(to: CGPoint(x: r.minX, y: bottom - tooth))
        }
        p.closeSubpath()
        return p
    }
}

/// Star with `points` tips. Five points and a deep inner radius make a classic star;
/// many points and a shallow one make a sunburst badge.
struct Starburst: Shape {
    var points = 5
    var innerRatio: CGFloat = 0.5

    func path(in r: CGRect) -> Path {
        let center = CGPoint(x: r.midX, y: r.midY)
        let outer = min(r.width, r.height) / 2
        var p = Path()
        for i in 0..<(points * 2) {
            let angle = Double(i) * .pi / Double(points) - .pi / 2
            let radius = i.isMultiple(of: 2) ? outer : outer * innerRatio
            let point = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

struct HeartShape: Shape {
    func path(in r: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height)
        }
        var p = Path()
        p.move(to: pt(0.5, 1.0))
        p.addCurve(to: pt(0.0, 0.34), control1: pt(0.36, 0.86), control2: pt(0.0, 0.62))
        p.addCurve(to: pt(0.5, 0.2), control1: pt(0.0, 0.02), control2: pt(0.42, -0.04))
        p.addCurve(to: pt(1.0, 0.34), control1: pt(0.58, -0.04), control2: pt(1.0, 0.02))
        p.addCurve(to: pt(0.5, 1.0), control1: pt(1.0, 0.62), control2: pt(0.64, 0.86))
        p.closeSubpath()
        return p
    }
}

/// Four-point twinkle with pinched sides.
struct SparkleShape: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        let w = r.width / 2, h = r.height / 2
        let pinch: CGFloat = 0.16
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - h))
        p.addQuadCurve(to: CGPoint(x: c.x + w, y: c.y), control: CGPoint(x: c.x + w * pinch, y: c.y - h * pinch))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + h), control: CGPoint(x: c.x + w * pinch, y: c.y + h * pinch))
        p.addQuadCurve(to: CGPoint(x: c.x - w, y: c.y), control: CGPoint(x: c.x - w * pinch, y: c.y + h * pinch))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - h), control: CGPoint(x: c.x - w * pinch, y: c.y - h * pinch))
        p.closeSubpath()
        return p
    }
}

/// Bottom-right page curl for the sticky note.
struct CornerCurl: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Hand-drawn arrow curving up and to the left, ending in an open arrowhead.
struct DoodleArrow: Shape {
    func path(in r: CGRect) -> Path {
        let start = CGPoint(x: r.maxX - r.width * 0.08, y: r.maxY - r.height * 0.18)
        let end = CGPoint(x: r.minX + r.width * 0.16, y: r.minY + r.height * 0.06)
        var p = Path()
        p.move(to: start)
        p.addCurve(
            to: end,
            control1: CGPoint(x: r.midX, y: r.maxY + r.height * 0.12),
            control2: CGPoint(x: r.minX - r.width * 0.04, y: r.midY + r.height * 0.1)
        )
        p.move(to: CGPoint(x: end.x - 8, y: end.y + 7))
        p.addLine(to: end)
        p.addLine(to: CGPoint(x: end.x + 7, y: end.y + 8))
        return p
    }
}

/// A loose marker squiggle.
struct Squiggle: Shape {
    var loops = 4

    func path(in r: CGRect) -> Path {
        let step = r.width / CGFloat(loops)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        for i in 0..<loops {
            let x0 = r.minX + step * CGFloat(i)
            let up = i.isMultiple(of: 2)
            p.addQuadCurve(
                to: CGPoint(x: x0 + step, y: r.midY),
                control: CGPoint(x: x0 + step / 2, y: up ? r.minY : r.maxY)
            )
        }
        return p
    }
}

/// Doodled smiley face (stroke it).
struct SmileyDoodle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(ellipseIn: r.insetBy(dx: 2, dy: 2))
        let eye = r.width * 0.07
        p.addEllipse(in: CGRect(x: r.minX + r.width * 0.33 - eye / 2, y: r.minY + r.height * 0.36, width: eye, height: eye * 1.4))
        p.addEllipse(in: CGRect(x: r.minX + r.width * 0.67 - eye / 2, y: r.minY + r.height * 0.36, width: eye, height: eye * 1.4))
        p.move(to: CGPoint(x: r.minX + r.width * 0.28, y: r.minY + r.height * 0.6))
        p.addQuadCurve(
            to: CGPoint(x: r.minX + r.width * 0.72, y: r.minY + r.height * 0.6),
            control: CGPoint(x: r.midX, y: r.minY + r.height * 0.86)
        )
        return p
    }
}
