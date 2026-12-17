import Foundation

/// Deterministic, seeded layout for the sticker board. Pure functions only, no UI.
enum BoardLayout {

    // MARK: Stickers

    /// Turns a lesson into its 12-ish stickers: styles, slot tilts and per-sticker seeds.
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
                slotTilt: rng.double(in: -3...3),
                variant: rng.next()
            )
        }
    }

    /// Fall order and trajectories for the pieces left on the board when the sentence is
    /// solved: the decoys and the decorations.
    static func fallParams(for ids: [String], seed: UInt64) -> [String: FallParams] {
        var rng = SeededGenerator(seed: seed &+ 0xFA11)
        var order = ids
        rng.shuffle(&order)

        var params: [String: FallParams] = [:]
        for (index, id) in order.enumerated() {
            params[id] = FallParams(
                delay: Double(index) * 0.06,
                vx: rng.double(in: 30...120) * rng.sign(),
                vy: -rng.double(in: 160...320),
                spin: rng.double(in: 90...280) * rng.sign()
            )
        }
        return params
    }

    // MARK: Decoration

    /// Four die-cut decoration stickers that drop into the pile with the words: the lesson's
    /// own icon, a star, a heart and a little blob character.
    static func decor(icon: String) -> [DecorItem] {
        [
            DecorItem(id: "decor.icon", kind: .symbol(icon, .cobalt)),
            DecorItem(id: "decor.star", kind: .symbol("star.fill", .sunny)),
            DecorItem(id: "decor.blob", kind: .blob(.calm, .mint)),
            DecorItem(id: "decor.heart", kind: .symbol("heart.fill", .bubblegum)),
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

    // MARK: Drop

    /// How much to shrink every piece so the settled pile stays in the lower part of the
    /// board. 1 on roomy screens; never below 0.72 so words stay readable.
    ///
    /// A loose pile of boxes covers about 1.6× their own area, so `fill` 0.42 leaves the pile
    /// about two thirds of the board's height at most.
    static func fitScale(pieceArea: CGFloat, boardArea: CGFloat, fill: CGFloat = 0.42) -> CGFloat {
        guard pieceArea > 0, boardArea > 0 else { return 1 }
        return min(1, max(0.72, (boardArea * fill / pieceArea).squareRoot()))
    }

    /// One piece to drop: its id and its collision size (the visible outline, on screen).
    struct DropItem: Sendable {
        let id: String
        let size: CGSize
    }

    /// When and where a piece appears above the screen, and how it's already moving.
    struct DropSpawn: Equatable, Sendable {
        let id: String
        /// Seconds after the drop starts.
        let delay: Double
        let center: CGPoint
        /// Degrees.
        let angle: Double
        /// Points per second.
        let velocity: CGPoint
        /// Radians per second.
        let spin: Double
    }

    /// The drop: pieces appear above the screen one after another, already falling, and rain
    /// down into a pile at the bottom. Seeded, so a lesson always drops the same way.
    ///
    /// Bigger pieces tend to go first so the pile gets a flat base. Pieces arrive in loose
    /// waves (sometimes two together, then a beat). Each one picks a lane away from the last
    /// few, and never spawns where an earlier piece will still be by then; if every lane is
    /// taken it waits a moment.
    static func dropPlan(
        _ items: [DropItem],
        in bounds: CGRect,
        top: CGFloat,
        gravity: Double,
        entrySpeed: Double,
        seed: UInt64,
        startDelay: Double = 0
    ) -> [DropSpawn] {
        var rng = SeededGenerator(seed: seed ^ 0xD20F_5EED)

        let order = items
            .map { item in (item, Double(item.size.width * item.size.height) * rng.double(in: 0.55...1.45)) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)

        struct Flight {
            let time: Double
            let x: Double
            let y0: Double
            let half: CGSize
            func y(at t: Double, entry: Double, gravity: Double) -> Double {
                let dt = max(0, t - time)
                return y0 + entry * dt + 0.5 * gravity * dt * dt
            }
        }

        var flights: [Flight] = []
        var spawns: [DropSpawn] = []
        var t = startDelay

        for (index, item) in order.enumerated() {
            if index > 0 {
                t += rng.unit() < 0.3 ? 0.03 : rng.double(in: 0.07...0.1)
            }
            let angle = rng.double(in: 2...11) * rng.sign()
            let box = rotatedBounds(of: item.size, degrees: angle)
            let half = CGSize(width: box.width / 2, height: box.height / 2)
            let lo = Double(bounds.minX + half.width), hi = Double(bounds.maxX - half.width)
            let y0 = Double(top - half.height)

            var chosen: Double?
            for _ in 0..<40 {
                var best: Double?
                var bestScore = -Double.infinity
                for _ in 0..<24 {
                    let x = hi > lo ? rng.double(in: lo...hi) : (lo + hi) / 2
                    let blocked = flights.contains { other in
                        let dy = abs(other.y(at: t, entry: entrySpeed, gravity: gravity) - y0)
                        let dx = abs(other.x - x)
                        return dx < Double(half.width + other.half.width) + 6
                            && dy < Double(half.height + other.half.height) + 6
                    }
                    if blocked { continue }
                    // Away from the last few lanes, so the pile fills evenly.
                    let recent = flights.suffix(3)
                    let spread = recent.map { abs($0.x - x) }.min() ?? 200
                    let score = min(spread, 200) + rng.double(in: 0...30)
                    if score > bestScore {
                        bestScore = score
                        best = x
                    }
                }
                if let best {
                    chosen = best
                    break
                }
                t += 0.02
            }
            let x = chosen ?? (lo + hi) / 2

            flights.append(Flight(time: t, x: x, y0: y0, half: half))
            spawns.append(DropSpawn(
                id: item.id,
                delay: t,
                center: CGPoint(x: x, y: y0),
                angle: angle,
                velocity: CGPoint(x: rng.double(in: -14...14), y: entrySpeed),
                spin: rng.double(in: 0.15...0.7) * rng.sign()
            ))
        }
        return spawns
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
}
