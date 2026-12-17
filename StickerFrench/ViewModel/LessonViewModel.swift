#if canImport(Accessibility)
import Accessibility
#endif
import Observation
import SwiftUI

/// Everything one sentence-builder screen needs: which words are placed, what is being
/// dragged, what the feedback line says, and where every piece on the board is.
///
/// The board is a real pile. Words and decorations rain down from above the screen when the
/// lesson opens, then land, tumble and settle at the bottom in a small physics world
/// (`PhysicsWorld`). Lift a sticker and it leaves the world, so the ones resting on it fall into
/// the gap; let go anywhere but the tray and it drops back in from where you let go.
///
/// Geometry lives in the `.lesson` coordinate space. Views report the board, tray and sticker
/// frames; the model builds the world, lays out the tray's sentence, and hands back one render
/// state per piece. Visual state changes happen inside a single `withAnimation` per event, and
/// anything the physics or a finger moves carries a flag that strips animation from its
/// position, so neither ever picks up a spring by accident.
@MainActor
@Observable
final class LessonViewModel {

    // MARK: - Types

    enum Phase: Equatable {
        case playing
        case celebrating
        case solved
    }

    enum Feedback: Equatable {
        case instructions
        case correct(word: String, remaining: Int)
        case wrong(reason: String)
        case solved
    }

    enum TrayMood: Equatable {
        case idle
        case hovering
        case error
        case solved
    }

    /// A sticker off the board: where it was in the pile, and how far it has moved since.
    struct Hold: Equatable {
        var origin: Pose
        var translation: CGSize = .zero

        var center: CGPoint {
            CGPoint(x: origin.center.x + translation.width, y: origin.center.y + translation.height)
        }
    }

    struct Drag: Equatable {
        let id: WordSticker.ID
        var hold: Hold
        /// Degrees, from horizontal drag velocity: the paper swings a little.
        var tilt: Double = 0
        var startedAt: Date = .now
        /// Set by previews; any real touch clears it.
        var isSynthetic = false
        /// The furthest the finger has pulled, in points: the sticker peels off as it grows.
        var pulled: CGFloat = 0
    }

    struct TrayLift: Equatable {
        var scale: CGFloat = 1
        var y: CGFloat = 0
        static let none = TrayLift()
        static let hovering = TrayLift(scale: 1.025, y: -4)
    }

    // MARK: - Tuning

    static let trayScale: CGFloat = 0.8
    /// Padding inside the tray card.
    static let trayPadding: CGFloat = 14
    /// Every empty sticker spot is this wide, whatever word belongs there, so spots give nothing away.
    static let placeholderWidth: CGFloat = 76
    /// Gaps between words in the tray. Negative because a sticker's frame carries a few points of
    /// invisible margin around its white rim; this leaves a ~5 pt visible gap, like words in a sentence.
    static let slotSpacing: CGFloat = -2
    static let slotLineSpacing: CGFloat = -6
    static let liftScale: CGFloat = 1.1
    static let tapSlop: CGFloat = 10
    static let tapMaxDuration: TimeInterval = 0.35
    static let trayHitMargin: CGFloat = 14
    /// Pieces appear this far above the top of the lesson space: above the status bar, out of sight.
    static let spawnTop: CGFloat = -110
    /// The pile's walls sit this far in from the board's sides.
    static let wallInset: CGFloat = 8
    /// The pile's floor sits this far above the bottom of the board (the bottom of the screen).
    static let floorInset: CGFloat = 12
    /// Past this tilt a soft spring turns a word back toward level. Words still lean on each
    /// other, but settle within about 25°, so they stay readable.
    static let wordUprightLimit = 12.0
    static let decorUprightLimit = 30.0

    // MARK: - Content

    let lesson: Lesson
    let stickers: [WordSticker]
    let decor: [DecorItem]
    let fallParams: [String: FallParams]
    let playsEntrance: Bool

    // MARK: - Game state

    private(set) var placedIDs: Set<WordSticker.ID> = []
    private(set) var phase: Phase = .playing
    private(set) var feedback: Feedback = .instructions
    /// Bumps on every feedback change, to swap the feedback line in.
    private(set) var feedbackCount = 0
    private(set) var trayMood: TrayMood = .idle

    // MARK: - Interaction

    private(set) var drag: Drag?
    private(set) var liftedIDs: Set<WordSticker.ID> = []
    /// Wrong stickers shaking where they were dropped, before they're tossed back on the pile.
    private(set) var rejections: [WordSticker.ID: Hold] = [:]
    private(set) var shakeCounts: [WordSticker.ID: Int] = [:]
    /// The last sticker touched stays on top while it travels.
    private(set) var topID: WordSticker.ID?
    /// Which corner of each sticker lifts when it's peeled: the one nearest the finger that
    /// picked it up. Kept after the drag, so the same corner smooths flat where it lands.
    private(set) var peelCorners: [WordSticker.ID: CGPoint] = [:]

    // MARK: - Board

    /// True while the pile is moving: the board's timeline ticks and steps the world.
    private(set) var isSimulating = false
    /// Where everything came to rest. Read while the world sleeps.
    private(set) var restPoses: [String: Pose] = [:]
    /// Stacking order: later drops land on top.
    private(set) var dropOrder: [String: Double] = [:]

    private let world = PhysicsWorld()
    @ObservationIgnored private var spawnPoses: [String: Pose] = [:]
    /// Where each word's vinyl sits inside its frame. The physics body is the vinyl, so
    /// neighbours in the pile touch rim to rim.
    @ObservationIgnored private var inkRects: [String: CGRect] = [:]
    @ObservationIgnored private var dropCount: UInt64 = 0
    @ObservationIgnored private var nextZ = 0.0
    @ObservationIgnored private var toss: SeededGenerator

    // MARK: - Celebration

    private(set) var fallStart: Date?
    /// Where each decoy and decoration was when the pile broke up.
    private(set) var fallOrigins: [String: Pose] = [:]
    private(set) var decoysHidden = false
    private(set) var showParfait = false
    private(set) var celebrateCount = 0

    // MARK: - Haptic triggers

    private(set) var liftEvents = 0
    private(set) var successEvents = 0
    private(set) var errorEvents = 0
    private(set) var slapEvents = 0

    // MARK: - Geometry (`.lesson` space)

    private(set) var boardFrame: CGRect = .zero
    private(set) var trayFrame: CGRect = .zero
    private(set) var stickerSizes: [WordSticker.ID: CGSize] = [:]
    private(set) var boardScale: CGFloat = 1
    private(set) var isLaidOut = false

    /// Mirrors the Reduce Motion setting; the view keeps it in sync.
    var reduceMotion = false

    @ObservationIgnored private var tiltRelaxTask: Task<Void, Never>?
    @ObservationIgnored private var revealTask: Task<Void, Never>?
    @ObservationIgnored private var celebrationTask: Task<Void, Never>?
    @ObservationIgnored private var rejectTasks: [WordSticker.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingPreviewDrag: (id: WordSticker.ID, progress: CGFloat)?

    init(lesson: Lesson, playsEntrance: Bool = true) {
        self.lesson = lesson
        self.stickers = BoardLayout.makeStickers(for: lesson)
        self.decor = BoardLayout.decor(icon: lesson.icon)
        let falling = stickers.filter { !$0.isTarget }.map(\.id) + decor.map(\.id)
        self.fallParams = BoardLayout.fallParams(for: falling, seed: lesson.seed)
        self.playsEntrance = playsEntrance
        self.toss = SeededGenerator(seed: lesson.seed &+ 0x7055)
    }

    // MARK: - Derived

    var placedCount: Int { placedIDs.count }
    var targetCount: Int { lesson.targets.count }
    var trayLift: TrayLift { trayMood == .hovering ? .hovering : .none }

    /// The board's clock runs while the pile moves or the decoys are falling off.
    var isTicking: Bool {
        isSimulating || (fallStart != nil && phase != .solved)
    }

    /// The sentence is built word after word: this is the blank the next word goes into.
    var nextSlot: Int? {
        (0..<targetCount).first { !isSlotFilled($0) }
    }

    func isSlotFilled(_ slot: Int) -> Bool {
        stickers.contains { $0.slot == slot && placedIDs.contains($0.id) }
    }

    /// Empty slots are all the same size. A placed word takes its own size at tray scale, and
    /// the sentence reflows around it.
    func slotSize(for slot: Int, placed: Set<WordSticker.ID>? = nil) -> CGSize {
        guard let sticker = stickers.first(where: { $0.slot == slot }),
              (placed ?? placedIDs).contains(sticker.id),
              let size = stickerSizes[sticker.id]
        else { return placeholderSize }
        return CGSize(width: size.width * Self.trayScale, height: size.height * Self.trayScale)
    }

    var placeholderSize: CGSize {
        let tallest = stickers.filter(\.isTarget).compactMap { stickerSizes[$0.id]?.height }.max() ?? 58
        return CGSize(width: Self.placeholderWidth, height: tallest * Self.trayScale)
    }

    private var trayContentWidth: CGFloat {
        max(0, trayFrame.width - Self.trayPadding * 2)
    }

    /// Fixed for the whole lesson: tall enough for the sentence in any state.
    var trayHeight: CGFloat {
        guard trayContentWidth > 0, stickerSizes.count == stickers.count else { return 112 }
        let placed = (0..<targetCount).map { slotSize(for: $0, placed: Set(stickers.map(\.id))) }
        let content = BoardLayout.reservedHeight(
            placedSizes: placed,
            placeholder: placeholderSize,
            width: trayContentWidth,
            spacing: Self.slotSpacing,
            lineSpacing: Self.slotLineSpacing
        )
        return max(96, content + Self.trayPadding * 2)
    }

    /// Where each slot sits inside the tray card (tray-local points), for the current placements.
    /// Placed stickers and empty slots both read this, so they move together in one animation.
    var slotRects: [CGRect] {
        guard trayContentWidth > 0 else { return [] }
        let sizes = (0..<targetCount).map { slotSize(for: $0) }
        let layout = BoardLayout.sentenceRows(sizes, width: trayContentWidth, spacing: Self.slotSpacing, lineSpacing: Self.slotLineSpacing)
        let top = (trayHeight - layout.height) / 2
        return layout.rects.map { $0.offsetBy(dx: Self.trayPadding, dy: top) }
    }

    /// VoiceOver value for the tray, e.g. "Je, voudrais, empty, empty".
    var trayAccessibilityValue: String {
        lesson.targets.indices.map { slot in
            isSlotFilled(slot) ? lesson.targets[slot] : "empty"
        }
        .joined(separator: ", ")
    }

    // MARK: - Frames

    /// Where every piece on the board is at `date`. While the pile is moving this steps the
    /// world up to `date` first. The board's timeline calls it every frame; the world isn't
    /// observed, so stepping it here invalidates nothing.
    func boardPoses(at date: Date) -> [String: Pose] {
        guard isSimulating else { return restPoses }
        world.advance(toClock: date.timeIntervalSinceReferenceDate)
        return worldPoses
    }

    /// After each frame: once the pile has come to rest, stop the clock.
    func frameDidRender() {
        guard isSimulating, world.isAsleep else { return }
        restPoses = worldPoses
        isSimulating = false
    }

    func renderState(at index: Int, poses: [String: Pose]) -> StickerRenderState {
        let sticker = stickers[index]
        let id = sticker.id
        let isPlaced = placedIDs.contains(id)
        let isDragging = drag?.id == id
        let isLifted = liftedIDs.contains(id)

        var center = CGPoint.zero
        var offset = CGSize.zero
        var angle = 0.0
        var scale = isLifted ? boardScale * Self.liftScale : boardScale
        var lift = TrayLift.none
        var isPhysical = false
        var isOnScreen = true
        var fall: FallParams?

        if isPlaced, let slot = sticker.slot, let slotPoint = slotCenter(slot) {
            lift = trayLift
            center = slotPoint
            scale = Self.trayScale * lift.scale
            angle = sticker.slotTilt
        } else if isDragging, let drag {
            center = drag.hold.origin.center
            offset = drag.hold.translation
            angle = drag.tilt
        } else if let hold = rejections[id] {
            center = hold.origin.center
            offset = hold.translation
        } else if let origin = fallOrigins[id] {
            center = origin.center
            angle = origin.angle
            fall = fallParams[id]
        } else if let pose = poses[id] {
            center = pose.center
            angle = pose.angle
            isPhysical = true
        } else {
            // Still waiting to drop.
            let spawn = spawnPoses[id]
            center = spawn?.center ?? .zero
            angle = spawn?.angle ?? 0
            isOnScreen = false
        }

        let z: Double = if isDragging {
            1000
        } else if isLifted {
            900
        } else if isPlaced {
            600 + Double(sticker.slot ?? 0)
        } else if topID == id {
            500
        } else {
            dropOrder[id] ?? Double(index)
        }

        let isVisible = isLaidOut && isOnScreen && (sticker.isTarget || !decoysHidden)
        let canTouch = isVisible && phase == .playing && !isPlaced && rejections[id] == nil
            && (isPhysical || isDragging)
        let isLive = isPhysical && !reduceMotion

        return StickerRenderState(
            sticker: sticker,
            center: center,
            offset: offset,
            scale: scale,
            angle: angle,
            z: z,
            isLifted: isLifted,
            isDragging: isDragging,
            isVisible: isVisible,
            isInteractive: canTouch,
            isAccessible: isVisible && !isPlaced && phase == .playing,
            positionIsLive: isDragging || isLive,
            angleIsLive: isLive,
            shakeCount: shakeCounts[id] ?? 0,
            wiggleCount: sticker.isTarget ? celebrateCount : 0,
            wiggleDelay: Double(sticker.slot ?? 0) * 0.07,
            trayLift: lift,
            fall: fall,
            peel: peel(for: id, isDragging: isDragging, isLifted: isLifted)
        )
    }

    /// Pressed, a corner lifts; pulled, it peels off; carried or shaking, it stays peeled;
    /// anywhere else (in the pile, in its slot) it lies flat. Never under Reduce Motion.
    private func peel(for id: WordSticker.ID, isDragging: Bool, isLifted: Bool) -> StickerPeel {
        let corner = peelCorners[id] ?? CGPoint(x: StickerPeel.defaultDirection.dx, y: StickerPeel.defaultDirection.dy)
        var amount = 0.0
        if reduceMotion {
            amount = 0
        } else if isDragging, let drag {
            amount = drag.isSynthetic ? 1 : StickerPeel.amount(pulled: Double(drag.pulled))
        } else if isLifted {
            amount = 1
        }
        return StickerPeel(amount: amount, dx: Double(corner.x), dy: Double(corner.y))
    }

    func decorStates(poses: [String: Pose]) -> [DecorRenderState] {
        decor.enumerated().map { index, item in
            var center = CGPoint.zero
            var angle = 0.0
            var isPhysical = false
            var isOnScreen = true
            var fall: FallParams?
            if let origin = fallOrigins[item.id] {
                center = origin.center
                angle = origin.angle
                fall = fallParams[item.id]
            } else if let pose = poses[item.id] {
                center = pose.center
                angle = pose.angle
                isPhysical = true
            } else {
                let spawn = spawnPoses[item.id]
                center = spawn?.center ?? .zero
                angle = spawn?.angle ?? 0
                isOnScreen = false
            }
            return DecorRenderState(
                item: item,
                center: center,
                angle: angle,
                scale: boardScale,
                z: dropOrder[item.id] ?? Double(index),
                isVisible: isLaidOut && isOnScreen && !decoysHidden,
                isLive: isPhysical && !reduceMotion,
                fall: fall
            )
        }
    }

    // MARK: - Gestures

    /// `startLocation` is where the finger came down (`.lesson` space): that corner peels up.
    func dragChanged(_ id: WordSticker.ID, translation: CGSize, velocity: CGSize, startLocation: CGPoint? = nil) {
        if let current = drag, current.isSynthetic {
            pendingPreviewDrag = nil
            release(current.id, at: current.hold.center, tilt: current.tilt, velocity: .zero)
        }

        if drag == nil {
            guard canPickUp(id), let origin = takeFromBoard(id) else { return }
            topID = id
            peelCorners[id] = peelCorner(for: id, origin: origin, touching: startLocation)
            animate(Motion.lift) {
                liftedIDs.insert(id)
                drag = Drag(id: id, hold: Hold(origin: origin))
            }
            liftEvents += 1
        }

        // A second finger on another sticker is ignored until the first one lets go.
        guard var current = drag, current.id == id else { return }
        current.hold.translation = translation
        current.pulled = max(current.pulled, hypot(translation.width, translation.height))
        if !reduceMotion {
            let target = max(-10, min(10, Double(velocity.width) / 110))
            current.tilt += (target - current.tilt) * 0.5
        }
        drag = current

        if !reduceMotion { scheduleTiltRelax() }
        updateHover()
    }

    func dragEnded(_ id: WordSticker.ID, translation: CGSize, velocity: CGSize = .zero) {
        guard let current = drag, current.id == id else { return }
        tiltRelaxTask?.cancel()

        let distance = hypot(translation.width, translation.height)
        let isTap = distance < Self.tapSlop && Date.now.timeIntervalSince(current.startedAt) < Self.tapMaxDuration
        let hold = Hold(origin: current.hold.origin, translation: translation)

        if isTap || isOverTray(hold.center) {
            submit(id, hold: hold)
        } else {
            release(id, at: hold.center, tilt: current.tilt, velocity: velocity)
        }
    }

    /// The system cancelled the touch (an alert, a call…). Let go of the sticker, no penalty.
    func dragCancelled(_ id: WordSticker.ID) {
        guard let current = drag, current.id == id, !current.isSynthetic else { return }
        tiltRelaxTask?.cancel()
        release(id, at: current.hold.center, tilt: current.tilt, velocity: .zero)
    }

    /// VoiceOver activation (and anything else that isn't a drag): same as dropping on the tray.
    func activate(_ id: WordSticker.ID) {
        guard drag == nil, canPickUp(id), let origin = takeFromBoard(id) else { return }
        topID = id
        submit(id, hold: Hold(origin: origin))
    }

    // MARK: - Lesson flow

    /// The finished sentence breaks out of the tray and tumbles back onto the board, and the
    /// decoys and decorations rain down again on top.
    func replay() {
        celebrationTask?.cancel()
        rejectTasks.values.forEach { $0.cancel() }
        rejectTasks = [:]
        tiltRelaxTask?.cancel()
        pendingPreviewDrag = nil

        let fromTray: [(id: WordSticker.ID, pose: Pose)] = stickers.compactMap { sticker in
            guard placedIDs.contains(sticker.id), let slot = sticker.slot, let point = slotCenter(slot) else { return nil }
            return (sticker.id, Pose(center: point, angle: sticker.slotTilt))
        }

        world.removeAllPieces()
        for (id, pose) in fromTray {
            var body = makeBody(id, center: pose.center, degrees: pose.angle)
            body.velocity = Vec2(toss.double(in: 30...110) * toss.sign(), -toss.double(in: 220...360))
            body.angularVelocity = toss.double(in: 1.5...3.5) * toss.sign()
            world.add(body)
            dropOrder[id] = nextZ
            nextZ += 1
        }
        let tossed = Set(fromTray.map(\.id))
        scheduleDrop(allPieceIDs.filter { !tossed.contains($0) }, startDelay: 0.25)

        animate(Motion.returnHome) {
            placedIDs = []
            liftedIDs = []
            rejections = [:]
            drag = nil
            topID = nil
            fallStart = nil
            fallOrigins = [:]
            decoysHidden = false
            showParfait = false
            trayMood = .idle
            phase = .playing
        }
        resolveWorld()
        setFeedback(.instructions)
    }

    // MARK: - Geometry input

    func updateBoard(_ frame: CGRect) {
        guard !frame.isClose(to: boardFrame) else { return }
        boardFrame = frame
        relayout()
    }

    func updateTray(_ frame: CGRect) {
        guard !frame.isClose(to: trayFrame) else { return }
        trayFrame = frame
        relayout()
    }

    func updateSize(_ id: WordSticker.ID, _ size: CGSize) {
        guard stickerSizes[id] != size else { return }
        stickerSizes[id] = size
        if let sticker = stickers.first(where: { $0.id == id }) {
            inkRects[id] = WordSticker.inkRect(for: sticker.text, frame: size)
        }
        relayout()
    }

    // MARK: - Private: picking up and letting go

    private func canPickUp(_ id: WordSticker.ID) -> Bool {
        phase == .playing && isLaidOut && !placedIDs.contains(id) && rejections[id] == nil && world.contains(id)
    }

    /// Lifts a piece out of the pile and returns where it was. Whatever rested on it falls.
    private func takeFromBoard(_ id: String) -> Pose? {
        guard let pose = world.remove(id) else { return nil }
        resolveWorld()
        return viewPose(id, body: pose)
    }

    /// Lets go of a sticker anywhere but the tray: it drops back into the pile from there,
    /// carrying some of the finger's speed.
    private func release(_ id: WordSticker.ID, at center: CGPoint, tilt: Double, velocity: CGSize) {
        var body = makeBody(id, center: center, degrees: tilt)
        let vx = Double(velocity.width) * 0.5, vy = Double(velocity.height) * 0.5
        body.velocity = Vec2(min(900, max(-900, vx)), min(1100, max(-650, vy)))
        body.angularVelocity = min(3, max(-3, vx / 450))
        world.add(body)
        resolveWorld()
        animate(Motion.returnHome) {
            if drag?.id == id { drag = nil }
            liftedIDs.remove(id)
            if trayMood == .hovering { trayMood = .idle }
        }
    }

    /// A wrong word after its shake: flicked up off the tray, it tumbles back onto the pile.
    private func tossBack(_ id: WordSticker.ID, from center: CGPoint) {
        var body = makeBody(id, center: center, degrees: 0)
        body.velocity = Vec2(toss.double(in: 40...120) * toss.sign(), -toss.double(in: 240...340))
        body.angularVelocity = toss.double(in: 2...4) * toss.sign()
        world.add(body)
        resolveWorld()
        animate(Motion.returnHome) {
            rejections[id] = nil
            liftedIDs.remove(id)
        }
    }

    /// After any change to the pile: let it move. Under Reduce Motion, work out where it comes
    /// to rest and snap there instead.
    private func resolveWorld() {
        if reduceMotion {
            world.settle()
            withAnimation(Motion.snap) {
                restPoses = worldPoses
            }
            isSimulating = false
        } else {
            world.wake()
            isSimulating = true
        }
    }

    // MARK: - Private: drop outcomes

    private func submit(_ id: WordSticker.ID, hold: Hold) {
        guard let sticker = stickers.first(where: { $0.id == id }) else { return }
        if let slot = sticker.slot {
            if slot == nextSlot {
                place(sticker)
            } else {
                // Right word, wrong moment: the sentence goes word after word.
                reject(sticker, hold: hold, reason: notYetReason(for: sticker))
            }
        } else {
            reject(sticker, hold: hold, reason: sticker.reason ?? "Not this one.")
        }
    }

    private func notYetReason(for sticker: WordSticker) -> String {
        guard let next = nextSlot, next > 0 else {
            return "“\(sticker.text)” is in the sentence, but not first. How does it start?"
        }
        return "“\(sticker.text)” comes later. What goes after “\(lesson.targets[next - 1])”?"
    }

    private func place(_ sticker: WordSticker) {
        let remaining = targetCount - placedIDs.count - 1
        animate(Motion.dropIntoSlot) {
            placedIDs.insert(sticker.id)
            liftedIDs.remove(sticker.id)
            if drag?.id == sticker.id { drag = nil }
            trayMood = remaining == 0 ? .solved : .idle
        }
        setFeedback(.correct(word: sticker.text, remaining: remaining))
        successEvents += 1
        announce(remaining == 0
            ? "\(sticker.text). That's the whole sentence!"
            : "\(sticker.text). Correct, \(remaining) to go.")
        if remaining == 0 { celebrate() }
    }

    private func reject(_ sticker: WordSticker, hold: Hold, reason: String) {
        let id = sticker.id

        // Stays where it was dropped, still lifted, while it shakes.
        animate(Motion.lift) {
            liftedIDs.insert(id)
            rejections[id] = hold
            if drag?.id == id { drag = nil }
        }
        trayMood = .error
        if !reduceMotion { shakeCounts[id, default: 0] += 1 }
        errorEvents += 1
        setFeedback(.wrong(reason: reason))
        announce("Not quite. \(reason)")

        rejectTasks[id]?.cancel()
        rejectTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(self?.reduceMotion == true ? 220 : 420))
            guard let self, !Task.isCancelled, let hold = self.rejections[id] else { return }
            self.tossBack(id, from: hold.center)
            if self.trayMood == .error {
                self.trayMood = .idle
                self.updateHover()
            }
            self.rejectTasks[id] = nil
        }
    }

    // MARK: - Private: celebration

    private func celebrate() {
        phase = .celebrating
        celebrationTask?.cancel()
        celebrationTask = Task { [weak self] in
            await self?.runCelebration()
        }
    }

    /// The pile breaks up and falls off the screen, the sentence wiggles, then "Parfait !"
    /// slaps on.
    private func runCelebration() async {
        let quick = reduceMotion

        try? await Task.sleep(for: .milliseconds(quick ? 120 : 300))
        guard !Task.isCancelled else { return }
        if quick {
            decoysHidden = true // each piece fades with its own quick spring
        } else {
            breakUpPile()
        }

        try? await Task.sleep(for: .milliseconds(quick ? 60 : 160))
        guard !Task.isCancelled else { return }
        if !quick { celebrateCount += 1 }

        try? await Task.sleep(for: .milliseconds(quick ? 60 : 260))
        guard !Task.isCancelled else { return }
        showParfait = true
        setFeedback(.solved)

        try? await Task.sleep(for: .milliseconds(quick ? 10 : 120))
        guard !Task.isCancelled else { return }
        slapEvents += 1
        announce("Parfait ! \(lesson.solution)")

        try? await Task.sleep(for: .seconds(FallParams.maxDuration))
        guard !Task.isCancelled else { return }
        decoysHidden = true
        phase = .solved
    }

    /// Everything left on the board hops and falls off the bottom of the screen.
    private func breakUpPile() {
        // The world is wherever the last frame drew it, moving or not.
        let origins = worldPoses
        world.removeAllPieces()
        isSimulating = false
        restPoses = [:]
        fallOrigins = origins
        fallStart = .now
    }

    // MARK: - Private: hover & tilt

    private func isOverTray(_ point: CGPoint) -> Bool {
        trayFrame.width > 0 && trayFrame.insetBy(dx: -Self.trayHitMargin, dy: -Self.trayHitMargin).contains(point)
    }

    /// The tray animates its own mood changes, so this never mixes a spring into the drag.
    private func updateHover() {
        guard trayMood != .error, trayMood != .solved else { return }
        let over = drag.map { isOverTray($0.hold.center) } ?? false
        let mood: TrayMood = over ? .hovering : .idle
        if mood != trayMood { trayMood = mood }
    }

    /// Touch-move events stop when the finger stops, so ease the swing back to flat.
    private func scheduleTiltRelax() {
        tiltRelaxTask?.cancel()
        tiltRelaxTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard let self, !Task.isCancelled, self.drag != nil else { return }
            withAnimation(Motion.settle) {
                self.drag?.tilt = 0
            }
        }
    }

    /// The finger's spot as a direction from the sticker's middle, in the sticker's own
    /// (unscaled, untilted) points. `origin` is where it sat in the pile.
    private func peelCorner(for id: WordSticker.ID, origin: Pose, touching location: CGPoint?) -> CGPoint {
        let fallback = StickerPeel.defaultDirection
        guard let location, let size = stickerSizes[id], boardScale > 0
        else { return CGPoint(x: fallback.dx, y: fallback.dy) }
        let angle = origin.angle * .pi / 180
        let x = Double(location.x - origin.center.x), y = Double(location.y - origin.center.y)
        let local = CGPoint(
            x: (x * cos(angle) + y * sin(angle)) / Double(boardScale),
            y: (-x * sin(angle) + y * cos(angle)) / Double(boardScale)
        )
        let direction = StickerPeel.direction(touch: local, size: size)
        return CGPoint(x: direction.dx, y: direction.dy)
    }

    // MARK: - Private: layout and the world

    private func slotCenter(_ slot: Int) -> CGPoint? {
        let rects = slotRects
        guard rects.indices.contains(slot) else { return nil }
        let frame = rects[slot]
        let lift = trayLift
        let point = CGPoint(x: trayFrame.minX + frame.midX, y: trayFrame.minY + frame.midY)
        let center = trayFrame.center
        return CGPoint(
            x: center.x + (point.x - center.x) * lift.scale,
            y: center.y + (point.y - center.y) * lift.scale + lift.y
        )
    }

    private var allPieceIDs: [String] {
        stickers.map(\.id) + decor.map(\.id)
    }

    /// The pile's floor is just above the bottom of the board; its walls are just in from the sides.
    private var physicsBounds: CGRect {
        CGRect(
            x: boardFrame.minX + Self.wallInset,
            y: boardFrame.minY,
            width: max(40, boardFrame.width - Self.wallInset * 2),
            height: max(40, boardFrame.height - Self.floorInset)
        )
    }

    /// A piece's physics size: its vinyl, on screen.
    private func collisionSize(_ id: String) -> CGSize {
        if let item = decor.first(where: { $0.id == id }) {
            let size = item.kind.inkSize
            return CGSize(width: size.width * boardScale, height: size.height * boardScale)
        }
        let ink = inkRects[id] ?? CGRect(x: 0, y: 0, width: 80, height: 40)
        return CGSize(width: ink.width * boardScale, height: ink.height * boardScale)
    }

    /// How far a word's vinyl sits below its frame's center, on screen. Decorations are centered.
    private func inkDrop(_ id: String) -> CGFloat {
        guard let ink = inkRects[id], let size = stickerSizes[id] else { return 0 }
        return (ink.midY - size.height / 2) * boardScale
    }

    /// The physics tracks the vinyl; the view places the frame. Converts a body's pose to the
    /// sticker's.
    private func viewPose(_ id: String, body: Pose) -> Pose {
        let d = Double(inkDrop(id))
        let radians = body.angle * .pi / 180
        return Pose(
            center: CGPoint(x: Double(body.center.x) + d * sin(radians), y: Double(body.center.y) - d * cos(radians)),
            angle: body.angle
        )
    }

    /// Where the body goes for a sticker drawn at `center`, turned `degrees`.
    private func bodyCenter(_ id: String, view center: CGPoint, degrees: Double) -> CGPoint {
        let d = Double(inkDrop(id))
        let radians = degrees * .pi / 180
        return CGPoint(x: Double(center.x) - d * sin(radians), y: Double(center.y) + d * cos(radians))
    }

    /// Every piece in the world, as the views place them.
    private var worldPoses: [String: Pose] {
        var poses = world.poses
        for (id, pose) in poses {
            poses[id] = viewPose(id, body: pose)
        }
        return poses
    }

    /// A body for a piece drawn at `center` (view coordinates).
    private func makeBody(_ id: String, center: CGPoint, degrees: Double) -> PhysicsBody {
        let position = bodyCenter(id, view: center, degrees: degrees)
        var body = PhysicsBody(id: id, size: collisionSize(id), center: position, degrees: degrees)
        let isDecor = decor.contains { $0.id == id }
        body.uprightLimit = (isDecor ? Self.decorUprightLimit : Self.wordUprightLimit) * .pi / 180
        return body
    }

    /// Schedules pieces to rain down from above the screen, staggered.
    private func scheduleDrop(_ ids: [String], startDelay: Double) {
        let tuning = world.tuning
        let plan = BoardLayout.dropPlan(
            ids.map { BoardLayout.DropItem(id: $0, size: collisionSize($0)) },
            in: physicsBounds,
            top: Self.spawnTop,
            gravity: tuning.gravity,
            entrySpeed: tuning.entrySpeed,
            seed: lesson.seed &+ dropCount,
            startDelay: startDelay
        )
        dropCount += 1
        for spawn in plan {
            let pose = viewPose(spawn.id, body: Pose(center: spawn.center, angle: spawn.angle))
            var body = makeBody(spawn.id, center: pose.center, degrees: pose.angle)
            body.velocity = Vec2(spawn.velocity)
            body.angularVelocity = spawn.spin
            world.add(body, after: spawn.delay)
            spawnPoses[spawn.id] = pose
            dropOrder[spawn.id] = nextZ
            nextZ += 1
        }
    }

    private func relayout() {
        guard boardFrame.width > 40, boardFrame.height > 40,
              stickerSizes.count == stickers.count
        else { return }

        let pieceArea = stickers.reduce(CGFloat(0)) { total, sticker in
            let ink = inkRects[sticker.id] ?? .zero
            return total + ink.width * ink.height
        } + decor.reduce(CGFloat(0)) { total, item in
            total + item.kind.inkSize.width * item.kind.inkSize.height
        }
        let scale = BoardLayout.fitScale(pieceArea: pieceArea, boardArea: boardFrame.width * boardFrame.height)

        if isLaidOut {
            // e.g. Dynamic Type changed the header height: move the floor, resize, let it settle.
            if abs(scale - boardScale) > 0.005 {
                animate(Motion.returnHome) { boardScale = scale }
            }
            world.setBounds(physicsBounds)
            for id in allPieceIDs where world.contains(id) {
                world.resize(id, to: collisionSize(id))
            }
            resolveWorld()
            applyPreviewDragIfNeeded()
        } else {
            boardScale = scale
            scheduleReveal()
        }
    }

    /// Geometry settles over a couple of layout passes; start the drop once it has.
    private func scheduleReveal() {
        revealTask?.cancel()
        revealTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard let self, !Task.isCancelled else { return }
            self.startBoard()
        }
    }

    private func startBoard() {
        world.removeAllPieces()
        world.setBounds(physicsBounds)
        scheduleDrop(allPieceIDs.filter { !placedIDs.contains($0) }, startDelay: 0.05)

        if playsEntrance && !reduceMotion {
            isSimulating = true
        } else {
            // Previews and Reduce Motion: the pile is simply there (fading in, for Reduce Motion).
            world.settle()
            restPoses = worldPoses
            isSimulating = false
        }
        isLaidOut = true
        applyPreviewDragIfNeeded()
    }

    // MARK: - Private: helpers

    private func animate(_ animation: Animation, _ changes: () -> Void) {
        withAnimation(reduceMotion ? Motion.snap : animation, changes)
    }

    private func setFeedback(_ new: Feedback) {
        feedback = new
        feedbackCount += 1
    }

    private func announce(_ message: String) {
        AccessibilityNotification.Announcement(message).post()
    }

    private func applyPreviewDragIfNeeded() {
        guard let pending = pendingPreviewDrag,
              isLaidOut,
              trayFrame.width > 0,
              let sticker = stickers.first(where: { $0.id == pending.id })
        else { return }

        let origin: Pose
        if let current = drag, current.id == sticker.id {
            origin = current.hold.origin
        } else if let pose = world.remove(sticker.id) {
            origin = viewPose(sticker.id, body: pose)
            world.settle()
            restPoses = worldPoses
            isSimulating = false
        } else {
            return
        }

        let target = sticker.slot.flatMap { slotCenter($0) } ?? trayFrame.center
        let translation = CGSize(
            width: (target.x - origin.center.x) * pending.progress,
            height: (target.y - origin.center.y) * pending.progress
        )
        liftedIDs.insert(sticker.id)
        topID = sticker.id
        drag = Drag(
            id: sticker.id,
            hold: Hold(origin: origin, translation: translation),
            tilt: 7,
            startedAt: .distantPast,
            isSynthetic: true
        )
        trayMood = isOverTray(drag?.hold.center ?? .zero) ? .hovering : .idle
    }
}

// MARK: - Render state

/// Everything a word sticker needs to draw itself this frame. Value-only, so SwiftUI can
/// skip stickers that didn't change.
struct StickerRenderState: Identifiable, Equatable {
    let sticker: WordSticker
    var id: WordSticker.ID { sticker.id }

    var center: CGPoint
    var offset: CGSize
    var scale: CGFloat
    /// Degrees: the pile's tilt, the slot tilt, or the drag swing.
    var angle: Double
    var z: Double
    var isLifted: Bool
    var isDragging: Bool
    var isVisible: Bool
    var isInteractive: Bool
    var isAccessible: Bool
    /// A finger or the physics moves this frame by frame: never animate its position.
    var positionIsLive: Bool
    /// The physics turns it frame by frame: never animate its angle.
    var angleIsLive: Bool
    var shakeCount: Int
    var wiggleCount: Int
    var wiggleDelay: Double
    var trayLift: LessonViewModel.TrayLift
    /// Set while it falls off the board at the end.
    var fall: FallParams?
    /// How far it's peeled off the sheet, and from which corner.
    var peel: StickerPeel
}

/// A decoration sticker's frame on the board.
struct DecorRenderState: Identifiable, Equatable {
    let item: DecorItem
    var id: String { item.id }

    var center: CGPoint
    /// Degrees.
    var angle: Double
    var scale: CGFloat
    var z: Double
    var isVisible: Bool
    /// The physics moves it frame by frame: never animate it.
    var isLive: Bool
    var fall: FallParams?
}

// MARK: - Preview states

#if DEBUG
extension LessonViewModel {
    /// A board with some words already placed and, optionally, one frozen mid-drag
    /// `progress` of the way from the pile to its slot.
    static func preview(
        _ lesson: Lesson = .coffee,
        placing words: [String] = [],
        dragging word: String? = nil,
        progress: CGFloat = 0.88
    ) -> LessonViewModel {
        let model = LessonViewModel(lesson: lesson, playsEntrance: false)
        for word in words {
            if let sticker = model.stickers.first(where: { $0.text == word && $0.isTarget }) {
                model.placedIDs.insert(sticker.id)
            }
        }
        if let last = words.last {
            model.feedback = .correct(word: last, remaining: model.targetCount - model.placedIDs.count)
        }
        if let word, let sticker = model.stickers.first(where: { $0.text == word }) {
            model.pendingPreviewDrag = (sticker.id, progress)
        }
        return model
    }

    /// The finished sentence, the board cleared, "Parfait !" on screen.
    static func previewSolved(_ lesson: Lesson = .coffee) -> LessonViewModel {
        let model = LessonViewModel(lesson: lesson, playsEntrance: false)
        model.placedIDs = Set(model.stickers.filter(\.isTarget).map(\.id))
        model.phase = .solved
        model.decoysHidden = true
        model.showParfait = true
        model.feedback = .solved
        model.trayMood = .solved
        return model
    }
}
#endif
