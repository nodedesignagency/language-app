import SwiftUI

/// A decoration sticker: an SF Symbol cut out of vinyl, or the little blob. They drop into the
/// pile with the words (see `StickerLayer`).
struct DecorView: View {
    let kind: DecorKind

    var body: some View {
        switch kind {
        case .symbol(let name, let tint):
            SymbolSticker(symbol: name, tint: tint, size: 28)
        case .blob(let mood, let tint):
            BlobSticker(mood: mood, tint: tint)
        }
    }
}

/// Warm greige paper: a plain, quiet page with the faintest top-to-bottom falloff. No pattern.
struct PaperBackground: View {
    var body: some View {
        LinearGradient(colors: [Palette.page, Palette.pageDeep], startPoint: .top, endPoint: .bottom)
    }
}
