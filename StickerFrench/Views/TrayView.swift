import SwiftUI

/// The open box the sentence gets built in, word after word. Each word still to come is a
/// dotted underline on the box's floor, all the same length, so they give nothing away; the
/// next one breathes in periwinkle. A placed word takes its own width and the sentence reflows.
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
        .background { TrayBox(tint: tint(for: mood), emphasis: emphasis(for: mood)) }
        .scaleEffect(lift.scale)
        .offset(y: lift.y)
        // A drop brings its own spring: the tray settling, the blanks making room and the word
        // landing move as one. Hover and the red flash come unanimated and get the tray's spring.
        .transaction(value: mood) { transaction in
            if transaction.animation == nil {
                transaction.animation = reduceMotion ? Motion.snap : Motion.tray
            }
        }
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

/// An empty cardstock box seen from above (`TrayBox` in the asset catalog, generated in
/// Magnific). Its walls are about 15 pt, just inside the tray's 14 pt padding plus a sticker's
/// invisible margin, so words land on the floor. The image is drawn for a 370 × 115 pt tray
/// (iPhone 16 Pro, two-row sentence) and nine-sliced: the 22 pt corners, which hold the
/// diagonal seams, never stretch, so it fits any width and sentence height.
private struct TrayBox: View {
    var tint: Color
    /// 0 at rest, 1 when it's the active drop target or flashing an error.
    var emphasis: CGFloat

    var body: some View {
        let box = Image("TrayBox")
            .resizable(capInsets: EdgeInsets(top: 22, leading: 22, bottom: 22, trailing: 22), resizingMode: .stretch)

        box
            .overlay {
                // Mood: a wash of the tint over the box only, like colored light on the card.
                tint
                    .opacity(0.12 * emphasis)
                    .blendMode(.multiply)
                    .mask { box }
            }
            .softShadow(lifted: emphasis)
            .accessibilityHidden(true)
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
