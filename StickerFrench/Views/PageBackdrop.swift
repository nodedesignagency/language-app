import SwiftUI
import UIKit

/// The page behind everything, in the chosen style.
struct PageBackdrop: View {
    let style: PageStyle

    var body: some View {
        switch style {
        case .ripple: RippleBackdrop()
        case .crayon: CrayonBackdrop()
        case .paper: PaperBackground()
        }
    }
}

/// `RipplePattern`, drawn once per screen size into a bitmap and then only shown, so it never
/// redraws while stickers move over it.
private struct RippleBackdrop: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            if let image = RippleArt.image(size: proxy.size, scale: displayScale) {
                Image(decorative: image, scale: displayScale)
            } else {
                RippleArt.placeholder
            }
        }
        .accessibilityHidden(true)
    }
}

/// The ripple page's colors and its drawing.
@MainActor
enum RippleArt {
    /// Each ink at the top and at the bottom of the screen. The blues drift from violet at the
    /// top to cobalt at the bottom; the ribbon warms from tangerine to a redder orange.
    static func colors(for ink: RipplePattern.Ink) -> (top: UInt32, bottom: UInt32) {
        switch ink {
        case .deep: (0x3A2ED6, 0x263EE0)
        case .light: (0x5A4CF0, 0x3D62FA)
        case .ribbon: (0xFF8048, 0xFF6638)
        }
    }

    /// Shown for the one frame before the size is known: the deep blue.
    static let placeholder = LinearGradient(
        colors: [Color(hex: colors(for: .deep).top), Color(hex: colors(for: .deep).bottom)],
        startPoint: .top,
        endPoint: .bottom
    )

    private static var cache: [String: CGImage] = [:]

    static func image(size: CGSize, scale: CGFloat) -> CGImage? {
        guard size.width >= 1, size.height >= 1, scale > 0 else { return nil }
        let key = "\(Int((size.width * scale).rounded()))x\(Int((size.height * scale).rounded()))@\(scale)"
        if let cached = cache[key] { return cached }

        let pattern = RipplePattern(size: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { context in
            draw(pattern, in: context.cgContext)
        }
        guard let image = rendered.cgImage else { return nil }
        // Rotation and split view bring new sizes; a handful is plenty to keep.
        if cache.count >= 6 { cache.removeAll() }
        cache[key] = image
        return image
    }

    /// The deep blue everywhere, then the light and ribbon cells, then the dots on top. Each
    /// ink's cells (or dots) are one path, filled with that ink's top-to-bottom gradient.
    private static func draw(_ pattern: RipplePattern, in context: CGContext) {
        let cell = RipplePattern.cellSize
        let inset = (cell - RipplePattern.dotSize) / 2
        let bounds = CGRect(origin: .zero, size: pattern.size)

        var cells: [RipplePattern.Ink: CGMutablePath] = [:]
        var dots: [RipplePattern.Ink: CGMutablePath] = [:]
        for ink in RipplePattern.Ink.allCases {
            cells[ink] = CGMutablePath()
            dots[ink] = CGMutablePath()
        }
        for row in 0..<pattern.rows {
            for column in 0..<pattern.columns {
                let ink = pattern.ink(column: column, row: row)
                guard ink != .deep else { continue }
                let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                cells[ink]?.addRect(rect)
            }
        }
        for dot in pattern.dots {
            let rect = CGRect(x: CGFloat(dot.column) * cell, y: CGFloat(dot.row) * cell, width: cell, height: cell)
            dots[dot.ink]?.addRect(rect.insetBy(dx: inset, dy: inset))
        }

        fill(CGPath(rect: bounds, transform: nil), with: .deep, in: context, height: bounds.height)
        for ink in [RipplePattern.Ink.light, .ribbon] {
            if let path = cells[ink], !path.isEmpty {
                fill(path, with: ink, in: context, height: bounds.height)
            }
        }
        for ink in RipplePattern.Ink.allCases {
            if let path = dots[ink], !path.isEmpty {
                fill(path, with: ink, in: context, height: bounds.height)
            }
        }
    }

    private static func fill(_ path: CGPath, with ink: RipplePattern.Ink, in context: CGContext, height: CGFloat) {
        let (top, bottom) = colors(for: ink)
        let colors = [cgColor(top), cgColor(bottom)] as CFArray
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1])
        else { return }
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(
            gradient,
            start: .zero,
            end: CGPoint(x: 0, y: height),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        context.restoreGState()
    }

    private static func cgColor(_ hex: UInt32) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// The painted alternative: oil pastel and wax crayon strokes in the same blues and violets,
/// with a few tangerine and pink flecks (`CrayonPage` in the asset catalog, generated in
/// Magnific). A wash of deep blue calms it, so it reads as texture behind the cards rather
/// than as a picture. Filled to the screen without changing anyone's layout.
private struct CrayonBackdrop: View {
    var body: some View {
        Color.clear
            .overlay {
                Image("CrayonPage")
                    .resizable()
                    .scaledToFill()
            }
            .overlay {
                Color(hex: 0x2A28B8).opacity(0.3)
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
