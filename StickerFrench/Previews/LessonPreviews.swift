import SwiftUI

#if DEBUG
// The three states the screen spends its life in. All are live: you can keep playing
// from any of them in the canvas.

#Preview("Start") {
    LessonView(lesson: .coffee)
}

#Preview("Mid-drag") {
    // "Je" and "voudrais" are placed; "un café" is lifted and hovering over the tray.
    LessonView(model: .preview(placing: ["Je", "voudrais"], dragging: "un café", progress: 0.88))
}

#Preview("Solved") {
    LessonView(model: .previewSolved())
}

#Preview("Another lesson") {
    LessonView(lesson: .friend)
}
#endif
