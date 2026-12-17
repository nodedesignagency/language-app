import SwiftUI

/// A few die-cut decoration stickers around the board edges: the lesson's icon, a star, a
/// heart and a blob. Drawn under the words, not interactive, invisible to VoiceOver. They drop
/// in from above the screen with the words.
struct DecorLayer: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dropStart = model.dropStart

        // Ticks only while the pieces drop in.
        TimelineView(.animation(minimumInterval: nil, paused: dropStart == nil)) { context in
            let dropTime = dropStart.map { context.date.timeIntervalSince($0) } ?? 0
            ZStack {
                ForEach(model.decorPlacements) { item in
                    let drop = (dropStart == nil ? nil : model.dropIns[item.dropID])?.pose(at: dropTime) ?? DropPose()
                    DecorView(kind: item.kind)
                        .frame(width: item.kind.size.width, height: item.kind.size.height)
                        .rotationEffect(.degrees(item.tilt + drop.angle))
                        .offset(y: drop.dy)
                        .opacity(drop.isHidden ? 0 : 1)
                        .position(item.center)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .opacity(model.isLaidOut ? 1 : 0)
        // Dropping pieces just appear above the screen; without the drop they fade in.
        .animation(dropStart != nil ? nil : (reduceMotion ? Motion.snap : Motion.entrance), value: model.isLaidOut)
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

/// Warm greige paper: a plain, quiet page with the faintest top-to-bottom falloff. No pattern.
struct PaperBackground: View {
    var body: some View {
        LinearGradient(colors: [Palette.page, Palette.pageDeep], startPoint: .top, endPoint: .bottom)
    }
}
