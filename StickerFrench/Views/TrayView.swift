import SwiftUI

/// The card the sentence gets built in: one dashed slot per target word, in order.
///
/// Placed stickers are not drawn here. They stay on the sticker layer and fly to the slot
/// centers this view reports, which keeps the sticker-to-slot move a single, seamless
/// spring. Slot frames are measured inside the lift transform (`.tray` space) and the tray
/// frame outside it, so the model can apply the same lift to the placed stickers.
struct TrayView: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mood = model.trayMood
        let lift = model.trayLift

        FlowLayout(spacing: 10, lineSpacing: 10) {
            ForEach(0..<model.targetCount, id: \.self) { slot in
                SlotView(
                    number: slot + 1,
                    size: model.slotSize(for: slot),
                    isFilled: model.isSlotFilled(slot),
                    mood: mood
                )
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .tray)
                } action: { frame in
                    model.updateSlot(slot, frame: frame)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 112)
        .background { TrayCard(mood: mood) }
        .coordinateSpace(.tray)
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

private struct SlotView: View {
    let number: Int
    let size: CGSize
    let isFilled: Bool
    let mood: LessonViewModel.TrayMood

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        shape
            .fill(Palette.paper.opacity(mood == .hovering ? 0.9 : 0.6))
            .overlay {
                shape.strokeBorder(strokeColor, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [6, 5]))
            }
            .overlay {
                Text("\(number)")
                    .font(.rounded(.footnote, weight: .bold))
                    .foregroundStyle(Palette.line)
            }
            .frame(width: size.width, height: size.height)
            .opacity(isFilled ? 0 : 1)
    }

    private var strokeColor: Color {
        switch mood {
        case .hovering: Palette.cobalt.opacity(0.6)
        case .error: Palette.error.opacity(0.6)
        case .idle, .solved: Palette.line
        }
    }
}

/// Wraps its children into centered rows.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = makeRows(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + CGFloat(max(rows.count - 1, 0)) * lineSpacing
        return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = makeRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for (index, size) in zip(row.indices, row.sizes) {
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func makeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !row.indices.isEmpty, row.width + spacing + size.width > maxWidth {
                rows.append(row)
                row = Row()
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            row.sizes.append(size)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
