import SwiftUI

/// One die-cut word sticker. Six materials, each with a thick white border and a soft
/// shadow that deepens when the sticker is lifted.
///
/// Value-only and `Equatable`: on the board it is wrapped in `.equatable()`, so a sticker
/// that isn't moving is never redrawn while another one is dragged.
struct StickerView: View, Equatable {
    let text: String
    let style: StickerStyle
    var variant: UInt64 = 0
    var lifted = false

    /// The white die-cut margin around every sticker.
    static let border: CGFloat = 5

    private var lines: [String] { text.balancedLines(threshold: style.wrapThreshold) }

    var body: some View {
        face
            .padding(Self.border)
            .compositingGroup()
            // Contact shadow + ambient shadow. Lifted: higher, softer, further away.
            .shadow(color: .black.opacity(lifted ? 0.10 : 0.16), radius: lifted ? 3 : 0.8, x: 0, y: lifted ? 4 : 1)
            .shadow(color: .black.opacity(lifted ? 0.24 : 0.10), radius: lifted ? 18 : 5, x: 0, y: lifted ? 18 : 3)
            .fixedSize()
    }

    @ViewBuilder private var face: some View {
        switch style {
        case .puffy: puffy
        case .pixel: pixel
        case .stickyNote: stickyNote
        case .chunky: chunky
        case .chrome: chrome
        case .paperScrap: paperScrap
        }
    }

    // MARK: - Materials

    /// Puffy bubble letters on a soft pink chip.
    private var puffy: some View {
        TypeSet(lines: lines, font: .modak, size: 27, trim: 0.2, nudge: 0.076)
            .foregroundStyle(
                LinearGradient(colors: [Palette.pinkInkTop, Palette.pinkInkBottom], startPoint: .top, endPoint: .bottom)
            )
            .shadow(color: .white.opacity(0.75), radius: 0, x: -0.8, y: -1)
            .shadow(color: Palette.pinkExtrude, radius: 0, x: 0, y: 2.2)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background {
                DieCut(
                    shape: Capsule(),
                    fill: LinearGradient(colors: [Palette.pinkChipTop, Palette.pinkChipBottom], startPoint: .top, endPoint: .bottom)
                )
            }
    }

    /// Pixel font on a bold blue chip.
    private var pixel: some View {
        TypeSet(lines: lines, font: .silkscreen, size: 16, trim: 0.06, nudge: -0.03)
            .foregroundStyle(.white)
            .shadow(color: Palette.navy, radius: 0, x: 2, y: 2)
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background {
                DieCut(shape: PixelRect(step: 4), fill: Palette.electricBlue, join: .miter, gloss: false)
                    .overlay(alignment: .topLeading) {
                        // 8-bit highlight
                        HStack(spacing: 3) {
                            Rectangle().frame(width: 10, height: 3)
                            Rectangle().frame(width: 3, height: 3)
                        }
                        .foregroundStyle(.white.opacity(0.45))
                        .offset(x: 9, y: 5)
                    }
            }
    }

    /// Handwritten word on a yellow sticky note with a strip of tape.
    private var stickyNote: some View {
        TypeSet(lines: lines, font: .permanentMarker, size: 20, trim: 0.15, nudge: -0.016)
            .foregroundStyle(Palette.ink.opacity(0.88))
            .padding(.horizontal, 12)
            .padding(.top, 15)
            .padding(.bottom, 11)
            .frame(minWidth: 70, minHeight: 62)
            .background {
                DieCut(
                    shape: Rectangle(),
                    fill: LinearGradient(colors: [Palette.noteTop, Palette.noteBottom], startPoint: .top, endPoint: .bottom),
                    join: .miter,
                    gloss: false
                )
                .overlay(alignment: .bottomTrailing) {
                    CornerCurl()
                        .fill(LinearGradient(colors: [Palette.noteCurl, Palette.noteTop], startPoint: .bottomTrailing, endPoint: .topLeading))
                        .frame(width: 13, height: 13)
                }
            }
            .overlay(alignment: .top) {
                TapeStrip(tint: .white)
                    .frame(width: 46, height: 15)
                    .rotationEffect(.degrees(Double(variant % 13) - 6))
                    .offset(y: -9)
            }
    }

    /// Chunky black type on a lime chip.
    private var chunky: some View {
        TypeSet(lines: lines, font: .archivoBlack, size: 20, trim: 0, nudge: -0.024)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                DieCut(shape: shape, fill: Palette.lime)
                    .overlay { shape.strokeBorder(Palette.ink, lineWidth: 2) }
            }
    }

    /// Chrome / metallic sticker.
    private var chrome: some View {
        TypeSet(lines: lines, font: .bungee, size: 17, trim: 0.08, nudge: 0.06)
            .foregroundStyle(
                LinearGradient(colors: [Color(hex: 0x4A525C), Color(hex: 0x15181C)], startPoint: .top, endPoint: .bottom)
            )
            .shadow(color: .white.opacity(0.95), radius: 0, x: 0, y: 1.2)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background {
                DieCut(shape: Capsule(), fill: Self.chromeGradient, gloss: false)
                    .overlay {
                        Capsule().strokeBorder(
                            LinearGradient(colors: [.white, Color(hex: 0x7D848D)], startPoint: .top, endPoint: .bottom),
                            lineWidth: 1.5
                        )
                    }
                    .overlay {
                        // Diagonal sheen
                        Capsule()
                            .fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(0), location: 0.25),
                                        .init(color: .white.opacity(0.7), location: 0.42),
                                        .init(color: .white.opacity(0), location: 0.55),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "sparkle")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.3), radius: 0.6)
                    .offset(x: -5, y: 1)
            }
    }

    /// Serif italic on a torn cream paper scrap.
    private var paperScrap: some View {
        TypeSet(lines: lines, font: .instrumentSerifItalic, size: 27, trim: 0.07, nudge: -0.08)
            .foregroundStyle(Palette.creamInk)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background {
                let shape = TornPaper(seed: variant)
                DieCut(shape: shape, fill: Palette.cream, gloss: false)
                    .overlay {
                        ZStack(alignment: .leading) {
                            RuledLines().stroke(Palette.ruledBlue, lineWidth: 1)
                            Rectangle().fill(Palette.marginRed).frame(width: 1).padding(.leading, 9)
                        }
                        .clipShape(shape)
                    }
            }
    }

    private static let chromeGradient = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFDFEFF), location: 0),
            .init(color: Color(hex: 0xC9CFD6), location: 0.3),
            .init(color: Color(hex: 0x959CA5), location: 0.5),
            .init(color: Color(hex: 0xF2F4F6), location: 0.54),
            .init(color: Color(hex: 0xB6BCC4), location: 0.8),
            .init(color: Color(hex: 0xE6E9ED), location: 1),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

// MARK: - Building blocks

/// Sticker type, one `Text` per line. Display fonts carry very different amounts of
/// built-in line spacing, so each style trims its line box (`trim`, in ems) and nudges the
/// glyphs (`nudge`, in ems) until the letters sit optically centered on the chip.
private struct TypeSet: View {
    let lines: [String]
    let font: StickerFont
    let size: CGFloat
    let trim: CGFloat
    let nudge: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(font.fixed(size))
                    .padding(.vertical, -trim * size)
                    .offset(y: nudge * size)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize()
    }
}

/// A filled shape with a white die-cut margin that follows its outline: the outer half of a
/// thick white stroke, plus a hairline so the white reads against light paper.
struct DieCut<S: Shape, Fill: ShapeStyle>: View {
    let shape: S
    let fill: Fill
    var border: CGFloat = StickerView.border
    var join: CGLineJoin = .round
    var gloss = true

    var body: some View {
        shape
            .fill(fill)
            .overlay {
                if gloss {
                    shape.fill(
                        LinearGradient(
                            colors: [.white.opacity(0.5), .white.opacity(0)],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: 0.6)
                        )
                    )
                }
            }
            .background {
                shape.stroke(.white, style: StrokeStyle(lineWidth: border * 2, lineJoin: join))
            }
            .background {
                shape.stroke(Color.black.opacity(0.07), style: StrokeStyle(lineWidth: border * 2 + 1, lineJoin: join))
            }
    }
}

/// Semi-transparent washi tape.
struct TapeStrip: View {
    var tint: Color

    var body: some View {
        TapeShape()
            .fill(tint.opacity(0.6))
            .overlay(TapeShape().stroke(Color.black.opacity(0.06), lineWidth: 0.5))
    }
}

#Preview("All materials") {
    let samples: [(String, StickerStyle)] = [
        ("voudrais", .puffy), ("un café", .pixel), ("s'il vous plaît", .stickyNote),
        ("Je", .chunky), ("bonjour", .chrome), ("le pain", .paperScrap),
        ("s'il vous plaît", .puffy), ("je suis", .chrome),
    ]
    ZStack {
        Palette.paper.ignoresSafeArea()
        VStack(spacing: 22) {
            ForEach(Array(samples.enumerated()), id: \.offset) { index, sample in
                StickerView(text: sample.0, style: sample.1, variant: UInt64(index * 7), lifted: index == 2)
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -6 : 5))
            }
        }
    }
}
