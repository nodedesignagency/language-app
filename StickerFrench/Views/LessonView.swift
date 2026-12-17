import SwiftUI

/// The sticker sentence builder. Read the English, build it in French by dragging the
/// right word stickers into the tray. The stickers rain down from above the screen into a pile
/// at the bottom when it opens; wrong ones get tossed back onto it with a "why" line.
///
/// Layers, back to front: the page (`PageBackdrop`) → header, tray and feedback line → the
/// board (decorations and word stickers) → "Parfait !" → Replay and Continue. Every layer
/// shares the `.lesson` coordinate space.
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

            StickerLayer(model: model)
            ParfaitOverlay(model: model)

            SolvedButtons(isShown: model.feedback == .solved, onReplay: { model.replay() }, onContinue: onContinue)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        .coordinateSpace(.lesson)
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
