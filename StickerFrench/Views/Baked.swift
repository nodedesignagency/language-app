import SwiftUI

/// Shows `content` drawn once into a bitmap, at exactly its own size and position.
///
/// A puffy sticker is a few hundred stamped glyph draws plus a few filters. Standing still that
/// costs nothing, but while stickers move (dropping in, being dragged, falling off) SwiftUI
/// redraws every one of them every frame, and a board of them crawls along at a handful of
/// frames a second. A bitmap moves and turns for free.
///
/// Bitmaps are cached by `key`, size and screen scale, so each sticker is drawn once per run.
/// Until its bitmap exists (its first frame), the live drawing shows; the two look the same.
/// Shadows belong outside: apply them to the `Baked` view so they stay live and can animate.
struct Baked<Content: View>: View {
    /// Everything that changes how `content` looks.
    let key: String
    let content: Content

    @Environment(\.displayScale) private var displayScale
    @State private var size: CGSize = .zero
    /// The last bitmap this view rendered, and the cache key it was rendered for.
    @State private var baked: (key: String, image: CGImage)?

    var body: some View {
        let cacheKey = BakeCache.key(key, size: size, scale: displayScale)
        let image = baked?.key == cacheKey ? baked?.image : BakeCache.image(for: cacheKey)

        Group {
            if let image {
                // Same size as the live drawing, which is no longer drawn at all.
                Color.clear
                    .frame(width: size.width, height: size.height)
                    .overlay(alignment: .topLeading) {
                        Image(decorative: image, scale: displayScale)
                    }
            } else {
                content
            }
        }
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            size = newSize
        }
        .task(id: cacheKey) { @MainActor in
            guard size.width >= 1, size.height >= 1 else { return }
            if let image = BakeCache.render(content, size: size, scale: displayScale, key: cacheKey) {
                baked = (cacheKey, image)
            }
        }
    }
}

/// The bitmaps behind `Baked`, shared across the app so a sticker is only ever drawn once.
@MainActor
enum BakeCache {
    private static var images: [String: CGImage] = [:]

    static func key(_ key: String, size: CGSize, scale: CGFloat) -> String {
        let width = Int((size.width * scale).rounded())
        let height = Int((size.height * scale).rounded())
        return "\(key)|\(width)x\(height)@\(scale)"
    }

    static func image(for key: String) -> CGImage? {
        images[key]
    }

    static func render(_ content: some View, size: CGSize, scale: CGFloat, key: String) -> CGImage? {
        if let cached = images[key] { return cached }
        let renderer = ImageRenderer(content: content.frame(width: size.width, height: size.height))
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(size)
        guard let image = renderer.cgImage else { return nil }
        images[key] = image
        return image
    }
}
