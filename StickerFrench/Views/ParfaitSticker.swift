import SwiftUI

/// The win state: a big puffy "Parfait !" sticker slaps onto the (now empty) board,
/// with the French sentence and its English on a card underneath and a few stickers popping
/// around it.
struct ParfaitOverlay: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let board = model.boardFrame
        let shown = model.showParfait

        ParfaitCollage(
            solution: model.lesson.solution,
            prompt: model.lesson.prompt,
            shown: shown,
            reduceMotion: reduceMotion
        )
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Parfait ! \(model.lesson.solution)"))
        .accessibilityAddTraits(.isHeader)
        .accessibilityHidden(!shown)
        .scaleEffect(min(1, max(0.62, board.height / 300)))
        .position(x: board.midX, y: board.midY)
        .opacity(board.width > 0 ? 1 : 0)
        .allowsHitTesting(false)
    }
}

struct ParfaitCollage: View {
    let solution: String
    let prompt: String
    let shown: Bool
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            VStack(spacing: 4) {
                PuffyLabel(lines: ["Parfait\u{00A0}!"], fontSize: 48, ink: StickerStyle.navy.ink)
                    .stickerShadow()
                    .modifier(SlapIn(shown: shown, fromScale: 0.4, fromAngle: -30, toAngle: -5, delay: 0, reduceMotion: reduceMotion))

                answerCard
                    .modifier(SlapIn(shown: shown, fromScale: 0.85, fromAngle: 6, toAngle: 2, delay: 0.14, reduceMotion: reduceMotion))
            }

            pop(SymbolSticker(symbol: "star.fill", tint: .sunny, size: 22), x: -138, y: -86, delay: 0.22)
            pop(SymbolSticker(symbol: "heart.fill", tint: .bubblegum, size: 20), x: 136, y: -104, delay: 0.27)
            pop(BlobSticker(mood: .love, tint: .lavender).frame(width: 46, height: 42), x: 140, y: 34, delay: 0.32)
        }
        .frame(width: 330, height: 300)
    }

    private var answerCard: some View {
        VStack(spacing: 4) {
            Text(solution)
                .font(.rounded(.title3, weight: .heavy))
                .foregroundStyle(Palette.cobalt)
            Text(prompt)
                .font(.rounded(.subheadline, weight: .medium))
                .foregroundStyle(Palette.inkSoft)
        }
        .multilineTextAlignment(.center)
        .frame(width: 240)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Palette.card))
        .stickerShadow()
    }

    private func pop(_ sticker: some View, x: CGFloat, y: CGFloat, delay: Double) -> some View {
        sticker
            .animation(reduceMotion ? Motion.snap : Motion.slap.delay(delay)) { content in
                content
                    .scaleEffect(shown ? 1 : 0.01)
                    .opacity(shown ? 1 : 0)
            }
            .offset(x: x, y: y)
    }
}

/// Slap a sticker onto the page: it starts small and spun, then lands with a bouncy spring.
/// Reduce Motion: a quick fade, nothing moves.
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
                .rotationEffect(.degrees(toAngle))
                .animation(Motion.snap) { $0.opacity(shown ? 1 : 0) }
        } else {
            content
                .animation(shown ? Motion.slap.delay(delay) : Motion.snap) { view in
                    view
                        .scaleEffect(shown ? 1 : fromScale)
                        .rotationEffect(.degrees(shown ? toAngle : fromAngle))
                        .opacity(shown ? 1 : 0)
                }
        }
    }
}
