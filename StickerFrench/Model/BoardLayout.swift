import Foundation

/// Deterministic, seeded layout for the sticker board. Pure functions only, no UI.
enum BoardLayout {

    // MARK: Stickers

    /// Turns a lesson into its 12-ish stickers: board order, styles, tilts and per-sticker seeds.
    ///
    /// Every style appears equally often, and the target words always get different
    /// styles from each other, so the finished sentence in the tray reads like a collage.
    static func makeStickers(for lesson: Lesson) -> [WordSticker] {
        var rng = SeededGenerator(seed: lesson.seed)

        struct Entry {
            let id: String
            let text: String
            let role: WordSticker.Role
        }
        var entries: [Entry] = lesson.targets.enumerated().map { slot, text in
            Entry(id: "t\(slot)", text: text, role: .target(slot: slot))
        }
        entries += lesson.decoys.enumerated().map { index, decoy in
            Entry(id: "d\(index)", text: decoy.text, role: .decoy(reason: decoy.reason))
        }
        rng.shuffle(&entries)

        var deck: [StickerStyle] = []
        while deck.count < entries.count { deck += StickerStyle.allCases }
        rng.shuffle(&deck)

        var styles: [StickerStyle?] = Array(repeating: nil, count: entries.count)
        var targetStyles: Set<StickerStyle> = []
        for (index, entry) in entries.enumerated() {
            guard case .target = entry.role else { continue }
            let pick = deck.firstIndex { !targetStyles.contains($0) } ?? 0
            let style = deck.remove(at: pick)
            targetStyles.insert(style)
            styles[index] = style
        }
        for index in entries.indices where styles[index] == nil {
            styles[index] = deck.removeFirst()
        }

        return entries.enumerated().map { index, entry in
            WordSticker(
                id: entry.id,
                text: entry.text,
                role: entry.role,
                style: styles[index] ?? .chunky,
                homeTilt: rng.double(in: 4...13) * rng.sign(),
                slotTilt: rng.double(in: -3...3),
                variant: rng.next()
            )
        }
    }

    /// Fall order and trajectories for the decoys when the sentence is solved.
    static func fallParams(for stickers: [WordSticker], seed: UInt64) -> [WordSticker.ID: FallParams] {
        var rng = SeededGenerator(seed: seed &+ 0xFA11)
        var decoys = stickers.filter { !$0.isTarget }.map(\.id)
        rng.shuffle(&decoys)

        var params: [WordSticker.ID: FallParams] = [:]
        for (order, id) in decoys.enumerated() {
            params[id] = FallParams(
                delay: Double(order) * 0.075,
                vx: rng.double(in: 30...120) * rng.sign(),
                vy: -rng.double(in: 160...320),
                spin: rng.double(in: 90...280) * rng.sign()
            )
        }
        return params
    }

    // MARK: Decoration

    /// Scrapbook decoration around the board edges, plus a few sparkles above the tray.
    static func decor(board: CGRect, tray: CGRect, seed: UInt64, arrowLabel: String = "drop it here!") -> [DecorPlacement] {
        var rng = SeededGenerator(seed: seed &+ 0xDEC0)
        func jitter(_ amount: Double = 6) -> CGFloat {
            CGFloat(rng.double(in: -amount...amount))
        }

        let b = board
        var items: [DecorPlacement] = [
            DecorPlacement(
                id: 0, kind: .checker,
                center: CGPoint(x: b.maxX - 22, y: b.maxY - 8),
                tilt: -7, isObstacle: false
            ),
            DecorPlacement(
                id: 1, kind: .squiggle,
                center: CGPoint(x: b.minX + 6, y: b.minY + b.height * 0.44 + jitter(10)),
                tilt: 76, isObstacle: false
            ),
            DecorPlacement(
                id: 2, kind: .arrow(label: arrowLabel),
                center: CGPoint(x: b.minX + 70 + jitter(4), y: b.minY + 32),
                tilt: -3 + rng.double(in: -2...2), isObstacle: true
            ),
            DecorPlacement(
                id: 3, kind: .star,
                center: CGPoint(x: b.maxX - 36 + jitter(), y: b.minY + 30 + jitter(4)),
                tilt: rng.double(in: 8...20), isObstacle: true
            ),
            DecorPlacement(
                id: 4, kind: .smiley,
                center: CGPoint(x: b.maxX - 26, y: b.minY + b.height * 0.62 + jitter(12)),
                tilt: rng.double(in: -12...12), isObstacle: true
            ),
            DecorPlacement(
                id: 5, kind: .heart,
                center: CGPoint(x: b.minX + 32 + jitter(), y: b.maxY - 30 + jitter(4)),
                tilt: -rng.double(in: 8...20), isObstacle: true
            ),
        ]
        if tray.width > 0 {
            items.append(
                DecorPlacement(
                    id: 6, kind: .sparkles,
                    center: CGPoint(x: tray.maxX - 66, y: tray.minY - 14),
                    tilt: 0, isObstacle: false
                )
            )
        }
        return items
    }

    // MARK: Scatter

    struct Item: Sendable {
        let id: WordSticker.ID
        /// On-screen size (already multiplied by the board scale).
        let size: CGSize
        /// Degrees.
        let tilt: Double
    }

    /// How much to shrink every sticker so they fit the board without piling up.
    /// 1 on roomy screens; never below 0.72 so words stay readable.
    static func fitScale(stickerArea: CGFloat, boardArea: CGFloat, fill: CGFloat = 0.6) -> CGFloat {
        guard stickerArea > 0, boardArea > 0 else { return 1 }
        return min(1, max(0.72, (boardArea * fill / stickerArea).squareRoot()))
    }

    /// Scatters stickers inside `bounds` with seeded best-candidate sampling: each sticker
    /// tries a few dozen random spots and keeps the one with the least overlap and the most
    /// breathing room. Biggest stickers go first, smaller ones fill the gaps.
    ///
    /// Overlap is measured on boxes shrunk by `overlapAllowance` (a fraction of each side), so
    /// neighbours can tuck their corners under each other like a real sticker sheet while the
    /// words stay readable. Returns sticker centers.
    static func scatter(
        _ items: [Item],
        in bounds: CGRect,
        avoiding obstacles: [CGRect] = [],
        seed: UInt64,
        candidates: Int = 48,
        overlapAllowance: CGFloat = 0.08
    ) -> [WordSticker.ID: CGPoint] {
        var rng = SeededGenerator(seed: seed ^ 0x5CA7_7E12)
        var occupied = obstacles
        var centers: [WordSticker.ID: CGPoint] = [:]

        let order = items.indices.sorted { a, b in
            let areaA = items[a].size.width * items[a].size.height
            let areaB = items[b].size.width * items[b].size.height
            return areaA == areaB ? a < b : areaA > areaB
        }

        for index in order {
            let item = items[index]
            let box = rotatedBounds(of: item.size, degrees: item.tilt)
            let xRange = range(bounds.minX + box.width / 2, bounds.maxX - box.width / 2)
            let yRange = range(bounds.minY + box.height / 2, bounds.maxY - box.height / 2)

            var best = CGPoint(x: xRange.lowerBound + (xRange.upperBound - xRange.lowerBound) / 2,
                               y: yRange.lowerBound + (yRange.upperBound - yRange.lowerBound) / 2)
            var bestScore = Double.infinity

            for _ in 0..<candidates {
                let candidate = CGPoint(x: rng.double(in: xRange), y: rng.double(in: yRange))
                let rect = CGRect(
                    x: candidate.x - box.width / 2, y: candidate.y - box.height / 2,
                    width: box.width, height: box.height
                ).insetBy(dx: box.width * overlapAllowance, dy: box.height * overlapAllowance * 1.4)

                var overlap = 0.0
                var nearest = 160.0
                for other in occupied {
                    let intersection = rect.intersection(other)
                    if !intersection.isNull {
                        overlap += Double(intersection.width * intersection.height)
                    }
                    let distance = Double(hypot(other.midX - candidate.x, other.midY - candidate.y))
                    nearest = min(nearest, distance)
                }
                let score = overlap - 16 * nearest
                if score < bestScore {
                    bestScore = score
                    best = candidate
                }
            }

            centers[item.id] = best
            occupied.append(
                CGRect(x: best.x - box.width / 2, y: best.y - box.height / 2, width: box.width, height: box.height)
                    .insetBy(dx: box.width * overlapAllowance, dy: box.height * overlapAllowance * 1.4)
            )
        }
        return centers
    }

    /// Axis-aligned bounds of a `size` box rotated by `degrees`.
    static func rotatedBounds(of size: CGSize, degrees: Double) -> CGSize {
        let radians = degrees * .pi / 180
        let c = abs(cos(radians)), s = abs(sin(radians))
        return CGSize(
            width: Double(size.width) * c + Double(size.height) * s,
            height: Double(size.width) * s + Double(size.height) * c
        )
    }

    private static func range(_ low: CGFloat, _ high: CGFloat) -> ClosedRange<Double> {
        // If a sticker is wider than the board, pin it to the middle instead of crashing.
        high >= low ? Double(low)...Double(high) : Double((low + high) / 2)...Double((low + high) / 2)
    }
}
