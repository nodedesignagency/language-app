import SwiftUI

/// The board: every word sticker and decoration, positioned absolutely in the `.lesson` space.
///
/// The stickers read where they are from the model. While the pile falls (or falls away at the
/// end), a separate, invisible `BoardClock` ticks the model every display frame. The stickers
/// are never inside that clock, so starting or stopping it can't interrupt a finger on one.
///
/// One layer for all stickers means a sticker never changes parent: from the pile, to the
/// finger, to its slot and back, it is the same view moving to a new position.
struct StickerLayer: View {
    let model: LessonViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The screen's height. When the page turns to the success state, the sentence's words leave
    /// with their tray by this much (`PageAway`).
    var pageHeight: CGFloat = 0

    var body: some View {
        let elapsed = model.fallStart.map { model.clock.timeIntervalSince($0) }
        let decor = model.decorStates()
        let words = model.stickers.indices.map { model.renderState(at: $0) }

        ZStack {
            ForEach(decor) { state in
                BoardDecor(state: state, fallTime: elapsed)
                    // Café stickers always lie under the words, so they never cover a word.
                    .zIndex(state.z - 100_000)
            }
            ForEach(words) { state in
                BoardSticker(model: model, state: state, fallTime: state.fall == nil ? nil : elapsed)
                    // Only the sentence's words are left on the page when it turns; anything
                    // still falling off the board keeps falling.
                    .modifier(PageAway(isAway: model.showParfait && state.sticker.isTarget, distance: pageHeight, reduceMotion: reduceMotion))
                    .zIndex(state.z)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            BoardClock(model: model)
        }
    }
}

/// Ticks the model once per display frame while the board moves, and draws nothing. Kept apart
/// from the stickers so pausing or resuming it never touches their gestures.
private struct BoardClock: View {
    let model: LessonViewModel

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !model.isTicking)) { context in
            Color.clear
                .onChange(of: context.date) { _, date in
                    model.tick(date)
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct BoardSticker: View {
    let model: LessonViewModel
    let state: StickerRenderState
    /// Seconds since the pile started falling away, or nil.
    let fallTime: Double?

    @GestureState private var isTouching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let sticker = state.sticker
        let fall = state.fall.map { $0.displacement(at: fallTime ?? 0) } ?? (dx: 0, dy: 0, spin: 0)

        StickerView(text: sticker.text, style: sticker.style, variant: sticker.variant, lifted: state.isLifted, peel: state.peel)
            .equatable()
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { size in
                model.updateSize(sticker.id, size)
            }
            // 44 pt on screen, even when the board scale shrinks the sticker.
            .frame(minWidth: 44 / state.scale, minHeight: 44 / state.scale)
            .contentShape(Rectangle())
            // Wrong drop: a quick no-no shake.
            .keyframeAnimator(initialValue: 0.0, trigger: state.shakeCount) { content, x in
                content.offset(x: x)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(-13, duration: 0.06, spring: .snappy)
                    SpringKeyframe(11, duration: 0.07, spring: .snappy)
                    SpringKeyframe(-8, duration: 0.07, spring: .snappy)
                    SpringKeyframe(5, duration: 0.07, spring: .snappy)
                    SpringKeyframe(0, duration: 0.14, spring: .bouncy)
                }
            }
            // Solved: the placed words do a little celebratory wiggle, one after another.
            .keyframeAnimator(initialValue: Wiggle(), trigger: state.wiggleCount) { content, wiggle in
                content
                    .rotationEffect(.degrees(wiggle.angle))
                    .scaleEffect(wiggle.scale)
            } keyframes: { [delay = state.wiggleDelay] _ in
                KeyframeTrack(\.angle) {
                    CubicKeyframe(0, duration: max(delay, 0.001))
                    SpringKeyframe(-9, duration: 0.1, spring: .snappy)
                    SpringKeyframe(8, duration: 0.12, spring: .snappy)
                    SpringKeyframe(-5, duration: 0.12, spring: .snappy)
                    SpringKeyframe(0, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1, duration: max(delay, 0.001))
                    SpringKeyframe(1.14, duration: 0.14, spring: .snappy)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
            }
            // Pieces drop in from above the screen, so they simply appear up there. Under Reduce
            // Motion there's no drop: the settled pile fades in.
            .animation(reduceMotion ? Motion.snap : nil) { content in
                content.opacity(state.isVisible ? 1 : 0)
            }
            .gesture(dragGesture(for: sticker.id), including: state.isInteractive ? .all : .none)
            .scaleEffect(state.scale)
            // The falling pile owns the angle while it moves.
            .transaction { transaction in
                if state.angleIsLive { transaction.animation = nil }
            } body: { content in
                content.rotationEffect(.degrees(state.angle))
            }
            .rotationEffect(.degrees(fall.spin))
            .offset(x: fall.dx, y: fall.dy)
            .allowsHitTesting(state.isVisible)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(Self.frenchSpeech(sticker.text)))
            .accessibilityHint("Adds this word to your sentence.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.activate(sticker.id) }
            .accessibilityHidden(!state.isAccessible)
            // One point for where it is, pile, finger or slot, so a drop is one spring on a
            // straight path. The finger owns it while dragging: never let a spring sneak in.
            .transaction { transaction in
                if state.positionIsLive { transaction.animation = nil }
            } body: { content in
                content.position(state.center)
            }
            // Placed stickers ride along when the tray lifts. A drop brings its own spring,
            // which the tray and the sentence share; hover changes come unanimated and get the
            // tray's.
            .transaction(value: state.trayLift) { transaction in
                if transaction.animation == nil {
                    transaction.animation = reduceMotion ? Motion.snap : Motion.tray
                }
            }
            // The touch is over. SwiftUI can report this before the gesture's end; the model
            // acts on whichever comes first.
            .onChange(of: isTouching) { _, touching in
                if !touching { model.touchEnded(sticker.id) }
            }
    }

    private func dragGesture(for id: WordSticker.ID) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .lesson)
            .updating($isTouching) { _, touching, _ in
                touching = true
            }
            .onChanged { value in
                model.dragChanged(id, translation: value.translation, velocity: value.velocity, startLocation: value.startLocation)
            }
            .onEnded { value in
                model.dragEnded(id, translation: value.translation, velocity: value.velocity)
            }
    }

    /// Tags the word as French so VoiceOver pronounces it with a French voice.
    private static func frenchSpeech(_ text: String) -> AttributedString {
        var speech = AttributedString(text)
        speech.languageIdentifier = "fr-FR"
        return speech
    }
}

/// A decoration in the pile. Not interactive, hidden from VoiceOver.
private struct BoardDecor: View {
    let state: DecorRenderState
    let fallTime: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fall = state.fall.map { $0.displacement(at: fallTime ?? 0) } ?? (dx: 0, dy: 0, spin: 0)
        let size = state.item.kind.size

        DecorView(kind: state.item.kind)
            .frame(width: size.width, height: size.height)
            .animation(reduceMotion ? Motion.snap : nil) { content in
                content.opacity(state.isVisible ? 1 : 0)
            }
            .scaleEffect(state.scale)
            .transaction { transaction in
                if state.isLive { transaction.animation = nil }
            } body: { content in
                content
                    .rotationEffect(.degrees(state.angle))
                    .rotationEffect(.degrees(fall.spin))
                    .offset(x: fall.dx, y: fall.dy)
                    .position(state.center)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct Wiggle {
    var angle: Double = 0
    var scale: Double = 1
}
