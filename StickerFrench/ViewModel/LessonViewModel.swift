#if canImport(Accessibility)
import Accessibility
#endif
import Observation
import SwiftUI

/// Everything one sentence-builder screen needs: which words are placed, what is being
/// dragged, what the feedback line says, and where every piece on the board is.
///
/// The board is a pile. Words and decorations rain down from above the screen when the lesson
/// opens, then land, tumble and settle at the bottom in a small physics world (`PhysicsWorld`).
/// Lift a sticker and it leaves the world, so whatever rested on it falls into the gap. The
/// drag itself is the finger and springs: the sticker follows the finger and glides into the
/// tray. Let go anywhere else and it drops back onto the pile from there; a wrong word shakes,
/// then hops off the tray and lands back on the pile.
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
        /// Where the finger came down (`.lesson` space). Tells this touch apart from the next.
        var startLocation: CGPoint?
        /// The finger's latest speed, points per second: a sticker let go off the tray carries
        /// some of it as it drops back onto the pile.
        var velocity: CGSize = .zero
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
    /// How long after letting go a touch's late events are still recognised as its own.
    static let releasedTouchWindow: TimeInterval = 0.5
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
    /// Wrong drops this round (a decoy, or a right word too early). Shown on the receipt.
    private(set) var mistakes = 0
    private(set) var trayMood: TrayMood = .idle

    // MARK: - Interaction

    private(set) var drag: Drag?
    private(set) var liftedIDs: Set<WordSticker.ID> = []
    /// Wrong stickers shaking where they were dropped, before they spring back to the pile.
    private(set) var rejections: [WordSticker.ID: Hold] = [:]
    private(set) var shakeCounts: [WordSticker.ID: Int] = [:]
    /// The last sticker touched stays on top while it travels.
    private(set) var topID: WordSticker.ID?
    /// Which corner of each sticker lifts when it's peeled: the one nearest the finger that
    /// picked it up. Kept after the drag, so the same corner smooths flat where it lands.
    private(set) var peelCorners: [WordSticker.ID: CGPoint] = [:]
    /// The touch that last let go of a sticker: which sticker, where the finger came down, and
    /// when it let go. SwiftUI can still deliver that touch's last move and its end just after
    /// the sticker has been dropped; those must not pick it up again.
    @ObservationIgnored private var releasedTouch: (id: WordSticker.ID, start: CGPoint, at: Date)?

    // MARK: - Board

    /// True while anything in the pile moves (the drop, Replay, filling a gap, a sticker landing
    /// back on it): the board's clock ticks and steps the world.
    private(set) var isSimulating = false
    /// True while the pieces rain down (the entrance, and Replay). Nothing can be picked up until
    /// they've landed. A pile that's only settling (into a gap, or under a sticker dropped back on
    /// it) stays touchable, so the next word can be grabbed straight away.
    private(set) var isRaining = false
    /// Where every piece in the pile is. Updated every frame while the pile moves. A sticker in
    /// the finger, shaking on the tray or placed isn't in the pile.
    private(set) var poses: [String: Pose] = [:]
    /// The board clock's latest frame, for the pile falling away at the end.
    private(set) var clock = Date.now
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
    /// The page has turned to the success state: the exercise (top bar, prompt, tray and its
    /// sentence, feedback) slides up off the screen and the receipt rises from below to take the
    /// whole page, as one move.
    private(set) var showParfait = false
    /// True from the page turning until Replay has brought the exercise back. The exercise page
    /// moves by a visual offset, not a new layout, so its tray and board don't report new frames
    /// meanwhile (they'd move the slots and the pile's floor with it).
    @ObservationIgnored private var holdsGeometry = false
    @ObservationIgnored private var heldFrames: (board: CGRect?, tray: CGRect?) = (nil, nil)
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
        self.decor = BoardLayout.decor(lesson.decor)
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

    /// One display frame of the board's clock, which ticks only while the pile moves or falls
    /// away. Steps the pile and publishes where everything is; stops once it has settled.
    func tick(_ date: Date) {
        clock = date
        guard isSimulating else { return }
        world.advance(toClock: date.timeIntervalSinceReferenceDate)
        poses = worldPoses
        if world.isAsleep {
            isSimulating = false
            isRaining = false
        }
    }

    func renderState(at index: Int) -> StickerRenderState {
        let sticker = stickers[index]
        let id = sticker.id
        let isPlaced = placedIDs.contains(id)
        let isDragging = drag?.id == id
        let isLifted = liftedIDs.contains(id)

        // Where it is, as one point. A finger, a slot and the pile all move the same value, so
        // a drop is one spring from where the sticker is to where it goes: a straight path.
        var center = CGPoint.zero
        var angle = 0.0
        var scale = isLifted ? boardScale * Self.liftScale : boardScale
        var lift = TrayLift.none
        var isInPile = false
        var isOnScreen = true
        var fall: FallParams?

        if isPlaced, let slot = sticker.slot, let slotPoint = slotCenter(slot) {
            lift = trayLift
            center = slotPoint
            scale = Self.trayScale * lift.scale
            angle = sticker.slotTilt
        } else if isDragging, let drag {
            center = drag.hold.center
            angle = drag.tilt
        } else if let hold = rejections[id] {
            center = hold.center
        } else if let origin = fallOrigins[id] {
            center = origin.center
            angle = origin.angle
            fall = fallParams[id]
        } else if let pose = poses[id] {
            center = pose.center
            angle = pose.angle
            isInPile = true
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
        // Touchable once the rain has landed, even while the pile settles; a sticker in the
        // finger stays touchable.
        let canTouch = isVisible && phase == .playing && !isPlaced && rejections[id] == nil
            && (isDragging || (isInPile && !isRaining))
        let isLive = isInPile && isSimulating && !reduceMotion

        return StickerRenderState(
            sticker: sticker,
            center: center,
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

    func decorStates() -> [DecorRenderState] {
        decor.enumerated().map { index, item in
            var center = CGPoint.zero
            var angle = 0.0
            var isInPile = false
            var isOnScreen = true
            var fall: FallParams?
            if let origin = fallOrigins[item.id] {
                center = origin.center
                angle = origin.angle
                fall = fallParams[item.id]
            } else if let pose = poses[item.id] {
                center = pose.center
                angle = pose.angle
                isInPile = true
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
                isLive: isInPile && isSimulating && !reduceMotion,
                fall: fall
            )
        }
    }

    // MARK: - Gestures

    /// `startLocation` is where the finger came down (`.lesson` space): that corner peels up.
    func dragChanged(_ id: WordSticker.ID, translation: CGSize, velocity: CGSize, startLocation: CGPoint? = nil) {
        if let current = drag, current.isSynthetic {
            pendingPreviewDrag = nil
            dropOnPile(current.id, from: current.hold.center, degrees: current.tilt, velocity: .zero, spin: 0)
        }

        if drag == nil {
            // The tail of a touch that has already let go of this sticker: not a new pickup.
            if let released = releasedTouch, released.id == id, let startLocation,
               hypot(released.start.x - startLocation.x, released.start.y - startLocation.y) < 0.5,
               Date.now.timeIntervalSince(released.at) < Self.releasedTouchWindow {
                return
            }
            guard canPickUp(id), let origin = poses[id] else { return }
            releasedTouch = nil
            topID = id
            peelCorners[id] = peelCorner(for: id, origin: origin, touching: startLocation)
            animate(Motion.lift) {
                liftedIDs.insert(id)
                drag = Drag(id: id, hold: Hold(origin: origin), startLocation: startLocation)
                takeOutOfPile(id)
            }
            liftEvents += 1
        }

        // A second finger on another sticker is ignored until the first one lets go.
        guard var current = drag, current.id == id else { return }
        current.hold.translation = translation
        current.velocity = velocity
        current.pulled = max(current.pulled, hypot(translation.width, translation.height))
        if !reduceMotion {
            let target = max(-10, min(10, Double(velocity.width) / 110))
            current.tilt += (target - current.tilt) * 0.5
        }
        drag = current

        if !reduceMotion { scheduleTiltRelax() }
        updateHover()
    }

    /// The gesture ended, with the finger's last position and speed.
    func dragEnded(_ id: WordSticker.ID, translation: CGSize, velocity: CGSize = .zero) {
        letGo(id, translation: translation, velocity: velocity)
    }

    /// The touch is over: the finger lifted, or the system cancelled it (an alert, a call…).
    /// Comes from the gesture's touch state resetting, which SwiftUI can report before
    /// `dragEnded`, or instead of it when the touch is cancelled.
    func touchEnded(_ id: WordSticker.ID) {
        letGo(id, translation: nil, velocity: nil)
    }

    /// The finger let go: drop the sticker where it is, once. Whichever of `dragEnded` and
    /// `touchEnded` comes first decides; the other, and any late move from the same touch, is
    /// ignored. (When the touch reset sent the sticker home and the gesture's end then dropped
    /// it in the tray, it dipped toward the pile and swung back up into its slot.)
    private func letGo(_ id: WordSticker.ID, translation: CGSize?, velocity: CGSize?) {
        guard let current = drag, current.id == id, !current.isSynthetic else { return }
        tiltRelaxTask?.cancel()
        if let start = current.startLocation { releasedTouch = (id, start, .now) }

        let translation = translation ?? current.hold.translation
        let distance = hypot(translation.width, translation.height)
        let isTap = distance < Self.tapSlop && Date.now.timeIntervalSince(current.startedAt) < Self.tapMaxDuration
        let hold = Hold(origin: current.hold.origin, translation: translation)

        if isTap || isOverTray(hold.center) {
            submit(id, hold: hold)
        } else {
            // Dropped on the board: it falls back onto the pile from here, with a little of the
            // finger's speed.
            let speed = velocity ?? current.velocity
            let vx = Double(speed.width) * 0.5, vy = Double(speed.height) * 0.5
            dropOnPile(
                id,
                from: hold.center,
                degrees: current.tilt,
                velocity: Vec2(min(900, max(-900, vx)), min(1100, max(-650, vy))),
                spin: min(3, max(-3, vx / 450))
            )
        }
    }

    /// VoiceOver activation (and anything else that isn't a drag): same as dropping on the tray.
    func activate(_ id: WordSticker.ID) {
        guard drag == nil, canPickUp(id), let origin = poses[id] else { return }
        topID = id
        takeOutOfPile(id)
        submit(id, hold: Hold(origin: origin))
    }

    // MARK: - Lesson flow

    /// The page turns back to the exercise, the finished sentence in its tray; then the sentence
    /// breaks out of the tray and tumbles back onto the board, and the decoys and decorations
    /// rain down again on top.
    func replay() {
        celebrationTask?.cancel()
        guard showParfait else {
            restart()
            return
        }
        // The page's own spring brings it back (`LessonView`); Replay and Continue leave with it.
        showParfait = false
        celebrationTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(self?.reduceMotion == true ? 120 : Self.pageReturnMilliseconds))
            guard let self, !Task.isCancelled else { return }
            self.restart()
        }
    }

    /// How long the exercise page takes to be (almost) back in place after Replay, before the
    /// sentence breaks out of the tray. `Motion.pageTurn` is within a few points by then.
    private static let pageReturnMilliseconds = 460

    private func restart() {
        releaseGeometry()
        mistakes = 0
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
            body.angularVelocity = toss.double(in: 0.8...2) * toss.sign()
            world.add(body)
            dropOrder[id] = nextZ
            nextZ += 1
        }
        let tossed = Set(fromTray.map(\.id))
        scheduleDrop(allPieceIDs.filter { !tossed.contains($0) }, startDelay: 0.25)
        // The sentence's words are in the world at their slots already: show them there, so
        // they fall from the tray rather than blinking out for a frame.
        poses = worldPoses

        isRaining = true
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
        if holdsGeometry && boardFrame.width > 0 {
            heldFrames.board = frame
            return
        }
        guard !frame.isClose(to: boardFrame) else { return }
        boardFrame = frame
        relayout()
    }

    func updateTray(_ frame: CGRect) {
        if holdsGeometry && trayFrame.width > 0 {
            heldFrames.tray = frame
            return
        }
        guard !frame.isClose(to: trayFrame) else { return }
        trayFrame = frame
        relayout()
    }

    /// The exercise is back in place: take the latest frames it reported while away (normally
    /// the same as before it left).
    private func releaseGeometry() {
        holdsGeometry = false
        let held = heldFrames
        heldFrames = (nil, nil)
        if let board = held.board { updateBoard(board) }
        if let tray = held.tray { updateTray(tray) }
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

    /// Once the rain has landed, any sticker in the pile can be picked up, settling or not.
    private func canPickUp(_ id: WordSticker.ID) -> Bool {
        phase == .playing && isLaidOut && !isRaining && !placedIDs.contains(id)
            && rejections[id] == nil && poses[id] != nil
    }

    /// A sticker leaves the pile (a finger lifted it): whatever rested on it falls into the gap.
    /// The finger owns it now; the pile settles around it without touching the drag.
    private func takeOutOfPile(_ id: WordSticker.ID) {
        guard world.remove(id) != nil else { return }
        resolveWorld()
    }

    /// A sticker goes back onto the pile from `center` (`.lesson` space): it joins the world
    /// there, on top, and falls. Its lift, peel and shadow smooth flat while it drops.
    private func dropOnPile(_ id: WordSticker.ID, from center: CGPoint, degrees: Double, velocity: Vec2, spin: Double) {
        var body = makeBody(id, center: center, degrees: degrees)
        // Start inside the walls and above the floor, so it never pops in through one.
        let bounds = physicsBounds
        let half = body.halfExtent
        let minX = Double(bounds.minX) + half.x + 1, maxX = Double(bounds.maxX) - half.x - 1
        body.position = Vec2(
            minX < maxX ? min(maxX, max(minX, body.position.x)) : Double(bounds.midX),
            min(Double(bounds.maxY) - half.y - 1, body.position.y)
        )
        body.velocity = velocity
        body.angularVelocity = spin
        world.add(body)
        dropOrder[id] = nextZ
        nextZ += 1

        // One update: the pile takes over its position (frame by frame, never a spring) while
        // the lift, peel and shadow settle on the spring.
        animate(Motion.returnHome) {
            // In the pile from this frame on, exactly where it was let go.
            poses = worldPoses
            if drag?.id == id { drag = nil }
            rejections[id] = nil
            liftedIDs.remove(id)
            if trayMood == .hovering { trayMood = .idle }
            resolveWorld()
        }
    }

    /// After the pile changes (a sticker out or back, Replay, the screen's layout): let it fall.
    /// Under Reduce Motion, work out where it comes to rest and snap there instead.
    private func resolveWorld() {
        if reduceMotion {
            world.settle()
            withAnimation(Motion.snap) {
                poses = worldPoses
            }
            isSimulating = false
            isRaining = false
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
        // It lives in the tray now. (It left the pile when it was picked up.)
        world.remove(sticker.id)
        // One transaction for the whole landing: the word, the sentence making room and the
        // tray settling all move on the same spring.
        animate(Motion.dropIntoSlot) {
            poses[sticker.id] = nil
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

        // Stays where it was dropped, still lifted, while it shakes, then hops off onto the pile.
        animate(Motion.lift) {
            liftedIDs.insert(id)
            rejections[id] = hold
            if drag?.id == id { drag = nil }
        }
        trayMood = .error
        if !reduceMotion { shakeCounts[id, default: 0] += 1 }
        errorEvents += 1
        mistakes += 1
        setFeedback(.wrong(reason: reason))
        announce("Not quite. \(reason)")

        rejectTasks[id]?.cancel()
        rejectTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(self?.reduceMotion == true ? 220 : 420))
            guard let self, !Task.isCancelled, let hold = self.rejections[id] else { return }
            // Flicked off the tray, it tumbles back onto the pile.
            let velocity = Vec2(self.toss.double(in: 30...90) * self.toss.sign(), -self.toss.double(in: 180...260))
            let spin = self.toss.double(in: 0.6...1.6) * self.toss.sign()
            self.dropOnPile(id, from: hold.center, degrees: 0, velocity: velocity, spin: spin)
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

    /// The pile breaks up and falls off the screen and the sentence wiggles; then the page turns
    /// to the receipt and the "Parfait !" stamp thumps onto it.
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

        // A beat to see the finished sentence wiggle while the pile clears, then the page turns.
        try? await Task.sleep(for: .milliseconds(quick ? 60 : 520))
        guard !Task.isCancelled else { return }
        holdsGeometry = true
        showParfait = true
        setFeedback(.solved)

        // The stamp lands once the receipt has arrived (`ParfaitCollage.stampDelay`).
        try? await Task.sleep(for: .milliseconds(quick ? 10 : 600))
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
        var origins = poses
        // A wrong word still shaking on the tray falls away with the rest.
        for (id, hold) in rejections {
            origins[id] = Pose(center: hold.center, angle: 0)
            rejectTasks[id]?.cancel()
        }
        rejectTasks = [:]
        rejections = [:]
        liftedIDs = []
        world.removeAllPieces()
        isSimulating = false
        poses = [:]
        fallOrigins = origins
        fallStart = .now
    }

    // MARK: - Private: hover & tilt

    private func isOverTray(_ point: CGPoint) -> Bool {
        trayFrame.width > 0 && trayFrame.insetBy(dx: -Self.trayHitMargin, dy: -Self.trayHitMargin).contains(point)
    }

    /// Unanimated on purpose: the tray (and the words riding on it) give a change that brings no
    /// animation of its own the tray spring, so this never mixes a spring into the drag.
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
            poses = [:]
            isSimulating = true
            isRaining = true
        } else {
            // Previews and Reduce Motion: the pile is simply there (fading in, for Reduce Motion).
            world.settle()
            poses = worldPoses
            isSimulating = false
            isRaining = false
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
        } else if let pose = poses[sticker.id] {
            origin = pose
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

    /// Its middle in the `.lesson` space: in the pile, under the finger, or in its slot.
    var center: CGPoint
    var scale: CGFloat
    /// Degrees: the pile's tilt, the slot tilt, or the drag swing.
    var angle: Double
    var z: Double
    var isLifted: Bool
    var isDragging: Bool
    var isVisible: Bool
    var isInteractive: Bool
    var isAccessible: Bool
    /// A finger or the falling pile moves this frame by frame: never animate its position.
    var positionIsLive: Bool
    /// The falling pile turns it frame by frame: never animate its angle.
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
        model.holdsGeometry = true
        model.showParfait = true
        model.feedback = .solved
        model.trayMood = .solved
        return model
    }
}
#endif
