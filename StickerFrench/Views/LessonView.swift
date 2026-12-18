import SwiftUI

/// The sticker sentence builder. Read the English, build it in French by dragging the
/// right word stickers into the tray. The stickers rain down from above the screen into a pile
/// at the bottom when it opens; wrong ones get tossed back onto it with a "why" line.
///
/// Layers, back to front: the page (`PageBackdrop`) → header, tray and feedback line → the
/// board (decorations and word stickers) → "Parfait !" → Replay and Continue. Every layer
/// shares the `.lesson` coordinate space.
///
/// Solved, the page turns to the success state: the whole exercise (top bar, prompt, tray with
/// its sentence, feedback) slides up off the screen while the café receipt rises from below
/// into its place, as one strip on one spring (`PageAway`, `PageIn`). The backdrop stays.
struct LessonView: View {
    @State private var model: LessonViewModel
    /// The session's name, centered in the top bar.
    private let title: String
    private let onClose: () -> Void
    private let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The page's look (see `PageStyle`). Debug builds switch it with a double tap on an empty
    /// part of the page; it's remembered between runs.
    @AppStorage("pageStyle") private var pageStyle: PageStyle = .rings
    /// The screen's full height, safe areas included: how far the page travels when it turns.
    @State private var pageHeight: CGFloat = 0

    init(
        lesson: Lesson,
        title: String = "Daily practice",
        onClose: @escaping () -> Void = {},
        onContinue: @escaping () -> Void = {}
    ) {
        self.init(model: LessonViewModel(lesson: lesson), title: title, onClose: onClose, onContinue: onContinue)
    }

    init(
        model: LessonViewModel,
        title: String = "Daily practice",
        onClose: @escaping () -> Void = {},
        onContinue: @escaping () -> Void = {}
    ) {
        _model = State(initialValue: model)
        self.title = title
        self.onClose = onClose
        self.onContinue = onContinue
    }

    var body: some View {
        ZStack(alignment: .top) {
            PageBackdrop(style: pageStyle)
                .ignoresSafeArea()
                #if DEBUG
                .onTapGesture(count: 2) { pageStyle = pageStyle.next }
                #endif

            VStack(spacing: 0) {
                TopBar(title: title, onClose: onClose)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                // The sentence on a taped paper slip (`style: .notepad` brings back the torn
                // notepad sheet). Room to breathe around it: the tape sticks out ~17 pt above.
                PromptHeader(instruction: model.lesson.instruction, prompt: model.lesson.prompt)
                    .padding(.horizontal, 24)
                    .padding(.top, 36)

                TrayView(model: model)
                    .padding(.horizontal, 16)
                    .padding(.top, 30)

                FeedbackLine(feedback: model.feedback, bump: model.feedbackCount, isHolding: model.drag != nil)
                    .padding(.horizontal, 20)
                    .padding(.top, 10)

                // The board: the stickers rain down into a pile at the bottom of the screen.
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .lesson)
                    } action: { frame in
                        model.updateBoard(frame)
                    }
                    .ignoresSafeArea(edges: .bottom)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            // Solved: the exercise slides up and away; the receipt takes its place.
            .modifier(PageAway(isAway: model.showParfait, distance: pageHeight, reduceMotion: reduceMotion))
            .allowsHitTesting(!model.showParfait)
            .accessibilityHidden(model.showParfait)

            StickerLayer(model: model, pageHeight: pageHeight)
            ParfaitOverlay(model: model, pageHeight: pageHeight)
                // Centred in the page above Replay and Continue.
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 76)

            SolvedButtons(isShown: model.showParfait, onReplay: { model.replay() }, onContinue: onContinue)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        .coordinateSpace(.lesson)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
        } action: { height in
            pageHeight = height
        }
        .environment(\.pageStyle, pageStyle)
        // The pile reaches the bottom edge: a swipe up from a low sticker picks it up instead of
        // going home.
        .defersSystemGestures(on: .bottom)
        .preferredColorScheme(pageStyle.colorScheme)
        .sensoryFeedback(.impact(weight: .light), trigger: model.liftEvents)
        .sensoryFeedback(.success, trigger: model.successEvents)
        .sensoryFeedback(.error, trigger: model.errorEvents)
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.slapEvents)
        .sensoryFeedback(.selection, trigger: model.trayMood) { _, newMood in
            newMood == .hovering
        }
        .onChange(of: reduceMotion, initial: true) { _, isReduced in
            model.reduceMotion = isReduced
        }
    }
}

/// The exercise page leaving for the success state: it slides up off the screen on the page's
/// spring, and back down on Replay. The tray's placed words wear it too (`StickerLayer`), so the
/// sentence leaves in its tray. Reduce Motion: it fades instead of travelling.
struct PageAway: ViewModifier {
    let isAway: Bool
    /// The screen's height: the page leaves completely.
    let distance: CGFloat
    let reduceMotion: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content.animation(Motion.snap) { $0.opacity(isAway ? 0 : 1) }
        } else {
            content.animation(Motion.pageTurn) { $0.offset(y: isAway ? -distance : 0) }
        }
    }
}
