import SwiftUI

/// Every word sticker, positioned absolutely in the `.lesson` space.
///
/// One layer for all stickers means a sticker never changes parent: from the board, to the
/// finger, to its slot, it is the same view moving to a new position, so every transition
/// is one continuous spring.
struct StickerLayer: View {
    let model: LessonViewModel

    var body: some View {
        let states = model.stickers.indices.map { model.renderState(at: $0) }
        let fallStart = model.fallStart
        let dropStart = model.dropStart
        let isFalling = fallStart != nil && model.phase != .solved

        // The timeline only ticks while stickers drop in, or the decoys fall off.
        TimelineView(.animation(minimumInterval: nil, paused: !isFalling && dropStart == nil)) { context in
            let elapsed = fallStart.map { context.date.timeIntervalSince($0) }
            let dropTime = dropStart.map { context.date.timeIntervalSince($0) }
            ZStack {
                // Peeled-off stickers leave a dotted ghost on the sheet, so you can see where
                // they came from (and where a wrong one will go back to).
                ForEach(states.filter(\.showsGhost)) { state in
                    DottedCapsule(fill: Palette.ink.opacity(0.03), dots: Palette.inkFaint)
                        .frame(width: state.ghostSize.width, height: state.ghostSize.height)
                        .rotationEffect(.degrees(state.sticker.homeTilt))
                        .position(state.home)
                        .zIndex(-1)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                ForEach(states) { state in
                    BoardSticker(
                        model: model,
                        state: state,
                        fallTime: state.fall == nil ? nil : elapsed,
                        dropTime: dropTime
                    )
                    .zIndex(state.z)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct BoardSticker: View {
    let model: LessonViewModel
    let state: StickerRenderState
    /// Seconds since the decoys started falling, or nil.
    let fallTime: Double?
    /// Seconds since the stickers started dropping in, or nil.
    let dropTime: Double?

    @GestureState private var isTouching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let sticker = state.sticker
        let fall = (state.fall.map { $0.displacement(at: fallTime ?? 0) }) ?? (dx: 0, dy: 0, spin: 0)
        let drop = state.drop?.pose(at: dropTime ?? 0) ?? DropPose()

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
            // Under Reduce Motion (no drop), pop onto the sheet instead.
            .animation(entranceAnimation) { content in
                content
                    .opacity(state.isVisible ? 1 : 0)
                    .scaleEffect(state.isVisible ? 1 : 1.35)
            }
            .opacity(drop.isHidden ? 0 : 1)
            .gesture(dragGesture(for: sticker.id), including: state.isInteractive && drop.isResting ? .all : .none)
            .scaleEffect(state.scale)
            .rotationEffect(.degrees(state.baseTilt))
            .rotationEffect(.degrees(state.dragTilt))
            // The finger owns the offset while dragging: never let a spring sneak in.
            .transaction { transaction in
                if state.isDragging { transaction.animation = nil }
            } body: { content in
                content.offset(state.offset)
            }
            .rotationEffect(.degrees(fall.spin))
            .offset(x: fall.dx, y: fall.dy)
            // Dropping in: falls from above the screen onto its spot.
            .rotationEffect(.degrees(drop.angle))
            .offset(y: drop.dy)
            .allowsHitTesting(state.isVisible)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(Self.frenchSpeech(sticker.text)))
            .accessibilityHint("Adds this word to your sentence.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.activate(sticker.id) }
            .accessibilityHidden(!state.isAccessible || drop.isHidden)
            .position(state.center)
            // Placed stickers ride along when the tray lifts.
            .animation(reduceMotion ? Motion.snap : Motion.tray, value: state.trayLift)
            .onChange(of: isTouching) { _, touching in
                if !touching { model.dragCancelled(sticker.id) }
            }
    }

    private var entranceAnimation: Animation? {
        // Dropping stickers simply appear above the screen and fall in.
        guard model.playsEntrance, state.drop == nil else { return nil }
        return (reduceMotion ? Motion.snap : Motion.entrance).delay(state.entranceDelay)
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
                model.dragEnded(id, translation: value.translation)
            }
    }

    /// Tags the word as French so VoiceOver pronounces it with a French voice.
    private static func frenchSpeech(_ text: String) -> AttributedString {
        var speech = AttributedString(text)
        speech.languageIdentifier = "fr-FR"
        return speech
    }
}

private struct Wiggle {
    var angle: Double = 0
    var scale: Double = 1
}
