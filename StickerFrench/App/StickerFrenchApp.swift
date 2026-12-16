import SwiftUI

@main
struct StickerFrenchApp: App {
    init() {
        FontRegistry.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup {
            LessonFlow()
        }
    }
}

/// Demo shell: Continue moves to the next sample lesson, Close restarts the current one.
private struct LessonFlow: View {
    @State private var index = 0
    @State private var run = 0
    private let lessons = Lesson.samples

    var body: some View {
        let lesson = lessons[index]
        LessonView(
            lesson: lesson,
            onClose: { run += 1 },
            onContinue: {
                withAnimation(Motion.returnHome) {
                    index = (index + 1) % lessons.count
                }
            }
        )
        .id("\(lesson.id)-\(run)")
        .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
    }
}
