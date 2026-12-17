import SwiftUI

/// A decoration sticker: a café sticker (the board's own), or an SF Symbol cut out of vinyl or
/// the little blob. They drop into the pile with the words (see `StickerLayer`).
struct DecorView: View {
    let kind: DecorKind

    var body: some View {
        switch kind {
        case .symbol(let name, let tint):
            SymbolSticker(symbol: name, tint: tint, size: 28)
        case .blob(let mood, let tint):
            BlobSticker(mood: mood, tint: tint)
        case .art(let art):
            ArtSticker(art: art)
        }
    }
}

/// Warm greige paper: a plain, quiet page with the faintest top-to-bottom falloff. No pattern.
/// A café sticker (`CafeArt`): its die-cut art with the stickers' shadow. On the garden page
/// it wears the print grain like the words, laid over the art once into a bitmap (`Baked`), so
/// it still moves smoothly; elsewhere it's simply the image.
struct ArtSticker: View {
    let art: CafeArt

    @Environment(\.pageStyle) private var page

    var body: some View {
        Group {
            if page.grainsStickers {
                Baked(key: "art|\(art.rawValue)|grain", content: GrainedArt(art: art))
            } else {
                Image(art.assetName)
                    .resizable()
                    .scaledToFit()
            }
        }
        .stickerShadow()
        .accessibilityHidden(true)
    }
}

/// The art with the print grain over it, for `Baked` to draw once.
private struct GrainedArt: View {
    let art: CafeArt

    var body: some View {
        Canvas { context, size in
            context.draw(Image(art.assetName), in: CGRect(origin: .zero, size: size))
            StickerGrain.lay(over: context, size: size)
        }
    }
}

struct PaperBackground: View {
    var body: some View {
        LinearGradient(colors: [Palette.page, Palette.pageDeep], startPoint: .top, endPoint: .bottom)
    }
}
