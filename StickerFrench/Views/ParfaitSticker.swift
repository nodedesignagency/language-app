import SwiftUI

/// The win collage: a sunburst, a big die-cut "Parfait !" slapped on top, and the full
/// French sentence on a taped paper scrap underneath. Centered on the (now empty) board.
struct ParfaitOverlay: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let board = model.boardFrame
        let shown = model.showParfait

        ParfaitCollage(solution: model.lesson.solution, shown: shown, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Parfait ! \(model.lesson.solution)"))
            .accessibilityAddTraits(.isHeader)
            .accessibilityHidden(!shown)
            .scaleEffect(min(1, max(0.62, board.height / 310)))
            .position(x: board.midX, y: board.midY)
            .opacity(board.width > 0 ? 1 : 0)
            .allowsHitTesting(false)
    }
}

struct ParfaitCollage: View {
    let solution: String
    let shown: Bool
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            Starburst(points: 14, innerRatio: 0.8)
                .fill(LinearGradient(colors: [Color(hex: 0xFFE45E), Color(hex: 0xFFC21A)], startPoint: .top, endPoint: .bottom))
                .background(
                    Starburst(points: 14, innerRatio: 0.8)
                        .stroke(.white, style: StrokeStyle(lineWidth: 12, lineJoin: .round))
                )
                .frame(width: 186, height: 186)
                .modifier(SlapIn(shown: shown, fromScale: 0.3, fromAngle: 70, toAngle: 12, delay: 0, reduceMotion: reduceMotion))
                .offset(y: -28)

            DieCutText(
                text: "Parfait\u{00A0}!",
                font: StickerFont.modak.fixed(62),
                fill: LinearGradient(colors: [Color(hex: 0x4D68FF), Palette.electricBlue], startPoint: .top, endPoint: .bottom),
                extrude: Palette.navy,
                nudge: 0.076 * 62
            )
            .modifier(SlapIn(shown: shown, fromScale: 0.4, fromAngle: -34, toAngle: -7, delay: 0.06, reduceMotion: reduceMotion))
            .offset(y: -30)

            sentenceScrap
                .modifier(SlapIn(shown: shown, fromScale: 0.85, fromAngle: 8, toAngle: 2, delay: 0.16, reduceMotion: reduceMotion))
                .offset(y: 84)

            sparkle(size: 26, color: Palette.ink, x: -132, y: -96, delay: 0.22)
            sparkle(size: 18, color: Palette.heartPink, x: 128, y: -110, delay: 0.27)
            sparkle(size: 14, color: Palette.electricBlue, x: 140, y: 20, delay: 0.31)
        }
        .frame(width: 320, height: 300)
    }

    private var sentenceScrap: some View {
        Text(solution)
            .font(StickerFont.instrumentSerifItalic.fixed(24))
            .foregroundStyle(Palette.creamInk)
            .multilineTextAlignment(.center)
            .frame(width: 236)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background {
                DieCut(shape: TornPaper(seed: 7), fill: Palette.cream, gloss: false)
            }
            .overlay(alignment: .top) {
                TapeStrip(tint: Palette.tapeMint)
                    .frame(width: 64, height: 18)
                    .rotationEffect(.degrees(-5))
                    .offset(y: -11)
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.14), radius: 6, x: 0, y: 5)
    }

    private func sparkle(size: CGFloat, color: Color, x: CGFloat, y: CGFloat, delay: Double) -> some View {
        SparkleShape()
            .fill(color)
            .frame(width: size, height: size)
            .animation(reduceMotion ? Motion.snap : Motion.slap.delay(delay)) { content in
                content
                    .scaleEffect(shown ? 1 : 0.01)
                    .opacity(shown ? 1 : 0)
            }
            .offset(x: x, y: y)
    }
}

/// Slap a sticker onto the page: it starts small, spun and high (big blurry shadow), then
/// lands with a bouncy spring. Reduce Motion: a quick fade, nothing moves.
private struct SlapIn: ViewModifier {
    let shown: Bool
    let fromScale: CGFloat
    let fromAngle: Double
    let toAngle: Double
    let delay: Double
    let reduceMotion: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content
                .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 6)
                .rotationEffect(.degrees(toAngle))
                .animation(Motion.snap) { $0.opacity(shown ? 1 : 0) }
        } else {
            content
                .animation(shown ? Motion.slap.delay(delay) : Motion.snap) { view in
                    view
                        .shadow(color: .black.opacity(0.18), radius: shown ? 6 : 24, x: 0, y: shown ? 6 : 34)
                        .scaleEffect(shown ? 1 : fromScale)
                        .rotationEffect(.degrees(shown ? toAngle : fromAngle))
                        .opacity(shown ? 1 : 0)
                }
        }
    }
}

/// Text with a white die-cut contour that follows the letterforms, plus a hard extrusion.
/// The contour is the text stamped in a ring of offsets; `drawingGroup()` flattens it into
/// one layer, so it scales and spins as cheaply as an image.
private struct DieCutText<Fill: ShapeStyle>: View {
    let text: String
    let font: Font
    let fill: Fill
    var extrude: Color = Palette.navy
    var outline: CGFloat = 7
    /// Vertical optical correction for the font, in points.
    var nudge: CGFloat = 0

    var body: some View {
        let glyphs = Text(text).font(font)
        ZStack {
            ForEach(0..<16, id: \.self) { step in
                let angle = Double(step) / 16 * 2 * Double.pi
                glyphs
                    .foregroundStyle(.white)
                    .offset(x: CGFloat(cos(angle)) * outline, y: CGFloat(sin(angle)) * outline + 3)
            }
            glyphs
                .foregroundStyle(extrude)
                .offset(y: 4)
            glyphs
                .foregroundStyle(fill)
        }
        .offset(y: nudge)
        .padding(outline + 6)
        .drawingGroup()
    }
}
