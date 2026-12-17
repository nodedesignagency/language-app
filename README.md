# Sticker French: sticker sentence builder

A SwiftUI screen for a language-learning app. You read a sentence in English and build it in
French by peeling the right word stickers off a scrapbook sheet and dropping them into a tray.
Decoys bounce back with a one-line explanation of why they're wrong.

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
styles.

In the demo app, **Continue** moves to the next sample lesson and the close button restarts the
current one.

## How it plays

| Action | What happens |
| --- | --- |
| Press | The sticker lifts: scales to 1.1, straightens to 0°, the shadow deepens, light haptic |
| Drag | Follows the finger 1:1 and swings a few degrees with horizontal velocity |
| Over the tray | The tray glows blue and lifts; placed stickers ride along |
| Correct drop | Springs into its own slot (any order) with a little overshoot, progress steps up, success haptic |
| Wrong drop | Shakes, tray flashes red, springs back to its spot and tilt, error haptic, the hint shows the decoy's "why" |
| Drop elsewhere | Springs home, no penalty |
| Tap | Same as dropping on the tray (also the VoiceOver path) |
| Win | Decoys fall off one by one under gravity, the sentence wiggles, "Parfait !" slaps on, and the hint turns into Replay and Continue |

## Structure

```
StickerFrench/
  App/StickerFrenchApp.swift       App entry and demo lesson flow
  Model/
    Lesson.swift                   Lesson struct and sample lessons (data only)
    WordSticker.swift              Sticker, style enum, fall physics, line splitting
    BoardLayout.swift              Seeded styles, tilts, scatter layout and decor placement
    Decor.swift                    Non-interactive decoration kinds
    SeededGenerator.swift          SplitMix64, so every board is reproducible
  ViewModel/LessonViewModel.swift  Placed state, drag state, feedback and the win sequence
  Views/
    LessonView.swift               The screen
    StickerView.swift              The six sticker materials (style enum → look)
    StickerLayer.swift             Positions, gestures, shake, wiggle and the gravity fall
    TrayView.swift                 Tray card, dashed slots, flow layout
    TopBar.swift                   Close, progress, counter, prompt header, hint pill, buttons
    DecorLayer.swift               Star, heart, doodles, paper background
    ParfaitSticker.swift           The win collage
    Shapes.swift                   Pixel corners, torn paper, tape, starburst, heart…
  Support/                         Fonts, palette, spring constants
  Resources/Fonts/                 Bundled fonts, registered at launch (no Info.plist edits)
Licenses/                          Font licenses (OFL 1.1, Apache 2.0)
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
every style appears equally often. Phrases of 11 or more characters wrap onto two balanced
lines.

## Design notes

- **One layer for all words.** A sticker never changes parent. Board, finger and slot are just
  positions in one `.lesson` coordinate space, so each move is one continuous spring. Slots
  report their frames from inside the tray's lift transform, and the model applies the same
  lift to placed stickers, so they move with the tray.
- **Springs only.** All constants are in `Support/Motion.swift`. The decoy fall is real
  ballistics (a small hop, then gravity, driven by `TimelineView`) rather than a tween.
- **1:1 drag.** The finger's offset sits in a scoped `transaction` that strips animation while
  dragging, so a tray hover spring can never add lag to it.
- **Performance.** `StickerView` is `Equatable` and value-only, so stickers that aren't moving
  skip body updates during a drag. The only blurs are a few shadows; the win text's die-cut
  outline is flattened with `drawingGroup()`.
- **Reduce Motion.** No fall, shake, wiggle or velocity tilt. Moves become quick,
  critically damped snaps and the win state fades in.
- **Accessibility.** Each word is a button whose activation drops it on the tray. VoiceOver
  announces correct and wrong drops, and the solution. The tray reports its contents. UI text
  uses Dynamic Type (capped at accessibility2); stickers are fixed size. Touch targets are at
  least 44 pt.

## Fonts

Modak (puffy), Silkscreen (pixel), Permanent Marker (handwriting), Archivo Black (chunky),
Bungee (chrome) and Instrument Serif Italic (paper scrap), all from Google Fonts. Licenses are
in `/Licenses`.
