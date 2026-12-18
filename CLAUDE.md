# Sticker French: working notes

## Design rules (from the product owner)

- **SF Pro Rounded only.** Every piece of text, including stickers, headings, labels, buttons,
  counters and hints, uses SF Pro Rounded (`Font.rounded` / `Font.roundedFixed` in
  `Support/Typography.swift`). No serif, no monospace, no bundled fonts.
- **References are inspiration, not specs.** When the owner shares screenshots (apps, Dribbble,
  Mobbin), take the feeling and the details they point at (cleanliness, spacing, surface
  treatment, puffiness). Don't copy their fonts, label casing, layouts or copy literally. Check
  Mobbin for patterns too.
- **Premium but playful.** The stickers are the hero. Keep everything around them quiet:
  - one accent color;
  - generous but not empty spacing.
- **The page is vibrant now (owner's request).** A glow of color with a pale, textured pattern
  moving over it, drawn by Metal shaders (`PagePatterns.metal` + `PageBackdrop`) the way Dwell's
  wrap pages do theirs (`nodedesignagency/dwell`: `SwirlStripesLive`, `SteppedWavesLive`).
  Default `PageStyle.rings` (crayon rings on violet); `weave` and `braid` (crayon threads in
  image-1 lilac and ice, woven or braided), `garden` (riso flowers on ink blue, dark color
  scheme), `lanes` (green, keep it: the owner may use it elsewhere) and `swoop` (tangerine) are
  options, and the old plain paper; a double tap on an empty part of the page switches in debug
  builds. The owner rejected a pixel-stepped look as cheap: keep edges smooth and the texture
  analog (crayon, grain, spray). Nothing that reads as a road (dashed lines down a band,
  overpass crossings): the owner said roads make no sense here; threads, weaving and braids do.
  Text written straight on the page must use the `@Environment(\.pageStyle)` colors (`page.ink`,
  `page.inkSoft`, ...), never `Palette.ink` directly: white on violet and ink blue, ink on
  lilac, green and tangerine. Cards, the tray and stickers keep their own surfaces.
- **Shaders:** write them in a plain subset (float math, single `.x` or `.r` members, no
  swizzles, no half literals), so they also compile as C++ for preview renders on Linux. Pass
  colors opaque with a separate strength. Never put the stickers inside the backdrop's
  `TimelineView`. Building them needs Xcode's Metal Toolchain, which Xcode 26 doesn't install
  by default: `run.sh` fetches it when it's missing.
- **No "AI look".** Avoid generic gray blurs, random decorative patterns and heavy embossing.
  Shadows are layered and warm (contact + short + ambient). Surfaces have small real details:
  an inner highlight and a border that deepens toward the bottom.
- **Stickers:** puffy letters, an outline of the same hue, a thin white rim, always one line.
- **Tray:** the sentence is built word after word. Words still to come are identical
  placeholders that never hint at which word goes where.
- **Motion:** springs for UI. The board is a physics pile: stickers rain down and pile up at the
  bottom like the owner's reference video (`PhysicsWorld`). The owner wants the pile live: take a
  sticker out and what rested on it falls into the gap; let one go off the tray (or a wrong one
  after its shake) and it falls back onto the pile from there. The drag itself stays the finger
  and springs, and must never be slowed or cut off by the pile: only the rain (`isRaining`)
  locks pickups, and a settling pile stays touchable. Respect Reduce Motion (the pile snaps).
- **Drop = one decision, one spring.** Letting go is decided once, by whichever of `dragEnded`
  and `touchEnded` (the touch state reset) comes first; late events from the same touch are
  ignored. Never send a sticker home from the reset alone: on the owner's simulator it arrives
  before the gesture's end, and the word dipped toward the pile before swinging into its slot.
  A sticker's position is one value (`center`), and a landing moves word, sentence and tray on
  `Motion.dropIntoSlot`, which doesn't bounce (the owner found the overshoot too bouncy).
- **Never put stickers inside a `TimelineView`.** The board's clock is a separate invisible view.
  When stickers sat inside it, starting the clock on pickup cut every drag off.
- **No instruction hint.** The owner asked to hide "Press, drag and drop". Feedback after an
  answer sits under the tray; Replay and Continue sit at the bottom once solved.
- **Success is a page of its own (owner's request).** Never show the receipt under the tray.
  Solved, the page turns: the whole exercise (top bar, prompt, tray and its placed words,
  feedback) slides up off the screen while the receipt rises from one screen below into the
  middle, one strip on `Motion.pageTurn` (`PageAway`, `PageIn`); the backdrop stays. The page
  moves by a visual offset, so the model holds the tray and board frames meanwhile
  (`holdsGeometry`). Replay turns the page back first, then the sentence breaks out of the tray.
- **Smoothness:** stickers are drawn once into bitmaps (`Baked`). Never draw puffy stickers live
  in anything that moves every frame: that ran at 4–10 fps. A bitmap is cached under the size it
  was drawn at, and only looked up once the view has been measured: a full-size bitmap filed
  under the unmeasured 0×0 key made later copies of the same art (the café sticker by the
  feedback line) hang corner-first off the middle of their spot, at the wrong size.
- **Change only what's asked.** When the owner asks for an animation, animate the existing
  layout and stickers. Don't redesign the board, the sticker look or the layout along the way.

## Branch: main only

All work happens on `main`, in every chat. Commit and push straight to `main`; never create
or push other branches, whatever a session's default says. The owner's Mac stays on `main`, so
a plain `git pull` always gets the latest.

## After every push

Always end the message with the one-line command to pull and run in the simulator:

```bash
cd ~/language-app && git pull && ./scripts/run.sh
```

## Verifying

There's no Xcode in the cloud container. Before pushing:
- run `swiftc -parse` on every Swift file;
- type-check and exercise `Model/` and `ViewModel/` on Linux with a small stand-in for the few
  SwiftUI APIs they use, plus a scripted play-through.

Views can only be checked by the owner's simulator run, so say clearly what hasn't been seen yet.

The container has no Swift toolchain: download the Linux tarball from swift.org (6.1 works) into
`/opt/swift`. Corelibs Foundation's `CGPoint` isn't `Hashable` (Apple's is), so the stand-in
module needs that conformance. If you render frames on Linux to check timing, they're crude
boxes, not the real stickers: don't show them to the owner as if they were the app.
