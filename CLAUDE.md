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
  - a plain warm page with no background patterns;
  - one accent color;
  - generous but not empty spacing.
- **No "AI look".** Avoid generic gray blurs, random decorative patterns and heavy embossing.
  Shadows are layered and warm (contact + short + ambient). Surfaces have small real details:
  an inner highlight and a border that deepens toward the bottom.
- **Stickers:** puffy letters, an outline of the same hue, a thin white rim, always one line.
- **Tray:** the sentence is built word after word. Words still to come are identical
  placeholders that never hint at which word goes where.
- **Motion:** springs only. Respect Reduce Motion.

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
