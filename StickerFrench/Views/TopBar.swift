import SwiftUI

/// Close button, chunky progress bar and a little "0/4" counter tag.
struct TopBar: View {
    let placed: Int
    let total: Int
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
                    .background {
                        Circle()
                            .fill(.white)
                            .shadow(color: .black.opacity(0.10), radius: 3, x: 0, y: 2)
                    }
            }
            .buttonStyle(SquishStyle())
            .accessibilityLabel("Close lesson")

            ProgressTrack(progress: total > 0 ? Double(placed) / Double(total) : 0)
                .frame(height: 18)
                .accessibilityElement()
                .accessibilityLabel("Progress")
                .accessibilityValue("\(placed) of \(total) words placed")

            Text("\(placed)/\(total)")
                .font(StickerFont.silkscreen.scaled(15, relativeTo: .subheadline))
                .contentTransition(.numericText(value: Double(placed)))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Palette.ink))
                .padding(3)
                .background(Capsule().fill(.white))
                .rotationEffect(.degrees(4))
                .accessibilityHidden(true) // the progress bar already says this
        }
        .animation(reduceMotion ? Motion.snap : Motion.progress, value: placed)
    }
}

private struct ProgressTrack: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let width = max(height, proxy.size.width * progress)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.ink.opacity(0.07))
                Capsule()
                    .fill(Palette.lime)
                    .overlay(alignment: .top) {
                        // Shine
                        Capsule()
                            .fill(.white.opacity(0.6))
                            .frame(height: 4)
                            .padding(.horizontal, 7)
                            .padding(.top, 4)
                    }
                    .overlay { Capsule().strokeBorder(Palette.ink, lineWidth: 2) }
                    .frame(width: width)
                    .opacity(progress > 0 ? 1 : 0)
            }
        }
        .overlay { Capsule().strokeBorder(Palette.ink, lineWidth: 2) }
    }
}

/// "Make it in French" on a strip of lime tape, then the English sentence, big and bold.
struct PromptHeader: View {
    let instruction: String
    let prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(instruction)
                .font(StickerFont.archivoBlack.scaled(12, relativeTo: .caption))
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(TapeShape().fill(Palette.lime))
                .rotationEffect(.degrees(-2.5))

            Text(prompt)
                .font(.system(.largeTitle, weight: .black))
                .tracking(-0.6)
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The bottom hint pill. It speaks for the game (instructions, "oui !", the decoy's "why"
/// line), then becomes Replay + Continue once the sentence is solved.
struct HintBar: View {
    let feedback: LessonViewModel.Feedback
    let bump: Int
    let onReplay: () -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Fixed room for the pill, so a longer "why" line never shifts the board. Scaled here,
    /// inside the screen's Dynamic Type cap.
    @ScaledMetric(relativeTo: .subheadline) private var areaHeight: CGFloat = 76

    var body: some View {
        ZStack(alignment: .bottom) {
            if feedback == .solved {
                HStack(spacing: 10) {
                    Button(action: onReplay) {
                        Label("Replay", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(StickerButtonStyle(kind: .secondary))

                    Button(action: onContinue) {
                        HStack(spacing: 8) {
                            Text("Continue")
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(StickerButtonStyle(kind: .primary))
                }
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else {
                HintPill(feedback: feedback)
                    .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : bump) { content, scale in
                        content.scaleEffect(scale)
                    } keyframes: { _ in
                        KeyframeTrack {
                            SpringKeyframe(1.07, duration: 0.1, spring: .snappy)
                            SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                        }
                    }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? Motion.snap : Motion.pill, value: feedback)
        .frame(height: areaHeight, alignment: .bottom)
    }
}

private struct HintPill: View {
    let feedback: LessonViewModel.Feedback

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.system(.subheadline, weight: .black))
                .accessibilityHidden(true)
            Text(message)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .contentTransition(.opacity)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minHeight: 48)
        .background {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            shape
                .fill(background)
                .background(shape.stroke(.white, lineWidth: 8)) // 4 pt die-cut margin
                .shadow(color: .black.opacity(0.12), radius: 6, x: 0, y: 4)
        }
        .padding(4)
        .accessibilityElement(children: .combine)
    }

    private var message: String {
        switch feedback {
        case .instructions, .solved:
            "Press, drag and drop the right stickers"
        case .correct(let word, let remaining):
            remaining > 0 ? "Oui ! “\(word)” fits. \(remaining) to go." : "Oui ! That's the whole sentence."
        case .wrong(let reason):
            reason
        }
    }

    private var icon: String {
        switch feedback {
        case .instructions, .solved: "hand.point.up.left.fill"
        case .correct: "checkmark"
        case .wrong: "xmark"
        }
    }

    private var foreground: Color {
        switch feedback {
        case .correct: Palette.ink
        case .instructions, .solved, .wrong: .white
        }
    }

    private var background: Color {
        switch feedback {
        case .instructions, .solved: Palette.ink
        case .correct: Palette.lime
        case .wrong: Palette.error
        }
    }
}

/// Die-cut button: a colored chip with a white margin. Squishes on press.
struct StickerButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded, weight: .heavy))
            .foregroundStyle(kind == .primary ? Color.white : Palette.ink)
            .padding(.horizontal, 22)
            .frame(minHeight: 52)
            .frame(maxWidth: kind == .primary ? .infinity : nil)
            .background {
                Capsule()
                    .fill(fill)
                    .overlay {
                        Capsule().fill(
                            LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0)], startPoint: .top, endPoint: .center)
                        )
                    }
                    .overlay {
                        if kind == .secondary {
                            Capsule().strokeBorder(Palette.ink, lineWidth: 2)
                        }
                    }
            }
            .padding(4)
            .background(Capsule().fill(.white))
            .compositingGroup()
            .shadow(color: .black.opacity(configuration.isPressed ? 0.10 : 0.16), radius: configuration.isPressed ? 2 : 6, x: 0, y: configuration.isPressed ? 1 : 5)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .rotationEffect(.degrees(configuration.isPressed ? -1.5 : 0))
            .animation(Motion.lift, value: configuration.isPressed)
    }

    private var fill: AnyShapeStyle {
        switch kind {
        case .primary:
            AnyShapeStyle(LinearGradient(colors: [Palette.accentTop, Palette.accentBottom], startPoint: .top, endPoint: .bottom))
        case .secondary:
            AnyShapeStyle(Palette.lime)
        }
    }
}

/// Small press feedback for icon buttons.
struct SquishStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(Motion.lift, value: configuration.isPressed)
    }
}
