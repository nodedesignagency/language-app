import SwiftUI

/// What the page behind everything looks like, and the colors of the few things written
/// straight onto it (the title and the feedback line). Cards, the tray and the stickers bring
/// their own surfaces, so they look the same on every page.
///
/// - `ripple`: the vibrant page. Wide pixel-stepped ripples in two blues with one tangerine
///   ribbon (`RipplePattern`). The default.
/// - `crayon`: a painted alternative in the same blues, oil pastel and wax crayon.
/// - `paper`: the original quiet greige paper.
///
/// In debug builds a double tap on an empty part of the page switches to the next one. The
/// choice is remembered between runs.
enum PageStyle: String, CaseIterable {
    case ripple, crayon, paper

    var next: PageStyle {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// Text written on the page: the title.
    var ink: Color {
        self == .paper ? Palette.ink : .white
    }

    /// The rest of the feedback line. White on the blues: 4.9:1 on the lightest, 8.3:1 on the
    /// deepest.
    var inkSoft: Color {
        self == .paper ? Palette.inkSoft : .white
    }

    /// "Oui !" on the page. On the blues, a mint pale enough for 4.7:1 where the feedback line
    /// sits; the blob beside it carries the color.
    var yesInk: Color {
        self == .paper ? Palette.successInk : Color(hex: 0xD2FCE6)
    }

    /// "Oups !" on the page. On the blues, a pale pink: 4.5:1 where the feedback line sits.
    var oopsInk: Color {
        self == .paper ? Palette.errorInk : Color(hex: 0xFFE8EE)
    }

    /// A soft deep-indigo shadow under text on the page, so it holds up where it crosses the
    /// ribbon or a busy stretch of crayon. None on paper.
    var textShadow: Color {
        self == .paper ? .clear : Color(hex: 0x16126B, opacity: 0.5)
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
