import SwiftUI

/// Close button, progress bar and a "0/4" counter.
struct TopBar: View {
    let placed: Int
    let total: Int
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.cobalt)
                    .frame(width: 40, height: 40)
                    .background {
                        Circle()
                            .fill(Palette.card)
                            .shadow(color: Palette.shadow.opacity(0.10), radius: 4, x: 0, y: 2)
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SquishStyle())
            .accessibilityLabel("Close lesson")

            ProgressTrack(progress: total > 0 ? Double(placed) / Double(total) : 0)
                .frame(height: 12)
                .accessibilityElement()
                .accessibilityLabel("Progress")
                .accessibilityValue("\(placed) of \(total) words placed")

            Text("\(placed)/\(total)")
                .font(.rounded(.subheadline, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(placed)))
                .foregroundStyle(Palette.cobalt)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .overlay(Capsule().strokeBorder(Palette.cobalt, lineWidth: 1.5))
                .accessibilityHidden(true) // the progress bar already says this
        }
        .animation(reduceMotion ? Motion.snap : Motion.progress, value: placed)
    }
}

private struct ProgressTrack: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.track)
                Capsule()
                    .fill(LinearGradient(colors: [Palette.cobaltLight, Palette.cobalt], startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(.white.opacity(0.35))
                            .frame(height: 3)
                            .padding(.horizontal, 6)
                            .padding(.top, 2.5)
                    }
                    .frame(width: max(proxy.size.height, proxy.size.width * progress))
                    .opacity(progress > 0 ? 1 : 0)
            }
        }
    }
}

/// "Make it in French" chip, the English sentence in big cobalt type, and the mascot.
struct PromptHeader: View {
    let instruction: String
    let prompt: String
    let mood: BlobMood
    let bump: Int

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(instruction)
                    .font(.rounded(.caption, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Palette.cobalt))

                Text(prompt)
                    .font(.rounded(.largeTitle, weight: .heavy))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.cobalt)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Mascot(mood: mood, bump: bump)
        }
    }
}

/// A little blob who reacts: content while you think, happy on a right word, "oops" on a
/// wrong one, heart eyes when the sentence is done.
struct Mascot: View {
    let mood: BlobMood
    let bump: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        BlobSticker(mood: mood, tint: .sunny)
            .frame(width: 66, height: 60)
            .keyframeAnimator(initialValue: Bounce(), trigger: reduceMotion ? 0 : bump) { content, bounce in
                content
                    .scaleEffect(bounce.scale)
                    .rotationEffect(.degrees(bounce.angle))
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.16, duration: 0.12, spring: .snappy)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.angle) {
                    SpringKeyframe(-9, duration: 0.1, spring: .snappy)
                    SpringKeyframe(7, duration: 0.12, spring: .snappy)
                    SpringKeyframe(0, duration: 0.3, spring: .bouncy)
                }
            }
            .rotationEffect(.degrees(6))
            .accessibilityHidden(true)
    }

    private struct Bounce {
        var scale: Double = 1
        var angle: Double = 0
    }
}

/// The bottom hint pill. It speaks for the game (instructions, "Oui !", the decoy's "why"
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
                    .buttonStyle(PillButtonStyle(kind: .secondary))

                    Button(action: onContinue) {
                        HStack(spacing: 8) {
                            Text("Continue")
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(PillButtonStyle(kind: .primary))
                }
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else {
                HintPill(feedback: feedback)
                    .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : bump) { content, scale in
                        content.scaleEffect(scale)
                    } keyframes: { _ in
                        KeyframeTrack {
                            SpringKeyframe(1.06, duration: 0.1, spring: .snappy)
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
                .font(.rounded(.body, weight: .bold))
                .accessibilityHidden(true)
            Text(message)
                .font(.rounded(.subheadline, weight: .semibold))
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .contentTransition(.opacity)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(minHeight: 50)
        .background {
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .fill(background)
                .shadow(color: Palette.shadow.opacity(0.08), radius: 8, x: 0, y: 4)
        }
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
        case .correct: "checkmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        }
    }

    private var foreground: Color {
        switch feedback {
        case .instructions, .solved: Palette.cobalt
        case .correct: Palette.successInk
        case .wrong: Palette.errorInk
        }
    }

    private var background: Color {
        switch feedback {
        case .instructions, .solved: Palette.card
        case .correct: Palette.successBackground
        case .wrong: Palette.errorBackground
        }
    }
}

/// Capsule buttons: filled cobalt (primary) or outlined (secondary). Squish on press.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(.headline, weight: .bold))
            .foregroundStyle(kind == .primary ? Color.white : Palette.cobalt)
            .padding(.horizontal, 22)
            .frame(minHeight: 54)
            .frame(maxWidth: kind == .primary ? .infinity : nil)
            .background {
                if kind == .primary {
                    Capsule().fill(LinearGradient(colors: [Palette.cobaltLight, Palette.cobalt], startPoint: .top, endPoint: .bottom))
                } else {
                    Capsule().fill(Palette.card)
                        .overlay(Capsule().strokeBorder(Palette.cobalt, lineWidth: 1.5))
                }
            }
            .shadow(
                color: Palette.shadow.opacity(configuration.isPressed ? 0.06 : 0.12),
                radius: configuration.isPressed ? 2 : 8,
                x: 0,
                y: configuration.isPressed ? 1 : 4
            )
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(Motion.lift, value: configuration.isPressed)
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
