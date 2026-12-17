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
                style: styles[index] ?? .lavender,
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

    /// The entrance drop. Every piece appears above the screen and falls straight down onto
    /// its spot, bottom ones first, so a falling sticker never passes over one that has already
    /// landed. They come in loose waves like the reference: sometimes two together, then a beat.
    ///
    /// `spots` are each piece's id, its center on the board, and how tall it is on screen.
    /// Pieces appear centered `top` points into the lesson space (negative: above it).
    static func dropIns(
        _ spots: [(id: String, center: CGPoint, height: CGFloat)],
        appearingAt top: CGFloat,
        seed: UInt64,
        startDelay: Double = 0
    ) -> [String: DropIn] {
        var rng = SeededGenerator(seed: seed ^ 0xD20F_5EED)
        let order = spots.sorted { a, b in
            a.center.y == b.center.y ? a.id < b.id : a.center.y > b.center.y
        }

        var drops: [String: DropIn] = [:]
        var t = startDelay
        for (index, spot) in order.enumerated() {
            if index > 0 {
                t += rng.unit() < 0.35 ? 0.025 : rng.double(in: 0.05...0.08)
            }
            let start = Double(top - spot.height / 2)
            drops[spot.id] = DropIn(
                delay: t,
                height: Double(spot.center.y) - start,
                wobble: rng.double(in: 6...15) * rng.sign(),
                spin: rng.double(in: 10...30) * rng.sign()
            )
        }
        return drops
    }

    // MARK: Decoration

    /// Four die-cut decoration stickers near the board's edges: the lesson's own icon, a star,
    /// a heart and a little blob character. Words are scattered around them.
    static func decor(board: CGRect, seed: UInt64, icon: String) -> [DecorPlacement] {
        var rng = SeededGenerator(seed: seed &+ 0xDEC0)
        func jitter(_ amount: Double = 6) -> CGFloat {
            CGFloat(rng.double(in: -amount...amount))
        }

        let b = board
        return [
            DecorPlacement(
                id: 0, kind: .symbol(icon, .cobalt),
                center: CGPoint(x: b.maxX - 38 + jitter(), y: b.minY + 32 + jitter(4)),
                tilt: rng.double(in: 6...16), isObstacle: true
            ),
            DecorPlacement(
                id: 1, kind: .symbol("star.fill", .sunny),
                center: CGPoint(x: b.minX + 30 + jitter(4), y: b.minY + b.height * 0.36 + jitter(10)),
                tilt: -rng.double(in: 6...18), isObstacle: true
            ),
            DecorPlacement(
                id: 2, kind: .blob(.calm, .mint),
                center: CGPoint(x: b.maxX - 32, y: b.minY + b.height * 0.66 + jitter(10)),
                tilt: rng.double(in: -10...10), isObstacle: true
            ),
            DecorPlacement(
                id: 3, kind: .symbol("heart.fill", .bubblegum),
                center: CGPoint(x: b.minX + 34 + jitter(), y: b.maxY - 30 + jitter(4)),
                tilt: -rng.double(in: 8...18), isObstacle: true
            ),
        ]
    }

    // MARK: Tray

    /// Lays the slots out like a sentence: left to right in order, wrapping into rows, each row
    /// centered. Rects are relative to the top-left of a content area `width` wide.
    static func sentenceRows(
        _ sizes: [CGSize],
        width: CGFloat,
        spacing: CGFloat = 8,
        lineSpacing: CGFloat = 10
    ) -> (rects: [CGRect], height: CGFloat) {
        var rows: [[Int]] = [[]]
        var rowWidth: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            let isRowEmpty = rows[rows.count - 1].isEmpty
            let needed = isRowEmpty ? size.width : rowWidth + spacing + size.width
            if needed > width, !isRowEmpty {
                rows.append([index])
                rowWidth = size.width
            } else {
                rows[rows.count - 1].append(index)
                rowWidth = needed
            }
        }

        var rects = Array(repeating: CGRect.zero, count: sizes.count)
        var y: CGFloat = 0
        for row in rows where !row.isEmpty {
            let rowHeight = row.map { sizes[$0].height }.max() ?? 0
            let total = row.reduce(0) { $0 + sizes[$1].width } + spacing * CGFloat(row.count - 1)
            var x = (width - total) / 2
            for index in row {
                let size = sizes[index]
                rects[index] = CGRect(x: x, y: y + (rowHeight - size.height) / 2, width: size.width, height: size.height)
                x += size.width + spacing
            }
            y += rowHeight + lineSpacing
        }
        return (rects, max(0, y - lineSpacing))
    }

    /// The tallest the sentence can get, over every mix of placed words and empty slots, so the
    /// tray (and so the board under it) never changes height mid-game.
    static func reservedHeight(
        placedSizes: [CGSize],
        placeholder: CGSize,
        width: CGFloat,
        spacing: CGFloat = 8,
        lineSpacing: CGFloat = 10
    ) -> CGFloat {
        let count = placedSizes.count
        let masks: [Int] = count <= 10 ? Array(0..<(1 << count)) : [0, (1 << count) - 1]
        var tallest: CGFloat = 0
        for mask in masks {
            let sizes = (0..<count).map { mask & (1 << $0) != 0 ? placedSizes[$0] : placeholder }
            tallest = max(tallest, sentenceRows(sizes, width: width, spacing: spacing, lineSpacing: lineSpacing).height)
        }
        return tallest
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
