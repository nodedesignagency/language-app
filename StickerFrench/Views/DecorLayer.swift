import SwiftUI

/// A few die-cut decoration stickers around the board edges: the lesson's icon, a star, a
/// heart and a blob. Drawn under the words, not interactive, invisible to VoiceOver.
struct DecorLayer: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(model.decorPlacements) { item in
                DecorView(kind: item.kind)
                    .frame(width: item.kind.size.width, height: item.kind.size.height)
                    .rotationEffect(.degrees(item.tilt))
                    .position(item.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(model.isLaidOut ? 1 : 0)
        .animation(reduceMotion ? Motion.snap : Motion.entrance, value: model.isLaidOut)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct DecorView: View {
    let kind: DecorKind

    var body: some View {
        switch kind {
        case .symbol(let name, let tint):
            SymbolSticker(symbol: name, tint: tint, size: 28)
        case .blob(let mood, let tint):
            BlobSticker(mood: mood, tint: tint)
        }
    }
}

/// Cream graph paper.
struct PaperBackground: View {
    var body: some View {
        Palette.paper
            .overlay {
                Canvas { context, size in
                    let spacing: CGFloat = 24
                    var grid = Path()
                    var x = spacing / 2
                    while x < size.width {
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                        x += spacing
                    }
                    var y = spacing / 2
                    while y < size.height {
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        y += spacing
                    }
                    context.stroke(grid, with: .color(Palette.gridLine), lineWidth: 0.75)
                }
            }
    }
}
