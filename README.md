# Sticker French: sticker sentence builder

A SwiftUI screen for a language-learning app. You read a sentence in English and build it in
French by peeling the right word stickers off a scrapbook sheet and dropping them into a tray.
The stickers drop onto the sheet from above the screen when it opens. Decoys bounce back with
a one-line explanation of why they're wrong.

SwiftUI, iOS 17+, no third-party dependencies.

## Run it

From Terminal, with Xcode 16 or later installed, this builds the app and opens it in the
iOS Simulator:

```bash
git clone https://github.com/nodedesignagency/language-app.git ~/language-app && cd ~/language-app && ./scripts/run.sh
```

After that, to get the latest changes and run again:

```bash
cd ~/language-app && git pull && ./scripts/run.sh
```

`run.sh` uses an iPhone simulator that's already booted, otherwise the newest "iPhone NN Pro".
To choose one, pass its name: `./scripts/run.sh "iPhone 16"`. You can also open
`StickerFrench.xcodeproj` in Xcode and press Run.

Previews live in `StickerFrench/Previews/LessonPreviews.swift`: **Start**, **Mid-drag**, **Solved**
(plus a second lesson). `StickerView.swift` has an **All materials** preview of the six sticker
styles, and `PeelEffect.swift` a **Peel** preview of a sticker peeling.

In the demo app, **Continue** moves to the next sample lesson and the close button restarts the
current one.

## How it plays

| Action | What happens |
| --- | --- |
| Open | Stickers and decorations drop in from above the screen one after another, lowest spots first, fall under gravity and land on their spots with a small hop while their tilt settles. They can be picked up once they're still |
| Press | The sticker lifts: scales to 1.1, straightens to 0°, the shadow deepens, light haptic. The end under your finger starts to peel up at a corner, showing the white backing |
| Drag | Follows the finger 1:1 and swings a few degrees with horizontal velocity. The first 30 pt of pull peel it further off the sheet; it stays peeled while you carry it |
| Over the tray | The tray glows blue and lifts; placed stickers ride along |
| Correct drop | The next word in the sentence springs into the next blank with a little overshoot and smooths flat as it lands, the progress bar steps up, success haptic |
| Wrong drop | Shakes, the tray flashes red, the sticker springs back to its spot, error haptic. A decoy shows its "why" line; a right word too early says what comes first |
| Drop elsewhere | Springs home and smooths flat, no penalty |
| Tap | Same as dropping on the tray (also the VoiceOver path) |
| Win | Decoys fall off one by one under gravity, the sentence wiggles, "Parfait !" slaps on, and the hint turns into Replay and Continue |
| Replay | Placed words spring home and the decoys drop back in from above |

## Structure

```
StickerFrench/
  App/StickerFrenchApp.swift       App entry and demo lesson flow
  Model/
    Lesson.swift                   Lesson struct and sample lessons (data only)
    WordSticker.swift              Sticker, style enum, the drop-in and the fall, line splitting
    StickerPeel.swift              Which corner peels and how far, and the fold line's geometry
    BoardLayout.swift              Seeded styles, tilts, scatter layout, drop order, decor placement
    Decor.swift                    Non-interactive decoration kinds
    SeededGenerator.swift          SplitMix64, so every board is reproducible
  ViewModel/LessonViewModel.swift  Placed state, drag state, feedback and the win sequence
  Views/
    LessonView.swift               The screen
    StickerView.swift              Puffy sticker recipe: words, symbols, blob characters
    Baked.swift                    Draws a sticker once into a cached bitmap, so it moves smoothly
    PeelEffect.swift               The peel: the part still stuck, and the flap folded back over it
    StickerLayer.swift             Positions, gestures, shake, wiggle, the drop-in and the gravity fall
    TrayView.swift                 Tray box, dotted spots, flow layout
    TopBar.swift                   Close, progress, counter, prompt header, hint line, buttons
    DecorLayer.swift               Decoration stickers (they drop in too), paper background
    ParfaitSticker.swift           The win collage
    Shapes.swift                   Sparkle, blob, heart
  Support/                         SF Pro Rounded helpers, palette, spring constants
```

## Adding a lesson

```swift
static let bakery = Lesson(
    id: "bakery",
    prompt: "Where is the bakery?",
    targets: ["Où", "est", "la boulangerie"],
    decoys: [
        Lesson.Decoy(text: "le", reason: "Boulangerie is feminine: la boulangerie."),
        Lesson.Decoy(text: "sont", reason: "Sont is are, for more than one."),
    ],
    solution: "Où est la boulangerie ?",
    seed: 0xB4C3
)
```

The seed fixes each sticker's style, tilt, torn edges and position, so the same lesson always
gets the same board. Change the seed to reshuffle it. Targets always get distinct styles, and
every style appears equally often. Every sticker is a single line.

## Design notes

- **One layer for all words.** A sticker never changes parent. Board, finger and slot are just
  positions in one `.lesson` coordinate space, so each move is one continuous spring. Slots
  report their frames from inside the tray's lift transform, and the model applies the same
  lift to placed stickers, so they move with the tray.
- **Springs, plus gravity for falls.** UI springs are in `Support/Motion.swift`. Things that
  fall are real ballistics driven by `TimelineView` rather than tweens: the entrance drop
  (`DropIn`, gravity and entry speed measured off a reference video, then a small hop and a
  damped-spring tilt settle) and the decoys falling off at the end (`FallParams`).
- **The drop.** Each sticker falls straight down onto its own spot in the scatter, so the
  board ends up exactly as laid out. Lowest spots drop first, so a falling sticker never
  crosses one that has landed, and later stickers stack on top. They arrive in loose waves:
  sometimes two together, then a beat. The whole entrance takes under two seconds.
- **A tray that gives nothing away.** The sentence is built word after word. Each word still to
  come is a dotted sticker spot, like a sticker album, all the same size, so you can't match
  words by shape. The next spot gently breathes in cobalt. A placed word takes its own width
  and the sentence reflows snugly in the same spring. The model computes the layout
  (`BoardLayout.sentenceRows`) and reserves the tray's tallest possible height up front, so the
  board never shifts mid-game.
- **The peel.** Word stickers are wide and short, so a held sticker peels from the end
  nearest your finger, with a fold line that runs almost top to bottom and leans 8–24° toward
  the corner under it. The flap folds back across the word instead of flipping up off it.
  `PeelEffect` clips the sticker at the fold line, then draws the peeled part mirrored over it:
  the sticker's own outline in its white backing, a little darker where it bends and catching
  the light just after, with a crisp contact shadow and a short soft one under it. About a
  seventh of the word lifts (9–24 pt past a 5 pt lead), so even "un" stays readable. The peel
  springs up quickly (`Motion.peel`) and smooths flat a little more slowly, with no bounce
  (`Motion.layDown`), wherever the sticker lands.
- **Ghosts on the sheet.** A peeled-off sticker leaves a dotted ghost where it lived, as
  Duolingo does in its word bank, so you can see where it came from and where a wrong one
  goes back.
- **1:1 drag.** The finger's offset sits in a scoped `transaction` that strips animation while
  dragging, so a tray hover spring can never add lag to it.
- **Performance.** Each puffy sticker is a few hundred stamped glyph draws, so it's drawn once
  into a bitmap (`Baked`, cached per sticker) and the bitmap is what moves. Without that, the
  drop ran at a handful of frames a second. Shadows stay live on top of the bitmap, so the lift
  still animates them. `StickerView` is `Equatable` and value-only, so stickers that aren't
  moving skip body updates during a drag. The peel reuses the same bitmap for the part still
  stuck and for the flap, so peeling draws no extra stickers.
- **Reduce Motion.** No drop, fall, shake, wiggle, peel or velocity tilt. Moves become quick,
  critically damped snaps and the win state fades in.
- **Accessibility.** Each word is a button whose activation drops it on the tray. VoiceOver
  announces correct and wrong drops, and the solution. The tray reports its contents. UI text
  uses Dynamic Type (capped at accessibility2); stickers are fixed size. Touch targets are at
  least 44 pt.

## Look

- **Page:** warm greige paper with no pattern.
- **Type:** SF Pro Rounded everywhere.
- **Accent:** one periwinkle color.
- **Stickers:** every word is a puffy sticker drawn in one `Canvas`, with pastel letters and a
  saturated outline of the same hue. Around them sit a little depth, a thin white rim that shades
  slightly at the bottom like real vinyl, and three stacked warm shadows (contact, short and
  ambient). Big text inflates more than small text, so short words stay readable.
- **Surfaces:** cards share one `SoftCard`, with a warm-white-to-tint fill, a white inner
  highlight on top, a hairline border that deepens toward the bottom, and layered shadows.
- **Tray:** an empty off-white cardstock box seen from above, with a rounded rim and ~15 pt
  walls (`TrayBox` in the asset catalog, generated in Magnific at 370 × 115 pt, @2x and @3x).
  It's nine-sliced, so the corners never stretch on other widths or sentence heights. Hover,
  error and solved wash it in the tint. Each word still to come is a dotted underline on its floor.
- **Hint:** one quiet centered line under the board, a hand icon and "Press, drag and drop the
  right stickers", in the style of the mood app's "Swipe to select mood". Answers swap in with a
  small rise, tinted green or red, and the line steps back while you hold a sticker.
