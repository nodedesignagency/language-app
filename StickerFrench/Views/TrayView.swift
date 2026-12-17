import SwiftUI

/// The card the sentence gets built in, word after word. Each word to come is a blank: a short
/// underline, all the same length, so they give nothing away. The next blank has a blinking
/// caret. A placed word takes its own width and the sentence reflows around it.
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
                WordBlank(isNext: slot == next, mood: mood)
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

/// A word still to come: a short underline, the same for every word. The next one is cobalt,
/// with a blinking caret, like the cursor when you type.
private struct WordBlank: View {
    let isNext: Bool
    let mood: LessonViewModel.TrayMood

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Capsule()
                .fill(lineColor)
                .frame(height: isNext ? 4 : 3.5)

            if isNext {
                Capsule()
                    .fill(accent)
                    .frame(width: 3, height: 26)
                    .offset(x: 2, y: -7)
                    .phaseAnimator([true, false]) { caret, visible in
                        caret.opacity(reduceMotion || visible ? 1 : 0)
                    } animation: { visible in
                        // Hold, then a quick fade: a text cursor, not a pulse.
                        Animation.spring(response: 0.18, dampingFraction: 1).delay(visible ? 0.55 : 0.35)
                    }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private var accent: Color {
        mood == .error ? Palette.error : Palette.cobalt
    }

    private var lineColor: Color {
        if isNext { return accent.opacity(mood == .hovering ? 1 : 0.55) }
        return Palette.line.opacity(mood == .hovering ? 0.9 : 0.7)
    }
}
