import SwiftUI

/// The card the sentence gets built in, word after word. Each word still to come is a dotted
/// underline, all the same length, so they give nothing away; the next one breathes in
/// periwinkle. A placed word takes its own width and the sentence reflows.
///
/// Placed stickers are not drawn here. They stay on the sticker layer and fly to the slot
/// rects the model computes, the same rects these blanks use, so the sticker landing and the
/// sentence making room are one animation. The model also applies the tray's hover lift to
/// the placed stickers so they ride along.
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
        .background { SoftCard(tint: tint(for: mood), cornerRadius: 28, emphasis: emphasis(for: mood)) }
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

    private func tint(for mood: LessonViewModel.TrayMood) -> Color {
        switch mood {
        case .idle, .hovering: Palette.accent
        case .error: Palette.error
        case .solved: Palette.success
        }
    }

    private func emphasis(for mood: LessonViewModel.TrayMood) -> CGFloat {
        switch mood {
        case .idle: 0
        case .hovering, .error: 1
        case .solved: 0.6
        }
    }
}

/// A word still to come: a dotted underline, the same for every word.
private struct WordBlank: View {
    let isNext: Bool
    let mood: LessonViewModel.TrayMood

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DottedLine(color: color, weight: isNext ? 3 : 2.6)
            .padding(.horizontal, 6)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 9)
            .phaseAnimator([false, true]) { line, dim in
                line.opacity(isNext && !reduceMotion && dim ? 0.45 : 1)
            } animation: { _ in
                Animation.spring(response: 0.9, dampingFraction: 1)
            }
    }

    private var color: Color {
        guard isNext else { return Palette.inkFaint }
        let accent = mood == .error ? Palette.error : Palette.accent
        return accent.opacity(mood == .hovering ? 1 : 0.75)
    }
}
