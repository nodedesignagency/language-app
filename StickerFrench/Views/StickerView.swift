import SwiftUI

/// One word sticker: puffy pastel SF Pro Rounded letters, a saturated outline of the same hue
/// that wraps the whole word, a thin white rim, a little depth underneath, and layered warm
/// shadows that spread out when the sticker is lifted.
///
/// Value-only and `Equatable`: on the board it is wrapped in `.equatable()`, so a sticker
/// that isn't moving is never redrawn while another one is dragged.
struct StickerView: View, Equatable {
    let text: String
    let style: StickerStyle
    var variant: UInt64 = 0
    var lifted = false
    /// Peeled off the sheet while held: a corner folds back to show the backing.
    var peel: StickerPeel = .flat

    static let fontSize = WordSticker.fontSize

    /// The page: on the garden the art carries its grain, so the peel looks up that bitmap.
    @Environment(\.pageStyle) private var page

    /// The sticker's own values; the page comes from the environment and updates it by itself.
    static func == (lhs: StickerView, rhs: StickerView) -> Bool {
        lhs.text == rhs.text && lhs.style == rhs.style && lhs.variant == rhs.variant
            && lhs.lifted == rhs.lifted && lhs.peel == rhs.peel
    }

    var body: some View {
        let artKey = PuffyLabel.bakeKey(lines: [text], fontSize: Self.fontSize, ink: style.ink, grain: page.grainsStickers)
        PuffyLabel(lines: [text], fontSize: Self.fontSize, ink: style.ink)
            .modifier(PeelEffect(peel: peel, artKey: artKey))
            // Peels up quickly under the finger; smooths flat a little more slowly where it lands.
            .animation(peel.amount > 0 ? Motion.peel : Motion.layDown, value: peel)
            .stickerShadow(lifted: lifted)
    }
}

extension View {
    /// Three stacked warm shadows: a tight contact line where the vinyl meets the paper, a short
    /// soft one, and a wide faint ambient one. Lifted, they spread out and fall further away.
    /// On the garden page they're deep ink instead, and stronger (`PageStyle.stickerShadow`).
    func stickerShadow(lifted: Bool = false) -> some View {
        modifier(StickerShadow(lifted: lifted))
    }
}

private struct StickerShadow: ViewModifier {
    let lifted: Bool

    @Environment(\.pageStyle) private var page

    func body(content: Content) -> some View {
        let (tone, strength) = page.stickerShadow
        content
            .shadow(color: tone.opacity((lifted ? 0.10 : 0.24) * strength), radius: lifted ? 1 : 0.4, x: 0, y: lifted ? 1 : 0.6)
            .shadow(color: tone.opacity((lifted ? 0.10 : 0.10) * strength), radius: lifted ? 6 : 2, x: 0, y: lifted ? 7 : 1.5)
            .shadow(color: tone.opacity((lifted ? 0.14 : 0.07) * strength), radius: lifted ? 22 : 8, x: 0, y: lifted ? 22 : 5)
    }
}

/// The garden page's print grain, for stickers (`PageStyle.grainsStickers`): a 48-point tile of
/// half-point specks, each a touch lighter or darker, the same every run. Laid over a sticker's
/// art source-atop, so it only lands on the vinyl, never round it.
enum StickerGrain {
    static let tile: Image = {
        let side = 96
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        var random = SeededGenerator(seed: 0x6A12_D0C5)
        for index in 0..<(side * side) {
            let value = random.unit() * 2 - 1
            // Premultiplied: a light speck is white at a low alpha, a dark one deep ink.
            let (red, green, blue, alpha): (Double, Double, Double, Double) = value > 0
                ? (1, 1, 1, value * 0.12)
                : (0.06, 0.07, 0.16, -value * 0.10)
            bytes[index * 4] = UInt8((red * alpha * 255).rounded())
            bytes[index * 4 + 1] = UInt8((green * alpha * 255).rounded())
            bytes[index * 4 + 2] = UInt8((blue * alpha * 255).rounded())
            bytes[index * 4 + 3] = UInt8((alpha * 255).rounded())
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(
                  width: side,
                  height: side,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: side * 4,
                  space: space,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              )
        else { return Image(systemName: "circle").renderingMode(.template) }
        // Two pixels to the point: half-point specks, like the page's own grain.
        return Image(decorative: image, scale: 2)
    }()

    /// Lays the grain over everything already drawn in `context`, inside its shape only.
    static func lay(over context: GraphicsContext, size: CGSize) {
        var grain = context
        grain.blendMode = .sourceAtop
        grain.fill(Path(CGRect(origin: .zero, size: size)), with: .tiledImage(tile))
    }
}

// MARK: - Ink

/// Colors for a puffy sticker.
struct StickerInk: Equatable {
    /// The letter face, top to bottom.
    var face: [Color]
    /// The bold outline.
    var outline: Color
    /// The soft shading inside the bottom-right edges that makes the letters look inflated.
    var shade: Color
}

extension StickerStyle {
    var ink: StickerInk {
        switch self {
        case .pink: Self.make(face: (0xFFD6E6, 0xFBAECD), outline: 0xD9306A, shade: 0xEE7FA6)
        case .lavender: Self.make(face: (0xEAE5FF, 0xCFC5FF), outline: 0x5B4BD6, shade: 0xA396F0)
        case .sky: Self.make(face: (0xDCEFFF, 0xB5DAFF), outline: 0x2878D8, shade: 0x86BDF2)
        case .mint: Self.make(face: (0xD6F7E7, 0xA9EACB), outline: 0x13935F, shade: 0x74CFA5)
        case .peach: Self.make(face: (0xFFE6CF, 0xFFC89A), outline: 0xDE6A22, shade: 0xF2A56B)
        case .butter: Self.make(face: (0xFFF4C2, 0xFFE07A), outline: 0xC98E00, shade: 0xE9C14A)
        }
    }

    private static func make(face: (UInt32, UInt32), outline: UInt32, shade: UInt32) -> StickerInk {
        StickerInk(face: [Color(hex: face.0), Color(hex: face.1)], outline: Color(hex: outline), shade: Color(hex: shade))
    }
}

extension DecorTint {
    var ink: StickerInk {
        switch self {
        case .sunny: StickerStyle.butter.ink
        case .bubblegum: StickerStyle.pink.ink
        case .cobalt: StickerStyle.sky.ink
        case .mint: StickerStyle.mint.ink
        case .lavender: StickerStyle.lavender.ink
        }
    }
}

// MARK: - The puffy recipe

/// What a layer of the sticker is painted with. Each shape maps the face gradient onto itself.
enum PuffyPaint {
    case solid(Color)
    /// The white rim: bright on top, a touch of gray at the bottom, like the edge of real vinyl.
    case rim
    case face
}

/// Draws one puffy sticker into a `Canvas`. The glyph is "stamped" in rings of offsets to grow
/// outlines that follow its shape, then painted back to front:
/// faint edge → white rim → colored outline (with depth) → inflated face with inner shading.
enum PuffyCut {
    typealias Metrics = PuffyMetrics

    static func draw(
        in context: inout GraphicsContext,
        size: CGFloat,
        ink: StickerInk,
        stamp: (GraphicsContext, PuffyPaint, CGPoint) -> Void
    ) {
        let m = Metrics(size: size)

        func ring(_ ctx: GraphicsContext, _ paint: PuffyPaint, radius: CGFloat, dy: CGFloat = 0, dense: Bool) {
            for unit in dense ? Contour.disc : Contour.ring {
                stamp(ctx, paint, CGPoint(x: unit.x * radius, y: unit.y * radius + dy))
            }
        }

        // 1. Faint outer edge, so the white rim reads on light paper.
        let edge = Color.black.opacity(0.06)
        ring(context, .solid(edge), radius: m.cut + 1, dense: false)
        ring(context, .solid(edge), radius: m.cut + 1, dy: m.depth, dense: false)

        // 2. Thin white rim, wrapping the depth too.
        ring(context, .rim, radius: m.cut, dense: true)
        ring(context, .rim, radius: m.cut, dy: m.depth, dense: false)

        // 3. Bold outline, with a little depth underneath.
        ring(context, .solid(ink.outline), radius: m.outline, dy: m.depth, dense: false)
        ring(context, .solid(ink.outline), radius: m.outline, dense: true)

        // 4. The inflated face, drawn as one inner layer so the shading follows the face's
        //    outer edge rather than each stamped copy.
        context.drawLayer { layer in
            // Soft shading inside the bottom-right edges: the "inflated" look.
            layer.addFilter(.shadow(
                color: ink.shade.opacity(0.7),
                radius: size * 0.05,
                x: -size * 0.025,
                y: -size * 0.05,
                blendMode: .sourceAtop,
                options: [.shadowAbove, .invertsAlpha]
            ))
            // A crisp darker line just inside the edge.
            layer.addFilter(.shadow(
                color: ink.outline.opacity(0.22),
                radius: size * 0.02,
                x: 0,
                y: 0,
                blendMode: .sourceAtop,
                options: [.shadowAbove, .invertsAlpha]
            ))
            // Light catching the top-left edges of each letter.
            layer.addFilter(.shadow(
                color: .white.opacity(0.55),
                radius: size * 0.025,
                x: size * 0.015,
                y: size * 0.035,
                blendMode: .sourceAtop,
                options: [.shadowAbove, .invertsAlpha]
            ))
            layer.drawLayer { face in
                if m.inflate > 0.3 {
                    ring(face, .face, radius: m.inflate, dense: true)
                } else {
                    stamp(face, .face, .zero)
                }
            }
        }
    }
}

/// Unit offsets used to stamp a shape into an outline.
enum Contour {
    /// 24 points on the unit circle.
    static let ring: [CGPoint] = (0..<24).map { step in
        let angle = Double(step) / 24 * 2 * .pi
        return CGPoint(x: cos(angle), y: sin(angle))
    }
    /// The ring plus two smaller rings and the center: fills counters and tight corners.
    static let disc: [CGPoint] = ring + [0.33, 0.66].flatMap { radius in
        (0..<12).map { step in
            let angle = (Double(step) + 0.5) / 12 * 2 * .pi
            return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
        }
    } + [.zero]
}

// MARK: - Puffy text

/// Text as a puffy sticker, drawn once into a bitmap (see `Baked`) so it moves smoothly.
struct PuffyLabel: View {
    let lines: [String]
    let fontSize: CGFloat
    let ink: StickerInk

    /// On the garden page the art carries the page's grain (`PageStyle.grainsStickers`).
    @Environment(\.pageStyle) private var page

    /// The `Baked` key for this art. The peel looks its bitmap up for the flap.
    static func bakeKey(lines: [String], fontSize: CGFloat, ink: StickerInk, grain: Bool = false) -> String {
        "puffy|\(lines.joined(separator: "\n"))|\(fontSize)|\(String(describing: ink))" + (grain ? "|grain" : "")
    }

    var body: some View {
        let grain = page.grainsStickers
        Baked(
            key: Self.bakeKey(lines: lines, fontSize: fontSize, ink: ink, grain: grain),
            content: PuffyArt(lines: lines, fontSize: fontSize, ink: ink, grain: grain)
        )
    }
}

/// The live puffy text. Hidden copies of the text give it its size; one `Canvas` draws it.
private struct PuffyArt: View {
    let lines: [String]
    let fontSize: CGFloat
    let ink: StickerInk
    let grain: Bool

    private var lineGap: CGFloat { -fontSize * 0.2 }
    private var tracking: CGFloat { -fontSize * 0.015 }

    var body: some View {
        let font = Font.roundedFixed(fontSize, weight: .black)
        VStack(spacing: lineGap) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).tracking(tracking)
            }
        }
        .font(font)
        .multilineTextAlignment(.center)
        .fixedSize()
        .hidden()
        .padding(PuffyCut.Metrics(size: fontSize).margin)
        .overlay {
            PuffyTextCanvas(lines: lines, font: font, fontSize: fontSize, lineGap: lineGap, tracking: tracking, ink: ink, grain: grain)
        }
    }
}

private struct PuffyTextCanvas: View, Equatable {
    let lines: [String]
    let font: Font
    let fontSize: CGFloat
    let lineGap: CGFloat
    let tracking: CGFloat
    let ink: StickerInk
    let grain: Bool

    var body: some View {
        Canvas { context, size in
            // Lay the lines out exactly like the hidden VStack: centered, stacked.
            let resolved = lines.map { context.resolve(Text($0).tracking(tracking).font(font)) }
            let sizes = resolved.map { $0.measure(in: CGSize(width: 10_000, height: 10_000)) }
            let blockHeight = sizes.reduce(0) { $0 + $1.height } + lineGap * CGFloat(max(sizes.count - 1, 0))
            var lineRects: [CGRect] = []
            var y = (size.height - blockHeight) / 2
            for lineSize in sizes {
                lineRects.append(CGRect(x: (size.width - lineSize.width) / 2, y: y, width: lineSize.width, height: lineSize.height))
                y += lineSize.height + lineGap
            }

            PuffyCut.draw(in: &context, size: fontSize, ink: ink) { ctx, paint, offset in
                for index in resolved.indices {
                    var text = resolved[index]
                    let rect = lineRects[index]
                    switch paint {
                    case .solid(let color):
                        text.shading = .color(color)
                    case .rim:
                        text.shading = .linearGradient(
                            Gradient(colors: [.white, Color(hex: 0xEAE5EC)]),
                            startPoint: CGPoint(x: 0, y: rect.minY + rect.height * 0.2),
                            endPoint: CGPoint(x: 0, y: rect.maxY + fontSize * 0.25)
                        )
                    case .face:
                        text.shading = .linearGradient(
                            Gradient(colors: ink.face),
                            startPoint: CGPoint(x: 0, y: rect.minY + rect.height * 0.25),
                            endPoint: CGPoint(x: 0, y: rect.maxY - rect.height * 0.15)
                        )
                    }
                    ctx.draw(text, at: CGPoint(x: rect.midX + offset.x, y: rect.midY + offset.y))
                }
            }
            if grain {
                StickerGrain.lay(over: context, size: size)
            }
        }
    }
}

// MARK: - Decoration stickers

/// An SF Symbol as a puffy sticker, drawn once into a bitmap (see `Baked`) so it moves smoothly.
struct SymbolSticker: View {
    let symbol: String
    let tint: DecorTint
    var size: CGFloat = 30

    @Environment(\.pageStyle) private var page

    var body: some View {
        let grain = page.grainsStickers
        Baked(
            key: "symbol|\(symbol)|\(tint)|\(size)" + (grain ? "|grain" : ""),
            content: SymbolArt(symbol: symbol, tint: tint, size: size, grain: grain)
        )
        .stickerShadow()
    }
}

/// The live symbol sticker: the symbol stamped into a puffy cut in one `Canvas`.
private struct SymbolArt: View {
    let symbol: String
    let tint: DecorTint
    let size: CGFloat
    let grain: Bool

    var body: some View {
        let side = size + PuffyCut.Metrics(size: size).margin * 2
        Canvas { context, canvasSize in
            var glyph = context.resolve(Image(systemName: symbol))
            let natural = glyph.size
            let scale = size / max(natural.width, natural.height, 1)
            let glyphSize = CGSize(width: natural.width * scale, height: natural.height * scale)
            let rect = CGRect(
                x: (canvasSize.width - glyphSize.width) / 2,
                y: (canvasSize.height - glyphSize.height) / 2,
                width: glyphSize.width,
                height: glyphSize.height
            )
            let ink = tint.ink

            PuffyCut.draw(in: &context, size: size, ink: ink) { ctx, paint, offset in
                switch paint {
                case .solid(let color):
                    glyph.shading = .color(color)
                case .rim:
                    glyph.shading = .linearGradient(
                        Gradient(colors: [.white, Color(hex: 0xEAE5EC)]),
                        startPoint: CGPoint(x: 0, y: rect.minY),
                        endPoint: CGPoint(x: 0, y: rect.maxY + size * 0.3)
                    )
                case .face:
                    glyph.shading = .linearGradient(
                        Gradient(colors: ink.face),
                        startPoint: CGPoint(x: 0, y: rect.minY),
                        endPoint: CGPoint(x: 0, y: rect.maxY)
                    )
                }
                ctx.draw(glyph, in: rect.offsetBy(dx: offset.x, dy: offset.y))
            }
            if grain {
                StickerGrain.lay(over: context, size: canvasSize)
            }
        }
        // Symbols resolve at the environment's font size: match it so they stay crisp.
        .font(.system(size: size, weight: .black, design: .rounded))
        .frame(width: side, height: side)
    }
}

/// A little blob character with a face, in the same puffy style.
struct BlobSticker: View {
    let mood: BlobMood
    let tint: DecorTint

    @Environment(\.pageStyle) private var page

    var body: some View {
        let grain = page.grainsStickers
        Canvas { context, size in
            let m = PuffyCut.Metrics(size: min(size.width, size.height) * 0.4)
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: m.cut + 1, dy: m.cut + 1)
            let blob = BlobShape().path(in: rect)
            let ink = tint.ink

            let outlines: [(width: CGFloat, color: Color)] = [
                (m.cut + 1, Color.black.opacity(0.06)),
                (m.cut, Color.white),
                (m.outline - m.inflate, ink.outline),
            ]
            for (width, color) in outlines {
                context.stroke(blob, with: .color(color), style: StrokeStyle(lineWidth: width * 2, lineJoin: .round))
            }

            context.drawLayer { layer in
                layer.addFilter(.shadow(
                    color: ink.shade,
                    radius: rect.width * 0.06,
                    x: -rect.width * 0.03,
                    y: -rect.width * 0.07,
                    blendMode: .sourceAtop,
                    options: [.shadowAbove, .invertsAlpha]
                ))
                layer.fill(blob, with: .linearGradient(
                    Gradient(colors: ink.face),
                    startPoint: CGPoint(x: 0, y: rect.minY),
                    endPoint: CGPoint(x: 0, y: rect.maxY)
                ))
            }
            BlobFace.draw(mood, in: rect, context: context)
            if grain {
                StickerGrain.lay(over: context, size: size)
            }
        }
        .stickerShadow()
    }
}

/// Faces for `BlobSticker` and the mascot.
enum BlobFace {
    static let ink = Color(hex: 0x2A2833)
    static let blush = Color(hex: 0xFF7FA0, opacity: 0.55)

    static func draw(_ mood: BlobMood, in rect: CGRect, context: GraphicsContext) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        let weight = max(1.6, rect.width * 0.05)
        let line = StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round)
        let w = rect.width, h = rect.height

        // Blush
        for x in [0.24, 0.76] {
            context.fill(Path(ellipseIn: CGRect(x: p(x, 0).x - w * 0.09, y: p(0, 0.6).y - h * 0.05, width: w * 0.18, height: h * 0.1)), with: .color(blush))
        }

        var face = Path()
        switch mood {
        case .calm:
            // Closed eyes ‿ ‿ and a small smile.
            for x in [0.33, 0.67] {
                face.move(to: p(x - 0.07, 0.48))
                face.addQuadCurve(to: p(x + 0.07, 0.48), control: p(x, 0.56))
            }
            face.move(to: p(0.44, 0.63))
            face.addQuadCurve(to: p(0.56, 0.63), control: p(0.5, 0.69))
            context.stroke(face, with: .color(ink), style: line)

        case .happy:
            // Happy ^ ^ eyes and an open smile.
            for x in [0.33, 0.67] {
                face.move(to: p(x - 0.07, 0.52))
                face.addQuadCurve(to: p(x + 0.07, 0.52), control: p(x, 0.4))
            }
            context.stroke(face, with: .color(ink), style: line)
            var mouth = Path()
            mouth.move(to: p(0.41, 0.6))
            mouth.addQuadCurve(to: p(0.59, 0.6), control: p(0.5, 0.78))
            mouth.closeSubpath()
            context.fill(mouth, with: .color(ink))

        case .oops:
            // Dot eyes, a little "o", and a sweat drop.
            for x in [0.34, 0.66] {
                context.fill(Path(ellipseIn: CGRect(x: p(x, 0).x - w * 0.04, y: p(0, 0.45).y, width: w * 0.08, height: h * 0.1)), with: .color(ink))
            }
            context.stroke(Path(ellipseIn: CGRect(x: p(0.5, 0).x - w * 0.045, y: p(0, 0.6).y, width: w * 0.09, height: h * 0.09)), with: .color(ink), style: line)
            var drop = Path()
            drop.move(to: p(0.84, 0.18))
            drop.addQuadCurve(to: p(0.84, 0.36), control: p(0.74, 0.32))
            drop.addQuadCurve(to: p(0.84, 0.18), control: p(0.94, 0.32))
            context.fill(drop, with: .color(Color(hex: 0x8FD0FF)))

        case .love:
            // Heart eyes and a smile.
            for x in [0.33, 0.67] {
                let size = w * 0.15
                let heart = HeartPath.path(in: CGRect(x: p(x, 0).x - size / 2, y: p(0, 0.42).y, width: size, height: size * 0.9))
                context.fill(heart, with: .color(Color(hex: 0xFF4F8B)))
            }
            face.move(to: p(0.42, 0.62))
            face.addQuadCurve(to: p(0.58, 0.62), control: p(0.5, 0.72))
            context.stroke(face, with: .color(ink), style: line)
        }
    }
}

#Preview("Stickers") {
    let words: [(String, StickerStyle)] = [
        ("Je", .lavender), ("voudrais", .pink), ("un café", .sky),
        ("s'il vous plaît", .mint), ("bonjour", .peach), ("merci", .butter),
    ]
    ZStack {
        Palette.page.ignoresSafeArea()
        VStack(spacing: 14) {
            PuffyLabel(lines: ["Parfait\u{00A0}!"], fontSize: 48, ink: StickerStyle.pink.ink)
                .stickerShadow()
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                StickerView(text: word.0, style: word.1, lifted: index == 3)
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -6 : 5))
            }
            HStack(spacing: 12) {
                SymbolSticker(symbol: "cup.and.saucer.fill", tint: .cobalt)
                SymbolSticker(symbol: "star.fill", tint: .sunny)
                SymbolSticker(symbol: "heart.fill", tint: .bubblegum)
                BlobSticker(mood: .calm, tint: .mint).frame(width: 56, height: 52)
                BlobSticker(mood: .love, tint: .sunny).frame(width: 56, height: 52)
            }
        }
    }
}
