import SwiftUI

/// The sticker sentence builder. Read the English, build it in French by dragging the
/// right word stickers into the tray. Decoys bounce back with a "why" line.
///
/// Layers, back to front: grid paper → header, tray and hint pill → decoration → word
/// stickers → "Parfait !". Every layer shares the `.lesson` coordinate space.
struct LessonView: View {
    @State private var model: LessonViewModel
    private let onClose: () -> Void
    private let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(lesson: Lesson, onClose: @escaping () -> Void = {}, onContinue: @escaping () -> Void = {}) {
        self.init(model: LessonViewModel(lesson: lesson), onClose: onClose, onContinue: onContinue)
    }

    init(model: LessonViewModel, onClose: @escaping () -> Void = {}, onContinue: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.onClose = onClose
        self.onContinue = onContinue
    }

    var body: some View {
        ZStack(alignment: .top) {
            PaperBackground()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TopBar(placed: model.placedCount, total: model.targetCount, onClose: onClose)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                PromptHeader(
                    instruction: model.lesson.instruction,
                    prompt: model.lesson.prompt,
                    mood: mascotMood,
                    bump: model.feedbackCount
                )
                .padding(.leading, 22)
                .padding(.trailing, 16)
                .padding(.top, 14)

                TrayView(model: model)
                    .padding(.horizontal, 16)
                    .padding(.top, 18)

                // The sticker board: an empty region the stickers are scattered over.
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .lesson)
                    } action: { frame in
                        model.updateBoard(frame)
                    }

                HintBar(
                    feedback: model.feedback,
                    bump: model.feedbackCount,
                    onReplay: { model.replay() },
                    onContinue: onContinue
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)

            DecorLayer(model: model)
            StickerLayer(model: model)
            ParfaitOverlay(model: model)
        }
        .coordinateSpace(.lesson)
        .preferredColorScheme(.light)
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

    private var mascotMood: BlobMood {
        switch model.feedback {
        case .instructions: .calm
        case .correct: .happy
        case .wrong: .oops
        case .solved: .love
        }
    }
}
