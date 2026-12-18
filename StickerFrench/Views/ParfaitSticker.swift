import SwiftUI

/// The success state, a page of its own: a café receipt for the sentence you just "ordered",
/// taped to the page like the prompt's slip. The sentence and its English on top; then each word
/// with its meaning, dot-leadered like the lines of a bill; then how it went ("Sans faute", or
/// how many mistakes) beside a round ink stamp, "Parfait !", thumped on. Two of the lesson's café
/// stickers are stuck on its top corners, clear of the words.
///
/// The page turns to it: the receipt waits one screen below and rises into the middle of the
/// page as the exercise slides up and away (`PageAway`), on the same spring, so the two move as
/// one strip. Lesson-complete screens on Mobbin (Duolingo, Mimo, Brilliant, Speak) are a page
/// of their own too: the hero centred, Continue at the bottom.
///
/// In the app's paper-and-print world rather than a glossy card: pinked paper edges, dotted
/// rules like the tray's blanks, riso-pink ink.
struct ParfaitOverlay: View {
    let model: LessonViewModel
    /// The screen's height: how far below the page the receipt waits.
    let pageHeight: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = model.showParfait

        GeometryReader { proxy in
            let fit = min(1, proxy.size.height / ParfaitCollage.frameSize.height, proxy.size.width / ParfaitCollage.frameSize.width)
            ParfaitCollage(
                solution: model.lesson.solution,
                prompt: model.lesson.prompt,
                lines: zip(model.lesson.targets, model.lesson.meanings).map { (word: $0, meaning: $1) },
                mistakes: model.mistakes,
                cafe: model.lesson.decor,
                shown: shown,
                reduceMotion: reduceMotion
            )
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Parfait ! \(model.lesson.solution) \(model.lesson.prompt) \(ParfaitCollage.tally(model.mistakes).english)."))
            .accessibilityAddTraits(.isHeader)
            .accessibilityHidden(!shown)
            .scaleEffect(max(0.62, fit))
            .modifier(PageIn(shown: shown, distance: pageHeight, reduceMotion: reduceMotion))
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .allowsHitTesting(false)
    }
}

struct ParfaitCollage: View {
    let solution: String
    let prompt: String
    /// Each word of the sentence and what it means, in order: the receipt's lines.
    let lines: [(word: String, meaning: String)]
    /// Wrong drops on the way there.
    let mistakes: Int
    /// The lesson's café stickers; the first two go on the receipt's corners.
    let cafe: [CafeArt]
    let shown: Bool
    let reduceMotion: Bool

    /// The stamp's size, and the receipt's width: a touch bigger now it has the page to itself.
    private static let stampSize: CGFloat = 92
    private static let width: CGFloat = 300
    /// Room for the receipt, its tape and the café stickers sticking out over its corners.
    static let frameSize = CGSize(width: Self.width + 48, height: 420)
    /// The stamp thumps on once the page has turned and the receipt has (nearly) arrived; the
    /// café stickers pop on after it. The model's heavy haptic lands with the stamp.
    static let stampDelay = 0.48
    /// Leaving (Replay), the stamp and stickers stay on the receipt until it's off the page.
    static let resetDelay = 0.5

    var body: some View {
        receipt
            .frame(width: Self.frameSize.width, height: Self.frameSize.height)
    }

    private var receipt: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                Text(solution)
                    .font(.rounded(.title2, weight: .bold))
                    .foregroundStyle(Palette.ink)
                Text(prompt)
                    .font(.rounded(.footnote, weight: .medium))
                    .foregroundStyle(Palette.inkSoft)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            if !lines.isEmpty {
                DottedLine(color: Palette.inkFaint, weight: 2)

                // What you ordered, word by word: the French, a dotted leader, the English.
                VStack(spacing: 6) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        ReceiptLine(word: line.word, meaning: line.meaning)
                    }
                }
            }

            DottedLine(color: Palette.inkFaint, weight: 2)

            HStack(alignment: .center, spacing: 8) {
                let tally = Self.tally(mistakes)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tally.french)
                        .font(.rounded(.subheadline, weight: .bold))
                        .foregroundStyle(Palette.ink)
                    Text(tally.english)
                        .font(.rounded(.caption, weight: .medium))
                        .foregroundStyle(Palette.inkSoft)
                }
                Spacer(minLength: 0)
                // Room for the stamp, which thumps on a beat after the receipt lands.
                ParfaitStamp()
                    .frame(width: Self.stampSize, height: Self.stampSize)
                    .modifier(StampIn(shown: shown, delay: Self.stampDelay, resetDelay: Self.resetDelay, reduceMotion: reduceMotion))
            }
        }
        .frame(width: Self.width - 40)
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 14)
        .background { ReceiptPaper() }
        .overlay(alignment: .top) {
            // Taped to the page like the prompt's slip.
            Image("WashiTape")
                .resizable()
                .frame(width: 96, height: 28)
                .opacity(0.92)
                .shadow(color: Palette.shadow.opacity(0.12), radius: 0.5, x: 0, y: 0.5)
                .rotationEffect(.degrees(-4))
                .offset(y: -15)
                .accessibilityHidden(true)
        }
        // Two café stickers stuck on the top corners, clear of every word.
        .overlay(alignment: .topLeading) {
            corner(cafe.first ?? .croissant, width: 50, angle: -14, delay: Self.stampDelay + 0.18)
                .offset(x: -22, y: -20)
        }
        .overlay(alignment: .topTrailing) {
            corner(cafe.count > 1 ? cafe[1] : .cafeCreme, width: 48, angle: 10, delay: Self.stampDelay + 0.26)
                .offset(x: 20, y: -18)
        }
    }

    /// How it went, in French with the English under it, like the sentence above.
    static func tally(_ mistakes: Int) -> (french: String, english: String) {
        switch mistakes {
        case 0: ("Sans faute", "No mistakes")
        case 1: ("1 faute", "1 mistake")
        default: ("\(mistakes) fautes", "\(mistakes) mistakes")
        }
    }

    /// A café sticker for a corner of the receipt, popping on after the stamp.
    private func corner(_ art: CafeArt, width: CGFloat, angle: Double, delay: Double) -> some View {
        let size = art.size(width: width)
        return ArtSticker(art: art)
            .frame(width: size.width, height: size.height)
            .rotationEffect(.degrees(angle))
            .animation(reduceMotion ? Motion.snap : shown ? Motion.slap.delay(delay) : Motion.snap.delay(Self.resetDelay)) { content in
                content
                    .scaleEffect(shown ? 1 : 0.01)
                    .opacity(shown ? 1 : 0)
            }
    }
}

// MARK: - Receipt

/// One line of the bill: the French word, a dotted leader, and what it means in English, like
/// an item and its price.
private struct ReceiptLine: View {
    let word: String
    let meaning: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(word)
                .font(.rounded(.subheadline, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .layoutPriority(1)
            // The dots sit just above the baseline, like a receipt's leader.
            DottedLine(color: Palette.inkFaint, weight: 1.6)
                .frame(minWidth: 12)
                .alignmentGuide(.firstTextBaseline) { dimensions in dimensions[.bottom] + 2 }
            Text(meaning)
                .font(.rounded(.subheadline, weight: .medium))
                .foregroundStyle(Palette.inkSoft)
                .layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// A café receipt's paper: pinked edges top and bottom, warm white turning a touch creamier
/// toward the bottom, a hairline that deepens toward the bottom, and the usual layered shadow.
private struct ReceiptPaper: View {
    var body: some View {
        let shape = ReceiptShape()
        shape
            .fill(LinearGradient(colors: [Color(hex: 0xFDFCFA), Color(hex: 0xF5F1E9)], startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.stroke(
                    LinearGradient(colors: [.white, Palette.shadow.opacity(0.16)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8
                )
            }
            .softShadow()
    }
}

/// A strip of paper with pinked (zigzag) top and bottom edges, as torn off a till roll.
struct ReceiptShape: Shape {
    /// Width of one tooth, roughly; teeth are evened out to fit.
    var tooth: CGFloat = 10
    /// How deep the teeth cut.
    var depth: CGFloat = 4

    func path(in rect: CGRect) -> Path {
        let count = max(2, Int((rect.width / tooth).rounded()))
        let step = rect.width / CGFloat(count)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + depth))
        for index in 0..<count {
            let x = rect.minX + CGFloat(index) * step
            path.addLine(to: CGPoint(x: x + step / 2, y: rect.minY))
            path.addLine(to: CGPoint(x: x + step, y: rect.minY + depth))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - depth))
        for index in 0..<count {
            let x = rect.maxX - CGFloat(index) * step
            path.addLine(to: CGPoint(x: x - step / 2, y: rect.maxY))
            path.addLine(to: CGPoint(x: x - step, y: rect.maxY - depth))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Stamp

/// A round rubber stamp in riso pink: a thick ring and a thin one, "très bien" running round
/// between them, "Parfait !" across the middle, and the ink worn through in places, as a real
/// stamp prints.
struct ParfaitStamp: View {
    var ink = Color(hex: 0xD8345F)

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            func ring(_ inset: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - radius + inset, y: center.y - radius + inset,
                                       width: (radius - inset) * 2, height: (radius - inset) * 2))
            }
            context.stroke(ring(1.6), with: .color(ink), lineWidth: 3.2)
            context.stroke(ring(17), with: .color(ink), lineWidth: 1.2)

            // The words round the ring, letter by letter.
            let letters = Array("très bien · très bien · ")
            let font = Font.roundedFixed(8.5, weight: .heavy)
            for (index, letter) in letters.enumerated() {
                let angle = Double(index) / Double(letters.count) * 2 * .pi
                var slot = context
                slot.translateBy(x: center.x, y: center.y)
                slot.rotate(by: .radians(angle))
                slot.draw(Text(String(letter)).font(font).foregroundStyle(ink), at: CGPoint(x: 0, y: -(radius - 9.5)))
            }

            var middle = context
            middle.translateBy(x: center.x, y: center.y)
            middle.rotate(by: .degrees(-8))
            // Sized to sit inside the inner ring with a little room, not run over it.
            middle.draw(Text("Parfait\u{00A0}!").font(.roundedFixed(12, weight: .black)).foregroundStyle(ink), at: .zero)

            // Worn ink: specks where the stamp didn't print.
            var wear = context
            wear.blendMode = .destinationOut
            wear.fill(Path(CGRect(origin: .zero, size: size)), with: .tiledImage(InkWear.tile))
        }
        .opacity(0.92)
        .accessibilityHidden(true)
    }
}

/// The specks a stamp misses: a 64-point tile of point-sized holes, about one in eight, at
/// varying strength, the same every run.
enum InkWear {
    static let tile: Image = {
        let side = 64
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        var random = SeededGenerator(seed: 0x57A4_9E11)
        for index in 0..<(side * side) {
            let hole = random.unit() < 0.13
            let strength = 0.55 + 0.45 * random.unit()
            // Premultiplied black at that alpha: only the alpha matters for knocking out.
            if hole {
                bytes[index * 4 + 3] = UInt8(strength * 255)
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(
                  width: side,
                  height: side,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: side * 4,
                  space: space,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              )
        else { return Image(systemName: "circle") }
        return Image(decorative: image, scale: 1)
    }()
}

/// The stamp thumps down as the receipt arrives: from big and faint to its size, with a bouncy
/// spring and a slight turn. Reduce Motion: it fades in where it lands.
private struct StampIn: ViewModifier {
    let shown: Bool
    let delay: Double
    let resetDelay: Double
    let reduceMotion: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content
                .rotationEffect(.degrees(-10))
                .animation(Motion.snap) { $0.opacity(shown ? 1 : 0) }
        } else {
            content
                .animation(shown ? Motion.slap.delay(delay) : Motion.snap.delay(resetDelay)) { view in
                    view
                        .scaleEffect(shown ? 1 : 1.6)
                        .rotationEffect(.degrees(shown ? -10 : -24))
                        .opacity(shown ? 1 : 0)
                }
        }
    }
}

/// The success page arriving: the receipt waits one screen below and rises into the middle as
/// the exercise slides up and away, on the same spring (`PageAway`), turning from a slight tilt
/// to its resting one as it settles. On Replay it rides back down. Reduce Motion: it fades in and
/// out where it rests.
private struct PageIn: ViewModifier {
    let shown: Bool
    /// The screen's height.
    let distance: CGFloat
    let reduceMotion: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content
                .rotationEffect(.degrees(-2))
                .animation(Motion.snap) { $0.opacity(shown ? 1 : 0) }
        } else {
            content
                .rotationEffect(.degrees(shown ? -2 : 4))
                .offset(y: shown ? 0 : distance)
                // Only the page turning moves it: the screen being measured (or rotated) while it
                // waits below mustn't slide it across the page.
                .animation(Motion.pageTurn, value: shown)
                // Below the screen while it waits; hidden until the screen has been measured.
                .opacity(shown || distance > 0 ? 1 : 0)
        }
    }
}
