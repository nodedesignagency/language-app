import SwiftUI

/// How the prompt is presented.
enum PromptStyle {
    /// A paper slip, a little crooked, held on by a strip of periwinkle washi tape. The default.
    case tapedNote
    /// A sheet torn off a spiral notepad, with two sheets fanned out behind it. Kept in case the
    /// owner wants it back: pass it to `PromptHeader`.
    case notepad
}

/// What to do ("Make it in French"), then the sentence to translate, written on paper.
struct PromptHeader: View {
    let instruction: String
    let prompt: String
    var style: PromptStyle = .tapedNote

    var body: some View {
        Group {
            switch style {
            case .tapedNote: TapedNote(instruction: instruction, prompt: prompt)
            case .notepad: NotepadNote(instruction: instruction, prompt: prompt)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Taped note

/// The sentence on a small paper slip, centered, tilted a touch to the left, held to the page by
/// a strip of periwinkle washi tape across the middle of its top edge. The tape is a real photo
/// (`WashiTape` in the asset catalog, generated in Magnific: torn ends, paper fibers); the slip
/// is drawn, so it grows with longer sentences.
private struct TapedNote: View {
    let instruction: String
    let prompt: String

    /// The tape's size on screen. The asset is cut to this, at @2x and @3x.
    private static let tapeSize = CGSize(width: 108, height: 32)

    var body: some View {
        VStack(spacing: 6) {
            Text(instruction)
                .font(.rounded(.subheadline, weight: .semibold))
                .foregroundStyle(Palette.inkSoft)

            Text(prompt)
                .font(.rounded(.title, weight: .bold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.top, 28) // clear of the tape
        .padding(.bottom, 22)
        .background { PaperSlip() }
        .overlay(alignment: .top) {
            // Half on the paper, half on the page, at a slightly different angle to the slip.
            Image("WashiTape")
                .resizable()
                .frame(width: Self.tapeSize.width, height: Self.tapeSize.height)
                .opacity(0.92)
                .shadow(color: Palette.shadow.opacity(0.12), radius: 0.5, x: 0, y: 0.5)
                .rotationEffect(.degrees(5))
                .offset(y: -Self.tapeSize.height / 2 - 1)
                .accessibilityHidden(true)
        }
        .rotationEffect(.degrees(-1.5))
        // A slip, not a card: narrower than the tray below it.
        .padding(.horizontal, 8)
    }
}

/// A plain slip of paper: crisp white, a touch warmer toward the bottom, a bright top edge, a
/// hairline that deepens toward the bottom, and the usual warm contact, short and ambient
/// shadows.
private struct PaperSlip: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color(hex: 0xFDFCFA), Color(hex: 0xF6F3EE)], startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [.white, Palette.shadow.opacity(0.16)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8
                )
            }
            .softShadow()
    }
}

// MARK: - Notepad sheet (kept, not in use)

/// The sentence on a sheet torn off a spiral notepad. A row of keyhole punches runs along its
/// top edge, and two more sheets (periwinkle and warm sand) fan out behind it at different
/// angles, so it reads as a little pile of notes on the page. The punches are real cut-outs:
/// the sheets behind (or the page) show through them.
private struct NotepadNote: View {
    let instruction: String
    let prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(instruction)
                .font(.rounded(.subheadline, weight: .semibold))
                .foregroundStyle(Palette.inkSoft)

            Text(prompt)
                .font(.rounded(.title, weight: .bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 32) // clear of the punches
        .padding(.bottom, 20)
        .background { PaperSheet() }
        .background { BackSheets() }
    }
}

/// The front sheet: crisp white paper, a touch warmer toward the bottom, with a bright top edge
/// and a hairline that deepens toward the bottom (around the punches too), on the usual warm
/// contact, short and ambient shadows.
private struct PaperSheet: View {
    var body: some View {
        NotepadSheet()
            .fill(
                LinearGradient(colors: [Color(hex: 0xFDFCFA), Color(hex: 0xF7F5F0)], startPoint: .top, endPoint: .bottom)
            )
            .overlay {
                NotepadSheet().stroke(
                    LinearGradient(colors: [.white, Palette.shadow.opacity(0.16)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8
                )
            }
            .softShadow()
    }
}

/// Two sheets underneath, fanned out: periwinkle peeking out at the top left, warm sand at the
/// bottom right. Each casts a small contact shadow on whatever is below it.
private struct BackSheets: View {
    /// Warm sand paper. Lives here rather than in `Palette`: it's only ever this sheet.
    private static let sand = Color(hex: 0xD9CDB8)

    var body: some View {
        ZStack {
            sheet(Palette.accentMid)
                .rotationEffect(.degrees(-4))
                .offset(x: -9, y: -6)
            sheet(Self.sand)
                .rotationEffect(.degrees(3))
                .offset(x: 10, y: 8)
        }
        .accessibilityHidden(true)
    }

    private func sheet(_ color: Color) -> some View {
        NotepadSheet()
            .fill(color)
            .shadow(color: Palette.shadow.opacity(0.16), radius: 0.5, x: 0, y: 0.5)
            .shadow(color: Palette.shadow.opacity(0.10), radius: 3, x: 0, y: 2)
    }
}

/// A sheet torn off a spiral notepad: keyhole punches along the top edge, each a round hole with
/// a thin slit running up to the edge where the sheet tore free.
///
/// The whole sheet is one outline: along the top edge it dips down each slit, goes the long way
/// round the hole (through its bottom) and comes back up. No overlapping parts, so a plain fill
/// leaves real holes and a stroke traces the paper's edge, punches included.
struct NotepadSheet: Shape {
    var holeDiameter: CGFloat = 13
    /// From the top edge to the middle of a hole.
    var holeCenterY: CGFloat = 15
    /// From one hole to the next.
    var pitch: CGFloat = 25
    var slitWidth: CGFloat = 3.4
    /// The punches start at least this far in from the sides.
    var sideMargin: CGFloat = 20
    var cornerRadius: CGFloat = 3

    func path(in rect: CGRect) -> Path {
        let corner = min(cornerRadius, rect.width / 2, rect.height / 2)
        let radius = holeDiameter / 2
        let halfSlit = slitWidth / 2
        // Where the slit's sides meet the hole, above its center.
        let rise = (radius * radius - halfSlit * halfSlit).squareRoot()
        let count = max(1, Int((rect.width - 2 * sideMargin) / pitch) + 1)
        let firstX = rect.midX - CGFloat(count - 1) * pitch / 2
        // From the top of the slit's left side, round through the bottom, to its right side.
        let start = atan2(-Double(rise), -Double(halfSlit))
        let end = atan2(-Double(rise), Double(halfSlit))
        let sweep = end - start - 2 * Double.pi

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + corner, y: rect.minY))
        for index in 0..<count {
            let center = CGPoint(x: firstX + CGFloat(index) * pitch, y: rect.minY + holeCenterY)
            path.addLine(to: CGPoint(x: center.x - halfSlit, y: rect.minY))
            path.addLine(to: CGPoint(x: center.x - halfSlit, y: center.y - rise))
            path.addRelativeArc(center: center, radius: radius, startAngle: .radians(start), delta: .radians(sweep))
            path.addLine(to: CGPoint(x: center.x + halfSlit, y: rect.minY))
        }
        path.addLine(to: CGPoint(x: rect.maxX - corner, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + corner), radius: corner)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - corner))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - corner, y: rect.maxY), radius: corner)
        path.addLine(to: CGPoint(x: rect.minX + corner, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - corner), radius: corner)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + corner))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + corner, y: rect.minY), radius: corner)
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("Prompt styles") {
    VStack(spacing: 56) {
        PromptHeader(instruction: "Make it in French", prompt: "I'd like a coffee, please.")
        PromptHeader(instruction: "Make it in French", prompt: "My friend is very nice.", style: .notepad)
    }
    .padding(24)
    .frame(maxHeight: .infinity)
    .background(Palette.page)
}
#endif
