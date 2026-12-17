import SwiftUI

/// The page behind everything, in the chosen style.
struct PageBackdrop: View {
    let style: PageStyle

    var body: some View {
        switch style {
        case .paper: PaperBackground()
        case .rings, .weave, .braid, .garden, .lanes, .swoop: PatternBackdrop(look: PatternLook(style))
        }
    }
}

/// A moving page: a glow of color (a radial gradient, lighter behind the tray) with a pale,
/// textured pattern flowing over it, drawn a pixel at a time on the GPU by the shaders in
/// `PagePatterns.metal`, so a frame costs next to nothing, as Dwell's wrap backgrounds are.
///
/// It ticks 30 times a second in its own `TimelineView`, apart from the stickers, which are
/// never inside it. Its patterns only move slowly (a ring every 7 s, dashes marching 14 pt a
/// second), so 30 is plenty, and it leaves the GPU to the finger. Under Reduce Motion it holds
/// still on the designed frame.
private struct PatternBackdrop: View {
    let look: PatternLook

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            // Every pattern loops, so time can wrap; an hour keeps the floats precise.
            let elapsed = reduceMotion ? 0 : context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: 3600)
            GeometryReader { proxy in
                Rectangle()
                    .fill(
                        RadialGradient(
                            colors: [look.glow, look.edge],
                            center: UnitPoint(x: 0.5, y: PatternLook.glowCenter),
                            startRadius: 0,
                            endRadius: proxy.size.height * 0.62
                        )
                    )
                    .colorEffect(look.shader(size: proxy.size, time: elapsed))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Each pattern's colors, and the shader that draws it. Pattern colors go in opaque, each with
/// its strength as a number, so nothing depends on how alpha reaches a shader.
private struct PatternLook {
    var style: PageStyle
    /// The glow in the middle, behind the tray, and the color at the edges.
    var glow: Color
    var edge: Color

    /// How far down the screen the glow's middle sits: the tray's middle on an iPhone, where
    /// the rings also start.
    static let glowCenter: CGFloat = 0.43

    init(_ style: PageStyle) {
        self.style = style
        switch style {
        case .weave, .braid:
            glow = Color(hex: 0xA88EF0)
            edge = Color(hex: 0x8F74DC)
        case .garden:
            glow = Color(hex: 0x2C3268)
            edge = Color(hex: 0x181C3A)
        case .lanes:
            glow = Color(hex: 0x34CF78)
            edge = Color(hex: 0x12A257)
        case .swoop:
            glow = Color(hex: 0xFFA25E)
            edge = Color(hex: 0xFF6A2E)
        case .rings, .paper:
            glow = Color(hex: 0x5B4BE8)
            edge = Color(hex: 0x3826C2)
        }
    }

    func shader(size: CGSize, time: TimeInterval) -> Shader {
        let sizeArgument = Shader.Argument.float2(size)
        let timeArgument = Shader.Argument.float(time)
        switch style {
        case .weave:
            // Pale-ice bands between thin pale-lilac ones.
            return ShaderLibrary.pageWeave(
                sizeArgument, timeArgument,
                .color(Color(hex: 0xCFF1F4)), .float(0.95),
                .color(Color(hex: 0xEEE8FF)), .float(0.75)
            )
        case .braid:
            return ShaderLibrary.pageBraid(
                sizeArgument, timeArgument,
                .color(Color(hex: 0xCFF1F4)), .float(0.95),
                .color(Color(hex: 0xEEE8FF)), .float(0.75)
            )
        case .garden:
            // Riso inks: tomato, leaf green, lavender, marigold, pink; the smile in deep plum.
            return ShaderLibrary.pageGarden(
                sizeArgument, timeArgument,
                .color(Color(hex: 0xF2552C)),
                .color(Color(hex: 0x1FA35A)),
                .color(Color(hex: 0x9A8CF2)),
                .color(Color(hex: 0xFFB627)),
                .color(Color(hex: 0xFF8CC6)),
                .color(Color(hex: 0x2A1630))
            )
        case .lanes:
            // Pale lime and white lanes, a white dashed line.
            return ShaderLibrary.pageLanes(
                sizeArgument, timeArgument,
                .color(Color(hex: 0xF6FFC4)), .float(0.30),
                .color(.white), .float(0.20),
                .color(.white), .float(0.9)
            )
        case .swoop:
            // Deep red-orange bands, peach rims, a cream dashed line.
            return ShaderLibrary.pageSwoop(
                sizeArgument, timeArgument,
                .color(Color(hex: 0xE8461C)), .float(0.42),
                .color(Color(hex: 0xFFE2C2)), .float(0.55),
                .color(Color(hex: 0xFFF4E4)), .float(0.9)
            )
        case .rings, .paper:
            // Lilac crayon rings, white dots.
            return ShaderLibrary.pageRings(
                sizeArgument, timeArgument,
                .color(Color(hex: 0xE4DEFF)), .float(0.22),
                .color(.white), .float(0.6)
            )
        }
    }
}
