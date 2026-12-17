import SwiftUI

/// The card the sentence gets built in, word after word. Each word to come is a dotted sticker
/// spot, like the spaces in a sticker album, all the same size so they give nothing away. The
/// next spot breathes in cobalt. A placed word takes its own width and the sentence reflows.
///
/// Placed stickers are not drawn here. They stay on the sticker layer and fly to the slot
/// rects the model computes, the same rects these placeholders use, so the sticker landing
/// and the sentence making room are one animation. The model also applies the tray's hover
/// lift to the placed stickers so they ride along.
struct TrayView: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mood = model.trayMood
        let lift = model.trayLift
        let rects = model.slotRects
        let next = model.nextSlot

        ZStack(alignment: .topLeading) {
            ForEach(Array(rects.enumerated()), id: \.offset) { slot, rect in
                StickerSpot(isNext: slot == next, mood: mood)
                    .frame(width: rect.width, height: rect.height)
                    .opacity(model.isSlotFilled(slot) ? 0 : 1)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: model.trayHeight)
        .background { TrayCard(mood: mood) }
        .scaleEffect(lift.scale)
        .offset(y: lift.y)
        .animation(reduceMotion ? Motion.snap : Motion.tray, value: mood)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .lesson)
        } action: { frame in
            model.updateTray(frame)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your sentence")
        .accessibilityValue(model.trayAccessibilityValue)
    }
}

private struct TrayCard: View {
    let mood: LessonViewModel.TrayMood

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        shape
            .fill(Palette.card)
            .overlay { shape.fill(Palette.errorBackground.opacity(mood == .error ? 0.8 : 0)) }
            .overlay { shape.strokeBorder(borderColor, lineWidth: 2.5) }
            // Glow: one colored shadow on one layer, cheap enough to animate.
            .shadow(color: glowColor, radius: mood == .hovering || mood == .error ? 14 : 0)
            .shadow(
                color: Palette.shadow.opacity(mood == .hovering ? 0.14 : 0.07),
                radius: mood == .hovering ? 18 : 10,
                x: 0,
                y: mood == .hovering ? 12 : 5
            )
    }

    private var borderColor: Color {
        switch mood {
        case .idle: .clear
        case .hovering: Palette.cobalt
        case .error: Palette.error
        case .solved: Palette.success
        }
    }

    private var glowColor: Color {
        switch mood {
        case .hovering: Palette.cobalt.opacity(0.3)
        case .error: Palette.error.opacity(0.3)
        case .idle, .solved: .clear
        }
    }
}

/// Where a sticker goes: a dotted outline like a sticker album, the same for every word. The
/// next one is cobalt and gently breathes.
private struct StickerSpot: View {
    let isNext: Bool
    let mood: LessonViewModel.TrayMood

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DottedCapsule(fill: fill, dots: dots)
            .padding(4) // the visible size of a placed sticker
            .phaseAnimator([false, true]) { spot, breathe in
                spot.scaleEffect(isNext && !reduceMotion && breathe ? 1.05 : 1)
            } animation: { _ in
                Animation.spring(response: 0.9, dampingFraction: 0.9)
            }
    }

    private var accent: Color {
        mood == .error ? Palette.error : Palette.cobalt
    }

    private var fill: Color {
        guard isNext else { return Palette.paper.opacity(0.7) }
        return accent.opacity(mood == .hovering ? 0.12 : 0.06)
    }

    private var dots: Color {
        isNext ? accent.opacity(mood == .hovering ? 1 : 0.6) : Palette.line
    }
}

/// A capsule outlined in round dots.
struct DottedCapsule: View {
    var fill: Color
    var dots: Color

    var body: some View {
        Capsule()
            .fill(fill)
            .overlay {
                Capsule().strokeBorder(dots, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [0.1, 6.5]))
            }
    }
}
