import SwiftUI

/// The card the sentence gets built in. Empty slots are all the same size, so their shapes
/// give nothing away; a placed word takes its own width and the sentence reflows around it.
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

        ZStack(alignment: .topLeading) {
            ForEach(Array(rects.enumerated()), id: \.offset) { slot, rect in
                SlotPlaceholder(number: slot + 1, mood: mood)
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

/// An empty slot: a small, uniform cream socket with its number. Every slot looks the same,
/// whichever word belongs in it.
private struct SlotPlaceholder: View {
    let number: Int
    let mood: LessonViewModel.TrayMood

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        shape
            .fill(fill)
            .overlay {
                shape.strokeBorder(stroke, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [5, 4]))
            }
            .overlay {
                Text("\(number)")
                    .font(.rounded(.subheadline, weight: .bold))
                    .foregroundStyle(numberColor)
            }
    }

    private var fill: Color {
        switch mood {
        case .hovering: Palette.cobalt.opacity(0.07)
        case .error: Palette.error.opacity(0.07)
        case .idle, .solved: Palette.paper
        }
    }

    private var stroke: Color {
        switch mood {
        case .hovering: Palette.cobalt.opacity(0.55)
        case .error: Palette.error.opacity(0.5)
        case .idle, .solved: Palette.line.opacity(0.8)
        }
    }

    private var numberColor: Color {
        mood == .hovering ? Palette.cobalt.opacity(0.7) : Palette.line
    }
}
