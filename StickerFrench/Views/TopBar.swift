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
                    .font(.system(size: 13, weight: .semibold))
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
                .font(.label(.footnote))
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

/// A small lowercase label, then the sentence to translate in New York, centered, like the
/// first line of a page.
struct PromptHeader: View {
    let instruction: String
    let prompt: String

    var body: some View {
        VStack(spacing: 10) {
            Text(instruction.lowercased())
                .font(.label(.footnote))
                .tracking(0.3)
                .foregroundStyle(Palette.inkSoft)

            Text(prompt)
                .font(.display(.title))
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

/// A little blob who reacts: content while you think, happy on a right word, "oops" on a
/// wrong one, heart eyes when the sentence is done.
struct Mascot: View {
    let mood: BlobMood
    let bump: Int
    var size = CGSize(width: 52, height: 48)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        BlobSticker(mood: mood, tint: .sunny)
            .frame(width: size.width, height: size.height)
            .keyframeAnimator(initialValue: Bounce(), trigger: reduceMotion ? 0 : bump) { content, bounce in
                content
                    .scaleEffect(bounce.scale, anchor: .bottom)
                    .rotationEffect(.degrees(bounce.angle), anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.14, duration: 0.12, spring: .snappy)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.angle) {
                    SpringKeyframe(-8, duration: 0.1, spring: .snappy)
                    SpringKeyframe(6, duration: 0.12, spring: .snappy)
                    SpringKeyframe(0, duration: 0.3, spring: .bouncy)
                }
            }
            .accessibilityHidden(true)
    }

    private struct Bounce {
        var scale: Double = 1
        var angle: Double = 0
    }
}

/// The mascot and what it says: instructions, "Oui !", the decoy's "why" line. Once the
/// sentence is solved the speech bubble turns into Replay and Continue.
struct HintBar: View {
    let feedback: LessonViewModel.Feedback
    let bump: Int
    let mood: BlobMood
    let onReplay: () -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Fixed room, so a longer "why" line never shifts the board. Scaled here, inside the
    /// screen's Dynamic Type cap.
    @ScaledMetric(relativeTo: .subheadline) private var areaHeight: CGFloat = 76

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Mascot(mood: mood, bump: bump)
                .padding(.bottom, 2)

            ZStack(alignment: .bottomLeading) {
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
                    .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
                } else {
                    SpeechBubble(feedback: feedback)
                        .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : bump) { content, scale in
                            content.scaleEffect(scale, anchor: .bottomLeading)
                        } keyframes: { _ in
                            KeyframeTrack {
                                SpringKeyframe(1.04, duration: 0.1, spring: .snappy)
                                SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                            }
                        }
                        .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(reduceMotion ? Motion.snap : Motion.pill, value: feedback)
        .frame(height: areaHeight, alignment: .bottom)
    }
}

/// What the mascot says, in a soft card tinted by how it's going. The square bottom-left corner
/// points at the mascot.
private struct SpeechBubble: View {
    let feedback: LessonViewModel.Feedback

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            Image(systemName: icon)
                .font(.system(.subheadline, weight: .semibold))
                .accessibilityHidden(true)
            Text(message)
                .font(.rounded(.subheadline, weight: .medium))
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .contentTransition(.opacity)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 46)
        .background {
            SoftCard(
                shape: UnevenRoundedRectangle(
                    topLeadingRadius: 20,
                    bottomLeadingRadius: 6,
                    bottomTrailingRadius: 20,
                    topTrailingRadius: 20,
                    style: .continuous
                ),
                tint: tint
            )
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
        case .instructions, .solved: "hand.point.up.left"
        case .correct: "checkmark"
        case .wrong: "lightbulb"
        }
    }

    private var foreground: Color {
        switch feedback {
        case .instructions, .solved: Palette.ink
        case .correct: Palette.successInk
        case .wrong: Palette.errorInk
        }
    }

    private var tint: Color {
        switch feedback {
        case .instructions, .solved: Palette.accent
        case .correct: Palette.success
        case .wrong: Palette.error
        }
    }
}

/// Lowercase mono pill buttons. Primary: periwinkle with an ink outline. Secondary: quiet fill.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.label(.subheadline, weight: .semibold))
            .textCase(.lowercase)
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
