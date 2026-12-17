import SwiftUI

/// A soft card: warm white fading into a whisper of `tint`, a white inner highlight along the
/// top edge, a hairline border that deepens toward the bottom, and a layered shadow.
struct SoftCard<S: Shape>: View {
    var shape: S
    var tint: Color = Palette.accent
    /// 0 at rest, 1 when it's the active drop target.
    var emphasis: CGFloat = 0

    var body: some View {
        let border = 1.25 + 0.5 * emphasis
        shape
            .fill(
                LinearGradient(
                    colors: [Palette.surface, tint.opacity(0.03 + 0.07 * emphasis)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .shadow(.inner(color: .white, radius: 4, x: 0, y: 2))
                .shadow(.inner(color: tint.opacity(0.04 + 0.08 * emphasis), radius: 10, x: 0, y: -4))
            )
            .overlay {
                // A stroke twice as wide, clipped to the shape: the inner half is the border.
                shape
                    .stroke(
                        LinearGradient(
                            colors: [tint.opacity(0.06 + 0.25 * emphasis), tint.opacity(0.26 + 0.5 * emphasis)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: border * 2
                    )
                    .clipShape(shape)
            }
            .softShadow(tint: tint, lifted: emphasis)
    }
}

extension SoftCard where S == RoundedRectangle {
    init(tint: Color = Palette.accent, cornerRadius: CGFloat = 26, emphasis: CGFloat = 0) {
        self.init(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), tint: tint, emphasis: emphasis)
    }
}

extension View {
    /// Three stacked shadows (contact, short, ambient) in a warm or tinted tone. Reads as an
    /// object resting on paper rather than a blur.
    func softShadow(tint: Color = Palette.shadow, lifted: CGFloat = 0) -> some View {
        self
            .shadow(color: Palette.shadow.opacity(0.08), radius: 0.5, x: 0, y: 0.5)
            .shadow(color: Palette.shadow.opacity(0.06), radius: 3, x: 0, y: 2)
            .shadow(color: tint.opacity(0.10 + 0.08 * lifted), radius: 14 + 8 * lifted, x: 0, y: 8 + 6 * lifted)
    }
}

/// A capsule outlined in round dots.
struct DottedCapsule: View {
    var fill: Color
    var dots: Color

    var body: some View {
        Capsule()
            .fill(fill)
            .overlay {
                Capsule().strokeBorder(dots, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [0.1, 6]))
            }
    }
}

/// A row of round dots, the dotted underline under a word still to come.
struct DottedLine: View {
    var color: Color
    var weight: CGFloat = 2.6

    var body: some View {
        HorizontalLine()
            .stroke(color, style: StrokeStyle(lineWidth: weight, lineCap: .round, dash: [0.1, weight + 3.6]))
            .frame(height: weight)
    }
}

/// A straight line through the middle of its frame.
struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 1, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.midY))
        return path
    }
}
