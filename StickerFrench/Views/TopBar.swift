import SwiftUI

/// Close button, one progress segment per word, and a "0/4" counter.
struct TopBar: View {
    let placed: Int
    let total: Int
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.inkSoft)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Palette.control))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SquishStyle())
            .accessibilityLabel("Close lesson")

            SegmentedProgress(placed: placed, total: total)
                .frame(height: 6)
                .accessibilityElement()
                .accessibilityLabel("Progress")
                .accessibilityValue("\(placed) of \(total) words placed")

            Text("\(placed)/\(total)")
                .font(.rounded(.footnote, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(placed)))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Palette.control))
                .accessibilityHidden(true) // the progress bar already says this
        }
        .animation(reduceMotion ? Motion.snap : Motion.progress, value: placed)
    }
}

private struct SegmentedProgress: View {
    let placed: Int
    let total: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Capsule()
                    .fill(index < placed ? Palette.accent : Palette.control)
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(.white.opacity(index < placed ? 0.35 : 0))
                            .frame(height: 2)
                            .padding(.horizontal, 3)
                            .padding(.top, 1)
                    }
            }
        }
    }
}

/// A small label, then the sentence to translate, big and centered.
struct PromptHeader: View {
    let instruction: String
    let prompt: String

    var body: some View {
        VStack(spacing: 10) {
            Text(instruction)
                .font(.rounded(.subheadline, weight: .semibold))
                .foregroundStyle(Palette.inkSoft)

            Text(prompt)
                .font(.rounded(.title, weight: .bold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// What to do, then how it's going, in one quiet centered line under the board: a hand and
/// "Press, drag and drop the right stickers", then "Oui !" or the decoy's "why" line, tinted.
/// No card and no bubble, so the stickers stay the loudest thing on screen. Each new message
/// rises in as the old one fades, and the line steps back while a sticker is held. Once the
/// sentence is solved it turns into Replay and Continue.
struct HintBar: View {
    let feedback: LessonViewModel.Feedback
    let bump: Int
    /// A sticker is in the finger: the hint steps back.
    let isHolding: Bool
    let onReplay: () -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Fixed room, so a longer "why" line never moves the board's floor. Scaled here, inside
    /// the screen's Dynamic Type cap.
    @ScaledMetric(relativeTo: .subheadline) private var areaHeight: CGFloat = 58

    var body: some View {
        ZStack {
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
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else {
                HintLine(feedback: feedback)
                    .id(bump)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 8)),
                        removal: .opacity.combined(with: .offset(y: -4))
                    ))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: areaHeight)
        .opacity(isHolding && feedback != .solved ? 0.38 : 1)
        .animation(reduceMotion ? Motion.snap : Motion.settle, value: isHolding)
        .animation(reduceMotion ? Motion.snap : Motion.pill, value: bump)
    }
}

/// One hint: an SF Symbol and a sentence, centered.
private struct HintLine: View {
    let feedback: LessonViewModel.Feedback

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: icon)
                .font(.rounded(.subheadline, weight: .semibold))
                .accessibilityHidden(true)
            Text(message)
                .font(.rounded(.subheadline, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 12)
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
        case .instructions, .solved: "hand.point.up.left"
        case .correct: "checkmark"
        case .wrong: "lightbulb"
        }
    }

    private var color: Color {
        switch feedback {
        case .instructions, .solved: Palette.inkSoft
        case .correct: Palette.successInk
        case .wrong: Palette.errorInk
        }
    }
}

/// Pill buttons. Primary: periwinkle with an ink outline. Secondary: quiet fill.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(.headline, weight: .semibold))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 20)
            .frame(minHeight: 52)
            .frame(maxWidth: kind == .primary ? .infinity : nil)
            .background {
                if kind == .primary {
                    Capsule()
                        .fill(
                            LinearGradient(colors: [Color(hex: 0xE9E7FC), Palette.accentSoft], startPoint: .top, endPoint: .bottom)
                                .shadow(.inner(color: .white.opacity(0.85), radius: 3, x: 0, y: 2))
                        )
                        .overlay(Capsule().strokeBorder(Palette.ink, lineWidth: 1.5))
                } else {
                    Capsule()
                        .fill(Palette.control.shadow(.inner(color: .white.opacity(0.6), radius: 2, x: 0, y: 1.5)))
                }
            }
            .softShadow(tint: kind == .primary ? Palette.accent : Palette.shadow, lifted: configuration.isPressed ? 0 : 0.3)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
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
