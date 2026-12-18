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
        // The key, the bitmap and its frame all come from this one measured size. Until the
        // live drawing has been measured there is no bitmap to show: a 0×0 frame never measures
        // again, and its bitmap would hang off the frame's middle at whatever size it was baked.
        let measured = size
        let scale = displayScale
        let isMeasured = measured.width >= 1 && measured.height >= 1
        let cacheKey = BakeCache.key(key, size: measured, scale: scale)
        let image = isMeasured ? (baked?.key == cacheKey ? baked?.image : BakeCache.image(for: cacheKey)) : nil

        Group {
            if let image {
                // Same size as the live drawing, which is no longer drawn at all.
                Color.clear
                    .frame(width: measured.width, height: measured.height)
                    .overlay(alignment: .topLeading) {
                        Image(decorative: image, scale: scale)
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
            // Bake at the size this key was made from, never `size` as it is by the time the task
            // runs: the first task (keyed 0×0) used to run after the measurement and file a full
            // bitmap under the 0×0 key. The next view of the same art then showed that bitmap in a
            // 0×0 frame, corner-first from its middle: the café stickers beside the feedback line,
            // and any art shown again later, sat off their spot and at the wrong size.
            guard isMeasured, !Task.isCancelled else { return }
            if let image = BakeCache.render(content, size: measured, scale: scale, key: cacheKey) {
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

    /// `key` must come from `size` (see `key(_:size:scale:)`), so a bitmap is only ever found under
    /// the size it was drawn at.
    static func render(_ content: some View, size: CGSize, scale: CGFloat, key: String) -> CGImage? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        if let cached = images[key] { return cached }
        let renderer = ImageRenderer(content: content.frame(width: size.width, height: size.height))
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(size)
        guard let image = renderer.cgImage else { return nil }
        images[key] = image
        return image
    }
}
