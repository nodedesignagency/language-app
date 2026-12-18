# Sticker French: sticker sentence builder

A SwiftUI screen for a language-learning app. You read a sentence in English and build it in
French by picking the right word stickers out of a pile and dropping them into a tray. When it
opens, the stickers rain down from above the screen and pile up at the bottom, landing on top of
and beside each other under real physics. Wrong ones spring back to their spot with a one-line
explanation of why they're wrong. The physics is only the falling: once the pile has landed it
stays put, and drag and drop works with springs.

SwiftUI, iOS 17+, no third-party dependencies.

## Run it

From Terminal, with Xcode 16 or later installed, this builds the app and opens it in the
iOS Simulator. The page's patterns are Metal shaders, so Xcode needs its Metal Toolchain;
Xcode 26 doesn't install it by default, and `run.sh` fetches it the first time (once per Mac,
a few minutes; or Xcode → Settings → Components → Metal Toolchain → Get):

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
| Open | Stickers and decorations rain down from above the screen in loose waves, land, tumble and settle into a pile at the bottom of the screen. Stickers can be picked up once the pile has landed |
| Press | The sticker lifts out of the pile: scales to 1.1, straightens to 0°, the shadow deepens, light haptic. Whatever rested on it falls into the gap and the pile settles; you can grab the next sticker while it does. The end under your finger starts to peel up at a corner, showing the white backing |
| Drag | Follows the finger 1:1 and swings a few degrees with horizontal velocity. The first 30 pt of pull peel it further off; it stays peeled while you carry it |
| Over the tray | The tray glows blue and lifts; placed stickers ride along |
| Correct drop | The next word glides straight from the finger into the next blank and settles without a bounce, smoothing flat as it lands; the tray settles and the sentence makes room on the same spring. Success haptic |
| Wrong drop | Shakes (still peeled), the tray flashes red, then the sticker hops off the tray and tumbles back onto the pile, smoothing flat as it falls, error haptic. A decoy shows its "why" line under the tray; a right word too early says what comes first |
| Drop elsewhere | Drops back onto the pile from where you let go, carrying a little of the finger's speed, and smooths flat as it falls. No penalty |
| Tap | Same as dropping on the tray (also the VoiceOver path) |
| Win | The pile breaks up and falls off the bottom of the screen and the sentence wiggles. Then the page turns: the whole exercise (top bar, prompt, tray with its sentence, feedback) slides up off the screen while a café receipt for the sentence rises from below into the middle, as one strip. A round "Parfait !" ink stamp thumps onto it, and Replay and Continue appear at the bottom. Replay turns the page back, then the sentence breaks out of the tray |
| Replay | The sentence is knocked out of the tray and tumbles down, and everything else rains down again on top |

## Structure

```
StickerFrench/
  App/StickerFrenchApp.swift       App entry and demo lesson flow
  Model/
    Lesson.swift                   Lesson struct and sample lessons (data only)
    WordSticker.swift              Sticker, style enum, the fall at the end
    StickerPhysics.swift           The pile's rigid-body world (a Box2D-Lite port) and poses
    StickerShape.swift             Puffy metrics, and where each sticker's vinyl sits in its frame
    StickerPeel.swift              Which corner peels and how far, and the fold line's geometry
    BoardLayout.swift              Seeded styles and tilts, the drop plan, decorations, tray rows
    Decor.swift                    Decoration kinds, and the café stickers (`CafeArt`)
    SeededGenerator.swift          SplitMix64, so every board is reproducible
  ViewModel/LessonViewModel.swift  Placed state, drag state, feedback and the win sequence
  Views/
    LessonView.swift               The screen
    StickerView.swift              Puffy sticker recipe: words, symbols, blob characters
    Baked.swift                    Draws a sticker once into a cached bitmap, so it moves smoothly
    PeelEffect.swift               The peel: the part still stuck, and the flap folded back over it
    StickerLayer.swift             The board: physics poses, gestures, shake, wiggle and the fall
    TrayView.swift                 Tray box, dotted spots, flow layout
    TopBar.swift                   Glass close + title bar, feedback line, buttons
    PromptNote.swift               The prompt on a taped paper slip (or the kept notepad-sheet look)
    DecorLayer.swift               Decoration stickers (they join the pile), paper background
    PageBackdrop.swift             The page: a moving pattern or paper, with each one's colors
    PagePatterns.metal             The patterns' shaders: rings, weave, braid, garden, lanes, swoop
    ParfaitSticker.swift           The win: a café receipt with a "Parfait !" ink stamp
    Shapes.swift                   Sparkle, blob, heart
  Support/                         SF Pro Rounded helpers, palette, page styles, spring constants
```

## Adding a lesson

```swift
static let bakery = Lesson(
    id: "bakery",
    prompt: "Where is the bakery?",
    targets: ["Où", "est", "la boulangerie"],
    meanings: ["where", "is", "the bakery"],
    decoys: [
        Lesson.Decoy(text: "le", reason: "Boulangerie is feminine: la boulangerie."),
        Lesson.Decoy(text: "sont", reason: "Sont is are, for more than one."),
    ],
    solution: "Où est la boulangerie ?",
    seed: 0xB4C3,
    decor: [.baguette, .painAuChocolat, .croissant, .macaron]
)
```

`decor` picks the café stickers that drop in with the words (`CafeArt`).

The seed fixes each sticker's style, tilt, torn edges and position, so the same lesson always
gets the same board. Change the seed to reshuffle it. Targets always get distinct styles, and
every style appears equally often. Every sticker is a single line.

## Design notes

- **One layer for all words.** A sticker never changes parent. Board, finger and slot are just
  positions in one `.lesson` coordinate space, so each move is one continuous spring. Slots
  report their frames from inside the tray's lift transform, and the model applies the same
  lift to placed stickers, so they move with the tray.
- **Physics for the pile, springs for the finger and the tray.** UI springs are in
  `Support/Motion.swift`. The pile is a small rigid-body world (`PhysicsWorld`, a Swift port of
  Box2D-Lite: box collisions, friction, a little bounce, stacking that comes to rest, then
  sleep). Gravity and entry speed are measured off the owner's reference video. It runs for the
  drop and Replay, and whenever the pile changes: a sticker picked up leaves the world, so what
  rested on it falls into the gap (0.3–1.5 s to settle); one let go off the tray, or a wrong
  word after its shake, joins the world where it is and falls back on. Only the rain locks the
  board (`isRaining`); a settling pile stays touchable. The world sleeps when speeds are near
  zero, or when nothing has moved more than a point in a quarter second, so a word creeping
  against its neighbours can't keep it awake.
- **A clock that can't touch a finger.** An invisible `BoardClock` (a `TimelineView` in the
  board's background) ticks the model while the pile moves or falls away, and pauses after.
  The stickers are never inside it: an earlier version had them inside, and starting the clock
  when a sticker was picked up cut the drag off. Now picking one up starts the clock without
  touching the finger.
- **The pile.** Each sticker's physics box is its vinyl, not its frame (`WordSticker.inkRect`
  knows how tall the letters reach), so stickers touch rim to rim. A soft upright spring past
  12° keeps words readable: they lean on each other but settle within about 25°. Pieces drop in
  loose waves, bigger ones first for a flat base, each in a lane clear of the last few. The pile
  sits on the bottom edge of the screen, and swipes from there pick stickers up instead of going
  home. A placed word's gap fills as the pile settles.
- **A tray that gives nothing away.** The sentence is built word after word. Each word still to
  come is a dotted sticker spot, like a sticker album, all the same size, so you can't match
  words by shape. The next spot gently breathes in cobalt. A placed word takes its own width
  and the sentence reflows snugly in the same spring. The model computes the layout
  (`BoardLayout.sentenceRows`) and reserves the tray's tallest possible height up front, so the
  board never shifts mid-game.
- **The peel.** Word stickers are wide and short, so a held sticker peels from the end
  nearest your finger, with a fold line that runs almost top to bottom and leans 8–24° toward
  the corner under it. The flap folds back across the word instead of flipping up off it.
  `PeelEffect` clips the sticker at the fold line, then draws the peeled part mirrored over it
  in one `Canvas`, from the sticker's baked bitmap with plain Core Graphics transforms: the
  sticker's own outline in its white backing, a little darker where it bends and catching the
  light just after, with a crisp contact shadow and a short soft one under it. About a
  seventh of the word lifts (9–24 pt past a 5 pt lead), so even "un" stays readable. The peel
  springs up quickly (`Motion.peel`) and smooths flat a little more slowly, with no bounce
  (`Motion.layDown`), wherever the sticker lands.
- **1:1 drag.** A sticker's position is one point (`center`), whether it's in the pile, under
  the finger or in its slot, so a drop is one spring on a straight path. While dragging it
  sits in a scoped `transaction` that strips animation, so a tray hover spring can never add
  lag to it.
- **Letting go happens once.** SwiftUI reports a finger lifting twice, in no fixed order: the
  gesture's end and its touch state resetting, and the simulator can follow the reset with a
  late move of the same touch. Whichever comes first decides (`letGo`), from where the sticker
  is; the rest of that touch is ignored. Sending the sticker home on the reset made a word
  dropped in the tray dip toward the pile, then swing up and overshoot into its slot.
- **One spring per landing.** The word, the sentence making room and the tray settling all
  move on `Motion.dropIntoSlot`. The tray and the placed words only fall back to
  `Motion.tray` for changes that bring no animation of their own (hover, the red flash).
- **Performance.** Each puffy sticker is a few hundred stamped glyph draws, so it's drawn once
  into a bitmap (`Baked`, cached per sticker) and the bitmap is what moves. Without that, the
  drop ran at a handful of frames a second. Shadows stay live on top of the bitmap, so the lift
  still animates them. `StickerView` is `Equatable` and value-only, so stickers that aren't
  moving skip body updates during a drag. The peel reuses the same bitmap for the part still
  stuck and for the flap, so peeling draws no extra stickers.
- **Reduce Motion.** No drop, fall, shake, wiggle, peel or velocity tilt. The pile is worked out
  instantly and fades in; when it changes, everything snaps to where it would settle. The win
  state fades in.
- **Accessibility.** Each word is a button whose activation drops it on the tray. VoiceOver
  announces correct and wrong drops, and the solution. The tray reports its contents. UI text
  uses Dynamic Type (capped at accessibility2); stickers are fixed size. Touch targets are at
  least 44 pt.

## Look

- **Page:** vibrant, textured and gently moving, drawn the way Dwell's wrap pages draw theirs:
  a glow of color (lighter behind the tray) with a pale, textured pattern flowing over it and a
  fine paper grain over all, a pixel at a time on the GPU (`PagePatterns.metal`, shown by
  `PageBackdrop` in its own 30 fps `TimelineView`, never around the stickers). Still under
  Reduce Motion. Six patterns, after the owner's references:
  - **Rings** (the default): hand-drawn crayon rings on a violet glow, rippling out from behind
    the tray where the words land, a new one every 7 s; ragged, streaky edges like wax on
    paper; one ring in four is a dotted line (like the tray's dotted blanks) whose dots march
    slowly round.
  - **Weave**: crayon threads on a lilac glow, each a broad pale-ice band between thin
    pale-lilac ones with ragged edges, three running down and four across, woven over and
    under like a basket (the sentence gets woven together word by word); they wave gently.
  - **Braid**: two of those threads braiding straight down the page, flowing slowly. (An
    earlier lilac look had dashed lines down them; they read as roads, so they're gone.)
  - **Garden**: riso-printed crayon flowers and leaves round the edges of a deep ink-blue page,
    each printed a little off register over a copy of itself in another ink, with flecks and
    scratches; they turn and sway slowly, and one small flower smiles. The screen goes to the
    dark color scheme here so the status bar turns white; the close button's ✕ goes white too.
    The stickers belong to the print here: their shadows are deep ink (twice as strong) instead
    of warm brown, and they wear a whisper of print grain, baked into their bitmaps. The garden
    only; every other page keeps the stickers exactly as they were.
  - **Lanes**: four pale lanes running round a green page like a transit line with rounded
    bends, a dashed line marching along them the way the words travel. Kept for other screens.
  - **Swoop**: big bands sweeping up from the bottom left on a tangerine glow, sprayed in out
    of grain on one side, crisp with a soft light rim on the other, drifting outward; a dashed
    cream line rides one band in three.
  - **Paper**: the original quiet greige.

  In debug builds, a double tap on an empty part of the page switches between them; the choice
  sticks between runs (rings → weave → braid → garden → lanes → swoop → paper). Text written
  straight on the page (the title, the feedback line) takes its colors from `PageStyle`: white
  with a soft indigo shadow on the violet and the ink blue, ink on the lilac, green and
  tangerine.
- **Type:** SF Pro Rounded everywhere.
- **Accent:** one periwinkle color.
- **Decorations:** café stickers drop into the pile with the words, chosen per lesson
  (`Lesson.decor`): a croissant, a café crème, a sugar cube, a macaron, a baguette and a pain au
  chocolat. They're images (`Decor…` in the asset catalog), generated in Magnific with the word
  stickers as the style reference (pastel face, an outline of the same hue, a thin white rim)
  and cut out along the rim; they replaced the stock star, heart and cup icons and the blob.
  They always lie under the words in the pile, so they never cover one. One also pops in beside
  the feedback line, and two are stuck on the win receipt's corners.
- **Win:** a page of its own, like the lesson-complete screens on Mobbin (Duolingo, Mimo,
  Brilliant, Speak). The page turns to it on `Motion.pageTurn`: the exercise slides up and away
  and the receipt rises from one screen below, the backdrop staying put. A café receipt for the
  sentence you just "ordered", taped to the page like the prompt's slip: pinked paper edges, the French and its English
  on top; then each word with its meaning, dot-leadered like the lines of a bill ("voudrais ····
  would like", from `Lesson.meanings`); then how it went, "Sans faute" or how many mistakes,
  with the English under it. A round riso-pink
  rubber stamp, "Parfait !" with "très bien" running round it and the ink worn through in
  places, thumps onto it as it arrives; two of the lesson's café stickers pop onto its
  top corners, clear of the words.
- **Stickers:** every word is a puffy sticker drawn in one `Canvas`, with pastel letters and a
  saturated outline of the same hue. Around them sit a little depth, a thin white rim that shades
  slightly at the bottom like real vinyl, and three stacked warm shadows (contact, short and
  ambient). Big text inflates more than small text, so short words stay readable.
- **Surfaces:** cards share one `SoftCard`, with a warm-white-to-tint fill, a white inner
  highlight on top, a hairline border that deepens toward the bottom, and layered shadows.
- **Top bar:** a glass close button (real Liquid Glass on iOS 26, a paper-glass stand-in on
  iOS 17–18 or Xcode 16) and the session's name, "Daily practice", centered like a navigation
  title. No progress bar or counter: the tray already shows how far the sentence has got.
- **Prompt:** "Make it in French" and the sentence, centered on a small paper slip tilted a
  touch to the left, held on by a strip of periwinkle washi tape across the middle of its top
  edge (`PromptNote.swift`). The tape is a photo (`WashiTape` in the asset catalog, generated in
  Magnific: torn ends, paper fibers, 108 × 32 pt at @2x and @3x); the slip is drawn, so it grows
  with longer sentences. A second look is kept, not in use: a sheet torn off a spiral notepad
  with keyhole punches and two sheets fanned out behind it. Pass `style: .notepad` to
  `PromptHeader` to bring it back; the "Prompt styles" preview shows both.
- **Tray:** an empty off-white cardstock box seen from above, with a rounded rim and ~15 pt
  walls (`TrayBox` in the asset catalog, generated in Magnific at 370 × 115 pt, @2x and @3x).
  It's nine-sliced, so the corners never stretch on other widths or sentence heights. Hover,
  error and solved wash it in the tint. Each word still to come is a dotted underline on its floor.
- **Feedback:** no instruction line. After each answer, one quiet line under the tray: a café
  sticker pops in with a bouncy spring (a treat for a right word, a different one each time:
  croissant, macaron, pain au chocolat, café crème; for a wrong one a sugar cube that lands
  tipped over). Beside it a
  short bold "Oui !" or "Oups !" in green or red, then the rest ("“Je” fits. 3 to go." or why
  it's wrong) in calm grey ink, like the right/wrong panels in Duolingo, Brilliant and Mimo but
  without a card. It swaps in with a small rise and steps back while you hold a sticker.
