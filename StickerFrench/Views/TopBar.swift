import SwiftUI

/// A glass close button, and the session's name ("Daily practice") centered in the bar like a
/// navigation title. No progress up here: the tray already shows the sentence being built.
struct TopBar: View {
    let title: String
    let onClose: () -> Void

    @Environment(\.pageStyle) private var page

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(page.closeInk)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassCircleButtonStyle())
            .accessibilityLabel("Close lesson")

            Text(title)
                .font(.rounded(.headline, weight: .semibold))
                .foregroundStyle(page.ink)
                .pageTextShadow(page)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            // Same width as the close button, so the title sits on the screen's center line.
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }
}

/// A round glass button. On iOS 26 it's real Liquid Glass: it picks up the paper behind it
/// and swells and glints under the finger. Built with an older SDK, or running on iOS 17–18,
/// it's a paper-glass stand-in: a milky translucent disc with a bright rim at the top that
/// fades toward the bottom, a warm contact shadow, and a small squish when pressed.
struct GlassCircleButtonStyle: ButtonStyle {
    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            configuration.label
                .glassEffect(.regular.interactive(), in: .circle)
        } else {
            PaperGlassCircle(isPressed: configuration.isPressed) { configuration.label }
        }
        #else
        PaperGlassCircle(isPressed: configuration.isPressed) { configuration.label }
        #endif
    }
}

private struct PaperGlassCircle<Label: View>: View {
    let isPressed: Bool
    @ViewBuilder let label: Label

    /// On the garden's dark page the disc is smoky instead of milky, so its white ✕ reads.
    @Environment(\.pageStyle) private var page

    var body: some View {
        let isDark = page.colorScheme == .dark
        label
            .background {
                Circle()
                    .fill(LinearGradient(
                        colors: isDark ? [.white.opacity(0.2), .white.opacity(0.08)] : [.white.opacity(0.62), .white.opacity(0.34)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .overlay {
                        Circle().strokeBorder(
                            LinearGradient(
                                colors: isDark ? [.white.opacity(0.5), .white.opacity(0.1)] : [.white.opacity(0.95), Palette.shadow.opacity(0.14)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                    }
            }
            .softShadow(lifted: isPressed ? 0 : 0.15)
            .scaleEffect(isPressed ? 0.9 : 1)
            .animation(Motion.lift, value: isPressed)
    }
}

/// How it's going, in one quiet line under the tray: a café sticker pops in (a treat for a right
/// word, a tipped-over sugar cube for a wrong one), with a short tinted "Oui !" or "Oups !" and
/// the rest in calm ink. Empty until the first answer, so the stickers speak for themselves. No
/// card and no bubble. Each new message rises in as the old one fades, its sticker pops in with
/// it, and the line steps back while a sticker is held.
struct FeedbackLine: View {
    let feedback: LessonViewModel.Feedback
    let bump: Int
    /// A sticker is in the finger: the line steps back.
    let isHolding: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A right word earns a treat, a different one each time; a wrong one tips a sugar cube over.
    private static let treats: [CafeArt] = [.croissant, .macaron, .painAuChocolat, .cafeCreme]

    /// Fixed room for two lines, so a longer "why" line never moves the board.
    @ScaledMetric(relativeTo: .subheadline) private var areaHeight: CGFloat = 44

    var body: some View {
        ZStack {
            switch feedback {
            case .correct(let word, let remaining):
                HintLine(
                    mood: .happy,
                    art: Self.treats[bump % Self.treats.count],
                    title: "Oui\u{00A0}!",
                    message: remaining > 0 ? "“\(word)” fits. \(remaining) to go." : "That's the whole sentence.",
                    spokenTitle: "Correct."
                )
                .id(bump)
                .transition(transition)
            case .wrong(let reason):
                HintLine(mood: .oops, art: .sugarCube, title: "Oups\u{00A0}!", message: reason, spokenTitle: "Not quite.")
                    .id(bump)
                    .transition(transition)
            case .instructions, .solved:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: areaHeight)
        .opacity(isHolding ? 0.38 : 1)
        .animation(reduceMotion ? Motion.snap : Motion.settle, value: isHolding)
        .animation(reduceMotion ? Motion.snap : Motion.pill, value: bump)
    }

    /// Each new message rises in as the old one fades.
    private var transition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 8)),
            removal: .opacity.combined(with: .offset(y: -4))
        )
    }
}

/// Replay and Continue, at the bottom of the success page. They pop on as the page settles, and
/// leave at once when tapped.
struct SolvedButtons: View {
    let isShown: Bool
    let onReplay: () -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isShown {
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
                .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? Motion.snap : isShown ? Motion.pill.delay(0.34) : Motion.pill, value: isShown)
    }
}

/// One feedback message: its café sticker, then a short tinted title and the rest of the
/// sentence in calm ink, wrapping under it.
private struct HintLine: View {
    let mood: BlobMood
    /// The café sticker that pops in beside it.
    let art: CafeArt
    /// "Oui !" or "Oups !", in the state's color.
    let title: String
    let message: String
    /// What VoiceOver says for the title (the French interjection reads oddly in English).
    let spokenTitle: String

    @Environment(\.pageStyle) private var page

    var body: some View {
        let isHappy = mood == .happy
        HStack(alignment: .center, spacing: 10) {
            ReactionCafe(art: art, isHappy: isHappy)
            Text("\(Text(title).font(.rounded(.subheadline, weight: .bold)).foregroundStyle(isHappy ? page.yesInk : page.oopsInk)) \(Text(message).font(.rounded(.subheadline, weight: .medium)).foregroundStyle(page.inkSoft))")
                .pageTextShadow(page)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(spokenTitle) \(message)")
    }
}

/// The feedback's café sticker: a treat for a right word, popping in and settling upright; for a
/// wrong one the sugar cube, landing tipped over. (It replaced the blob: the owner's call.)
private struct ReactionCafe: View {
    let art: CafeArt
    let isHappy: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false

    var body: some View {
        let size = art.size(width: 38)
        ArtSticker(art: art)
            .frame(width: size.width, height: size.height)
            .scaleEffect(isIn ? 1 : 0.45)
            // A treat pops in upright; the sugar cube lands tipped over.
            .rotationEffect(.degrees(isIn ? (isHappy ? 0 : 16) : (isHappy ? -16 : 34)))
            .onAppear {
                if reduceMotion {
                    isIn = true
                } else {
                    withAnimation(Motion.react) { isIn = true }
                }
            }
            .accessibilityHidden(true)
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
