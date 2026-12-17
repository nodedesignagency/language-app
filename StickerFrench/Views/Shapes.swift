import SwiftUI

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

/// A plump blob with a soft dip on top, like a squishy heart.
struct BlobShape: Shape {
    func path(in r: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height)
        }
        var p = Path()
        p.move(to: pt(0.5, 0.13))
        p.addCurve(to: pt(0.93, 0.32), control1: pt(0.63, 0.0), control2: pt(0.88, 0.05))
        p.addCurve(to: pt(0.84, 0.88), control1: pt(1.0, 0.55), control2: pt(0.98, 0.78))
        p.addCurve(to: pt(0.16, 0.88), control1: pt(0.64, 1.02), control2: pt(0.36, 1.02))
        p.addCurve(to: pt(0.07, 0.32), control1: pt(0.02, 0.78), control2: pt(0.0, 0.55))
        p.addCurve(to: pt(0.5, 0.13), control1: pt(0.12, 0.05), control2: pt(0.37, 0.0))
        p.closeSubpath()
        return p
    }
}

/// A small heart, for heart eyes.
enum HeartPath {
    static func path(in r: CGRect) -> Path {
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
