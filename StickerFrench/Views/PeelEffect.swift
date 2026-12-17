import SwiftUI

/// Peels a sticker off the sheet: everything past the fold line lifts and folds back over the
/// sticker, so its white backing shows, with a soft shadow under the flap. The geometry lives
/// in `PeelFold`. Flat, it clips nothing and draws nothing extra.
///
/// The flap is the sticker's own baked bitmap (see `Baked`), drawn once more in a `Canvas`:
/// clipped to the peeled part, mirrored across the fold line and tinted to the backing. Plain
/// Core Graphics transforms, so it lands exactly where `PeelFold` says.
///
/// Animatable, so the peel springs in and smooths back out with whatever animation changes it.
struct PeelEffect: ViewModifier, Animatable {
    var peel: StickerPeel
    /// The sticker art's `Baked` key, to find its bitmap for the flap.
    let artKey: String

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(peel.amount, AnimatablePair(peel.dx, peel.dy)) }
        set { peel = StickerPeel(amount: newValue.first, dx: newValue.second.first, dy: newValue.second.second) }
    }

    func body(content: Content) -> some View {
        content
            // The part still stuck to the sheet.
            .clipShape(PeelClip(peel: peel))
            .overlay {
                if peel.amount > 0.004 {
                    PeelFlap(peel: peel, artKey: artKey)
                }
            }
    }
}

/// The part of the sticker still on the sheet: everything before the fold line.
private struct PeelClip: Shape {
    var peel: StickerPeel

    func path(in rect: CGRect) -> Path {
        let fold = PeelFold(size: rect.size, peel: peel)
        guard !fold.isFlat else { return Path(rect.insetBy(dx: -40, dy: -40)) }
        return Path(polygon: fold.polygon(in: rect, margin: 40, peeledSide: false))
    }
}

/// The lifted part, folded back over the sticker: its backing in the sticker's own shape,
/// darker where it bends at the crease and catching the light just after it.
private struct PeelFlap: View {
    let peel: StickerPeel
    let artKey: String

    @Environment(\.displayScale) private var displayScale

    /// Room around the sticker's frame for the flap and its shadow to spill into.
    private static let bleed: CGFloat = 24

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let art = BakeCache.image(for: BakeCache.key(artKey, size: size, scale: displayScale))
            let bleed = Self.bleed
            let scale = displayScale
            // The flap casts more shadow the further it has lifted.
            let lift = min(1, max(0, peel.amount) / 0.45)

            Canvas { context, _ in
                let fold = PeelFold(size: size, peel: peel)
                guard !fold.isFlat, let art else { return }
                let frame = CGRect(origin: .zero, size: size)
                let peeled = Path(polygon: fold.polygon(in: frame, margin: 40, peeledSide: true))
                let m = fold.reflection(size: size)
                let mirror = CGAffineTransform(
                    a: CGFloat(m.a), b: CGFloat(m.b), c: CGFloat(m.c), d: CGFloat(m.d), tx: CGFloat(m.tx), ty: CGFloat(m.ty)
                )
                let crease = fold.crease(size: size)

                // Everything below is in the sticker's own points.
                context.translateBy(x: bleed, y: bleed)
                // A short soft shadow under the flap, and a crisp line where its edge meets the sticker.
                context.addFilter(.shadow(color: Palette.shadow.opacity(0.16 * lift), radius: 3.5, x: 0, y: 2.5))
                context.addFilter(.shadow(color: Palette.shadow.opacity(0.26 * lift), radius: 0.7, x: 0, y: 0.6))
                context.drawLayer { flap in
                    // Fold the peeled part back across the fold line…
                    flap.concatenate(mirror)
                    flap.clip(to: peeled)
                    // …in the sticker's own shape…
                    flap.draw(Image(decorative: art, scale: scale), in: frame)
                    // …showing its backing instead of its face.
                    flap.blendMode = .sourceIn
                    flap.fill(
                        Path(frame),
                        with: .linearGradient(Self.backing(depth: fold.depth), startPoint: crease.start, endPoint: crease.end)
                    )
                }
            }
            .padding(-bleed)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The sticker's backing, from the crease (t = 0) to the tip of the flap (t = depth).
    /// Measured in points, so the bend looks the same on short and long peels.
    static func backing(depth: Double) -> Gradient {
        let length = max(depth, 1)
        let stops: [(points: Double, color: Color)] = [
            (0, Color(hex: 0xD3CBBE)),   // the bend, turning away from the light
            (2.5, Color(hex: 0xEAE5DC)),
            (6, Color(hex: 0xFFFFFF)),   // the top of the roll catches the light
            (13, Color(hex: 0xFAF8F4)),
        ]
        var gradient = stops
            .filter { $0.points < length }
            .map { Gradient.Stop(color: $0.color, location: CGFloat($0.points / length)) }
        gradient.append(Gradient.Stop(color: Color(hex: 0xF1EDE6), location: 1))
        return Gradient(stops: gradient)
    }
}

private extension Path {
    /// A closed polygon, or an empty path for fewer than three points.
    init(polygon points: [CGPoint]) {
        self.init()
        guard points.count >= 3 else { return }
        addLines(points)
        closeSubpath()
    }
}

#Preview("Peel") {
    // Flat, pressed, half pulled, carried; then each end and corner.
    let right = StickerPeel.defaultDirection
    let ends: [(x: Double, y: Double)] = [(0.5, 0.6), (0.5, -0.6), (-0.5, 0.6), (-0.5, -0.6)]
    ZStack {
        Palette.page.ignoresSafeArea()
        VStack(spacing: 18) {
            ForEach(Array([0.0, StickerPeel.pressedAmount, 0.8, 1.0].enumerated()), id: \.offset) { _, amount in
                HStack(spacing: 6) {
                    StickerView(text: "voudrais", style: .pink, lifted: amount > 0, peel: StickerPeel(amount: amount, dx: right.dx, dy: right.dy))
                    StickerView(text: "un", style: .sky, lifted: amount > 0, peel: StickerPeel(amount: amount, dx: -right.dx, dy: -right.dy))
                }
            }
            HStack(spacing: 6) {
                ForEach(Array(ends.enumerated()), id: \.offset) { _, end in
                    let size = CGSize(width: 100, height: 58)
                    let direction = StickerPeel.direction(touch: CGPoint(x: end.x * 50, y: end.y * 29), size: size)
                    StickerView(text: "café", style: .mint, lifted: true, peel: StickerPeel(amount: 1, dx: direction.dx, dy: direction.dy))
                }
            }
        }
    }
}
