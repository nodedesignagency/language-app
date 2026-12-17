import SwiftUI

/// Peels a sticker off the sheet: everything past the fold line lifts and folds back over the
/// sticker, so its white backing shows, with a soft shadow under the flap. The geometry lives
/// in `PeelFold`. Flat, it clips nothing and draws nothing extra.
///
/// Animatable, so the peel springs in and smooths back out with whatever animation changes it.
struct PeelEffect: ViewModifier, Animatable {
    var peel: StickerPeel

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(peel.amount, AnimatablePair(peel.dx, peel.dy)) }
        set { peel = StickerPeel(amount: newValue.first, dx: newValue.second.first, dy: newValue.second.second) }
    }

    func body(content: Content) -> some View {
        content
            // The part still stuck to the sheet.
            .clipShape(PeelClip(peel: peel, peeledSide: false))
            .overlay {
                if peel.amount > 0.004 {
                    PeelFlap(peel: peel, silhouette: content)
                }
            }
    }
}

/// One side of the fold line: what's still on the sheet, or the part that lifted.
private struct PeelClip: Shape {
    var peel: StickerPeel
    var peeledSide: Bool

    func path(in rect: CGRect) -> Path {
        let fold = PeelFold(size: rect.size, peel: peel)
        guard !fold.isFlat else {
            return peeledSide ? Path() : Path(rect.insetBy(dx: -40, dy: -40))
        }
        let points = fold.polygon(in: rect, margin: 40, peeledSide: peeledSide)
        guard points.count >= 3 else { return Path() }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// The lifted part, folded back over the sticker: its backing in the sticker's own shape,
/// darker where it bends at the crease and catching the light just after it.
private struct PeelFlap<Silhouette: View>: View {
    let peel: StickerPeel
    let silhouette: Silhouette

    var body: some View {
        // The flap casts more shadow the further it has lifted.
        let lift = min(1, max(0, peel.amount) / 0.45)
        Canvas { context, size in
            let fold = PeelFold(size: size, peel: peel)
            let crease = fold.crease(size: size)
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(Self.backing(depth: fold.depth), startPoint: crease.start, endPoint: crease.end)
            )
        }
        .mask {
            silhouette.clipShape(PeelClip(peel: peel, peeledSide: true))
        }
        .modifier(FoldOver(peel: peel))
        // A crisp line where the flap's edge meets the sticker, and a short soft one under it.
        .shadow(color: Palette.shadow.opacity(0.26 * lift), radius: 0.7, x: 0, y: 0.6)
        .shadow(color: Palette.shadow.opacity(0.16 * lift), radius: 3.5, x: 0, y: 2.5)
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

/// Mirrors the flap across the fold line, onto the sticker.
private struct FoldOver: GeometryEffect {
    var peel: StickerPeel

    var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let m = PeelFold(size: size, peel: peel).reflection(size: size)
        return ProjectionTransform(CGAffineTransform(
            a: CGFloat(m.a), b: CGFloat(m.b), c: CGFloat(m.c), d: CGFloat(m.d), tx: CGFloat(m.tx), ty: CGFloat(m.ty)
        ))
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
