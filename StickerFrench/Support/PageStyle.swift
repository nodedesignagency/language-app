import SwiftUI

/// What the page behind everything looks like, and the colors of the few things written
/// straight onto it (the title and the feedback line). Cards, the tray and the stickers bring
/// their own surfaces, so they look the same on every page.
///
/// Six moving patterns, after the owner's references and drawn the way Dwell's wrap pages
/// draw theirs (a color glow with a pale textured pattern flowing over it, on the GPU, still
/// under Reduce Motion), and the original paper:
///
/// - `rings`: crayon rings rippling out from behind the tray on a violet glow, one in four a
///   dotted line. The default.
/// - `weave`: crayon threads on a lilac glow (a broad pale-ice band between thin pale-lilac
///   ones, ragged edges), three down and four across, woven over and under like a basket, as
///   the sentence gets woven together; they wave gently.
/// - `braid`: two of those threads weaving straight down the page like a braid, flowing slowly.
/// - `garden`: riso-printed crayon flowers and leaves round the edges of a deep ink-blue page,
///   printed a little off register, turning and swaying slowly; one small flower smiles.
/// - `lanes`: a bundle of pale lanes running round the page like a transit line on a green
///   glow, a dashed line marching along it. Kept for elsewhere too.
/// - `swoop`: big sprayed bands sweeping up from the bottom left on a tangerine glow, with
///   light rims and a dashed line riding one of them.
/// - `paper`: the original quiet greige paper.
///
/// In debug builds a double tap on an empty part of the page switches to the next one. The
/// choice is remembered between runs.
enum PageStyle: String, CaseIterable {
    case rings, weave, braid, garden, lanes, swoop, paper

    var next: PageStyle {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// Whether text on the page is white (on the violet and the ink blue) or ink (on the paper,
    /// the lilac of the weave and the bright green and tangerine, where white wouldn't read).
    private var isDark: Bool { self == .rings || self == .garden }

    /// The screen's color scheme. Dark only on the garden's deep ink blue, so the status bar
    /// turns white there; everywhere else light, as before.
    var colorScheme: ColorScheme {
        self == .garden ? .dark : .light
    }

    /// The close button's ✕: white on the garden's dark glass, ink elsewhere.
    var closeInk: Color {
        self == .garden ? .white : Palette.ink
    }

    /// Whether the stickers wear a whisper of the page's print grain, baked into their bitmaps
    /// so they feel stuck onto the same printed paper. The garden only (the owner's ask).
    var grainsStickers: Bool {
        self == .garden
    }

    /// The stickers' shadow tone and how strong it is: deep ink, about twice as strong, on the
    /// garden's dark print, where warm brown doesn't show, so they sit on the page rather than
    /// float; the warm shadow everywhere else, as before.
    var stickerShadow: (tone: Color, strength: Double) {
        self == .garden ? (Color(hex: 0x05071A), 2.0) : (Palette.shadow, 1.0)
    }

    /// Text written on the page: the title.
    var ink: Color {
        isDark ? .white : Palette.ink
    }

    /// The rest of the feedback line. White on the violet (at least 4.3:1 where a ring crosses
    /// the lightest part of the glow, 5.9:1 off them) and the ink blue (over 12:1); full ink on
    /// lilac, green and tangerine (4.6:1 and up), which the paler soft ink wouldn't reach.
    var inkSoft: Color {
        switch self {
        case .paper: Palette.inkSoft
        case .rings, .garden: .white
        case .weave, .braid, .lanes, .swoop: Palette.ink
        }
    }

    /// "Oui !" on the page. On the dark pages a pale mint; on the light ones plain ink, as the
    /// greens and reds that read on paper don't read there (the blob beside it carries the mood).
    var yesInk: Color {
        switch self {
        case .paper: Palette.successInk
        case .rings, .garden: Color(hex: 0xD2FCE6)
        case .weave, .braid, .lanes, .swoop: Palette.ink
        }
    }

    /// "Oups !" on the page: the same idea, a pale pink on the dark pages.
    var oopsInk: Color {
        switch self {
        case .paper: Palette.errorInk
        case .rings, .garden: Color(hex: 0xFFE8EE)
        case .weave, .braid, .lanes, .swoop: Palette.ink
        }
    }

    /// A soft deep-indigo shadow under white text on the dark pages, so it holds up where a ring
    /// or a petal crosses it. None elsewhere.
    var textShadow: Color {
        isDark ? Color(hex: 0x16126B, opacity: 0.5) : .clear
    }
}

private struct PageStyleKey: EnvironmentKey {
    static let defaultValue: PageStyle = .paper
}

extension EnvironmentValues {
    /// The page the current view sits on. `LessonView` sets it.
    var pageStyle: PageStyle {
        get { self[PageStyleKey.self] }
        set { self[PageStyleKey.self] = newValue }
    }
}

extension View {
    /// The page style's soft shadow, for text written straight onto the page.
    func pageTextShadow(_ style: PageStyle) -> some View {
        shadow(color: style.textShadow, radius: 2.5, x: 0, y: 1)
    }
}
