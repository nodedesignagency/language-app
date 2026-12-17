#if canImport(Accessibility)
import Accessibility
#endif
import Observation
import SwiftUI

/// Everything one sentence-builder screen needs: which words are placed, what is being
/// dragged, what the hint pill says, and where things sit on screen.
///
/// Geometry lives in the `.lesson` coordinate space. Views report the board, tray and sticker
/// frames; the model scatters the stickers, lays out the tray's sentence, and hands back one `StickerRenderState`
/// per sticker. Visual state changes happen inside a single `withAnimation` per event, so a
/// drag's 1:1 tracking never picks up a spring by accident.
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

    struct Drag: Equatable {
        let id: WordSticker.ID
        var translation: CGSize = .zero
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
    /// Inset from a sticker's frame to its visible outline, for the ghost it leaves on the sheet.
    static let ghostInset: CGFloat = 5
    /// Dropping pieces appear centered this far above the lesson space: above the status bar,
    /// out of sight.
    static let dropTop: CGFloat = -110

    // MARK: - Content

    let lesson: Lesson
    let stickers: [WordSticker]
    let fallParams: [WordSticker.ID: FallParams]
    let playsEntrance: Bool

    // MARK: - Game state

    private(set) var placedIDs: Set<WordSticker.ID> = []
    private(set) var phase: Phase = .playing
    private(set) var feedback: Feedback = .instructions
    /// Bumps on every feedback change, to pop the hint pill.
    private(set) var feedbackCount = 0
    private(set) var trayMood: TrayMood = .idle

    // MARK: - Interaction

    private(set) var drag: Drag?
    private(set) var liftedIDs: Set<WordSticker.ID> = []
    /// Wrong stickers shaking where they were dropped, before they spring home.
    private(set) var rejections: [WordSticker.ID: CGSize] = [:]
    private(set) var shakeCounts: [WordSticker.ID: Int] = [:]
    /// The last sticker touched stays on top while it travels.
    private(set) var topID: WordSticker.ID?
    /// Which corner of each sticker lifts when it's peeled: the one nearest the finger that
    /// picked it up. Kept after the drag, so the same corner smooths flat where it lands.
    private(set) var peelCorners: [WordSticker.ID: CGPoint] = [:]

    // MARK: - Entrance

    /// When the stickers started dropping in. Nil once every one has landed.
    private(set) var dropStart: Date?
    /// Each dropping piece's fall, keyed by sticker id or `DecorPlacement.dropID`.
    private(set) var dropIns: [String: DropIn] = [:]
    /// Stacking order on the board: the drop goes bottom to top, so a sticker that lands later
    /// lands on top of its neighbours.
    private(set) var stackOrder: [WordSticker.ID: Double] = [:]

    // MARK: - Celebration

    private(set) var fallStart: Date?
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
    private(set) var homes: [WordSticker.ID: CGPoint] = [:]
    private(set) var decorPlacements: [DecorPlacement] = []
    private(set) var boardScale: CGFloat = 1
    private(set) var isLaidOut = false

    /// Mirrors the Reduce Motion setting; the view keeps it in sync.
    var reduceMotion = false

    @ObservationIgnored private var tiltRelaxTask: Task<Void, Never>?
    @ObservationIgnored private var revealTask: Task<Void, Never>?
    @ObservationIgnored private var celebrationTask: Task<Void, Never>?
    @ObservationIgnored private var dropTask: Task<Void, Never>?
    @ObservationIgnored private var dropRun: UInt64 = 0
    @ObservationIgnored private var rejectTasks: [WordSticker.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingPreviewDrag: (id: WordSticker.ID, progress: CGFloat)?

    init(lesson: Lesson, playsEntrance: Bool = true) {
        self.lesson = lesson
        self.stickers = BoardLayout.makeStickers(for: lesson)
        self.fallParams = BoardLayout.fallParams(for: stickers, seed: lesson.seed)
        self.playsEntrance = playsEntrance
    }

    // MARK: - Derived

    var placedCount: Int { placedIDs.count }
    var targetCount: Int { lesson.targets.count }
    var trayLift: TrayLift { trayMood == .hovering ? .hovering : .none }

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

    func renderState(at index: Int) -> StickerRenderState {
        let sticker = stickers[index]
        let id = sticker.id
        let isPlaced = placedIDs.contains(id)
        let isDragging = drag?.id == id
        let isLifted = liftedIDs.contains(id)

        var center = homes[id] ?? .zero
        var scale = boardScale
        var baseTilt = sticker.homeTilt
        var lift = TrayLift.none
        if isPlaced, let slot = sticker.slot, let slotPoint = slotCenter(slot) {
            lift = trayLift
            center = slotPoint
            scale = Self.trayScale * lift.scale
            baseTilt = sticker.slotTilt
        } else if isLifted {
            scale = boardScale * Self.liftScale
            baseTilt = 0
        }

        let offset: CGSize = if isDragging, let drag { drag.translation } else { rejections[id] ?? .zero }

        let z: Double = if isDragging {
            1000
        } else if isLifted {
            900
        } else if isPlaced {
            600 + Double(sticker.slot ?? 0)
        } else if topID == id {
            500
        } else {
            stackOrder[id] ?? Double(index)
        }

        let isVisible = isLaidOut && (sticker.isTarget || !decoysHidden)
        let size = stickerSizes[id] ?? .zero
        // The sticker's visible outline, minus the invisible margin its frame carries.
        let ghostSize = CGSize(
            width: max(0, size.width * boardScale - Self.ghostInset * 2),
            height: max(0, size.height * boardScale - Self.ghostInset * 2)
        )
        let isAway = isPlaced || isDragging || rejections[id] != nil
        let canTouch = isVisible && phase == .playing && !isPlaced && rejections[id] == nil

        return StickerRenderState(
            sticker: sticker,
            center: center,
            offset: offset,
            scale: scale,
            baseTilt: baseTilt,
            dragTilt: isDragging ? (drag?.tilt ?? 0) : 0,
            z: z,
            isLifted: isLifted,
            isDragging: isDragging,
            isVisible: isVisible,
            isInteractive: canTouch,
            isAccessible: isVisible && !isPlaced && phase == .playing,
            shakeCount: shakeCounts[id] ?? 0,
            wiggleCount: sticker.isTarget ? celebrateCount : 0,
            wiggleDelay: Double(sticker.slot ?? 0) * 0.07,
            entranceDelay: Double(index) * 0.03,
            drop: dropStart == nil ? nil : dropIns[id],
            trayLift: lift,
            fall: fallParams[id],
            home: homes[id] ?? .zero,
            ghostSize: ghostSize,
            showsGhost: isLaidOut && phase == .playing && isAway,
            peel: peel(for: id, isDragging: isDragging, isLifted: isLifted)
        )
    }

    /// Pressed, a corner lifts; pulled, it peels off; carried or shaking, it stays peeled;
    /// anywhere else (on the sheet, in its slot) it lies flat. Never under Reduce Motion.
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

    // MARK: - Gestures

    /// `startLocation` is where the finger came down (`.lesson` space): that corner peels up.
    func dragChanged(_ id: WordSticker.ID, translation: CGSize, velocity: CGSize, startLocation: CGPoint? = nil) {
        if let current = drag, current.isSynthetic {
            pendingPreviewDrag = nil
            returnHome(current.id)
        }

        if drag == nil {
            guard canPickUp(id) else { return }
            topID = id
            peelCorners[id] = peelCorner(for: id, touching: startLocation)
            animate(Motion.lift) {
                liftedIDs.insert(id)
                drag = Drag(id: id)
            }
            liftEvents += 1
        }

        // A second finger on another sticker is ignored until the first one lets go.
        guard var current = drag, current.id == id else { return }
        current.translation = translation
        current.pulled = max(current.pulled, hypot(translation.width, translation.height))
        if !reduceMotion {
            let target = max(-10, min(10, Double(velocity.width) / 110))
            current.tilt += (target - current.tilt) * 0.5
        }
        drag = current

        if !reduceMotion { scheduleTiltRelax() }
        updateHover()
    }

    func dragEnded(_ id: WordSticker.ID, translation: CGSize) {
        guard let current = drag, current.id == id else { return }
        tiltRelaxTask?.cancel()

        let distance = hypot(translation.width, translation.height)
        let isTap = distance < Self.tapSlop && Date.now.timeIntervalSince(current.startedAt) < Self.tapMaxDuration
        let droppedOnTray = homes[id].map { home in
            isOverTray(CGPoint(x: home.x + translation.width, y: home.y + translation.height))
        } ?? false

        if isTap || droppedOnTray {
            submit(id, at: translation)
        } else {
            returnHome(id)
        }
    }

    /// The system cancelled the touch (an alert, a call…). Put the sticker back, no penalty.
    func dragCancelled(_ id: WordSticker.ID) {
        guard let current = drag, current.id == id, !current.isSynthetic else { return }
        tiltRelaxTask?.cancel()
        returnHome(id)
    }

    /// VoiceOver activation (and anything else that isn't a drag): same as dropping on the tray.
    func activate(_ id: WordSticker.ID) {
        guard drag == nil, canPickUp(id) else { return }
        topID = id
        submit(id, at: .zero)
    }

    // MARK: - Lesson flow

    func replay() {
        celebrationTask?.cancel()
        rejectTasks.values.forEach { $0.cancel() }
        rejectTasks = [:]
        tiltRelaxTask?.cancel()
        pendingPreviewDrag = nil

        // Placed words spring home; the fallen decoys drop back in from above the screen.
        startDrop(only: Set(stickers.filter { !$0.isTarget }.map(\.id)), startDelay: 0.12)
        animate(Motion.returnHome) {
            placedIDs = []
            liftedIDs = []
            rejections = [:]
            drag = nil
            topID = nil
            fallStart = nil
            decoysHidden = false
            showParfait = false
            trayMood = .idle
            phase = .playing
        }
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
        relayout()
    }

    // MARK: - Private: drop outcomes

    private func canPickUp(_ id: WordSticker.ID) -> Bool {
        phase == .playing && isLaidOut && !placedIDs.contains(id) && rejections[id] == nil && !isDropping(id)
    }

    /// Still falling or landing: it can't be picked up yet.
    private func isDropping(_ id: WordSticker.ID) -> Bool {
        guard let dropStart, let drop = dropIns[id] else { return false }
        return Date.now.timeIntervalSince(dropStart) < drop.end
    }

    private func submit(_ id: WordSticker.ID, at translation: CGSize) {
        guard let sticker = stickers.first(where: { $0.id == id }) else { return }
        if let slot = sticker.slot {
            if slot == nextSlot {
                place(sticker)
            } else {
                // Right word, wrong moment: the sentence goes word after word.
                reject(sticker, at: translation, reason: notYetReason(for: sticker))
            }
        } else {
            reject(sticker, at: translation, reason: sticker.reason ?? "Not this one.")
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

    private func reject(_ sticker: WordSticker, at translation: CGSize, reason: String) {
        let id = sticker.id

        // Stays where it was dropped, still lifted, while it shakes.
        animate(Motion.lift) {
            liftedIDs.insert(id)
            rejections[id] = translation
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
            guard let self, !Task.isCancelled else { return }
            self.animate(Motion.returnHome) {
                self.rejections[id] = nil
                self.liftedIDs.remove(id)
            }
            if self.trayMood == .error {
                self.trayMood = .idle
                self.updateHover()
            }
            self.rejectTasks[id] = nil
        }
    }

    private func returnHome(_ id: WordSticker.ID) {
        animate(Motion.returnHome) {
            if drag?.id == id { drag = nil }
            liftedIDs.remove(id)
            if trayMood == .hovering { trayMood = .idle }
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

    /// Decoys fall off one by one, the sentence wiggles, then "Parfait !" slaps on.
    private func runCelebration() async {
        let quick = reduceMotion

        try? await Task.sleep(for: .milliseconds(quick ? 120 : 300))
        guard !Task.isCancelled else { return }
        if quick {
            decoysHidden = true // each sticker fades with its own quick spring
        } else {
            fallStart = .now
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

    // MARK: - Private: hover & tilt

    private func isOverTray(_ point: CGPoint) -> Bool {
        trayFrame.width > 0 && trayFrame.insetBy(dx: -Self.trayHitMargin, dy: -Self.trayHitMargin).contains(point)
    }

    /// The tray animates its own mood changes, so this never mixes a spring into the drag.
    private func updateHover() {
        guard trayMood != .error, trayMood != .solved else { return }
        var over = false
        if let drag, let home = homes[drag.id] {
            over = isOverTray(CGPoint(x: home.x + drag.translation.width, y: home.y + drag.translation.height))
        }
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
    /// (unscaled, untilted) points.
    private func peelCorner(for id: WordSticker.ID, touching location: CGPoint?) -> CGPoint {
        let fallback = StickerPeel.defaultDirection
        guard let location,
              let home = homes[id],
              let size = stickerSizes[id],
              let sticker = stickers.first(where: { $0.id == id }),
              boardScale > 0
        else { return CGPoint(x: fallback.dx, y: fallback.dy) }
        let angle = sticker.homeTilt * .pi / 180
        let x = Double(location.x - home.x), y = Double(location.y - home.y)
        let local = CGPoint(
            x: (x * cos(angle) + y * sin(angle)) / Double(boardScale),
            y: (-x * sin(angle) + y * cos(angle)) / Double(boardScale)
        )
        let direction = StickerPeel.direction(touch: local, size: size)
        return CGPoint(x: direction.dx, y: direction.dy)
    }

    // MARK: - Private: layout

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

    private func relayout() {
        guard boardFrame.width > 40, boardFrame.height > 40,
              stickerSizes.count == stickers.count
        else { return }

        let decor = BoardLayout.decor(board: boardFrame, seed: lesson.seed, icon: lesson.icon)
        let stickerArea = stickers.reduce(CGFloat(0)) { total, sticker in
            let size = stickerSizes[sticker.id] ?? .zero
            return total + size.width * size.height
        }
        let scale = BoardLayout.fitScale(
            stickerArea: stickerArea,
            boardArea: boardFrame.width * boardFrame.height
        )
        let items = stickers.map { sticker in
            let size = stickerSizes[sticker.id] ?? .zero
            return BoardLayout.Item(
                id: sticker.id,
                size: CGSize(width: size.width * scale, height: size.height * scale),
                tilt: sticker.homeTilt
            )
        }
        let newHomes = BoardLayout.scatter(
            items,
            in: boardFrame.insetBy(dx: 4, dy: 2),
            avoiding: decor.filter(\.isObstacle).map(\.frame),
            seed: lesson.seed
        )

        // Lower on the board means earlier in the drop, so further down the stack.
        let bottomFirst = newHomes.sorted { $0.value.y == $1.value.y ? $0.key < $1.key : $0.value.y > $1.value.y }
        stackOrder = Dictionary(uniqueKeysWithValues: bottomFirst.enumerated().map { ($1.key, Double($0)) })

        if isLaidOut {
            // e.g. Dynamic Type changed the header height: glide to the new spots.
            animate(Motion.returnHome) {
                homes = newHomes
                boardScale = scale
                decorPlacements = decor
            }
        } else {
            homes = newHomes
            boardScale = scale
            decorPlacements = decor
            scheduleReveal()
        }
        applyPreviewDragIfNeeded()
    }

    /// Geometry settles over a couple of layout passes; reveal once it has.
    private func scheduleReveal() {
        revealTask?.cancel()
        revealTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard let self, !Task.isCancelled else { return }
            // Every sticker and decoration drops in from above the screen. Under Reduce Motion
            // (and in previews) they pop or appear in place instead.
            self.startDrop(only: nil, startDelay: 0.05)
            self.isLaidOut = true
        }
    }

    /// Drops pieces in from above the screen onto their spots: `only` these stickers, or
    /// everything (decorations too) when nil.
    private func startDrop(only ids: Set<WordSticker.ID>?, startDelay: Double) {
        guard playsEntrance, !reduceMotion else { return }

        // How tall each piece is on screen at its tilt plus the most it wobbles, so it starts
        // fully above the screen.
        func height(_ size: CGSize, _ tilt: Double) -> CGFloat {
            BoardLayout.rotatedBounds(of: size, degrees: abs(tilt) + 15).height
        }
        var spots: [(id: String, center: CGPoint, height: CGFloat)] = stickers.compactMap { sticker in
            guard ids?.contains(sticker.id) ?? true,
                  let home = homes[sticker.id],
                  let size = stickerSizes[sticker.id]
            else { return nil }
            let onScreen = CGSize(width: size.width * boardScale, height: size.height * boardScale)
            return (sticker.id, home, height(onScreen, sticker.homeTilt))
        }
        if ids == nil {
            spots += decorPlacements.map { ($0.dropID, $0.center, height($0.kind.size, $0.tilt)) }
        }

        dropIns = BoardLayout.dropIns(spots, appearingAt: Self.dropTop, seed: lesson.seed &+ dropRun, startDelay: startDelay)
        dropRun += 1
        dropStart = .now

        let end = dropIns.values.map(\.end).max() ?? 0
        dropTask?.cancel()
        dropTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end + 0.05))
            guard let self, !Task.isCancelled else { return }
            self.dropStart = nil
            self.dropIns = [:]
        }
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
              let sticker = stickers.first(where: { $0.id == pending.id }),
              let home = homes[sticker.id],
              trayFrame.width > 0
        else { return }
        let target = sticker.slot.flatMap { slotCenter($0) } ?? trayFrame.center
        let translation = CGSize(
            width: (target.x - home.x) * pending.progress,
            height: (target.y - home.y) * pending.progress
        )
        liftedIDs.insert(sticker.id)
        topID = sticker.id
        drag = Drag(id: sticker.id, translation: translation, tilt: 7, startedAt: .distantPast, isSynthetic: true)
        let over = isOverTray(CGPoint(x: home.x + translation.width, y: home.y + translation.height))
        trayMood = over ? .hovering : .idle
    }
}

// MARK: - Render state

/// Everything a board sticker needs to draw itself this frame. Value-only, so SwiftUI can
/// skip stickers that didn't change while another one is being dragged.
struct StickerRenderState: Identifiable, Equatable {
    let sticker: WordSticker
    var id: WordSticker.ID { sticker.id }

    var center: CGPoint
    var offset: CGSize
    var scale: CGFloat
    /// Resting or slot tilt, degrees. Zero while lifted.
    var baseTilt: Double
    /// Velocity swing while dragging, degrees.
    var dragTilt: Double
    var z: Double
    var isLifted: Bool
    var isDragging: Bool
    var isVisible: Bool
    var isInteractive: Bool
    var isAccessible: Bool
    var shakeCount: Int
    var wiggleCount: Int
    var wiggleDelay: Double
    var entranceDelay: Double
    /// Set while it drops in from above the screen.
    var drop: DropIn?
    var trayLift: LessonViewModel.TrayLift
    var fall: FallParams?
    /// Where the sticker lives on the sheet.
    var home: CGPoint
    /// Size of the dotted ghost it leaves behind when peeled off (placed, dragged or bouncing back).
    var ghostSize: CGSize
    var showsGhost: Bool
    /// How far it's peeled off the sheet, and from which corner.
    var peel: StickerPeel
}

// MARK: - Preview states

#if DEBUG
extension LessonViewModel {
    /// A board with some words already placed and, optionally, one frozen mid-drag
    /// `progress` of the way from its home to its slot.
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

    /// The finished sentence, decoys gone, "Parfait !" on screen.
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
