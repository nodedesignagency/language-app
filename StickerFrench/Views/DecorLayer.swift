import SwiftUI

/// Scrapbook decoration: a star, a heart and a few doodles. Drawn under the word stickers,
/// not interactive, invisible to VoiceOver.
struct DecorLayer: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The "drop it here!" doodle is a first-move hint: gone once a word is placed.
        let showsHint = model.placedIDs.isEmpty

        ZStack {
            ForEach(model.decorPlacements) { item in
                DecorView(kind: item.kind)
                    .frame(width: item.kind.size.width, height: item.kind.size.height)
                    .rotationEffect(.degrees(item.tilt))
                    .opacity(isArrow(item.kind) && !showsHint ? 0 : 1)
                    .position(item.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(model.isLaidOut ? 1 : 0)
        .animation(reduceMotion ? Motion.snap : Motion.entrance, value: model.isLaidOut)
        .animation(reduceMotion ? Motion.snap : Motion.pill, value: showsHint)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func isArrow(_ kind: DecorKind) -> Bool {
        if case .arrow = kind { return true }
        return false
    }
}

private struct DecorView: View {
    let kind: DecorKind

    var body: some View {
        switch kind {
        case .star:
            DieCut(
                shape: Starburst(points: 5, innerRatio: 0.5),
                fill: LinearGradient(colors: [Palette.starYellow, Palette.starOrange], startPoint: .top, endPoint: .bottom),
                border: 4
            )
            .padding(6)
            .compositingGroup()
            .shadow(color: .black.opacity(0.14), radius: 4, x: 0, y: 3)

        case .heart:
            DieCut(
                shape: HeartShape(),
                fill: LinearGradient(colors: [Palette.heartPink, Palette.heartRed], startPoint: .top, endPoint: .bottom),
                border: 4
            )
            .padding(6)
            .compositingGroup()
            .shadow(color: .black.opacity(0.14), radius: 4, x: 0, y: 3)

        case .smiley:
            SmileyDoodle()
                .stroke(Palette.ink.opacity(0.75), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .padding(3)

        case .squiggle:
            Squiggle()
                .stroke(Palette.electricBlue.opacity(0.75), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                .padding(4)

        case .sparkles:
            ZStack(alignment: .topLeading) {
                SparkleShape().fill(Palette.ink).frame(width: 20, height: 20)
                SparkleShape().fill(Palette.starYellow).frame(width: 12, height: 12).offset(x: 20, y: 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        case .checker:
            CheckerPatch(cell: 10)
                .opacity(0.9)

        case .arrow(let label):
            ZStack(alignment: .topLeading) {
                DoodleArrow()
                    .stroke(Palette.ink.opacity(0.8), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .frame(width: 56, height: 46)
                Text(label)
                    .font(StickerFont.permanentMarker.fixed(14))
                    .foregroundStyle(Palette.ink.opacity(0.8))
                    .fixedSize()
                    .rotationEffect(.degrees(-4))
                    .offset(x: 46, y: 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// The grey-and-white "transparent PNG" checkerboard, as a printed scrap.
private struct CheckerPatch: View {
    let cell: CGFloat

    var body: some View {
        Canvas { context, size in
            var squares = Path()
            let columns = Int((size.width / cell).rounded(.up))
            let rows = Int((size.height / cell).rounded(.up))
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    squares.addRect(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                }
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            context.fill(squares, with: .color(Color(hex: 0xD9D6D0)))
        }
    }
}

/// Cream paper, a soft pink glow behind the board, and a dotted grid.
struct PaperBackground: View {
    var body: some View {
        ZStack {
            Palette.paper
            RadialGradient(
                colors: [Palette.paperGlow.opacity(0.55), Palette.paperGlow.opacity(0)],
                center: UnitPoint(x: 0.5, y: 0.68),
                startRadius: 0,
                endRadius: 330
            )
            Canvas { context, size in
                let spacing: CGFloat = 22
                var dots = Path()
                var y = spacing / 2
                while y < size.height {
                    var x = spacing / 2
                    while x < size.width {
                        dots.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                        x += spacing
                    }
                    y += spacing
                }
                context.fill(dots, with: .color(Palette.paperDot))
            }
        }
    }
}
