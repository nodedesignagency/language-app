import SwiftUI

/// What the page behind everything looks like, and the colors of the few things written
/// straight onto it (the title and the feedback line). Cards, the tray and the stickers bring
/// their own surfaces, so they look the same on every page.
///
/// Three moving patterns, after the owner's references and drawn the way Dwell's wrap pages
/// draw theirs (a color glow with a pale textured pattern flowing over it, on the GPU, still
/// under Reduce Motion), and the original paper:
///
/// - `rings`: crayon rings rippling out from behind the tray on a violet glow, one in four a
///   dotted line. The default.
/// - `lanes`: a bundle of pale lanes running round the page like a transit line on a green
///   glow, a dashed line marching along it.
/// - `swoop`: big sprayed bands sweeping up from the bottom left on a tangerine glow, with
///   light rims and a dashed line riding one of them.
/// - `paper`: the original quiet greige paper.
///
/// In debug builds a double tap on an empty part of the page switches to the next one. The
/// choice is remembered between runs.
enum PageStyle: String, CaseIterable {
    case rings, lanes, swoop, paper

    var next: PageStyle {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// Whether text on the page is white (on the violet) or ink (on the paper and the bright
    /// green and tangerine, where white wouldn't read).
    private var isDark: Bool { self == .rings }

    /// Text written on the page: the title.
    var ink: Color {
        isDark ? .white : Palette.ink
    }

    /// The rest of the feedback line. White on the violet (at least 4.3:1 where a ring crosses
    /// the lightest part of the glow, 5.9:1 off them); full ink on green and tangerine (5:1 and
    /// up), which the paler soft ink wouldn't reach.
    var inkSoft: Color {
        switch self {
        case .paper: Palette.inkSoft
        case .rings: .white
        case .lanes, .swoop: Palette.ink
        }
    }

    /// "Oui !" on the page. On the violet a pale mint; on green and tangerine plain ink, as the
    /// greens and reds that read on paper don't read there (the blob beside it carries the mood).
    var yesInk: Color {
        switch self {
        case .paper: Palette.successInk
        case .rings: Color(hex: 0xD2FCE6)
        case .lanes, .swoop: Palette.ink
        }
    }

    /// "Oups !" on the page: the same idea, a pale pink on the violet.
    var oopsInk: Color {
        switch self {
        case .paper: Palette.errorInk
        case .rings: Color(hex: 0xFFE8EE)
        case .lanes, .swoop: Palette.ink
        }
    }

    /// A soft deep-indigo shadow under white text on the violet, so it holds up where a ring
    /// crosses it. None elsewhere.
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
