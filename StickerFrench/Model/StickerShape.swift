import Foundation

/// The puffy cut's proportions for a given glyph size. Shared by the drawing code and by the
/// board, which needs to know where a sticker's vinyl actually is.
struct PuffyMetrics: Sendable {
    /// How much the letters themselves are fattened. Grows with size: big titles get the
    /// full bubble look, small words keep their counters open and stay legible.
    let inflate: CGFloat
    let outline: CGFloat
    let rim: CGFloat
    let depth: CGFloat

    init(size: CGFloat) {
        inflate = max(0, size * 0.045 - 1)
        outline = inflate + size * 0.15
        rim = size * 0.07
        depth = size * 0.07
    }

    var cut: CGFloat { outline + rim }
    /// Room needed around the glyph so nothing is clipped.
    var margin: CGFloat { cut + depth + 3 }
}

extension WordSticker {
    /// Point size of the letters on a word sticker.
    static let fontSize: CGFloat = 29

    /// The part of the sticker's frame its vinyl covers, in frame points.
    ///
    /// The frame is the text's line box plus the puffy margin all round, but the vinyl hugs the
    /// letters: "veux" has no tall letters and covers barely half its frame's height, "plaît"
    /// reaches both up and down. The pile stacks these, so stickers touch rim to rim instead
    /// of floating on invisible margins. Heights are SF Pro Rounded's proportions, good to a
    /// point or two.
    static func inkRect(for text: String, frame: CGSize, fontSize: CGFloat = fontSize) -> CGRect {
        let m = PuffyMetrics(size: fontSize)
        let ascent = 0.952, descent = 0.241

        var top = 0.53 // x-height
        var bottom = 0.0
        for character in text {
            let lower = Character(character.lowercased())
            if "gjpqy".contains(lower) { bottom = max(bottom, 0.21) }
            if lower == "ç" { bottom = max(bottom, 0.2) }
            if character.isUppercase {
                top = max(top, "ÀÂÄÉÈÊËÎÏÔÖÙÛÜŸÇ".contains(character) ? 0.92 : 0.71)
            } else if "bdfhklt".contains(lower) || "ij".contains(lower) {
                top = max(top, 0.74)
            } else if "éèêëàâäîïôöûüùÿ".contains(lower) {
                top = max(top, 0.78)
            } else if character.isNumber || "'’!?".contains(character) {
                top = max(top, 0.71)
            }
        }

        let size = Double(fontSize)
        let height = Double(frame.height)
        let baseline = (height - (ascent + descent) * size) / 2 + ascent * size
        let inkTop = max(0, baseline - top * size - Double(m.cut))
        let inkBottom = min(height, baseline + bottom * size + Double(m.cut + m.depth))
        let side = min(Double(m.margin - m.cut), Double(frame.width) / 4)
        return CGRect(
            x: side,
            y: inkTop,
            width: max(1, Double(frame.width) - side * 2),
            height: max(1, inkBottom - inkTop)
        )
    }
}

extension DecorKind {
    /// The part of the frame the decoration's vinyl covers, centered.
    var inkSize: CGSize {
        switch self {
        case .symbol: CGSize(width: 42, height: 39)
        case .blob: CGSize(width: 50, height: 45)
        // The art is cut along its rim, so nearly all of it is vinyl; its corners are round.
        case .art(let art): CGSize(width: art.boardSize.width * 0.92, height: art.boardSize.height * 0.92)
        }
    }
}
