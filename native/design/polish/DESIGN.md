# Midnight Brass: the Ledger design system

This is the shared design system for the polish pass. Every stage specification in `spec/` refers to the names in this file. Plan of record: `PLAN.md` (same folder). Chosen look: `board/world-brass.html` for the colours and `mockups/merged.png` for Home, the chat and the menus; the bank card follows the gold card in `mockups/refs/`.

How to read this file

- Every name marked NEW does not exist in the code yet. Create it exactly as spelled.
- Every other Swift name exists today in `native/App/Ledger` and was checked against the source.
- All paths are relative to `native/App/Ledger` unless they start with `native/`.
- All sizes are in points. All colours are sRGB hex. `@N%` after a hex is the opacity.
- Springs are written `spring(response / dampingFraction)`, which is `.spring(response:dampingFraction:)` in SwiftUI.
- All new types carry the prefix `MB`. All new view modifiers start with `mb`. All tokens live in the namespace `enum MB`. Nothing new uses an unprefixed name, so old and new can sit side by side during migration.
- Minimum system: iOS 18.0 (decision 0.1). No `if #available` checks for iOS 17. The one place that checks for iOS 26 is `Design/Surfaces/MBGlass.swift` (1.3).

Contents: 1 Principles (1.3 liquid glass on black), 2 Colour, 3 Type, 4 Space, radii, strokes, elevation, 5 Surfaces (5.8 the bank card), 6 Components (6.15 the bank card, 6.16 one chat system), 7 Motion, 8 Haptics, 9 Sound, 10 Events (10.5 conversations), 11 Paintings, 12 Icons, 13 Accessibility, 14 Performance, 15 Code layout and the deletion list, 16 Resolutions and the register of extra names.

This file describes the finished design, once. A type that an older build has and this file replaces is named in the "Replaces" line of its component and in the deletion list (15.3), and is removed in the package that migrates its last call site.

---

## 1. Principles

### 1.1 Eleven rules that make a screen Midnight Brass

1. The ground is `MB.ground` (#0B0D12, a dark navy-black) with two warm glows and gold specks (5.1). Home and company screens carry a heavily darkened picture field (5.1), so the floating glass layer has something to bend.
2. Content is a grid of flat tonal cards of different sizes (radius 18), not a list of rows. A list is used only for history and ledgers (statements, Inbox history, rankings). A card holds at most 5 elements; a screen section holds at most 4 cards; at least 28 percent of every screen is empty ground.
3. A card is flat (1.3): white at 7 percent over the ground, a 1 pt hairline at white 8 percent, no blur, no shadow, no gradient, no inner glow, no bevel. Glass is the floating layer only: bars, chips, sheets, toasts and the glass layer of a button.
4. Brass is the one vivid accent. It marks exactly three things: the main action on the screen, the selected state, and the player's own money and identity. It is never a section-label colour.
5. Colour carries meaning and nothing else: green is gain, soft red is loss, amber is caution, blue is information, red and gold together are an alarm, rarity colours are rarity.
6. Money is the largest thing on the screen: Light weight at 24 pt and above, monospaced digits, the currency sign small and raised. A figure that changes rolls to its new value (7.6).
7. Gold is one flat colour, `MB.brass` (#D6B889), used as an outline, a line, text, an icon, a tint of at most 18 percent, a mark of 12 pt or less (a dot, the chart end dot), or the coin (`MBCoin`, a picture of gold). No button, chip, seal, bar or card has a solid gold fill. The one gold gradient in the game is the bank card (5.8), once per screen.
8. Every change the player causes answers with the three channels together: motion from 7, a haptic from 8, a sound from 9, all named in this file.
9. Things arrive and leave. Every container has an entrance and a mirrored exit (7.3). A screen opened from a card grows from that card (7.4).
10. Something small is alive when nothing is happening (7.8): the main action's outline breathes, the chart end-dot pulses, the bank card face and rarity frames carry a slow sheen. It all stops in Low Power Mode, with Reduce Motion, and off screen.
11. Glow is kept for one thing per screen (1.3). Numerals are large against their neighbours and space is generous: `displayFigure` is 40 pt, `heroFigure` 30 pt, a card's padding is `MB.Space.l` (16), the gap between cards `MB.Space.gutter` (12) and between sections `MB.Space.xl` (32).

### 1.2 Five things that are forbidden

1. No live blur and no materials outside the glass recipe: `.ultraThinMaterial`, `.regularMaterial` and `.blur(radius:)` on anything larger than 64 x 64 pt are not used. `glassEffect` and `GlassEffectContainer` are used only inside `Design/Surfaces/` and `Design/Components/` (cards, bars, chips, sheets on iOS 26 and later), always through `mbGlass` (1.3), with the flat translucent fill below iOS 26.
2. No stock iOS controls showing through: `Toggle`, `Picker`, `Menu`, `Stepper`, `Slider`, `ProgressView`, `List` swipe actions, `.sheet`, `confirmationDialog`, `PasteButton`. Use the components in section 6.
3. No one-off values: no `Font.system(size:)`, no `Color(hex:)`, `Color(red:` or `Color.white/black` outside `Design/Tokens`, no raw `cornerRadius:` number, no raw `.padding(` number outside the `MB.Space` scale. The CI guard (decision 10.3) fails the build on these.
4. No uppercase tracked gold labels over blocks. `MBTextRole.overline` is allowed only inside `MBTag`, `MBSeal`, the picture-band kind line of `MBPictureBand`, the label above a moment figure, the channel pill of `MBChatThread`, the holder and expiry captions of `MBBankCard`, and the title, labels and progress labels of `MBWelcomeBack`.
5. No solid gold fill and no gold gradient outside `MBBankCard`; no overshoot or bounce except on real rewards (`MBMotion.reward`), no tilt or parallax driven by device motion, no flying coins, receipts or ink (decision 2.4), no engine call inside a view `body` (decision 3.1).

---

### 1.3 Surface treatment: liquid glass on black

Visual reference: `mockups/merged.png` (Home, chat, menu) and `mockups/home-liquid.png`. Midnight Brass keeps its colours and layouts; the surface treatment is Liquid: glass floats above flat content. Rules:

1. Glass is the floating layer. The tab bar, the toast, the header's gold balance pill, round buttons, small status chips and pills, the glass layer of every outline button (6.3), sheets, the morning card, receipts, and the cards of a moment or alarm are translucent glass. `Design/Surfaces/MBGlass.swift` (NEW) is the only file with `if #available(iOS 26, *)`. It exposes `func mbGlass<S: Shape>(_ shape: S, tint: Color? = nil, strong: Bool = false) -> some View`:
   - iOS 26 and later: `.glassEffect(.regular.tint(tint), in: shape)` (no tint when `tint` is nil). Glass views that sit next to each other are wrapped by their parent in one `GlassEffectContainer(spacing: MB.Space.gutter)`: `MBTabBar`, the two buttons of a footer, a row of chips.
   - The launch argument `-ui-flat-glass` forces the branch below iOS 26 on any system (the only way CI, which runs iOS 27, shows the fallback).
   - Below iOS 26: the flat translucent fill `MB.glassFill` (`strong: true`: `MB.glassFillStrong`; floating chrome: `MB.chromeTop`), with no blur and no material.
   - In both: the edge `MB.cardEdge` 1 pt (`strokeBorder`) and the lift of 4.4. `tint` is `MB.brass` @10% (`MB.buttonTint`, the glass layer of a main action), `MB.gain` @8%, `MB.loss` @8%, or an app or room accent @14%.
2. Content is flat. Net worth, rows, company cards, decision cards, reward cards, tiles, chat bubbles and every list sit on the ground as type or as the flat tonal card (`mbCard`, `mbWell`, `MBCardGrid`): `MB.cardFill` (white @7%) with the 1 pt `MB.cardHair`. Content never uses `mbGlass`.
3. Glass needs something behind it. Home and every company screen carry the darkened picture field of 5.1; every other screen has the phase glows. Content fades out under the floating bars (a scroll-edge fade of 16 pt) instead of a hard divider.
4. Gold is flat. `MB.brass` marks accents, outlines, the selected state, the main action's outline and text, and the chart line. There is no gold gradient, bevel, inner glow or brushed line, except on `MBBankCard` (5.8), once per screen, and the moving sheen (motion only). The tokens `MB.lit1` to `MB.lit4`, `MB.feat1` to `MB.feat4`, `MB.thumbTop` and `MB.thumbBottom` equal the one flat value (2.4).
5. Glow on one thing per screen. `MB.glowHot` (and, on a moment or alarm only, `MB.glowEdge`) is the only glow. The owner of the glow by screen: Home and every chart screen, the chart's end dot; a company page, the status light of the trade hero; a moment, the gold edge of its card; an alarm, the alarm edge; the box stage, the burst; the launch screen, the mark; any other screen, the first element in reading order that a step marks with `MB.glowHot`. A second mark on the same screen draws no shadow. Buttons never carry a shadow glow (the main action's outline breathes, 7.8). The tokens `MB.glowChip`, `MB.glowSelected`, `MB.glowFeature`, `MB.glowWide`, `MB.glowGain`, `MB.glowLoss` draw no glow (2.4).
6. Concentric shapes. An inner radius is its outer radius minus the padding between them. Chips, pills, buttons, bars and tab bar are capsules; cards are radius 18.
7. Numerals and space. A hero figure is `heroFigure` (30 pt, Light) with the small raised sign; `displayFigure` (40 pt) is for moments and alarms. Card padding is `MB.Space.l` (16); screen margin is `MB.Space.page` (20); cards are `MB.Space.gutter` (12) apart; sections `MB.Space.xl` (32). A card holds one idea and at most 5 elements; a section at most 4 cards.
8. Where glass is not used: the screen ground, picture bands, every card, the stage of a moment or alarm (`MB.groundDeep`), skeleton cards (they use the opaque `MB.cardBottom`), and any view that is the source or destination of a zoom (it uses the opaque `MB.cardBottom` for the 40% of the zoom in which the source colour holds, 7.4).

---

## 2. Colour

All tokens are `static let` on `enum MB` (NEW, file `Design/Tokens/MBColor.swift`). `Color(hex:opacity:)` moves from `Design/Theme.swift` into that file unchanged.

### 2.1 Ground and card fills

| Token | Value | Role | Used in |
|---|---|---|---|
| `MB.ground` | #0B0D12 | Screen ground: a dark navy-black | `MBGround`, tab bar ring around badges |
| `MB.groundDeep` | #080A0E | Stage ground | `MBMomentStage`, `MBAlarmCard` stage, box opening, launch |
| `MB.groundGlow` | #D6B889 | Colour of the ground glow; opacity from the day phase (2.9) | `MBGround` |
| `MB.cardTop` | #181A1F | Opaque equivalent of the flat card (the ground with `MB.cardFill` over it). Equal to `MB.cardBottom`: nothing draws a gradient from it | `MBSkeletonCard`, zoom sources, the opaque base under a sheet |
| `MB.cardBottom` | #181A1F | Opaque card colour (see `cardTop`) | same |
| `MB.cardGlow` | #D6B889 @0% | Draws nothing: cards have no inner glow. The name stays so gradient code that lists it resolves | none |
| `MB.cardFill` | #FFFFFF @7% | NEW. The flat tonal fill of every card and tile, drawn over the ground | `mbCard`, `MBChatBubble`, `MBChatOfferCard` |
| `MB.cardHair` | #FFFFFF @8% | NEW. The 1 pt edge of a flat card | `mbCard` |
| `MB.cardTopLight` | #FFFFFF @14% | The 1 pt inset highlight on the top-left of a chip, the tab bar and a round button (never on a card) | `MBChip`, `MBTabBar`, `MBRoundButton` |
| `MB.well` | #FFFFFF @4% | Inset well fill | `mbWell`, `MBSegmented` track, `MBBarSlots` empty slot, `MBRoundButton` fallback |
| `MB.glassFill` | #FFFFFF @8% | NEW. The flat translucent fill of every glass surface below iOS 26, and the base tint above it | `mbGlass` |
| `MB.glassFillStrong` | #28241F @38% | NEW. Same for sheets and the morning card | `MBSheet`, `MBMorningCard` |
| `MB.chromeTop` | #1E1A16 @80% | Flat fill of floating chrome below iOS 26 (needs more opacity than a card because it floats over moving content). Equal to `chromeBottom` | `MBTabBar`, `MBHeader` bar, `MBToast` |
| `MB.chromeBottom` | #1E1A16 @80% | Same | same |
| `MB.pillTop` | #FFFFFF @8% | A glass pill (`MB.glassFill`). Equal to `pillBottom` | gold balance pill, `MBChip` |
| `MB.pillBottom` | #FFFFFF @8% | Same | same |
| `MB.onGoldTop` | #221C13 | Dark disc inside the Next day dial and the arrow circle of a main action. Equal to `onGoldBottom` | `MBPrimaryButtonStyle` dial and arrow, `MBBankCard` chip well |
| `MB.onGoldBottom` | #221C13 | Same | same |
| `MB.glassTop` | #0C0E13 @90% | Black glass of a moment or alarm card: flat fill below iOS 26, tint above. Equal to `glassMid` and `glassBottom` | `mbGlassCard` |
| `MB.glassMid` | #0C0E13 @90% | Same | same |
| `MB.glassBottom` | #0C0E13 @90% | Same | same |
| `MB.pictureShade` | #110F0D @55% | Bottom of the shade over a picture band | `MBPictureBand` |
| `MB.statusPillFill` | #0E0C0A @78% | Status pill over a picture (opaque enough to need no blur) | `MBStatusPill` |
| `MB.scrim` | #000000 @60% | Dim behind a sheet, a moment, an alarm | `MBSheet`, `MBMomentStage` |
| `MB.scrimNight` | #05060A @45% | Night dim over the Home grid while the day turns | 7.7 |

### 2.2 Hairlines and edges

| Token | Value | Role |
|---|---|---|
| `MB.hair` | #F6EAD4 @10% | Default 1 pt hairline: dividers, well edges, segmented track edge |
| `MB.hairFaint` | #F6EAD4 @9% | Edge of empty bar slots and inner wells |
| `MB.hairStrong` | #F6EAD4 @14% | Edge of round icon buttons and status pills |
| `MB.gridLine` | #F6EAD4 @8.5% | Chart grid, dashed 2 on 4 off |
| `MB.edgeHi` | #FFFFFF @22% | Glass edge gradient, stop 0 (top-left) |
| `MB.edgeMid` | #FFFFFF @4% | Glass edge gradient, stop 0.38 |
| `MB.edgeMid2` | #FFFFFF @4% | Glass edge gradient, stop 0.62 |
| `MB.edgeLow` | #FFFFFF @8% | Glass edge gradient, stop 1 (bottom-right) |
| `MB.brassEdgeHi` | #F0D49A @55% | Brass-edged dark pill, stop 0 |
| `MB.brassEdgeMid` | #F0D49A @10% | Same, stop 0.5 |
| `MB.brassEdgeLow` | #F0D49A @28% | Same, stop 1 |

`MB.cardEdge` (NEW, `LinearGradient`) = stops `edgeHi` 0, `edgeMid` 0.38, `edgeMid2` 0.62, `edgeLow` 1, from `.topLeading` to `.bottomTrailing`.
`MB.brassEdge` (NEW, `LinearGradient`) = `brassEdgeHi` 0, `brassEdgeMid` 0.5, `brassEdgeLow` 1, `.topLeading` to `.bottomTrailing`.

### 2.3 Ivory inks

| Token | Value | Role | Contrast on `cardBottom` |
|---|---|---|---|
| `MB.ink` | #F3F0E9 | Primary text, names, titles | 16.8 : 1 |
| `MB.inkBright` | #F8F5EE | Hero and display numerals only | 17.6 : 1 |
| `MB.inkSoft` | #F3F0E9 @62% | Secondary text, captions, body in moments | 6.8 : 1 |
| `MB.inkFaint` | #F3F0E9 @50% | Tertiary text: axis labels, units, unselected tabs | 4.8 : 1 |
| `MB.inkOnPicture` | #F8F0E0 @86% | Overline text on a picture band | n/a (over shade) |

`MB.inkFaint` is the dimmest text allowed. Nothing below 50% opacity carries words.

### 2.4 The brass family

| Token | Value | Role |
|---|---|---|
| `MB.brass` | #D6B889 | Brass text, icons and outlines on dark: level label, tag text, links, the outline and label of the main action, the gold name label of a chat |
| `MB.brassHi` | #F0D49A | Lit brass: selected tab, currency sign on heroes, live dots, glow colour |
| `MB.brassLo` | #9B7B49 | Shade end of rims and rings. Never used for text |
| `MB.brassPale` | #F6E2B2 | Text and icons on a brass-tinted dark surface: the balance figure in the gold pill, the crest icon of an institution; the top of the level ring |
| `MB.brassSpark` | #FFF1CC | Glints, dust, thread highlight |
| `MB.brassLine` | #E9CE98 | Sparkline stroke, chart point rings |
| `MB.brassInk` | #1A1308 | Dark ink over a bright gold mark: the `MBCoin` glyph and the engraving of the bank card's chip |
| `MB.brassInkSoft` | #1A1308 @80% | Same, second line |
| `MB.lit1` `lit2` `lit3` `lit4` | #D6B889 (all four) | Retired gradient stops, kept as names: all equal `MB.brass`, so a gradient built from them is flat |
| `MB.feat1` `feat2` `feat3` `feat4` | #D6B889 (all four) | Retired, same as `lit1` to `lit4` |
| `MB.thumbTop` `MB.thumbBottom` | #D6B889 (both) | Retired, flat. The level badge fill |
| `MB.brassDimTop` `MB.brassDimBottom` | #D6B889 @45% (both) | Past (not today) fill of `MBBarSlots` |
| `MB.brassWash` | #D6B889 @7% | Fill of `MBTag`; empty term capsule fill is @10% |
| `MB.brassWashEdge` | #D6B889 @30% | Edge of `MBTag` and of empty term capsules |
| `MB.selectedTop` `MB.selectedBottom` | #FFFFFF @9% (both) | Fill of the selected tab pill and selected `MBChip`, with gold text and the ring `selectedEdge` |
| `MB.buttonTint` | #D6B889 @10% | NEW. Tint of the glass layer under a main-action button |
| `MB.buttonTintSoft` | #D6B889 @6% | NEW. Tint under a secondary button |
| `MB.bankGold1` `MB.bankGold2` `MB.bankGold3` | #8A6A2B, #6E5222, #3E2D10 | NEW. The three stops of the bank card's gold-to-dark-gold surface, top-left to bottom-right (5.8). Ivory text on every stop is at least 4.6 : 1 |
| `MB.bankSpecular` | #FFF1CC @38% | NEW. Peak of the bank card's fine specular band |
| `MB.selectedEdge` | #D6B889 @55% | 1 pt ring of the selected pill, chip and segment |
| `MB.sheen` | #FFFFFF @30% | Peak of the moving sheen band (motion only, never a static highlight): the bank card face and rarity frames only; no button, seal or card surface has a sheen |

Flat colours (NEW, all in `MBColor.swift`, all of type `Color`): `MB.litBrass` = #D6B889 (the chart line, the travelled part of a rail, gauge and bar fills: a data mark or a line, never a button, chip, seal or card fill). `MB.featureGold` = #D6B889 @14% (the tint of `mbFeatureCard`, 5.5). `MB.thumb` = #D6B889 (the level ring). Gradients that remain: `MB.cardEdge`, `MB.brassEdge` (hairlines only), the alarm edge, and the bank card surface `MB.bankGold` (NEW, `LinearGradient` of `bankGold1`, `bankGold2`, `bankGold3` from `.topLeading` to `.bottomTrailing`).

Glow colours. A glow is a shadow with no offset, or a radial gradient, in one of these:

| Token | Value | Radius | Used for |
|---|---|---|---|
| `MB.glowChip` | none | 0 | Retired (1.3): the gold balance pill has no glow |
| `MB.glowSelected` | none | 0 | Retired: the selected tab, chip and segment have a gold ring and gold text, no glow |
| `MB.glowFeature` | none | 0 | Retired: `mbFeatureCard` has no glow |
| `MB.glowAction` | #F0D49A @30% | 17 | Only the gold edge of `MBSpotlight`'s target; never a button |
| `MB.glowEdge` | #F0D49A @34% | 13 | The gold edge of `mbGlassCard` on a moment (the moment's one glow) |
| `MB.glowWide` | none | 0 | Retired |
| `MB.glowHot` | #F0D49A @55% | 7 | The one glow of a screen (1.3): chart end dot, live dot, seal landing, the box burst |
| `MB.glowGain` | none | 0 | Retired: gain is a flat green |
| `MB.glowLoss` | none | 0 | Retired: loss is a flat red |

### 2.5 Meaning colours (held back)

| Token | Value | Ink on it | Means | Allowed uses |
|---|---|---|---|---|
| `MB.gain` | #5AD79B | `MB.gainInk` #06281A | Money up, healthy, success | Figures, `MBPill(.up)`, `MBStatusPill(.ok)`, gain flash, good outcome |
| `MB.loss` | #F28D7C | `MB.lossInk` #2B0B06 | Money down, bad result | Figures, `MBPill(.down)`, `MBBadge`, loss flash, bad outcome |
| `MB.caution` | #F3B562 | `MB.cautionInk` #2A1903 | Needs attention, not yet bad | `MBStatusPill(.tight)`, cash low (first stage), expiry rings under 25% |
| `MB.info` | #8DB7F0 | `MB.infoInk` #07182C | Neutral information | Info toasts, help, links to explanations, neutral authority notes |

Rules: a meaning colour is never decoration and never a brand accent. Green and red always come with a sign or arrow (`+`, U+2212 minus, triangle) so they do not depend on hue. Chart series order when several lines share a chart: `MB.brassHi`, `MB.info`, `MB.gain`, #C97B5A (`MB.series4`), #9B86C4 (`MB.series5`).

### 2.6 Rarity: one set, with the Store's louder variants

`enum MBRarity: Int, Comparable` (NEW, `Design/Tokens/MBRarity.swift`) with cases `common, rare, epic, legendary`. Initialisers from `BoxRarity` (engine) and from `EmblemFrame` (`.plain` and `.common` map to `.common`).

| Case | `color` (whole game) | `vivid` (Store only, decision 9.1) | `ink` (text on a rarity fill) | Glow |
|---|---|---|---|---|
| `common` | #B9B4A8 pewter | #D3DAE2 silver | #15130F | none |
| `rare` | #6FA8E8 sapphire | #3E8BFF | #061426 | `color` @35%, radius 8 |
| `epic` | #B58CF0 amethyst | #A855FF | #150A26 | `color` @40%, radius 10 |
| `legendary` | #FFA94D flame gold | #FF8A1F | #2A1400 | `color` @50%, radius 14, plus sheen |

- `color` is used everywhere outside the Store tab: cabinet niches, profile, reward reveals, season track, item frames.
- `vivid` is used only by views under `Features/Store` and by the box opening. Same four hues, higher chroma. In the Store the glow opacity is 1.5 times the table value and the sheen cadence is 3 s instead of 6 s (7.8). Nothing else differs: same card radius 26, same type, same motion.
- A rarity colour is used as an edge (1.5 pt), a glow and a small `MBPill`. It never fills a whole card.
- This set replaces three existing sets: `BoxRarity.storeTint` and `StoreColors` (`Features/Store/StoreLook.swift`), the frame colours in `Design/EmblemView.swift`, and the tints in `ClipGrade` (`Design/AnimatedArt.swift`).

### 2.7 One accent per phone app and per World room

`struct MBAccent: Equatable` (NEW, `Design/Tokens/MBAccent.swift`) with fields `color: Color` (the accent), `ink: Color` (text on an accent fill), `light: Color` (the tint of the ground's top glow inside that app or room). Environment key `\.mbAccent`, default `MBAccent.brass` = (#D6B889, #1A1308, #D6B889). Set once by `mbScreen(accent:)`.

Inside an app or room the accent replaces brass for: the header flood (7.4), the selected thumb and chip, the outline, label and tint of the main action, links, and the ground's top glow. Everything else stays as in the rest of the game: card fills, inks, meaning colours, and the gold balance pill.

`extension PhoneApp { var mbAccent: MBAccent }` (NEW) replaces `PhoneApp.tint`, `PhoneApp.outsidePalette` and `PhoneApp.splashPalette`.

| `PhoneApp` case | `color` | `ink` | `light` | Note |
|---|---|---|---|---|
| `.bank` | #D6B889 | #1A1308 | #D6B889 | Private bank in black and gold (decision 8.2): brass itself |
| `.stats` | #8FB3D9 | #07182C | #5F7FA8 | |
| `.atlas` | #5E9BEA | #05142B | #2F5FA8 | Insurance |
| `.market` | #7AC8E0 | #052029 | #3E8BA0 | Never green: green and red are prices here |
| `.luxury` | #E8B9A0 | #2A140A | #B8806A | Rose gold |
| `.marketplace` | #3DBDB4 | #03211F | #1E7E78 | |
| `.auctions` | #E0935A | #2A1304 | #A85F2E | |
| `.airStay` | #F0647A | #2B060D | #B83A4E | |
| `.techPro` | #C6F04D | #1A2400 | #7FA020 | Acid lime |
| `.store` | #F0D49A | #1A1308 | #F0D49A | Gold as the base (decision 9.1) |
| `.competition` | #C98A6B | #2A1308 | #8F5A3E | |
| `.rankings` | #F2CF63 | #2A1F00 | #B8962E | |
| `.world` | #86A9DA | #07182C | #3E5F96 | The World hub (room `civic`) |
| `.inbox` | #E0A878 | #2A1606 | #A8743E | |
| `.news` | #EDE6D6 | #1C1A17 | #9A927E | Newsprint ivory |
| `.desk` | #D6B889 | #1A1308 | #D6B889 | The player's own desk: brass |
| `.profile` | #D6B889 | #1A1308 | #D6B889 | |
| `.season` | #D6B889 | #1A1308 | #D6B889 | |
| `.settings` | #A8A39A | #15130F | #6E6A62 | |
| `.admin` | #F2B84B | #1A1204 | #A87A1E | |

World rooms (decision 8.5), `extension MBAccent` statics. Each replaces the `OutsidePalette` of the same name in `Features/World/WorldKit.swift` or `Design/AccountPalettes.swift`.

| Static | Room and screen | `color` | `ink` | `light` |
|---|---|---|---|---|
| `MBAccent.civic` | World hub (`WorldApp.swift`) | #86A9DA | #07182C | #3E5F96 |
| `MBAccent.pledge` | Donate (`DonateScreen.swift`) | #D9788A | #2B0A12 | #8F3246 |
| `MBAccent.ballot` | Election (`ElectionScreen.swift`) | #6F97F2 | #06122E | #2F4FB0 |
| `MBAccent.oval` | President (`PresidentScreen.swift`) | #E2B46A | #2A1A04 | #7A2E3A |
| `MBAccent.shadow` | Shadow (`ShadowScreen.swift`) | #E2A53A | #1F1400 | #5A4210 |
| `MBAccent.docket` | Record (`RecordScreen.swift`) | #B4C0D0 | #0F1721 | #5A6A82 |
| `MBAccent.passport` | Terms and account link (`TermsView`, `LinkRewardBanner`) | #EDA98A | #1D120E | #A86A4E |

### 2.8 The alarm palette (decision 5.5)

| Token | Value | Role |
|---|---|---|
| `MB.alarm` | #E5463A | Alarm red: edge, glyph well, pulse on the affected card |
| `MB.alarmHi` | #FF7A68 | Top of the alarm edge, alarm title glow |
| `MB.alarmLo` | #7A1810 | Shade end of alarm rims |
| `MB.alarmGround` | #120605 | Stage ground under an alarm |
| `MB.alarmInk` | #FFE9E4 | Alarm title text |
| `MB.alarmGlow` | #E5463A @40%, radius 13 | Edge bloom of `MBAlarmCard` |

`MB.alarmEdge` (NEW, `LinearGradient`, `.top` to `.bottom`): #FF7A68 at 0, #E5463A @85% at 0.14, #F0D49A @30% at 0.42, #F0D49A @22% at 0.62, #F0D49A @90% at 1. Red on top, gold at the foot. Alarm red is used nowhere else in the game. A count badge is `MB.loss`, not `MB.alarm`.

### 2.9 Time-of-day tints (decision 2.5)

The engine has no hour of the day. The app holds `enum MBDayPhase { case morning, day, evening, night, dawn }` (NEW) in `MBAmbient` (7.8). Rule: after a day turn the phase is `.morning`; 45 s of foreground time later it becomes `.day`; 180 s after the turn it becomes `.evening` and stays. Pressing Next day goes `.night` then `.dawn` then `.morning` (7.7). The phase changes only the two ground glows and one overlay; it never changes a card, an ink or a meaning colour.

| Phase | Top glow (300 x 190 at top centre) | Bottom glow (260 x 160 at 83% height) | Overlay over the grid |
|---|---|---|---|
| `morning` | #F2C9A0 @18% | #D6B889 @10% | none |
| `day` | #D6B889 @16% | #D6B889 @10% | none |
| `evening` | #E0A070 @14% | #B8935C @8% | none |
| `night` | #6F7FA8 @10% | none | `MB.scrimNight` |
| `dawn` | #F6D2A8 @24% | #D6B889 @12% | none |

Phase changes cross-fade over 2.0 s `easeInOut`, except into `night` (0.25 s) and `night` to `dawn` (0.35 s). Inside an app or room the top glow colour is `mbAccent.light` at the phase's opacity.

### 2.10 Migration: `Theme` tokens

Replace by search over `native/App/Ledger`. "Delete" means remove the use; the neighbouring layout is rebuilt with a section 6 component.

| `Theme.` token (and aliases) | New token |
|---|---|
| `page`, `walnut`, `leather`, `background` | `MB.ground` (screens get it from `mbScreen`; do not paint it by hand) |
| `pageLift` | delete (the ground glows replace it) |
| `surface`, `surfaceTable` | `mbCard()`; where a flat colour is needed, `MB.cardBottom` |
| `surfaceRaised`, `walnutRaised`, `glass` | `MB.chromeTop` to `MB.chromeBottom` (chrome) or `mbCard()` |
| `inset`, `pill` | `MB.well` |
| `line`, `hairline`, `border`, `divider`, `tableLine` | `MB.hair` |
| `lineStrong`, `borderStrong` | `MB.hairStrong` |
| `ink`, `ivory`, `cream` | `MB.ink` |
| `inkSoft`, `ivoryMuted` | `MB.inkSoft` |
| `inkFaint`, `ivoryFaint`, `ivoryDim` | `MB.inkFaint` |
| `accent`, `gold`, `focus` | `MB.brass` for text, icons and outlines (the main action is the outline button of 6.3); `MB.brassHi` for a selected state |
| `accentInk`, `onGold` | `MB.brassInk` |
| `accentWash`, `pillOn`, `goldWash`, `goldSelected` | `MB.selectedTop` to `MB.selectedBottom` with `MB.selectedEdge` |
| `goldGradient` | `MB.litBrass` |
| `goldDeep` | `MB.lit4` |
| `goldLight` | `MB.brassPale` |
| `roseGold` | `MB.brass` |
| `gain` | `MB.gain` |
| `loss` | `MB.loss` |
| `warn`, `caution` | `MB.caution` |
| `alert` | `MB.loss` on `MBBadge`; `MB.alarm` only inside `MBAlarmCard` |
| `scrim` | `MB.scrim` |
| `slateBlue` | `MB.info` |
| `Theme.tone(_:)` | `MB.tone(_:)` NEW: "good" `MB.gain`, "bad" `MB.loss`, "warn" `MB.caution`, other `MB.inkSoft` |
| `Theme.change(_:)` | `MB.change(_:)` NEW: same thresholds, returns `MB.gain`, `MB.loss` or `MB.inkSoft` |
| `Theme.Space.*` | `MB.Space.*` (4.1; `page` and `margin` 20 stay 20 as `MB.Space.page`) |
| `Theme.Radius.*` | `MB.Radius.*` by role (4.2). There is no value-for-value map: a card is `card`, a control is `control`, a well is `well` |
| `Theme.Icon.small/medium/large`, `stroke` | `MB.Icon.s` 14, `m` 18, `l` 22; stroke `MB.Stroke.icon` 1.6 |
| `Theme.Elevation`, `Theme.Shadow`, `elevation(_:)` | `MBLift` and `mbLift(_:)` (4.4) |
| `Theme.windowInsets` | `MB.windowInsets` (moved unchanged) |
| `TextStep.display` | `MBTextRole.heroFigure` |
| `TextStep.title` | `MBTextRole.screenTitle` |
| `TextStep.figure` | `MBTextRole.cardFigure` |
| `TextStep.headline` | `MBTextRole.name` |
| `TextStep.body` | `MBTextRole.body` |
| `TextStep.caption` | `MBTextRole.caption` |
| `TextStep.label` | `MBTextRole.caption` in `MB.inkSoft` (sentence case). Not `overline` |
| `Font.hero(_:)` | `MBTextRole.heroFigure` through `MBHeroFigure` |
| `Font.figure(_:weight:)` | `MBTextRole.rowFigure` or `smallFigure` |
| `Font.serifTitle(_:)`, any `design: .serif` | `MBTextRole.screenTitle` or `cardTitle`. No serif remains |
| `Font.heading`, `Font.label`, `Font.bodyText`, `Font.caps` | `name`, `caption`, `body`, `caption` |
| `textStyle(_:tint:numeric:weight:)`, `capsLabel(_:)`, `popupText(_:variant:)` | `mbText(_:color:)` (3.3) |
| `Hairline` | `MBHairline` NEW (1 pt `MB.hair`) |
| `containerInk(_:)`, `Color.inPalette(_:)` | delete |
| `PopupTone.color`: `.success`, `.danger`, `.warning`, `.info`, `.investment`, `.prestige`, `.neutral` | `MB.gain`, `MB.loss`, `MB.caution`, `MB.info`, `MB.brass`, `MBRarity.epic.color`, `MB.inkSoft` |
| `FinanceColor.forest`, `.ivoryText`, `.champagne` | `MB.ground`, `MB.ink`, `MB.brass` |
| `StoreColors.*` | `MBRarity.vivid` for rarity; the outline button of 6.3 for price buttons; `StoreColors.corner` 4 becomes `MB.Radius.card` |
| `AppTab.accent` | delete (tabs are brass) |
| `Color("AccentColor")` #E6CF9A in the asset catalogue | set the colour set to #D6B889 |

### 2.11 Migration: `OutsidePalette`

`OutsidePalette`, `\.outsidePalette`, `outsideScreen(_:)` and `Color.inPalette` are deleted. Every screen is dark. Field map, valid inside any former palette:

| `OutsidePalette` field | New token |
|---|---|
| `ground`, `page`, `ground2` | `MB.ground` (from `mbScreen`) |
| `card`, `surface`, `cardDeep`, `raised`, `surfaceRaised` | `mbCard()` |
| `line`, `divider`, `hairline` | `MB.hair` |
| `lineStrong` | `MB.hairStrong` |
| `ink` / `inkSoft` / `inkFaint`, `inkDim` | `MB.ink` / `MB.inkSoft` / `MB.inkFaint` |
| `accent`, `focus` | `@Environment(\.mbAccent).color` |
| `accent2` | `MB.brass` |
| `onAccent`, `accentInk` | `@Environment(\.mbAccent).ink` |
| `accentWash`, `accentSelected`, `accent2Wash` | accent @20% to accent @7%, edge accent @34% (the `MBChip` selected recipe) |
| `gain` / `loss` / `caution`, `warn` / `alert` | `MB.gain` / `MB.loss` / `MB.caution` / `MB.loss` |
| `inset` | `MB.well` |
| `scrim` | `MB.scrim` |
| `isLight` | delete, with every `preferredColorScheme` and status-bar flip that reads it |
| `change(_:)` | `MB.change(_:)` |

Palette map:

| Palette | Defined in | Becomes |
|---|---|---|
| `.game` | `Design/OutsidePalettes.swift` | `MBAccent.brass` (default; pass nothing) |
| `.news` | same | `PhoneApp.news.mbAccent` |
| `.luxury` | same | `PhoneApp.luxury.mbAccent` |
| `.forest` | same | `PhoneApp.bank.mbAccent` |
| `.accounting`, `.bank` | same | `PhoneApp.bank.mbAccent`; delete `IvoryPanel` |
| `.inbox` | same | `PhoneApp.inbox.mbAccent` |
| `.airStay`, `.airStaySplash` | same | `PhoneApp.airStay.mbAccent` |
| `.techPro`, `.techProSplash` | same | `PhoneApp.techPro.mbAccent` |
| `.atlas`, `.atlasSplash` | same | `PhoneApp.atlas.mbAccent` |
| `.marketplace`, `.marketplaceSplash` | same | `PhoneApp.marketplace.mbAccent` |
| `.passport` | `Design/AccountPalettes.swift` | `MBAccent.passport` |
| `.control` | same | `PhoneApp.admin.mbAccent` |
| `.civic`, `.pledge`, `.ballot`, `.oval`, `.shadow`, `.docket` | `Features/World/WorldKit.swift` | `MBAccent.civic`, `.pledge`, `.ballot`, `.oval`, `.shadow`, `.docket` |

The six cosmetic colour themes in the engine's `badges_themes.json` are not wired: `MBAccent.brass` is the only game accent. Delete the one read of `CosmeticKeys.theme` (`Features/Home/HomeInsights.swift:10-16`). The engine JSON is left alone.

---

## 3. Type

### 3.1 The font

- Family: Plus Jakarta Sans, one variable file (weights 200 to 800), SIL Open Font License 1.1.
- Source: `github.com/google/fonts`, path `ofl/plusjakartasans/PlusJakartaSans[wght].ttf` (176,288 bytes), with `OFL.txt` from the same folder.
- Bundle it renamed (square brackets break project globs): `native/App/Ledger/Resources/Fonts/PlusJakartaSans-Variable.ttf` and `native/App/Ledger/Resources/Fonts/OFL-PlusJakartaSans.txt`. Both files are picked up by the existing `sources: - path: Ledger` entry; no new source entry is needed.
- PostScript name for lookups: `PlusJakartaSans-Regular`.
- `native/App/project.yml`, under `targets: Ledger: info: properties:` add:

```yaml
        UIAppFonts:
          - PlusJakartaSans-Variable.ttf
        CADisableMinimumFrameDurationOnPhone: true
```

  and set `options: deploymentTarget: iOS: "18.0"`. The plist at `InfoPlists/Ledger.plist` is generated from these properties; do not edit it by hand.
- Show the licence text on the Settings acknowledgements card.
- No other typeface is used. Every `design: .serif`, `.rounded` and `.monospaced` is removed.

### 3.2 The scale

`enum MBTextRole` (NEW, `Design/Type/MBTextRole.swift`). Tracking is in em; multiply by the size for `tracking(_:)` in points. The "Scale" column is the name the owner's scale gives the size (title, headline, body, caption).

| Role | Scale | Size | Weight | Tracking | Line height | Scales with | Used for |
|---|---|---|---|---|---|---|---|
| `displayFigure` | displayFigure | 40 | 300 | -0.04 | 44 | `.largeTitle` | The figure on a moment or alarm |
| `heroFigure` | heroFigure | 30 | 300 | -0.035 | 34 | `.largeTitle` | Net worth on the bank card, bank balance, company worth, recap headline |
| `bigFigure` | n/a | 24 | 400 | -0.03 | 28 | `.title` | Card headline figure (this week), amount in a confirm |
| `cardFigure` | cardFigure | 18 | 400 | -0.03 | 22 | `.title2` | Figure on a half-width card, stat tiles, prices |
| `rowFigure` | n/a | 15 | 500 | -0.02 | 20 | `.body` | Amount at the end of a row |
| `smallFigure` | n/a | 12 | 600 | 0 | 16 | `.footnote` | Small money in captions, chips, toasts |
| `momentTitle` | n/a | 26 | 600 | -0.03 | 32 | `.largeTitle` | Title of a moment, an alarm, a recap chapter |
| `screenTitle` | title | 17 | 600 | -0.02 | 22 | `.title3` | Header title, player name, chat name |
| `cardTitle` | headline | 15 | 500 | -0.015 | 20 | `.headline` | Title line of a card, sheet title |
| `name` | n/a | 13 | 700 | -0.01 | 18 | `.subheadline` | Company, person and item names; row titles; answer card titles |
| `body` | body | 13 | 400 | 0 | 20 | `.body` | Sentences, chat bubbles |
| `bodyStrong` | body | 13 | 600 | 0 | 20 | `.body` | Emphasis inside sentences |
| `caption` | caption | 12 | 500 | 0 | 16 | `.caption` | Second lines, labels beside figures |
| `micro` | floor | 11 | 600 | 0.01 | 14 | `.caption2` | Tab labels, axis labels, day letters |
| `overline` | floor | 11 | 700 | 0.12 | 14 | `.caption2` | Uppercase. Only where rule 1.2.4 allows |
| `buttonL` | n/a | 15 | 800 | -0.01 | 20 | `.headline` | Label of the main action (Next day, Continue) |
| `button` | n/a | 13 | 700 | 0 | 18 | `.subheadline` | Label on regular buttons |
| `buttonS` | n/a | 12 | 700 | 0 | 16 | `.footnote` | Label on small buttons and chips |
| `pill` | n/a | 11 | 600 | 0 | 14 | `.caption` | Text in pills, sentence case |

Rules

- Nothing is set smaller than 11 pt (`micro`, `overline`, `pill`). The mock-up's 9.5 to 10.5 pt labels become `micro`.
- Weight 300 (Light) is used only by `displayFigure` and `heroFigure`. Below 24 pt the lightest weight is 400.
- Labels are sentence case. Uppercase exists only in `overline`.
- A line of text never shrinks below 70% (`minimumScaleFactor(0.7)`); below that it wraps or truncates.

### 3.3 Declaring a role in SwiftUI

Text gets a role one way only: `Text("Net worth").mbText(.cardTitle)` or `.mbText(.caption, color: MB.inkSoft)`.

`func mbText(_ role: MBTextRole, color: Color? = nil) -> some View` (NEW, on `View`) applies, in this order: `.font(MBFont.font(role, dynamicTypeSize))`, `.tracking(role.tracking * scaledSize)`, `.lineSpacing(scaledLineHeight - scaledSize * 1.26)` clamped at 0, `.textCase(role == .overline ? .uppercase : nil)`, `.foregroundStyle(color ?? role.defaultColor)`. `defaultColor` is `MB.inkBright` for `displayFigure` and `heroFigure`, `MB.inkSoft` for `caption`, `MB.inkFaint` for `micro`, `MB.brass` for `overline`, `MB.brass` for `buttonL`, `button` and `buttonS` on an outline button (the style passes the role colour), else `MB.ink`.

`enum MBFont` (NEW, `Design/Type/MBFont.swift`):

```swift
enum MBFont {
    static let postScriptName = "PlusJakartaSans-Regular"
    private static let wghtAxis = 2003265652            // 'wght'
    // Scaled size comes from UIFontMetrics so custom sizes follow Dynamic Type.
    static func scaledSize(_ role: MBTextRole, _ type: DynamicTypeSize) -> CGFloat {
        let capped = min(type, role.maxDynamicType)
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(capped))
        return UIFontMetrics(forTextStyle: role.uiTextStyle).scaledValue(for: role.size, compatibleWith: traits)
    }
    // One UIFont per (role, type size), cached in a dictionary on the main actor.
    static func font(_ role: MBTextRole, _ type: DynamicTypeSize) -> Font {
        var attributes: [UIFontDescriptor.AttributeName: Any] = [
            .name: postScriptName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wghtAxis: role.weight]
        ]
        if role.isFigure {      // tabular lining figures on every figure role
            attributes[.featureSettings] = [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                                             UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]
        }
        return Font(UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: scaledSize(role, type)))
    }
}
```

- `role.weight` is the number in the table (300, 400, 500, 600, 700, 800) as `CGFloat`.
- `role.isFigure` is true for `displayFigure`, `heroFigure`, `bigFigure`, `cardFigure`, `rowFigure`, `smallFigure`. Any other text that shows a number (a count in a pill, a date, a percentage in a sentence) adds `.monospacedDigit()`.
- `role.maxDynamicType`: `.accessibility1` for `displayFigure`, `heroFigure`, `momentTitle`, `buttonL`; `.accessibility3` for `bigFigure`, `cardFigure`, `screenTitle`, `micro`, `overline`, `pill`, `buttonS`; `.accessibility5` for the rest.
- `mbText` reads `@Environment(\.dynamicTypeSize)`, exactly as `TextStepStyle` does today.
- A debug assertion at launch checks `UIFont(name: MBFont.postScriptName, size: 12) != nil`.

### 3.4 Numerals and money

- Every figure uses monospaced (tabular) lining digits. The font's default digits are proportional, so a figure that skips a figure role or `.monospacedDigit()` is a bug.
- The minus sign is U+2212, never a hyphen. A gain shows `+`. One formatter produces all money text: `MBMoneyFormat` (NEW, `Design/Type/MBMoneyFormat.swift`), which wraps the engine's `Currency.display` and the existing `tidyMoney` and returns the parts `sign: String`, `symbol: String`, `digits: String`, `suffix: String` (suffix is "k", "m" or empty), plus `spoken: String`.
- The currency sign is small and raised. `MBMoney` (6.4) draws three `Text` runs in one `HStack(alignment: .firstTextBaseline, spacing: 0)`:

| Run | Size | Weight | Colour | Offset |
|---|---|---|---|---|
| sign and symbol (`+£`, `−£`, `£`) | 0.54 x the figure size | 400 | `MB.brassHi` on `heroFigure` and `displayFigure`, no shadow; the figure's own colour on smaller roles | `.baselineOffset(0.33 x figure size)`; trailing gap 0.06 x figure size |
| digits | the role | the role | `MB.inkBright`, or `MB.gain` / `MB.loss` when the figure is a change | none |
| unit (`GBP`, `k`, `%`, "a year") | `caption` for words, 0.6 x the figure size for `%` and `k` | 600 | `MB.inkFaint` | leading gap 9 |

- On `rowFigure` and `smallFigure` the sign is not raised or shrunk: the amount is one run.
- One accessibility label per amount: the three runs are wrapped in `.accessibilityElement(children: .ignore)` with `.accessibilityLabel(MBMoneyFormat.spoken)`. `spoken` is the full amount in words order with the currency name and direction: "16,307,103 pounds", "up 28,000 pounds", "down 717 pounds". VoiceOver never reads the sign alone.
- In `displayFigure` and `heroFigure` each digit `1` is tightened by -0.055 em on both sides (`AttributedString` kerning), as in the mock-up.

---

## 4. Space, radii, strokes, elevation

### 4.1 Space (`MB.Space`, NEW)

| Token | Value | Use |
|---|---|---|
| `xxs` | 2 | Between a figure and its caption |
| `xs` | 4 | Icon to text inside a pill; between bubbles of one sender |
| `s` | 8 | Between related lines; between chips; between bubbles of different senders |
| `m` | 12 | Inside small cards; between a header and its content |
| `gutter` | 12 | Between cards, both directions (same value as `m`, named for intent) |
| `l` | 16 | Card padding |
| `page` | 20 | Screen side margin |
| `xl` | 32 | Between sections on a scrolling page |
| `xxl` | 40 | Above the first section on a stage (moment, alarm) |
| `touch` | 44 | Minimum hit target, both directions; the main action's visual height |
| `row` | 52 | Minimum row height (`MBRow`, answer cards of a chat) |
| `tabBarClearance` | 80 | Bottom inset a screen leaves for the tab bar (56 bar + 8 gap + 16 breathing room), on top of the safe area |

Only these values are passed to `padding` and `spacing`. A measured size of a specific part (a 44 pt dial, a 6 pt dot) is a named constant inside its component, never a number at a call site. Density rules that every screen meets: a card holds at most 5 elements (a figure with its caption is one), a screen section shows at most 4 cards, and at least 28 percent of the screen's area is empty ground (the gallery's Meter page measures it on the sample screens).

### 4.2 Corner radii (`MB.Radius`, NEW). All corners are `style: .continuous`.

| Token | Value | Use |
|---|---|---|
| `card` | 18 | Every card: flat, feature, picture, decision, answer card, skeleton, locked. `MBBankCard` is 14 at 300 pt wide, scaled with its width (5.8) |
| `stage` | 26 | `mbGlassCard` (moment, alarm, morning card, receipt), sheets |
| `well` | 14 | Inset wells inside cards |
| `control` | 12 | `MBSegmented` track, fields, steppers, `MBAppIcon`, zoom source clip |
| `thumb` | 9 | Thumb inside `MBSegmented` |
| `slot` | 6 | `MBBarSlots` bars, small picture thumbnails |
| `tick` | 4 | Term capsules, progress tracks |
| pill | `Capsule()` | Buttons, chips, pills, status pills, tab bar, toast, seal, bubbles' badges |

### 4.3 Strokes (`MB.Stroke`, NEW)

| Token | Value | Use |
|---|---|---|
| `hair` | 1 | Hairlines and card edges (`strokeBorder`) |
| `rim` | 2 | Crest rims, avatar level ring, mood ring, expiry ring |
| `gauge` | 4 | `MBRingGauge` track and fill at 36 pt and above (2.6 below) |
| `chart` | 2.2 | `MBGlowChart` line |
| `spark` | 1.6 | `MBSparkline` line |
| `icon` | 1.6 | Drawn glyphs (`MBGlyph`), round caps and joins |
| `thread` | 1.8 | The gold thread and the figure underline |

### 4.4 Elevation: what replaces the no-op `elevation()`

`enum MBLift` (NEW, `Design/Surfaces/MBLift.swift`) and `func mbLift(_ lift: MBLift) -> some View`. The shadow is applied to the surface's background shape only, never to the content, and never to a view that is animating its size.

| Case | Shadow | Used by |
|---|---|---|
| `.flat` | none | Every flat tonal card, tile and well (the default of `mbCard`) |
| `.card` | black @28%, radius 20, y 8 | `MBBankCard`, `mbFeatureCard` and picture cards that sit over the picture field |
| `.chrome` | black @40%, radius 24, y 10 | `MBTabBar`, `MBToast`, floating bars |
| `.action` | black @30%, radius 18, y 6 | The Next day bar floating over scrolling content (no glow, no ring) |
| `.stage` | black @50%, radius 50, y -14 for a sheet; black @70%, radius 35, y 34 for a moment card | `mbGlassCard`, `MBSheet` |

Rules: `mbCard()` is flat by itself; a card that needs depth over the picture field passes `lift: .card`. A surface never has two lifts. The four `elevation(.raised)` call sites (`Design/MotionFinance.swift:101`, `Features/Companies/CompanyOverview.swift:168`, `Features/Market/MarketApp.swift:257`, `Features/Home/HomeInsights.swift:48`) and the one use of `Theme.Shadow` (`Features/Phone/MarketCards.swift:145`) are replaced by the card recipe.

---

## 5. Surfaces

All recipes are view modifiers in `Design/Surfaces/`. Layers are listed bottom to top. `shape` is `RoundedRectangle(cornerRadius: radius, style: .continuous)`.

### 5.1 The screen ground: `MBGround` (NEW view, `Design/Surfaces/MBGround.swift`)

Replaces `LedgerBackdrop`, `LedgerBackground`, `ledgerBackground()`, `ScreenBackdropFill`, `PhoneBackdrop` and the `HomeBackdrop` image set (delete the image set).

1. `MB.ground`, ignoring safe areas.
2. Top glow: `RadialGradient` of the phase's top colour (2.9) to clear, in an ellipse 300 wide by 190 high (a 300 x 300 circle with `scaleEffect(y: 0.633)`), centred at x = mid, y = -30. The gradient reaches clear at 70% of the radius.
3. Bottom glow: the same with 260 x 160, centred at x = mid, y = 83% of the screen height.
4. Specks: one `Canvas` drawing 40 circles from a fixed seed (seed 7): radius 0.37 to 0.94 pt, opacity 0.10 to 0.42, 70% of them `MB.brassHi` and 30% #FFF4DC, spread evenly over the whole screen. Drawn once into a cached image (`drawingGroup` is not used; resolve the Canvas once and keep the image). Twinkle is one opacity animation on the whole layer (7.8).
5. The picture field (replaces `ScreenBackdropFill`, `LedgerBackdrop` and the `HomeBackdrop` photo): on Home the backdrop of the player's company with the highest attention score (6.6), on a company screen that company's backdrop, through `MBArt`, at the top, height 0.6 x width, masked by a vertical gradient from opaque to clear, under a `MB.ground` @78% scrim (so it is a darkened field, never a visible photo). It gives the floating glass something to bend. The equipped background (6.18) is the picture on Home and on a company screen whose company has no backdrop of its own. Other screens have no picture; a screen with no picture uses the glows only.

Gold dust (stages only: moments, alarms, the title screen, box opening): `MBGoldDust` (NEW), one `Canvas` inside `TimelineView(.animation(minimumInterval: 1.0 / 30))` with 120 specks (radius 0.7 to 1.7, `MB.brassSpark`, opacity 0.48 to 0.94), 11 soft discs (radius 3.3 to 6.6, `MB.brassHi` @6 to 16%, drawn through one shared blurred symbol) and 7 four-point glints (3 to 7 pt, `MB.brassSpark`). Two layers: `far` behind the card drifting 12 pt over 14 s, `front` above the card drifting 12 pt over 9 s in the opposite direction.

Rays (moments only): `MBRays` (NEW), a `Canvas` drawing 40 seeded wedges (each 0.6 to 2.4 degrees wide, `MB.brassHi` @7 to 28%) in a 700 pt circle centred on the card, masked by a radial gradient (clear to 70 pt, opaque at 190 pt, 35% at 270 pt, clear at 350 pt). The static picture is rendered once; only its rotation animates (7.8).

### 5.2 The header: `MBHeader` (NEW), replacing the live-blur header

The header of `AppScreen` today is `.ultraThinMaterial` (`Design/NewLook.swift:414-415`). The new header has no material.

- Height 44, top at the safe-area top + 6, side padding `MB.Space.page`.
- Background: no material and no glass; a `LinearGradient` from `MB.ground` @100% at the top of the screen to `MB.ground` @100% at the header's bottom edge, then to `MB.ground` @0% 16 pt below it (a fade, not a surface). It is drawn in `safeAreaInset(edge: .top)` so content scrolls under the fade.
- When the content is scrolled more than 4 pt (read with `onScrollGeometryChange`), a 1 pt `MB.hair` line fades in at the header's bottom edge over 0.15 s.
- Inside an app or room, a flood sits behind the header: a `LinearGradient` of `mbAccent.color` @22% at the top to clear at 140 pt, full width, ignoring the top safe area. During the grow transition it is the layer that floods (7.4).
- Content, left to right: back button (`MBRoundButton`, 44 pt hit, 30 pt visible circle, glyph `MBIcon.back`), title block (title `screenTitle`, optional subtitle `caption` in `MB.inkSoft`), trailing slot (at most two `MBRoundButton`s or one pill).
- Home variant (`MBHeader(home:)`): avatar 40 pt with a level ring (`MB.Stroke.rim`, track `MB.brass` @16%, fill `MB.brass`, round cap, starts at 12 o'clock) and a level badge (min 20 x 16, `MB.ground` fill, 1.5 pt `MB.brass` outline, `MB.brass` text 11/800, no shadow); name `screenTitle`; second line "Level 25" in `MB.brass` 12/600, a 3 pt `MB.inkFaint` dot, the date in `MB.inkSoft` `caption`; trailing gold balance pill (height 36, `mbGlass(Capsule())`, edge `MB.cardEdge`, `MBCoin` 20, figure 13/700 in `MB.brassPale`, a 24 pt round plus button: 1.5 pt `MB.brass` outline, `MB.brass` glyph, no fill).

### 5.3 Standard card: `mbCard(radius:lift:)` (NEW, default `MB.Radius.card`, `.flat`)

The flat tonal card (1.3). Layers bottom to top:

1. `shape.fill(MB.cardFill)` (white @7% over the ground), with the lift's shadow on this layer when the lift is not `.flat`. A card never has a gradient fill, a blur or a glass effect.
2. `shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair)`.
3. Content, padded `MB.Space.l` (16), clipped to `shape`.

There is no inner glow, no top highlight line and no inner bloom. A card may take one tint for meaning: the fill becomes `MB.gain` @8% or `MB.loss` @8% over `MB.cardFill` (the this-week card when the week is in profit or loss). The edge flash for gain or loss (7.6) animates the opacity of an extra `shape.strokeBorder(MB.gain or MB.loss, lineWidth: 1.5)`. Money that is income or expected profit is set in `MB.gain`; card titles and figures use the heavy weights of the type scale (3.2).

### 5.4 Black glass card: `mbGlassCard(edge:glow:)` (NEW, default edge `.gold`, `glow: Bool = true`; `.alarm` for alarms)

The card of a moment, an alarm, the morning card and a receipt. Radius `MB.Radius.stage`.

1. `mbGlass(shape, tint: MB.glassTop, strong: true)`, lift `.stage` (moment form). Below iOS 26: `shape.fill(MB.glassTop)`.
2. Edge: `shape.strokeBorder(goldEdge, lineWidth: 1.5)` where `goldEdge` is the flat `MB.brass` (`.alarm`: `MB.alarmEdge`). This edge is the one glow of the screen: one copy of the same stroke, blurred 8, `MB.glowEdge`, rasterised once per size by `MBGlassCache` (NEW), not per frame.
3. Content as written in 6.9. No top glow, no mid glow, no inner bloom, no edge flares.

The morning card and the receipt use `mbGlassCard(edge: .gold, glow: false)`: the edge is `MB.cardEdge` (no gold edge, no glow); their screen's glow is none. The founder card is content and uses `mbCard` (6.11).

### 5.5 Gold feature card: `mbFeatureCard()` (NEW)

A flat card tinted gold, not a gold slab.

1. `shape.fill(MB.cardFill)` with `shape.fill(MB.featureGold)` over it, lift `.card`.
2. Edge: `shape.strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair)`.
3. Content in `MB.ink` (labels `caption` in `MB.brass`, the figure in `MB.inkBright`). A button on it is `MBSecondaryButtonStyle(onGold: true)`: the secondary outline of 6.3 with its label in `MB.brassPale`.

### 5.6 Inset well: `mbWell(radius:)` (NEW, default `MB.Radius.well`)

1. `shape.fill(MB.well)` (inside `mbGlassCard` use #FFFFFF @2.8%).
2. `shape.strokeBorder(MB.hairFaint, lineWidth: 1)`.
No shadow, no highlight line. Padding `MB.Space.m` top and bottom and sides.

### 5.7 Picture card: `MBPictureBand` (NEW view) on top of `mbCard`

A picture card is a standard card whose top is a picture that melts into the card.

1. `mbCard()` layers 1 and 2.
2. The picture through `MBArt` (14.3), `scaledToFill`, full card width, height 60 on a 124 pt half card, 76 on a full-width card, 0.42 x width on a hero; clipped to the card's top corners; `saturation(0.9)`, `brightness(-0.18)`, and a warm grade `colorMultiply(Color(hex: 0xFFF1DC))`; masked by a vertical `LinearGradient` opaque from 0 to 0.35, clear at 1.
3. Shade: `LinearGradient` top to bottom: `MB.ground` @10% at 0, clear at 0.4, `MB.pictureShade` at 1.
4. Kind line: `overline` text in `MB.inkOnPicture` with shadow black @90% radius 3, 14 pt from the left, baseline 13 pt above the band's bottom.
5. `MBStatusPill` at top-right, 9 pt in.
6. Card content below the band.

### 5.8 The bank card surface: `mbBankSurface(radius:skin:)` (NEW, `Design/Surfaces/MBBankSurface.swift`)

The one gold gradient in the game. It is the surface of `MBBankCard` (6.15) and nothing else uses it. Layers bottom to top, with `shape` a `RoundedRectangle(cornerRadius: radius, style: .continuous)` whose radius is 14 at 300 pt width and scales with the width (`14 x width / 300`):

1. `shape.fill(skin gradient)`: by default `MB.bankGold`, the gradient from `MB.bankGold1` (top-left) through `MB.bankGold2` to `MB.bankGold3` (bottom-right); an equipped skin supplies its own three stops, ink, chip colour and pattern (6.18). Lift `.card`.
2. Pattern (the skin's `pattern`; the default is the guilloche): 18 concentric `MB.brassHi` @5% ellipses drawn once in a `Canvas` (the fine engraving of a card), centred at 70% x and 40% y, cached as an image.
3. Specular sheen (`MBCardSheen`, 6.15): a soft diagonal band of `MB.bankSpecular`, static, plus the moving sheen of 7.8.
4. Edge: `shape.strokeBorder(` a gradient of `MB.brassSpark` @50% at the top-left, @8% mid, @24% at the bottom-right `, lineWidth: 1)`.
5. Content (6.15).

The surface is opaque: it never uses `mbGlass`. Ivory text on it meets 4.6 : 1 on every gradient stop (13.4).

---

## 6. Components

Files are in `Design/Components/` unless a path is given. Every component is NEW. Each entry gives: purpose; anatomy; states; sizes; building blocks; accessibility; replaces. "States" lists only the states the component has. Disabled is always: opacity 0.4, no press response, haptic `refuse` and sound `refuse` on tap when a `blockedReason` is given (it is then shown as an `MBToast`), nothing when none is given.

### 6.1 Screen scaffold and navigation

**`mbScreen(title:subtitle:accent:showsBack:trailing:)`** (`Design/Components/MBScreen.swift`)
- Purpose: the one way to make a screen. Draws `MBGround`, sets `\.mbAccent`, hides the navigation bar, installs `MBHeader` in `safeAreaInset(edge: .top)`, adds `MB.Space.tabBarClearance` at the bottom on tab roots, keeps the swipe-back gesture (`swipeBackEnabled` from `Design/Motion.swift`, which moves to `Design/Navigation/SwipeBack.swift`).
- Content container: `MBScroll` (NEW): `ScrollView` with a `LazyVStack(spacing: MB.Space.gutter)`, side padding `MB.Space.page`, top padding `MB.Space.m`, max width 560, `scrollIndicators(.hidden)`.
- States: loading (`mbScreen` shows the screen's skeleton layout, 6.12), error (`MBEmptyState(kind: .error)` with Retry), normal.
- Accessibility: the title is the first element with trait `.isHeader`; the back button's label is "Back".
- Replaces: `AppScreen`, `appScreen(...)`, `AppHeader`, `RoundBackButton`, `ReturnLine`, `ReturnBar`, `LedgerScreen`, `ledgerScreen()`, `outsideScreen(_:)`, `ScrollScreen`, `FixedScreen`, `PhonePageScroll`, `SettingsPage`, `MoreHeader`.

**`MBTabBar`** (`MBTabBar.swift`)
- Anatomy: capsule 56 high, side margin `MB.Space.page`, 8 pt above the bottom safe area, padding 4. `mbGlass(Capsule())` (below iOS 26 the flat `MB.chromeTop`), edge `MB.cardEdge`, inner top-left line `MB.cardTopLight`, lift `.chrome`. Five equal items in bar order `AppTab.custom` (Store), `.group`, `.company` (Home), `.projects` (Startups), `.phone`: icon 22 (`MBIcon`, weight light, `MB.ink` @66%; the one icon size larger than 18) over a `micro` label in `MB.inkFaint`, gap 2.
- Selected item: a capsule behind it, flat fill `MB.selectedTop`, inner top-left line `MB.cardTopLight`, no shadow; icon and label `MB.brass`, label weight 700; the icon's filled variant is drawn under the outline at 16% opacity; no icon shadow. There is one selected capsule: it carries `matchedGeometryEffect(id: "tabPill", in:)` and glides (7.5).
- Badge: `MBBadge` at the icon's top-right (centre + 5 pt x, top 3 pt).
- States: rest, pressed (item scales 0.97), selected, locked (icon `MBIcon.lock`, label `MB.inkFaint`; tap plays `refuse` and shows an `MBToast` with the unlock reason), badge.
- Feedback: haptic `select` and sound `select` on a tap by the player; nothing on a programmatic `selectTab`. Reselect pops to root with haptic `tick`.
- Accessibility: each item is a button with trait `.isSelected`, label = tab title, value = "N new" when badged, hint "Locked. " + reason when locked. Container trait `.isTabBar`.
- Replaces: `PillTabBar`, `PillTabItem`, `TabPager` (the tabs are kept alive in a `ZStack`, 7.5), `PageSwipeGate`, `SidebarLabel`.

**`MBSegmented<T: Hashable>(selection:items:style:)`** (`MBSegmented.swift`)
- Purpose: choose one of 2 to 5 short labels. `style: .range` is the range switch on a chart (7D, 30D, 1Y); `style: .tabs` is the sub-tab strip of a screen.
- Anatomy: track `MB.well` with `MB.hair` edge, radius `MB.Radius.control`, padding 3, gap 2. Each item min width 32, side padding 8. Thumb: radius `MB.Radius.thumb`, flat fill `MB.selectedTop`, 1 pt ring `MB.selectedEdge` (the accent colour @55% inside an app or room), no shadow; it glides with `matchedGeometryEffect` on `MBMotion.pill`.
- Sizes: `.range` item height 20, text 11/700; `.tabs` item height 32, text `buttonS`, full width with equal items; both have a 44 pt hit area. More than 5 items: the strip scrolls horizontally and the selected item is scrolled to centre.
- States: rest (text `MB.inkFaint`), pressed (item 0.97), selected (text `MB.brass`, or the accent's colour).
- Feedback: haptic `select`, sound `select`.
- Accessibility: one element per item, trait `.isSelected` on the chosen one; the group has an `accessibilityLabel` passed by the caller ("Range").
- Replaces: `SegmentTrack`, `SegmentedPill`, `SegmentedChoice`, `SectionTabs` (both variants and its `Menu` overflow), `SegmentPager`'s strip (pages are built lazily: the visible page and its two neighbours).

### 6.2 Rows

**`MBRow`** (`MBRow.swift`)
- Purpose: the single row, used only inside a card or sheet for history and ledgers.
- Anatomy: leading slot 40, the picture badge (an `MBArt` thumbnail radius `slot`, an `MBPortrait(.s)`, or an `MBIcon` in a 40 pt `mbWell` circle); title `name`; subtitle `caption`; trailing `rowFigure` (through `MBRollingFigure` when it can change) or an `MBStatusPill`; chevron only when the row pushes a screen (`MBIcon.chevron`, 12, `MB.inkFaint`). Min height `MB.Space.row` (52), vertical padding `MB.Space.m`. Rows are separated by `MBHairline` inset to the title's leading edge.
- States: rest, pressed (background `MB.well`, scale 0.99), disabled, new (a 6 pt flat `MB.brassHi` dot before the title, no shadow).
- Accessibility: one combined element: "title, subtitle, value"; trait `.isButton` when tappable.
- Replaces: `LedgerRow`, `AcctRow`, `ListRow`, `RowLine`, `CardRow`, `OverviewRow`, `SettingsTableRow`, `GroupLinkRow`, `ManagementRow`, `StructureRow`, `TableRow`, `SharpTable`, `TableHeader`, `ValueRow`, `PopupRow`, `CardLine`.

### 6.3 Buttons

Every button is a capsule with a gold, red, blue or grey outline over a glass layer. There is no solid-filled button anywhere. All styles are in `MBButtons.swift`, read `configuration.isPressed`, and use `MBMotion.pressDown` / `MBMotion.release` (7.1): sink to 97 percent over 90 ms ease-out, release on spring 0.30 / 1.0, with the haptic tier of the control, no glow and no shadow change on press. Sizes: `.large` is the main action, visual height 44 (full width); `.regular` visual height 40; `.small` visual height 32. The hit area is 44 high in every size (an invisible `contentShape` grows the small ones). The five roles:

| Role | Used for | Style |
|---|---|---|
| Main action (`MBPrimaryButtonStyle`) | Next day, Continue, Start the day, Confirm, Pay, Sign. One per screen region | Capsule over `mbGlass(Capsule(), tint: MB.buttonTint)` (brass @10%), a 1.5 pt `MB.brass` outline, label `buttonL` in `MB.brass`; nothing moves across it |
| Secondary (`MBSecondaryButtonStyle`) | Agree, Claim, Open, Buy, Accept, Reply | The same outline at 1 pt over `MB.buttonTintSoft` (brass @6%), label `button` in `MB.brass` |
| Negative (`MBNegativeButtonStyle`) | Decline, Refuse, Cancel a deal, Sell, Close, Delete | A 1 pt `MB.loss` outline over `MB.loss` @6%, label in `MB.loss` |
| Postpone (`MBPostponeButtonStyle`) | Later, Not now, Remind me | A 1 pt `MB.info` outline over `MB.info` @6%, label in `MB.info` |
| Neutral (`MBQuietButtonStyle`) | Back, Skip, Close a sheet, Cancel, any answer that is none of the above | A 1 pt outline in `MB.ink` @55% over `MB.ink` @4%, label in `MB.ink`; as a text-only link (no outline) when it sits in a footer under a main action |

**`MBPrimaryButtonStyle(size:)`**: the main action. Layers: (1) `mbGlass(Capsule(), tint: MB.buttonTint)` (below iOS 26 the flat `MB.chromeTop` with `MB.buttonTint` over it); (2) `Capsule().strokeBorder(MB.brass, lineWidth: 1.5)`; (3) the label. There is no highlight band, no painted shine and no idle sweep: the button is the outline, the tint and the label. Optional trailing 28 pt circle (1.5 pt `MB.brass` outline over `MB.onGoldTop`) with `MBIcon.arrowRight` in `MB.brass`; optional leading dial (the Next day bar: a 32 pt `MB.onGoldTop` disc with seven trimmed arcs, done arcs `MB.brass`, remaining `MB.brass` @22%). The Next day bar is `.large` with the lift `.action`; every other main action has no lift.
- States: rest (the outline breathes 0.85 to 1.0 opacity, 4.2 s, 7.8); pressed: scale 0.97, the tint rises to `MB.brass` @18% over 90 ms; released: haptic `pressMain`, sound `tapMain`; disabled (outline 30%, no response); loading (label replaced by three 6 pt `MB.brass` dots pulsing 0.3 to 1.0 opacity, 0.9 s, 150 ms apart; no spinner).
- Accessibility: label = the title; when loading, value "Working".

**`MBSecondaryButtonStyle(size:onGold:)`**: any other action. Layers: `mbGlass(Capsule(), tint: MB.brass @6%)` (below iOS 26 flat `MB.pillTop`), 1 pt `MB.brass` outline, label `button` in `MB.brass`. `onGold: true` is the same on a gold-tinted card (5.5) with the label in `MB.brassPale`. States: rest; pressed (scale 0.97, tint to @12%); released (haptic `press`, sound `tap`); disabled (outline 30%); loading (three dots in `MB.brass`).

**`MBNegativeButtonStyle(size:)`** and **`MBPostponeButtonStyle(size:)`**: the same layers as the secondary in `MB.loss` and `MB.info`. Haptic `press` and sound `tap`; a negative that cannot be undone is an `MBHoldButton(tone: .danger)` instead.

**`MBQuietButtonStyle`**: the neutral role. Layers: the outline form is `mbGlass(Capsule())`, 1 pt `MB.ink` @55% outline, label `button` in `MB.ink`; the text-only form has no fill and no outline, label `button` in `MB.brass` (or `MB.inkSoft` when `role: .cancel`), hit area 44 high with 12 side padding. States: rest; pressed (opacity 0.6, no scale); released (haptic `tick`, sound `tap`); disabled.

Rules: the outline colour always equals the label colour; a disabled button keeps its outline at 30 percent opacity and says why when a `blockedReason` is given (`mbBlockedReason`); two main actions never share a screen region; no button ever has a solid fill; `MBHoldButton` takes the colour of its role.

**`MBRoundButton(icon:label:size:)`**: a round icon button. Sizes: 32 (visible) inside a 44 hit area; 40. Anatomy: `mbGlass(Circle())` (below iOS 26 flat `MB.well`), edge `MB.hairStrong`, inner top-left line `MB.cardTopLight`; icon 14 (in 32) or 18 (in 40), `MB.ink`. `.lit` variant: a 1.5 pt `MB.brass` outline over `MB.buttonTint`, icon `MB.brass`. States: rest, pressed (0.94), disabled. Feedback `tick` / `tap`. A label is required by the initialiser.

**`MBPressStyle`**: the press response for a whole tappable card: scale 0.97 on `MBMotion.pressDown`, back on `MBMotion.release`, haptic `tick` on release, no sound. Replaces `PressableStyle` (266 uses) and `AcctPressStyle`.

Replaces (all of 6.3): `PrimaryButtonStyle`, `SecondaryButtonStyle`, `TertiaryButtonStyle`, `GoldButtonStyle`, `QuietButtonStyle`, `SmallOutlineButtonStyle`, `ImportantButtonStyle`, `PlainTextButtonStyle`, `GreyOutlineButtonStyle`, `TinyButtonStyle`, `QuietButton`, `SmallOutlineButton`, `AcctPrimaryButton`, `AcctSecondaryButton`, `PrimaryAction`, `PopupPrimaryCapsuleStyle`, `PopupTextActionStyle`, `PopupPrimaryButtonStyle`, `PopupQuietButtonStyle`, `PopupOptionButton`, `PopupFooter`, `ClaimButton`, `LedgerButtonSize`, `LedgerButtonMetrics`.

**`MBHoldButton(title:doneTitle:tone:duration:action:)`** (`MBHoldButton.swift`): hold to confirm (decision 2.3).
- Purpose: every irreversible or signing action: sell, fire, close, sign a contract, found a company, pay in an app, place an order, open a box.
- Anatomy: a `.large` capsule (height 44), the outline button of its role (6.3). `tone: .gold` (signing, paying): `mbGlass(Capsule(), tint: MB.buttonTint)` with the 1.5 pt `MB.brass` outline; while held the capsule fills with `MB.brass` @24% from the leading edge (a tint, never a solid fill). `tone: .danger` (selling, firing, closing): the `MB.loss` outline and a `MB.loss` @24% fill. A 36 pt ring at the trailing end (`MB.Stroke.gauge`, track `MB.hair`, fill `MB.brassHi` or `MB.loss`) fills clockwise with the hold. Label `buttonL` in `MB.brass` (or `MB.loss`), unchanged while held.
- Timing: `duration` default 1.1 s (0.8 s for `.gold` payments under the player's "ask below" limit, `ConfirmThreshold`). The fill and ring advance linearly while held. Releasing early drains in 0.2 s `easeOut`.
- States: rest ("Hold to sign"), holding (scale 0.98; haptic `holdClimb` and sound `holdRise` run for the length of the hold), landed (fill complete: scale 0.96 to 1.0 on `MBMotion.reward`, label becomes `doneTitle`, haptic `holdLand`, sound `stamp`, then `action` runs), cancelled (haptic `holdCancel`), disabled.
- Accessibility: VoiceOver and Switch Control cannot hold: the element is a button whose activation opens `mbConfirm` with the same title, and confirming there runs `action`. `accessibilityHint` "Double tap to confirm".
- Replaces: `HoldToConfirmButton`, and the hold fills in `Features/Companies/CompanyCloseButton.swift`, `Features/Companies/GroupBoardroom.swift` and `Features/World/CivicHoldButton.swift`.

### 6.4 Chips, pills, figures

**`MBChip(title:icon:isSelected:)`**: an answer or a filter. Height 32 (44 hit area), capsule, side padding 12. Rest: `mbGlass(Capsule())` (below iOS 26 flat `MB.well`), inner top-left line `MB.cardTopLight`, text `buttonS` in `MB.ink`. Selected: fill `MB.selectedTop`, 1 pt ring `MB.selectedEdge`, text `MB.brass`, no glow. Pressed 0.97. Feedback `tick` / `tap`. Traits `.isButton`, `.isSelected`. Replaces `Chip`, `ChoiceCard`, `BudgetChip`, `HealthChip`, `StatusChip`, `RoleScopeBadge`.

**`MBPill(text:direction:)`**: a change pill. Height 18, capsule, padding 6 / 8. `.up`: fill `MB.gain` @16%, 1 pt `MB.gain` outline, text 11/800 in `MB.gain`, a 7 x 6 up triangle, no shadow. `.down`: the same in `MB.loss`, down triangle. `.flat`: fill `MB.well`, text `MB.inkSoft`, no triangle. Accessibility label is the spoken change ("up 28,000 pounds"). Replaces `ArrowAmount`, `StockArrow`, `StockTriangle`, `ChangeNote`, `AcctPill`.

**`MBStatusPill(text:state:)`**: a state with a dot. Height 20, capsule, padding 6 / 8; `mbGlass(Capsule())` over a picture (below iOS 26 `MB.statusPillFill`), flat `MB.well` elsewhere; edge `MB.hairStrong`; a 6 pt dot in its state colour (no glow; `.live` pulses its opacity, 7.8); text 11/700 in the dot's colour. States: `.ok` `MB.gain`, `.tight` `MB.caution`, `.bad` `MB.loss`, `.closed` `MB.inkFaint` (no glow), `.live` `MB.brassHi` (the dot pulses, 7.8). Label "Status: Healthy". Replaces `StructureHealthPill`, `ListingPill`, the status dot and word in `CompaniesView`. A chat status ("Needs decision", "Resolved") uses the same pill (6.16).

**`MBTag(text:)`**: the line above a moment ("New contract · 2 Feb 2027"). Height 24, capsule, fill `MB.brassWash`, edge `MB.brassWashEdge`, a 6 pt `MB.brass` dot, text `overline` in `MB.brass`.

**`MBSeal(text:)`**: the stamp that lands on a deal (Signed, Sold, Listed, Won, Filled, Approved, Paid). Height 26, capsule, padding 4 / 10. A gold-outline stamp: fill `MB.brass` @14% over the card, a 2 pt `MB.brass` outline, text `overline` weight 800 in `MB.brass`, a leading 16 pt check disc (1.5 pt `MB.brass` outline, check in `MB.brass`). No solid gold, no gold shadow and no sheen. Entrance is `MBMotion.sealLand` (7.2). `tone: .alarm` swaps the fill for `MB.alarmLo` with a 1.5 pt `MB.alarm` edge and text `MB.alarmInk` (Bankrupt, Seized; contrast 9.17 : 1). Label "Seal: Signed".

**`MBBadge(count:)`**: a count. Min 18 x 14, capsule, fill `MB.loss`, text 11/800 `MB.lossInk` (monospaced), 2 pt ring `MB.ground`, no shadow. Shows "9+" above 9. When the count rises it scales 1.0 to 1.18 to 1.0 on `MBMotion.reward`. Replaces `RedBubble`.

**`MBMoney(amount:currency:role:kind:)`** (`MBMoney.swift`): static money text with the small raised sign (3.4). `kind`: `.amount` (no sign, `MB.inkBright`), `.change` (signed, `MB.gain` / `MB.loss` / `MB.inkSoft` at zero), `.cost` (no sign, `MB.ink`). Replaces `Figure`, `Stat`, `FigureCard`, direct `store.money(...)` text.

**`MBHeroFigure(label:amount:currency:unit:delta:deltaCaption:)`**: the large figure block for a worth that is not on a bank card (a company worth under its trade hero, a recap headline). Top to bottom: label `cardTitle` in `MB.ink`; `MBRollingFigure` in `heroFigure` with the raised sign and the unit (`caption` 12/600, tracking 0.08 em, `MB.inkFaint`, 8 pt gap); a row with `MBPill` and a `caption` ("in 30 days"), gap 8. `lineLimit(1)`, `minimumScaleFactor(0.6)`. Accessibility: one element, "Net worth, 16,307,103 pounds, up 28,000 pounds in 30 days". Replaces `HeroFigure`, `OverviewFigureCard`, `Font.hero` call sites.

**`MBRollingFigure(value:currency:role:kind:)`** (`Design/Motion/MBRollingFigure.swift`): a figure that rolls when `value` changes and on first appearance (from 0 inside moments and recaps; from the previous value everywhere else). Recipe in 7.6. Replaces `CountedFigure`, `CountingText`, `RollingMoney`, `LiveFigure`, `MoneyFlash`, `moneyFlash(_:)`, `CountingNumber` (`Features/Store/StoreFx.swift`), `HeldValue`.

**`MBDeltaLabel(amount:currency:)`**: the small signed label that rises from a figure when it changes: `smallFigure` in `MB.gain` or `MB.loss`, starts 2 pt above the figure's top-right, rises 12 pt and fades over 900 ms (7.6). Hidden from accessibility (the change is announced, 13.3). Replaces `TransferChipView`, `MotionOverlay`, `ChipFlight`, `MoneyTravel`, `moneyTravel(_:source:)`, `MoneyBurst`.

### 6.5 Charts and gauges (`Design/Charts/`)

**`MBGlowChart(points:range:labels:)`**: the hero chart.
- Anatomy (height is fixed at 104, width fills): left inset 16, plot right edge 82% of the width, value labels in the right 18%. Four dashed grid lines `MB.gridLine`. Area: a vertical fade of flat `MB.brass` @16% at the line to clear at the baseline, masked left to right from 45% to 100% opacity by 60% of the width. Line: monotone cubic through the points, stroke `MB.Stroke.chart`, round caps, flat `MB.litBrass`, no gradient, no glow stroke. Point rings on the weekly points: radius 3, fill `MB.ground`, stroke `MB.brass` 1.5. Today column: a 20 pt wide rounded rect (radius 10) behind the last point, flat `MB.brass` @8%; a dashed stem (1.5 on 3 off) `MB.brass` @50% to the baseline; the end dot: radius 4, flat `MB.brassHi` with a 2 pt `MB.ground` ring and a 10 pt halo (a flat disc `MB.brassHi` @30%, plus the glow `MB.glowHot`: this is the one glow of every chart screen, 1.3) that pulses (7.8); a "Today" pill under the stem (40 x 16, capsule, 1 pt `MB.brass` outline, text 11/800 `MB.brass`). Axis text `micro` in `MB.inkFaint`.
- Building blocks: one `Canvas` for grid, area, line and rings; there is no glow stroke. The end dot and its halo are separate small views so the pulse does not redraw the chart.
- States: loading (skeleton), empty (fewer than 2 points: a flat dashed line at mid height and the caption "Your chart starts tomorrow"), normal.
- Motion: first appearance draws on left to right in 0.6 s (`MBMotion.draw`); a new point extends the line and slides the window in 0.5 s `easeInOut`; a range change cross-fades the path in 0.25 s.
- Accessibility: one element, label "Net worth chart", value "From 15.9 million on 3 January to 16.3 million today, up 2.5 percent". It conforms to `AXChartDescriptorRepresentable` with one series.
- Replaces: `ChartFrame`, `ChartPalette`, `ChartKey`, the hero use of `LiveSparkline`.

**`MBSparkline(points:tone:)`**: 56 x 26 by default (width flexible). Line 1.6 pt flat `MB.brass`, no blurred copy; area flat `MB.brass` @14% to clear, masked from clear at the left to opaque at 55%; end ring radius 2.4, stroke `MB.brass` on `MB.cardBottom`. `tone: .gain` / `.loss` colours only the end ring. Draws on in 0.6 s on first appearance; grows one point with `SeriesShape`'s interpolation (the animatable shape moves from `Design/LiveSparkline.swift` into this file). Accessibility: hidden when it sits beside a figure that says the same thing; else label "Trend" and value "rising", "falling" or "flat". Replaces `Sparkline`, `LiveSparkline`.

**`MBRingGauge(value:label:tone:size:)`**: a ring that fills. Sizes 24, 36, 56, 80. Track `MB.hair`, fill `MB.brassHi` (or `MB.gain`, `MB.caution`, `MB.loss` by `tone`), round caps, starts at 12 o'clock, clockwise; line width `MB.Stroke.gauge` at 36 and above, 2.6 at 28. Centre: the value as `cardFigure` (56, 80) or `smallFigure` (36), nothing at 24. The fill settles to its value on `MBMotion.gauge` on first appearance and on change. `style: .segments(n)` draws n separate arcs with 6 degree gaps (the day dial, escrow stages, shield segments). `style: .thinning` is the expiry ring: full at the start, emptying as time runs out, `MB.caution` under 25%. Accessibility: label = `label`, value "62 percent". Replaces `Meter`, `RateBar`, `ProgressLine`, `ThinProgress`, `GoldRingMark`, every `ProgressView`.

**`MBBarSlots(values:labels:currentIndex:)`**: seven day slots (or any 2 to 12 slots). Each slot 18 wide, 34 high, radius `MB.Radius.slot`, fill `MB.well`, edge `MB.hairFaint`; a filled part from the bottom: past slots `MB.brassDimTop`, the current slot `MB.litBrass` (a data bar: no highlight, no shadow); the current slot's edge is `MB.selectedEdge`; future slots empty. Label under each: `micro`, `MB.inkFaint`, the current one `MB.brass`. Fills grow from 0 on `MBMotion.gauge`, 35 ms apart. A negative day fills from the bottom in `MB.loss` @70%. Accessibility: one element, "This week: Monday 1,200 pounds, Tuesday 3,283 pounds, 5 days to come".

**`MBTermCapsules(total:done:)`**: a row of capsules for a term (12 months of a contract). Each flexible width, height 6, radius `MB.Radius.tick`, gap 4; empty: `MB.brass` @10% with edge `MB.brassWashEdge`; done: `MB.litBrass` (a data bar), no shadow. Appear in sequence 35 ms apart. Accessibility: "1 of 12 months".

### 6.6 The card grid (decision 4.4): `MBCardGrid` (`Design/Components/MBCardGrid.swift`)

- Purpose: the layout of Home and of every dashboard screen.
- Anatomy: two columns. Column width = (container width - 2 x `MB.Space.page` - `MB.Space.gutter`) / 2. An item spans `.full` or `.half`. Row gap and column gap `MB.Space.gutter` (12). Heights by `MBGridItem.Kind`: `.hero` the bank card (`MBBankCard`, 300 wide by 189 high, centred, 5.8), `.half` 124, `.wide` 148 (a full-width picture card), `.strip` 56, `.fit` (the item's own height, full width only). A section of the grid holds at most 4 cards (1.1.2); a screen never fills past 72 percent of its height with cards.
- Building blocks: `struct MBGridItem: Identifiable, Equatable { let id: String; var span: Span; var kind: Kind; var priority: Int }`; a custom `Layout` (`MBGridLayout`) that places items in array order, putting two consecutive `.half` items side by side and giving a lone `.half` the full width; each cell carries `matchedGeometryEffect(id: item.id, in: gridNamespace)`. The grid is not lazy: it holds at most 14 items.
- Order on Home (top to bottom). The order is computed in the Home summary struct (14.2), never in `body`:
  1. The card an alarm is about (while the alarm is unanswered).
  2. The net worth bank card (`MBBankCard(.net)`, `.full`, `.hero`), then the chart card: `mbCard`, `.full`, `.fit`, an `MBGlowChart` 104 high with the `MBSegmented(.range)` switch under the card's title.
  3. Decision entry cards (`MBDecisionCard`, `.full`, `.fit`), soonest expiry first, at most 2; each opens its chat (6.16); further ones collapse into one `.strip` card "3 more decisions" that opens the Inbox.
  4. Event cards (`MBEventCard`, `.full`, `.fit`), newest first, at most 3; further ones collapse into one `.strip` card.
  5. This-week card and rewards card as two `.half` items. The rewards card exists only when at least one reward is ready; without it the this-week card is `.full` `.half`-height.
  6. Company cards sorted by attention score, highest first; ties by larger absolute weekly profit, then by company id.
  7. The first-week goal card or the current goal card (`.strip`).
  The Next day bar is not in the grid; it is pinned above the tab bar.
- Attention score of a company card: 100 if an unanswered alarm names it; 60 if its status is trouble (cash below zero, or a loss on each of the last 3 days); 30 if its status is tight; 10 if an event card of today names it; else 0.
- Resizing: a company card with score 60 or more is `.full` `.wide` (picture band 76, sparkline 104 wide, one extra `caption` line that says why). All others are `.half`. At most 2 company cards are `.wide` at once; the third and later stay `.half`. More than 8 company cards: show the first 7 and one `.half` card "All companies (N)".
- When the order or a size may change: only (a) at beat 1.05 s of the day turning (7.7), (b) when a decision or event card is inserted or removed, (c) when an alarm is raised or answered. Never while the player is touching or scrolling the grid: a change that arrives during a touch waits until 300 ms after the touch ends.
- How it moves: `withAnimation(MBMotion.enter)` around the swap of the item array; cells travel by matched geometry; an inserted card uses the card entrance (7.3); a removed card uses the card exit. No stagger on a reorder. At most one reorder per 600 ms; later changes are merged into the next one.
- There is no edit mode and no drag.
- Dynamic Type at `.accessibility1` and larger: one column; every item is `.full`; heights become `.fit`.
- Accessibility: reading order is the visual order; after a reorder VoiceOver focus stays on the card it was on.
- Replaces: the `ScrollScreen` + `LedgerSection` + `CardSection` stacks on Home, Company overview, Bank, Stats; `StatStrip`, `KeyFigures`, `FigureStrip`, `FigureRow`, `OverviewTable`, `PageGroup`, `MoreBlock`, `EntityCard`, `AcctPanel`, `Card`, `LedgerSection`, `CardSection`.

### 6.7 People and objects

**`MBPortrait(face:mood:size:)`** (`MBPortrait.swift`): a person.
- Anatomy: a circular face image through `MBArt` (`.face(FaceKey)` from `Design/FaceSheet.swift`, or `.avatarHead` for a player), background #241E17, `brightness(0.12)`; a mood ring around it (`MB.Stroke.rim`, gap 2 pt from the face): track `MB.hair`, fill by mood from 0 to 1: under 0.34 `MB.loss`, under 0.67 `MB.caution`, else `MB.gain`; the ring is trimmed to the mood value, round cap, starts at 12 o'clock. `mood: nil` draws a full `MB.hairStrong` ring.
- Sizes: `.xs` 24, `.s` 32, `.m` 48, `.l` 80, `.hero` 128 (people events, decision 5.3, and the chat header at `.m`).
- States: rest; pressed (0.97); leaving (saturation 0, opacity 0.5); new (ring flashes `MB.brassHi` once, 0.6 s); a count overlay "+12" for grouped staff (a `MB.chromeTop` circle with `smallFigure`).
- Accessibility: "Maria Lopez, shop manager, mood good", mood words: low, fair, good.
- Replaces: `ThumbnailView` kind `.person`, `StructureAvatar`, `PeopleSheet`'s avatars, `AvatarHead` call sites in lists (the head is a cached flattened image, 14.3).

**`MBCrestWell(art:size:)`**: a company or rival crest in a dark well. Sizes 40 (the picture badge, case `s44`) and 64 (case `s78`); the case names are stable identifiers (15.2 rule 6). Circle fill flat `MB.portraitWell`; rim `MB.Stroke.rim` flat `MB.brass`; a 2 pt ring `MB.ground` @80% outside; no shadow; the crest image inset 13%. Rival logos from `Resources/art/cells/logos` are shown in the same well after the cream background is removed (11.4). Replaces `LogoBadge`, `ThumbnailView` kind `.logo`, `LedgerSeal`.

**`MBObjectCard(picture:name:detail:gauge:status:)`** (decision 7.3): a machine, vehicle, property or stock line.
- Anatomy: a `.half` picture card (5.7) with the object's real picture; below the band: name `name`; detail `caption`; bottom-right `MBRingGauge` size 36 (wear, occupancy, stock level) with its `micro` label under it; top-right `MBStatusPill`.
- States: rest; pressed; needs service (gauge `MB.caution` or `MB.loss`, pill `.tight` / `.bad`); servicing (the gauge sweeps back up on `MBMotion.gauge` with haptic `stamp` and sound `stamp` at the top); disabled; loading.
- Accessibility: "Delivery van, wear 62 percent, needs service".
- Replaces: equipment, vehicle and property rows built from `LedgerRow` + `ThumbnailView`, `SlotImage`.

**`MBTradeHero(summary:)`** (decision 7.1): the hero card that opens every company page.
- Anatomy: `.full`, height 206. Picture band 0.42 x width with the trade's premises picture, warm graded (5.7); `MBCrestWell` 64 overlapping the band's bottom-left by half; top-right `MBStatusPill` (`.ok` "Open", `.closed` "Closed", `.tight` "At capacity"); kind line "Café · London"; company name `screenTitle`; `MBHeroFigure` (worth) at the left; the signature gauge at the right: `MBRingGauge` size 56 with a `caption` under it. The company's own card (`MBBankCard(.company)`, 6.15) may sit under the hero as its worth and cash card.
- Signature gauge by trade family (the `family` field of `Resources/Content/trade_icons/trade_icons.json`, ten values):

| Family | Trades | Gauge label | Value shown |
|---|---|---|---|
| `venue` | cafés, restaurants, bars, hotels, gyms | Covers served (hotel: Rooms let; gym: Members) | Today's customers / capacity for trades that trade daily, else last week's |
| `retail` | shops, car dealers, used cars | Shelves full (car dealer and used cars: Cars on the lot) | Stock on hand / stock capacity |
| `svc` | services, consulting, software | Hours booked (Booked when the trade's unit is not hours) | Staff hours sold / hours available; for trades with a build, build progress |
| `prod` | production, farms | Line running (salmon: Ready to harvest) | Output / machine capacity |
| `logi` | haulage, logistics | Vehicles out | Vehicles on a job / fleet |
| `project` | builders, project trades | Jobs on site (developers: Units sold) | Active projects / crew capacity |
| `rent` | property, rentals | Let | Units let / units owned |
| `fin` | banks, finance | Book in use (insurer: Claims to premium; fund: Of high-water mark) | Money lent or invested / funds |
| `energy` | energy | Output (oil and gas: Fields producing) | Output / installed capacity |
| `club` | clubs | Stadium full | Attendance / stadium capacity |

- It is the zoom destination of the company card (7.4): the picture, name and worth figure are the travelling parts.
- Accessibility: one header element "Albionstone Partners, café in London, open, worth 37,400 pounds", then the gauge.
- Replaces: the top of `CompanyOverview` (label, 42 pt serif figure, key-figure grid), `ScreenBackdropFill` as the only trade identity.

### 6.8 Decisions and events on Home

**`MBDecisionCard(summary:onOpen:onLater:)`** (decision 4.5): the entry on Home that opens the decision's chat (6.16). It does not hold the answers.
- Anatomy: `mbCard`, `.full`, `.fit`, at most 5 elements. Row 1: `MBPortrait(.m)` of the sender with an expiry ring in place of the mood ring (`MBRingGauge` style `.thinning`); sender name `name` and role `caption`; the company as a `caption` at the right. Row 2: the question, `body` in `MB.ink`, at most 3 lines. Row 3: `MBSecondaryButtonStyle(.regular)` "Reply" (opens the chat) and `MBPostponeButtonStyle(.regular)` "Later" (leaves the decision for the next day without opening the chat).
- States: asked; pressed (the card scales 0.97 and the chat grows from it, 7.4); resolved good: after the chat closes, the card folds to a single line (height animates to 52 on `MBMotion.enter`) with a `MB.gain` dot, the outcome sentence in `caption`, and any amount as `MBRollingFigure`; haptic `outcomeGood`, sound `outcomeGood`; resolved bad: the same with `MB.loss`, haptic `outcomeBad`, sound `outcomeBad`; the line stays until the next day turn, then leaves with the card exit. Expiring (under 25% of the time left): the ring is `MB.caution`. Expired: the card folds to a `MB.loss` line "No answer in time" with the applied result.
- The answers, their consequence lines and any hold to confirm live in the chat (6.16). The card never opens a sheet.
- Accessibility: header "Decision from Maria Lopez, shop manager, expires in 2 days"; the question; the buttons "Reply" and "Later".
- Replaces: `HomeDecisionPopup`, `DecisionPopup`, `OutcomePopup`, `DecisionChoices`, `DecisionAnswerButton`, and the opened view of the older decision card (a chat, 6.16).

**`MBEventCard(event:)`** (level Card, 10.1): a notable event in the grid, in its family's style.
- Anatomy: `mbCard`, `.full`, `.fit`, min height 76. Leading: a 40 pt `mbWell` circle with the family glyph (10.3) in the family's tone, or an `MBPortrait(.m)` for people families, or an `MBCrestWell` 40 for rival and deal families. Title `name`; one sentence `caption` (2 lines); trailing `MBMoney` (`cardFigure`, `.change`) when the event has an amount. A 2 pt accent line down the leading edge in the family's tone. A large payment (size XL, 8.3) uses `mbCard` with the edge replaced by `MB.brassEdge` (the gold-edged card of decision 5.2).
- States: arriving (card entrance, haptic `cardLand`, sound `toast`); rest; pressed (opens the related screen by the grow transition); dismissed by swipe left (card exit to the left); it leaves by itself at the second day turn after it arrived.
- Accessibility: "Fine: food safety inspection, down 1,200 pounds. Button."
- Replaces: `HomeAlertPopup`, the plain `NoticePopup` for non-routine news, report-only lines for notable events.

**`MBToast`** and **`MBToastHost`** (`Design/Events/MBToast.swift`; level Toast, 10.1)
- Anatomy: a capsule at the top, 8 pt under the safe-area top, side margin `MB.Space.page`, min height 40, max width 400. `mbGlass(Capsule())` (below iOS 26 flat `MB.chromeTop`), edge `MB.brassEdge`, lift `.chrome`. Leading 6 pt flat dot in the tone colour, no glow (good `MB.gain`, bad `MB.loss`, warn `MB.caution`, info `MB.info`, neutral `MB.brassHi`); text `caption` weight 600 in `MB.ink`, 2 lines; optional trailing `smallFigure` amount.
- Behaviour: shows for 2.0 s, plus 0.4 s for each 40 characters over 40, at most 4.0 s. A tap dismisses it (or opens its link when it has one). A swipe up dismisses it. It never takes touches away from the screen outside its own frame. At most two are visible, the newer under the older, 6 pt apart. Rules for the queue are in 10.2.
- Motion: toast entrance and exit (7.3).
- Feedback: sound `toast` and no haptic for good, info and neutral; haptic `refuse` and sound `refuse` for bad and warn (a refusal).
- Accessibility: posted as an `AccessibilityNotification.Announcement` with the text; the visible toast is not focusable. With VoiceOver running the display time is doubled.
- Replaces: `Toast`'s modal rendering, `NoticePopup` (plain), `OutcomePopup` after confirmed actions, `InlineMessage`, `LinkRewardBanner`'s slide-in, and the dropped messages of `GameStore.show(_:tone:)`.

**`MBMorningCard(summary:)`** (`Design/Events/MBMorningCard.swift`; decision 4.2)
- Anatomy: `mbGlassCard`, width = screen - 40, rises from the bottom over the dimmed Home (`MB.scrim` @40%), bottom edge 16 pt above the tab bar. A 36 x 5 grabber `MB.hairStrong` at the top. Title: the date, `cardTitle`; then a 2 x 2 grid of tiles (each `mbWell`, height 76): "Profit today" (`MBRollingFigure`, `cardFigure`, `.change`), "Best company" (crest 24 + name + figure), "Coming up" (one line + `micro` date), "Needs you" (count of open decisions and alarms; tap scrolls Home to the first). A quiet day (no decision, no event of level Card or higher, profit within 10% of the 7-day average) shows two tiles in one row.
- Dismiss: swipe down (follows the finger; lets go past 80 pt or a 300 pt/s fling) or a tap outside. No button. It dismisses by itself after 8 s without a touch.
- Feedback: haptic `cardLand` when it settles; no sound (the day turn has just played).
- Accessibility: a modal region (`accessibilityAddTraits(.isModal)`) with an escape action (two-finger scrub) and a "Dismiss" custom action; each tile is one element.
- Replaces: `DailyReportPopup` (`Features/Reports/MorningBriefing.swift`), `DayCloseView`.

### 6.9 Moments and alarms

**`MBMomentStage`** and **`MBMomentCard(moment:)`** (`Design/Events/MBMoment.swift`; level Moment; decision 5.4)
- Stage, bottom to top: `MB.groundDeep`; the painting when the moment has one (`MBArt(.painting(id))`, aspect fill, top-aligned, opacity 0.55, masked to clear from 55% to 85% of the height); `MBRays` (faint, decision 5.4); `MBGoldDust` far; `MBTag` at y = 78; title `momentTitle` at y = 113 in flat `MB.inkBright`, no shadow; the card (320 x 330 at y = 234 on a 390 x 844 screen; on other sizes: width = screen - 60, vertically centred in the space between the title and the copy); `MBGoldDust` front; copy `body` weight 500 in `MB.inkSoft` with names and figures in `bodyStrong` `MB.ink`, centred, 30 pt side margins; a `.large` `MBPrimaryButtonStyle` "Continue" (the one main action of the stage) with the trailing arrow circle, `MB.Space.page` side margins, 48 pt above the bottom.
- Card (`mbGlassCard`), common parts: two `MBCrestWell` 64 overlapping the top edge by half (left 25 pt in: the player's company; right 25 pt in: the other party); the gold thread between them (a cubic from crest to crest sagging 27 pt, stroke `MB.Stroke.thread`, flat `MB.brass`, drawn in with `trim`; no blurred copy, no echo); `MBSeal` centred at y = 20; names row at y = 46 (`name` + `overline` role line in `MB.inkFaint`); label `overline` in `MB.brass` at y = 106; the figure `MBRollingFigure` in `displayFigure` (flat `MB.inkBright`, no shadow) with the raised sign; the underline (270 wide, a 2 pt flat `MB.brass` stroke that draws in, no blurred copy, no glint); a `caption`-size per line (13.5 becomes `caption` weight 600); a well at the bottom (52 high) with a two-sided row and `MBTermCapsules` or another strip.
- Layouts, `enum MBMomentLayout` (eight; all share the stage and the card shell):

| Case | Seal | Left / right crest | Figure label | Bottom well |
|---|---|---|---|---|
| `.contract` | Signed | Company / client | Contract value | Term and `MBTermCapsules` |
| `.tender` | Won | Company / awarding body | Award value | Start date and length |
| `.sale` | Sold | Company / buyer | Sale price | What the player keeps after debt and tax |
| `.listing` | Listed | Company / exchange glyph in a well | Value at listing | Shares kept and float |
| `.exit` | Exit | Startup / acquirer | Your stake pays | Multiple on money in ("2.3x") |
| `.trophy` | Won | One centred well, 80 pt, with the trophy art | Reward | Trophy ladder position |
| `.threshold` | none (the tag carries it) | One centred well with the player's portrait | Net worth | Next threshold and the distance to it |
| `.rank` | none | One centred well with the level number or rank glyph | Level reached, or the reward | What it unlocks (up to 2 lines) |

  Other moments reuse these: loan approved uses `.contract` with seal "Approved" and the bank's crest; a founding uses `.contract` with seal "Founded", one crest and the start-up cost; a hire is not a moment (decision 5.3).
- Choreography: 7.2 (`momentRise`). The entrance, haptics and sounds start only when the stage becomes visible, never while it waits in the queue.
- Dismiss: Continue, or a tap anywhere after the choreography has finished; a tap during the choreography skips to its last frame.
- Accessibility: modal; focus lands on the title; the card is one element announced as "Contract signed. Hughes Ltd and Thomas Services. Contract value 48,000 pounds a year. 12-month term, February 2027 to January 2028."; then Continue.
- Replaces: `FullScreenCelebration`, `CelebrationPopup`, `UnlockPopup`, `GoldReveal`, `ConfettiBurst`, `ConfettiPiece`, `confettiBurst()`, the luxury `NoticePopup`.

**`MBAlarmCard(alarm:)`** (`Design/Events/MBAlarm.swift`; level Alarm; decision 5.5)
- Stage: `MB.alarmGround`; `MBGoldDust` far only, at 40% opacity; no rays. The Home grid behind is desaturated (`saturation(0)`) before the stage covers it (7.2 `alarmStrike`).
- Card: `mbGlassCard(edge: .alarm)` with shadow `MB.alarmGlow`. Top: a 56 pt well with the crisis glyph (10.3) in `MB.alarmHi`; title `momentTitle` in `MB.alarmInk` (the event's own title, never a shared one); the company as crest 40 + `name`; "What it costs" label `overline` and the cost as `MBRollingFigure` in `displayFigure` rolling down in `MB.loss`; one `body` paragraph; then the choices: each an `MBSecondaryButtonStyle(.regular)` full width with its cost at the right (`MBNegativeButtonStyle` for a refusal, `MBPostponeButtonStyle` for a delay), the recommended one `MBPrimaryButtonStyle`; an irreversible choice is an `MBHoldButton(tone: .danger)`.
- It cannot be dismissed by a tap outside or a swipe. It must be answered. A notice with no choice has one button, "Understood".
- Feedback: haptic `alarm`, sound `alarm` when the card lands.
- Accessibility: modal; announcement "Alarm: " + title; choices are buttons with their costs in the label.
- Replaces: `RedAlertPopup`, `HomeAlertPopup` for crises, `ErrorPopup`'s look (an error uses `MBSheet` with tone bad, not the alarm).

### 6.10 Sheets, confirms, receipts

**`mbSheet(isPresented:title:detent:content:)`** and **`mbSheet(item:...)`** (`Design/Components/MBSheet.swift`)
- Purpose: what replaces `CenterSheetFrame` and the roughly 200 uses of `.centerSheet`, `GamePopup` and `.hostedPopup`. A sheet is for a task the player chose to start (a form, a detail, a picker). It is never used to tell the player that something happened: that is a toast, a card, a moment or an alarm (10.1).
- Anatomy: a bottom sheet. Card radius `MB.Radius.stage` on the top corners, 0 on the bottom, full width, `mbGlass(shape, strong: true)` (below iOS 26 flat `MB.glassFillStrong`), edge `MB.cardEdge`, lift `.stage`. Over `MB.scrim`. Grabber 36 x 5 `MB.hairStrong`, 8 pt from the top. Header: title `cardTitle` centred, `MBRoundButton(icon: .close)` at the right. Content scrolls inside. Optional pinned footer (`mbSheetFooter { }`) holding one main action and at most one quiet button, above the safe area, separated by `MBHairline`.
- Detents, `enum MBSheetDetent`: `.fit` (content height, at most 92% of the screen), `.half` (55%), `.full` (92%).
- Behaviour: one sheet at a time. A flow with several steps is one sheet whose content changes with a horizontal cross-slide (12 pt, `MBMotion.enter`); a sheet never opens a second sheet (decision 7.2). Drag down on the header or on content scrolled to its top follows the finger; lets go past 110 pt or a 260 pt/s fling. A tap on the scrim closes it unless `mbSheetLocked()` is set. With the keyboard up, the first tap outside only hides the keyboard.
- Implementation: one overlay host at the root (`MBSheetHost`, NEW, `Design/Components/MBSheetHost.swift`) owned by `@Observable final class MBSheetCenter`; a view registers its sheet with a `PreferenceKey` (no hidden `UIView`, no main-queue hop), and the content closure is built once, in place, so it keeps its environment. Height is measured with `onGeometryChange`, so content is built once, not twice.
- States: presenting, presented, dragging, locked, loading (content shows its skeleton), keyboard.
- Feedback: haptic `open` when it settles, `close` when it is dismissed by drag or tap; no sound.
- Accessibility: modal trait; focus moves to the title; escape gesture closes; Dynamic Type: at `.accessibility1` and larger every sheet is `.full`.
- Replaces: `CenterSheetFrame`, `CenterSheetSize`, `centerSheet(isPresented:...)`, `centerSheet(item:...)`, `centerSheetTitle(_:)`, `popupFooter(_:)`, `centerSheetLocked(_:)`, `GamePopup`, `PopupHeaderRow`, `PopupCloseButton`, `PopupGlass`, `PopupIconRing`, `PopupBody`, `PopupSection`, `PopupActionBar`, `PopupStack`, `PopupStep`, `PopupHost`, `PopupHostLayer`, `PopupRegistration`, `HostedPopupModifier`, `PopupCarriedEnvironment`, `PopupQueue`, `PopupPriority`, `PopupEntrance`, `PopupSizing`, `PopupLayout`, `PopupCategory`, `PopupTone`, `PopupRole`, `PopupVariant`, `PopupSpace`, `PopupRadius`, `InfoSheetButton`, `InfoLine`, `InfoPopoverButton` (help text becomes an `.fit` sheet opened by `MBRoundButton(icon: .info)`), the three system `.sheet`s and the 42 `Menu`s (a menu becomes a `.fit` sheet of `MBRow`s).

**`mbConfirm(_ pending: Binding<PendingAction?>)`** (`Design/Components/MBConfirm.swift`)
- Purpose: confirm a spend or an irreversible act. Keeps `PendingAction` and `ConfirmThreshold` (both move into this file unchanged, including the "ask below" skip).
- Anatomy: an `.fit` sheet. The thing itself at the top (its picture through `MBArt` 56 pt, or a portrait, or a crest; an `MBIcon` in a well only when the action has no object); title `cardTitle` ("Buy an espresso machine?"); the amount as `MBMoney` in `bigFigure`; one effect line `caption`; an optional risk line in `MB.caution` or `MB.loss`; footer: `MBHoldButton` (destructive: `tone: .danger`, "Hold to sell"; a spend above 10 times the "ask below" limit: `tone: .gold`, "Hold to pay") or the main action `MBPrimaryButtonStyle(.large)` for everything else; `MBQuietButtonStyle` "Cancel".
- On confirm: the sheet leaves; the amount rolls out of the cash figure wherever it is on screen (7.6); the result arrives as an `MBToast` (or an `MBReceipt` in the brand apps). There is no second card.
- Replaces: `ConfirmPopup`, `confirmAction(_:)`, `ConfirmActionModifier`.

**`MBReceipt(summary:)`** (`Design/Components/MBReceipt.swift`; decision 8.3): the end of every purchase in a phone app.
- Anatomy: `mbGlassCard`, width 280, centred over `MB.scrim`. Top: the brand's `MBAppIcon` 40 and name; `MBSeal("Paid")`; item rows (name `caption`, amount `smallFigure`), `MBHairline`, total as `MBMoney` `bigFigure`; a `micro` line with the game date and a reference; a plain glass card with no perforated edge (decision 2.4 forbids paper and flying receipts).
- Behaviour: appears after `MBHoldButton` lands; the total rolls out of the cash figure in the header; dismisses on tap or after 3.5 s by fading to 0 and scaling to 0.96 in place (`MBMotion.fade`); the view that holds the purchase (the cabinet, the fleet row, the tab) plays one `edgeFlash`. It never travels.
- Feedback: haptic `sealThud`, sound `till`.
- Accessibility: announcement "Paid 1,299 pounds to TechPro"; the card is one element.
- Replaces: the per-app success pages, `PurchaseNoticeCard`'s look.

### 6.11 Game-specific cards

**`MBFounderCard(summary:stage:)`** (`Design/Components/MBFounderCard.swift`; decisions 6.2 and 9.3)
- Anatomy: aspect 1.586 : 1 (card proportions), width = screen - 40, radius `MB.Radius.card`. A flat `mbCard` with a guilloche: 24 concentric `MB.brass` @6% ellipses drawn once in a `Canvas`. Left: portrait 80 with level ring. Right: name `screenTitle`; country flag and name `caption`; trade line `caption`; "Founder since" + date `micro`. Bottom strip: net worth `cardFigure`, level, a strip of up to 5 trophy thumbnails (24 pt, radius `slot`). Bottom-right: the Ledger mark, `MB.brass` @40%. The founder card is the player's identity card; the net worth card on Home is the bank card (6.15).
- `stage`: `.blank` (all fields are dashed `MB.hair` outlines), `.filling` (each chosen field sets in with the row stagger; the name sets letter by letter, 30 ms a letter, through a `TextRenderer`), `.signed` (a signature path draws across the bottom in 0.6 s with sound `signature`), `.stamped` (`MBSeal("Founder")` lands, `sealThud`), `.live` (profile: the card at rest).
- Accessibility: one element: "Founder card. Alex, United Kingdom, café owner, level 25, net worth 16.3 million pounds."
- Replaces: `PlayerCard`, `PlayerCardFigure`, `CardPart`, `ProfileBadgeRow` on the profile top. It is fed by the existing `PlayerCardData` (built in `Features/Profile/OwnPlayerCard.swift`).

**`MBSeasonTrack(summary:)`** (`MBSeasonTrack.swift`; decision 9.4)
- Anatomy: a horizontal scrolling track. Rail: 6 pt capsule `MB.well` with `MB.hair` edge; the travelled part `MB.litBrass` (a data line). Tier nodes every 88 pt: a 40 pt `MBCrestWell`-style well with the reward thumbnail above the rail and the tier number (`micro`) below; claimed: a `MB.gain` check badge; claimable: rim pulses `MB.brassHi` (7.8) and an `MBChip` "Claim" under it; locked: saturation 0, opacity 0.5. Marker: a 16 pt `MB.ground` disc with a 2.5 pt `MB.brassHi` ring on the rail at the player's XP, with `MB.glowHot` (the one glow of the Season Pass screen). Header above: tier `cardFigure`, XP as `MBRollingFigure`, "Claim all" `MBSecondaryButtonStyle(.small)`.
- Motion: XP gained rolls the figure and slides the marker on `MBMotion.enter`; a claim lifts the reward 24 pt and scales it to 1.15 on `MBMotion.reward`; gold and cash then fade in place while the balance figure rolls (no travel, decision 2.4), and an item travels to the Store tab (0.3 scale, 0.42 s on `MBMotion.zoom`; 16.4.16); "Claim all" does this for each tier 80 ms apart, at most 8, the rest instantly.
- Feedback: `rewardRise` + sound `reward` per claim (one for the whole cascade).
- Accessibility: each node "Tier 12, 500 gold, ready to claim. Button."; the rail is one adjustable-free summary "Tier 11 of 50, 120 of 180 XP".
- Replaces: the tier list in `Features/Season/SeasonView.swift`.

**`MBBoardTable(summary:)`** (`MBBoardTable.swift`; decision 7.4)
- Anatomy: a `Canvas` table seen from above: a rounded rectangle 0.86 x width by 0.5 x width, radius 48, flat fill #1E1812, rim 2 pt `MB.brass` @60%. Seats around it as `MBPortrait`s, sized by share: 5% or less `.xs`, up to 20% `.s`, up to 50% `.m`, above `.l`; the player always sits at the bottom centre. A tally bar under the table: 8 pt capsule `MB.well`, an `MB.litBrass` data fill for Yes from the left, a `MB.inkFaint` fill for No from the right, a 2 pt `MB.ink` tick at 50% with the label "50%" `micro`.
- Motion: votes resolve one seat at a time, 220 ms apart: the seat's ring turns `MB.brassHi` (yes) or `MB.inkFaint` (no) with haptic `tick`; the tally sweeps to its new width on `MBMotion.gauge`; crossing 50% plays `sealThud` and lands an `MBSeal` ("Carried" or "Rejected") on the table.
- A dividend: the profit figure at the centre splits into `MBDeltaLabel`-style shares that move to each portrait (0.42 s, `MBMotion.zoom`, 60 ms apart) while each owner's figure rolls.
- Accessibility: summary element "Board vote: 62 percent yes, carried"; each seat "Dana Reyes, 18 percent, voted yes".
- Replaces: the vote lists in `Features/Companies/GroupBoardroom.swift` and `JointVentureMeetings.swift`.

**`MBNetworkMap(summary:)`** (`MBNetworkMap.swift`; decision 7.5)
- Anatomy: one `Canvas` in a `.full` card, height 0.7 x width. Nodes: gold discs, radius 6 to 18 by profit rank, flat fill `MB.brass`, no glow; a loss-making node has a `MB.loss` ring; the head office is a 20 pt `MBCrestWell`. Lines: 1 pt `MB.brass` @35% curves from node to supplier nodes (suppliers are 8 pt `MB.info` @70% discs at the rim). Positions come from the summary (a seeded force layout computed once per change of the node set, off the main thread), not from `body`.
- Motion: a new node drops in from 12 pt above with `MBMotion.enter`, then one ring pulse; a rule change sends one ripple (a ring expanding from the head office at 300 pt/s) and each node flashes as it passes; shipments are 3 pt `MB.brassSpark` dots travelling along the lines, one per line every 4 s, drawn in the same `Canvas` under `TimelineView(.animation(minimumInterval: 1.0 / 30))` (ambient: stops under the rules of 7.8).
- A tap on a node opens an `.fit` sheet with that location's `MBObjectCard`-style summary.
- Accessibility: the map is one element "Chain map, 6 locations, 3 suppliers"; below it, the same data as a list of `MBRow`s that VoiceOver reads (visually shown under the map as well).
- Replaces: the chain list in `Features/Companies/ChainView.swift` and `OrgMotion`'s pieces (`OrgArrivals`, `OrgEdge`, `OrgConnector`, `OrgConnectorShape`, `OrgPin`).

### 6.12 Empty, loading, locked (decision 10.1)

**`MBEmptyState(drawing:title:action:)`**: a gold line drawing (120 x 80, `MBGlyph` paths stroked `MB.Stroke.icon` in `MB.brass` @70%, drawn on in 0.6 s), one line of text `body` in `MB.inkSoft` (max 2 lines, centred), one action `MBSecondaryButtonStyle(.regular)`. `kind: .error` uses `MB.loss` @70% for the drawing and "Try again". The roughly 40 main screens pass their own drawing; all others use one of three shared drawings: `.nothingYet` (an empty tray), `.nothingFound` (a magnifier), `.error` (a broken link). Replaces `EmptyState`, `AcctNotice`, `NoteCard` as an empty filler.

**`MBSkeletonCard(kind:)`**: a card outline that shimmers while loading. `mbCard(lift: .flat)` with the content replaced by `MB.well` blocks in the layout of the real card (`kind` is an `MBGridItem.Kind`); a shimmer band (`LinearGradient` clear, #FFFFFF @6%, clear, 40% of the width) sweeps left to right every 1.4 s, linear. Under Reduce Motion the blocks pulse opacity 0.6 to 1.0 over 1.4 s instead. Accessibility: one element "Loading". Replaces `LoadingState`, the bare `ProgressView` at `Features/Root/RootView.swift:21`, `redacted` rows.

**`MBLockedCard(title:requirement:progress:)`**: a locked feature. `mbCard` with the real card's content drawn at 30% opacity and saturation 0 under a frost layer (`MB.cardBottom` @72%; no blur); centred: `MBIcon.lock` 22 in `MB.brass`, title `name`, the requirement `caption` ("Unlocks at level 12"), and an `MBRingGauge` size 28 or a 4 pt progress capsule showing how close the player is, with "Level 9 of 12" `micro`. Tap: haptic `refuse`, the card shakes 6 pt twice (0.3 s), no toast. Accessibility: "Startups, locked. Unlocks at level 12. You are level 9." Replaces `LockedBlock`, the locked `NoticePopup`, `TabContent`'s empty locked state.

### 6.13 Controls

| Component | Anatomy and states | Replaces |
|---|---|---|
| `MBSlider(value:range:step:marks:)` | Track 6 pt capsule `MB.well`; filled part `MB.litBrass` (a data line); thumb 24 pt `MB.ground` disc with a 2 pt `MB.brass` ring, 1.12 scale while dragging; marks (cost, market price) as 2 x 12 pt `MB.inkFaint` ticks with a `micro` label. Haptic `step` on each step, `detent` and a 1.0 to 1.2 thumb pulse on crossing a mark. Adjustable trait with increment and decrement | `LedgerSlider`, `BudgetPicker`, `BudgetMenu` |
| `MBSwitch(isOn:)` | 46 x 28 capsule; off: `MB.well` with `MB.hairStrong`; on: `MB.buttonTint` with a 1.5 pt `MB.brass` outline; knob 22 pt `MB.inkBright` disc (off) or `MB.brass` ring over `MB.ground` (on), slides on `MBMotion.pill`. Haptic `select`. Trait `.isToggle` | `LedgerSwitch`, `LedgerToggleStyle`, every `Toggle` |
| `MBStepper(value:range:)` | A 32 pt high capsule `MB.well`: `MBRoundButton` minus, the value as `rowFigure` (rolls), `MBRoundButton` plus. Holding a button repeats after 0.4 s every 80 ms. Haptic `step`. Adjustable trait | `StepperPill`, `ShopQuantity` |
| `MBField(text:prefix:suffix:message:)` | Height 44, radius `control`, fill `MB.well`, edge `MB.hair`; focused: edge `mbAccent.color` 1.5 pt; invalid: edge `MB.loss`, a 6 pt shake twice, message `caption` in `MB.loss`. Text `rowFigure` for amounts, `body` for words | `AmountField`, `TypedPriceField`, `LedgerField`, `AcctSearchField`, `popupField()` |
| `MBAppIcon(app:size:badge:)` | 12.3 | `AppIconTile`, `IconCircle` |
| `MBSpotlight` (decision 6.4) | A full-screen `MB.scrim` @70% with a hole cut around the target card (the card's frame grown 6 pt, radius `card`), the target's edge lit with `MB.brass` 1.5 pt and `MB.glowAction` (the screen's one glow), one line of advice `bodyStrong` in a `MBToast`-shaped capsule above or below it, "Skip" quiet button. The hole travels to the next target on `MBMotion.enter`. Touches pass through the hole only | `CoachMarks`, `CoachMark`, `GuideMarkView`, `GuidePointer`, `GuideHint` |
| `MBNewDot` | 6 pt flat `MB.brassHi` dot, no glow; appears at scale 1.4 settling to 1.0 on `MBMotion.enter` | `NewMarker`, `NewMarkerShape`, `NewGroupMarker` |

### 6.14 The in-game gallery (decision 0.3): `MBGallery` (`Design/Gallery/MBGallery.swift`)

- Reach: five taps on the version line of Settings (a DEBUG 1.5 s long press on the same line opens the admin screen), and the launch argument `-ui-open gallery:<section>`. The screen is `GalleryScreen` (`Features/Gallery/GalleryScreen.swift`) with `GalleryCatalog`, `GallerySection` and `GalleryEntry`; `Design/Gallery/MBGallery.swift` holds `GalleryPage` and `MBGalleryPage`, and `GallerySection.page` selects a page.
- It is an `mbScreen` with an `MBSegmented(.tabs)` of nine pages:

| Page | Content |
|---|---|
| Colour | Every token of section 2 as a swatch with its name and hex; rarity (both sets); accents; alarm; the five day phases (tap to apply to the ground) |
| Type | Every `MBTextRole` set in a sample line with its name, size and weight; one sample of `MBMoney` per figure role |
| Surfaces | `mbCard`, `mbFeatureCard`, `mbGlassCard` (both edges), `mbWell`, `MBPictureBand`, each lift |
| Components | Every component of section 6 in every state, with sample data from `MBSample` (NEW, static fixtures; no engine) |
| Motion | A list of every named animation of section 7 with a Play button; a speed control `MBSegmented` 1x, 0.5x, 0.25x, 0.1x that sets `MBMotion.speed`; a Reduce Motion switch that forces the reduced versions; the day turning on a sample grid |
| Haptics | One `MBRow` per `MBFeel` case: tap to play; the row shows the name and when it fires |
| Sounds | One `MBRow` per `MBSoundCue` case: tap to play; a three-way `MBSegmented` per row: Not heard, Approved, Redo (9.4) |
| Events | One row per line of the table in 10.4: tap to fire that event through `MBEventCenter` with sample data, at its real level |
| Meter | The frame-time and dropped-frame meter (decision 3.4), and a switch that keeps it as an overlay over the whole game |

- Replaces: `PopupGallery`.

### 6.15 The bank card: `MBBankCard` (`Design/Components/MBBankCard.swift`, with `MBCardChip` and `MBCardSheen`)

The net worth is drawn as a real credit card, 300 by 189 pt. It is the one gold-gradient object of a screen and the hero of Home. It replaces the net worth card on Home, the group value card on the Group tab and the balance hero of the Bank app (`HeroFigure`, `OverviewFigureCard`); a company's own page may show the company's card in the company's accent (`.company`).

**`MBBankCard(summary: MBBankCardSummary, style: Style, skin: MBCardSkin = .gold, onTap:)`** with `enum Style { case net, group, bank, company(accent: MBAccent) }`. `MBBankCardSummary: Equatable` (built by the screen's summary struct, 14.2) holds `label`, `amount: Double`, `currency: String`, `changeMonth: Double?`, `changeWeek: Double?`, `numberLine: String`, `holder: String`, `holderCaption`, `expCaption`, `expText`, `spoken`.

Proportions and size
- ISO/IEC 7810 ID-1: 85.60 by 53.98 mm, ratio 1.586 : 1. On Home and the Group tab the card is 300 pt wide and 189 pt high, centred in the content width (when the content width is below 300 pt the card takes it, left-aligned on the 20 pt margin). On the Bank app's hero the card may be 340 pt wide and 214 pt high. Corner radius 14 pt at 300 pt width, scaled by `width / 300`. The card is deliberately smaller than the content width: the empty ground around it is part of the design (1.1.2).
- The printed details are the card's surface, not elements (1.1.2). The card has three readable parts: the figure, its two changes, and the holder line.

Anatomy at the 300 pt reference (positions scale by `width / 300`; text keeps its type role and Dynamic Type; inset 18 on every side)

| Part | Position (x, y from the top-left) | Spec |
|---|---|---|
| EMV chip (`MBCardChip`) | 18, 14 | 30 x 23, radius 4. Fill a `MB.brassPale` to `MB.brass` gradient (part of the card's illustration), contact pads and lines 0.8 pt `MB.brassInk` @55% drawn once in a `Canvas`: a centre rounded rectangle, two vertical and two horizontal lines |
| Contactless mark | right edge 18, y 16 | `MBIcon.contactless`, 18 pt, `MB.inkBright` @70% |
| Label | 18, 46 | "Net worth" in `caption`, `MB.inkBright` @72% |
| Figure | 18, 58 to 88 | `MBRollingFigure` at 26 pt Light (`MBFont.custom(size: 26, weight: 300, figure: true, relativeTo: .largeTitle)`) with the raised sign, `MB.inkBright`, `minimumScaleFactor(0.6)`; the figure on the 340 pt Bank card is 26 as well |
| Change line | 18, 92 to 108 | Two capsules, height 16, fill `MB.groundDeep` @55%, text 11/700: "+£28k in 30 days" and "+£4,483 this week" in `MB.gain` or `MB.loss` with sign and triangle (meaning never depends on hue) |
| Card number line | 18, 116 to 130 | Grouped digits in `smallFigure`, tracking +0.14 em, `MB.inkBright` @90%: "2 COMPANIES  ••••  LEVEL 25". The company count and the level take the place of the number; `.group`: "5 COMPANIES  ••••  GROUP"; `.bank`: "••••  ••••  ••••  4821" (last four of the account number); `.company`: "CAFÉ  ••••  LONDON" |
| HOLDER | 18, 142 and 154 | Caption "HOLDER" in `micro` (`overline` treatment, `MB.inkBright` @65%), under it the player's name in `name`, uppercase, `MB.inkBright` |
| EXP | x = 58% of the width, 142 and 154 | Caption "EXP", under it the season end as MM/YY from the game date (the Season Pass end; the end of the game year when no season runs) |
| Ledger mark | right edge 18, bottom 17 | `MBIcon.ledgerMark`, 24 pt, `MB.inkBright` @85%, in the place of a network logo |

SwiftUI layers, bottom to top
1. `mbBankSurface(radius:)` (5.8): the gradient `MB.bankGold` with the lift `.card` and the guilloche.
2. `MBCardSheen` (the fine specular sheen): a static `LinearGradient` at 28 degrees (clear 0.0, `MB.bankSpecular` 0.20, clear 0.36) plus a narrow line (6% of the width, `MB.bankSpecular` @24%) at 0.46 and a `RadialGradient` of `MB.brassSpark` @14% at the top-left, all `.plusLighter`; no `Canvas`, no per-frame work. The moving sheen is the loop `sheen` (7.8): one crossing every 6 s, taking turns with the main action's shine.
3. The content layer: a `ZStack` over a `GeometryReader` that gives the scale; the figure is an `MBRollingFigure`, the change capsules are `MBPill`-sized views, the printed details are `MBCardChip`, `MBIconView` and `Text`.
4. The edge (5.8 layer 4).
5. The press layer: scale 0.98 on `MBMotion.pressDown`, back on `MBMotion.release`.

States
- Rest: the surface with the static sheen. Tappable (`onTap` non-nil): Home opens the Stats app and the Group card opens the group, by the grow transition (7.4); haptic `tick`.
- Updating: the figure rolls (7.6) with its delta label at the figure's top-right; the card edge flashes `MB.gain` or `MB.loss` (`edgeFlash`, 1.5 pt); the change capsules cross-fade.
- Loading: `MBSkeletonCard(kind: .hero)` at the same proportion.
- Negative worth: the figure shows the U+2212 minus; the surface does not change.
- Day turning: the figure rolls with `feedback: false`; the change capsules update at 0.85 s (7.7).
- Reduce Motion: no moving sheen; the static specular stays; the figure cross-fades. Low Power Mode: the moving sheen stops.
- `.company(accent:)`: the three gradient stops are the accent colour at 62%, 46% and 26% brightness, the same layers; the gold gradient is only used when the accent is brass, and never twice on one screen.
- Largest text sizes (`.accessibility1` and up): the card keeps its proportion, the number line and the EXP block are hidden, the figure may scale to 60%.

Accessibility: one element, "Net worth card, Alex. 16,307,103 pounds, up 28,000 pounds in 30 days and up 4,483 pounds this week. 2 companies, level 25. Valid until December 2027." with the button trait when tappable. The chip, contactless mark, mark, guilloche and sheen are hidden.

Contrast: `MB.inkBright` on each of `MB.bankGold1`, `MB.bankGold2`, `MB.bankGold3` is at least 4.6 : 1 (13.4).

Replaces: the net worth hero card of Home, the group value card, `HeroFigure` and `OverviewFigureCard` on the net worth and group screens, the Bank app's balance hero.

### 6.16 One chat system for all conversations (`Design/Chat/`)

Every conversation in the game is the same chat, drawn from the reference (`mockups/refs/`, `mockups/merged.png` middle phone): a header with a round badge, the name, the role in gold and a status pill; dark tonal bubbles with a gold name label and a small round initial badge for the other person; a gold-outlined bubble for the player's own lines; answers as full-width option cards with an icon badge, a bold title, a consequence line and a chevron; centred system lines; offer and figure cards inside the thread; and a composer for free text only where real players chat. No conversation is a popup, a sheet of steps or a speech-bubble variant of its own.

Used for: decisions from advisers and rivals; hiring and candidate talks; pay and contract negotiation with staff; manager reviews and executive search; board meetings and owner reviews; tender and volume-contract discussions; supplier negotiation; franchise talks; buyer talks when a company is sold; joint venture meetings; accountant and banker talks; Marketplace haggling between players; friend messages and gift notes; player-to-player deals (`MBTalkKind`, below).

Components (all NEW, files in `Design/Chat/`; each is a view unless it says model)

**`MBChatScreen(talk: MBTalk, onAnswer:onSend:)`** (`MBChatScreen.swift`): the screen. An `mbScreen`-style page without the standard header: `MBGround`, `MBChatHeader` pinned at the top, `MBChatThread` filling the middle, and at the bottom either `MBChatAnswerCards` (a talk that needs an answer) or `MBChatComposer` (free text) or nothing (a resolved talk, read-only). It opens by the grow transition from the entry that was touched (a decision card, a candidate card, a Marketplace row, an Inbox row) and Back shrinks into it (7.4).

**`MBChatHeader(party:role:status:title:)`** (`MBChatHeader.swift`): back `MBRoundButton(icon: .back, size: 40)` on the first row; on the second row the round badge (`MBPortrait(.m)` 48 for a person, `MBCrestWell` 40 for an institution, or an `MBIcon` in a 40 pt `mbWell` circle with a 1.5 pt `MB.brass` @40% ring, like the reference's briefcase), the name in `screenTitle`, the role in `caption` weight 600 in `MB.brass`, and at the trailing edge the status pill (the `MBStatusPill` recipe with a state label: "Needs decision" `MB.brass`, "Waiting" `MB.info`, "Resolved" `MB.gain`, "Closed" `MB.inkFaint`); on the third row a 16 pt status mark (`MBIcon`) and the thread title in `cardTitle`. Height about 136 below the safe area, side margin `MB.Space.page`, a `MBHairline` under it. The status pill cross-fades when the status changes ("Needs decision" to "Resolved", `MBMotion.fade`).

**`MBChatThread(messages:)`** (`MBChatThread.swift`): a `ScrollView` with a `LazyVStack`, side margin `MB.Space.page`. At the top a channel pill (capsule, `overline` in `MB.inkSoft` over `MB.well`, 1 pt `MB.hair` edge: "SECURE CHAT", "NEGOTIATION", "BOARD ROOM", "PRIVATE MESSAGE" by `MBTalkKind.channel`). Spacing: 4 between bubbles of one sender, 8 between different senders or kinds. It keeps the newest message in view (scrolls on `MBMotion.enter` after each insert unless the player has scrolled up more than 80 pt). Content scrolls under the pinned header and answer tray with a 16 pt scroll-edge fade.

**`MBChatMessage`** (model, `MBChatMessage.swift`): `struct MBChatMessage: Identifiable, Equatable` with `id: String`, `kind: Kind`, `sender: MBTalkParty?`, `text: String`, `offer: MBChatOffer?`, `figures: [MBChatFigure]`, `payTrack: MBPayTrackModel?`, `vote: MBChatVote?`, `day: Int` (the game day), `delivery: Delivery` (`.local`, `.sending`, `.sent`, `.failed`, for lines sent to a real player). `enum Kind { case theirs, yours, system, offer, figures, payTrack, vote }`.

**`MBChatBubble(message:)`** (`MBChatBubble.swift`): `.theirs`: left, max width 78% of the thread width (88% at `.accessibility1` and larger); above it the sender's name in `caption` weight 600 in `MB.brass`; fill `MB.cardFill`, 1 pt `MB.cardHair`; radius 18 with the bottom-leading corner 6; padding 12 horizontal and 10 vertical; text `body` in `MB.ink`; a round initial badge 24 pt (the sender's initial in `caption` weight 700 `MB.brass` on `MB.portraitWell`, 1.5 pt `MB.brass` @40% ring) at the bottom-left outside the bubble, shown on the last bubble of a run. `.yours`: right, max width 78%, fill `MB.buttonTintSoft`, a 1.5 pt `MB.brass` outline (the gold-outlined bubble), bottom-trailing corner 6, text `body` in `MB.ink`, no name and no badge; a `.sending` line is at 60% opacity, `.failed` shows "Not sent. Tap to retry" in `micro` `MB.loss` under it. `.system`: centred, `caption` in `MB.inkFaint` between two `MBHairline`s ("You chose Take the deal", "Contract signed").

**`MBChatOfferCard(offer:)`** (`MBChatOfferCard.swift`): an offer inside the thread: a flat `mbCard` (lift `.flat`), full thread width, at most 5 elements: kind line `caption` ("Offer from Thomas Services"), the figure as `MBRollingFigure` in `cardFigure` (the headline number, "£48,000 a year"), up to 3 `MBRow`-style detail lines (`caption` label, `rowFigure` value), an optional `MBTermCapsules`, and once decided an `MBSeal` ("Signed", "Declined" in `.alarm` tone only for a real loss). `struct MBChatOffer: Equatable` carries these fields. A counter-offer is a new offer card; the earlier one dims to 60% and its seal reads "Countered".

**`MBChatFiguresCard(figures:)`** (`.figures`): a flat `mbCard` with two to four `MBChatFigure` cells (`caption` label over `cardFigure` value, with gain or loss colour) in a row: skills of a candidate, margin and volume, tax and loan terms. Figures roll in on first appearance (`MBRollingFigure`, from the previous value when the thread already showed one).

**`MBPayTalk(track:)`** (`Design/Components/MBPayTalk.swift`): the `.payTrack` message. Two figures (their ask, your offer) slide toward each other along a 6 pt track (`MB.well`) with the gap shown between them; the offer marker is a 20 pt `MB.ground` disc with a 2 pt `MB.brass` ring; the player's offer is changed by dragging the marker or with the answer cards ("Meet in the middle", "Hold firm") and haptics `step` and `detent` as in `MBSlider`. It exists only inside a thread; there is no pay-talk sheet. `MBPayTrackModel` holds the two figures, the range and the marks (their last ask, cost, market rate).

**`MBChatVoteCard(vote:)`** (`.vote`): a flat `mbCard` with an `MBBoardTallyBar` and a row of `MBPortrait(.xs)` seats whose rings turn `MB.brassHi` (yes) or `MB.inkFaint` (no) one seat at a time, 220 ms apart; the result lands as an `MBSeal` ("Carried", "Rejected"). Board meetings, owner reviews and joint venture meetings use it; the full board table (6.11) is opened from it by a quiet "Show the table" button.

**`MBChatAnswerCards(options:onPick:)`** (`MBChatAnswerCards.swift`): the tray at the bottom: a flat tray (`MB.cardFill` at 4% over the ground, a 1 pt `MB.hair` top line, padding `MB.Space.l`) with the title "Choose your response" in `cardTitle`, a one-line consequence note in `caption` `MB.inkSoft` ("Your decision will change next week's cash."), and the options as full-width answer cards, gap `MB.Space.gutter`, at most 4 (more scroll inside the tray). An answer card: flat `mbCard`, min height `MB.Space.row` + 8, radius `MB.Radius.card`, padding 12 / 16; leading icon badge 40 (a `mbWell` circle with the icon in the role colour: positive `MBIcon.arrowUpRight` in `MB.brass`, refusal `MBIcon.close` in `MB.loss`, postpone `MBIcon.hourglass` in `MB.info`, neutral `MBIcon.chevron` in `MB.ink`); title in `name` (bold); the consequence line in `caption` (the real engine figure, for example "+£4,200 a week, margin down 3 points", money in `MB.gain` or `MB.loss`); trailing chevron 12 in `MB.inkFaint`. `struct MBChatOption: Identifiable, Equatable` (`id`, `title`, `consequence`, `role: .positive/.refusal/.postpone/.neutral`, `cost: Double?`, `holds: Bool`, `blockedReason: String?`).
- States: rest; pressed (0.97, `MBMotion.pressDown`); chosen (the card's edge turns `MB.brass` 1 pt for 150 ms while the others fade to 0.3, then the tray leaves with `sheetOut` and the player's `.yours` bubble arrives); costly (`holds` true, or the cost is over `ConfirmThreshold`): tapping the card turns it in place into an `MBHoldButton` of the option's role ("Hold to sign"); the answer is given when the hold lands; disabled (opacity 0.4, the reason in `caption` `MB.loss`; a tap plays `refuse`); loading (three dots in place of the chevron).
- Accessibility: the tray is a group labelled "Choose your response"; each card is one button "Take the deal. Plus 4,200 pounds a week, margin down 3 points."

**`MBChatComposer(text:placeholder:onSend:)`** (`MBChatComposer.swift`): only where real players chat (Marketplace haggling, friend messages and gift notes, player-to-player deals; `MBTalk.allowsFreeText`). An `MBField` (44 pt, growing to 4 lines, `limit` 280) with a trailing `MBRoundButton(icon: .arrowRight, label: "Send")` in the `.lit` outline; empty text disables it. Above the field, a row of `MBChip`s for structured moves (Make an offer, Send a gift, Accept). Sending plays haptic `press` and sound `tap`.

**`MBChatTyping`** (`MBChatTyping.swift`): the typing indicator: a `.theirs` bubble holding three 5 pt dots in `MB.inkSoft` pulsing 0.3 to 1.0 opacity, 0.9 s, 150 ms apart (the loading-dots rhythm of 6.3).

Thread model: engine talk results map into it

`struct MBTalk: Identifiable, Equatable` (`id`, `kind: MBTalkKind`, `party: MBTalkParty`, `title`, `status: MBTalkStatus`, `messages: [MBChatMessage]`, `options: [MBChatOption]`, `allowsFreeText: Bool`, `expiry: Date?`, `messageID: Int?`, `route: NavRoute?`). `enum MBTalkKind { decision, hiring, pay, review, board, tender, supplier, franchise, buyer, jointVenture, advisor, haggle, friend, deal }` with `channel: String` and a default icon. `struct MBTalkParty` (`name`, `role`, `face: MBArtKey?`, `crest: MBArtKey?`, `icon: MBIcon?`, `initial`). `enum MBTalkStatus { needsAnswer, waiting, resolved, closed }`.

A talk advances in steps. The engine's rules are not touched: each existing talk result (the candidate's reaction and new asking pay, a tender counter, a buyer's bid, a decision's outcome) is turned by one mapper per feature into an `MBTalkStep` (`messages`, the next `options`, the new `status`). `MBTalkRouter` (`Design/Chat/MBTalkRouter.swift`) is the only place that maps engine results and messages to talks (it sits beside `MBEventRouter`, 10.1): `talk(for message: Message, in state:) -> MBTalk?` for engine messages that ask a question, and `step(for result:, in talk:) -> MBTalkStep` for answers. Picking an option calls `GameStore.perform` once, then appends the step: the player's line, then the other party's reply and the new options.

Beats (the beat sheet of the chat; Reduce Motion and Low Power below)

| At | What happens |
|---|---|
| 0.00 | The chat grows from its entry (7.4). Lines already seen are placed with no animation; unseen lines wait |
| 0.40 | Unseen lines arrive in order. A `.theirs` line: `MBChatTyping` appears (`cardIn`) and stays 600 ms, then the dots are replaced in place by the text (cross-fade 0.15 s, the bubble's height settles on `MBMotion.enter`). `.system`, `.offer`, `.figures`, `.payTrack` and `.vote` arrive with no typing |
| each line | The next element starts 35 ms after the previous one has landed (`MBMotion.stagger`); a second `.theirs` line from the same sender types for 400 ms |
| last line | The answer tray rises (`sheetIn`) 120 ms after the last element lands; the status pill is "Needs decision" |
| player picks | The chosen card holds 150 ms, the tray leaves, the player's `.yours` bubble arrives (`cardIn`); 400 ms pause, then the reply types 600 ms and lands, then any outcome offer or system line; the pill becomes "Resolved" |
| a tap | Skips the typing and shows every waiting line at once |

Feedback per message kind (existing feels and cues only, one pattern per frame, 8.4)

| Kind | Haptic | Sound |
|---|---|---|
| `.theirs` (first line of a run) | `tick` | `toast` |
| `.theirs` (later lines of the run) | none | none |
| `.yours` | `press` | `tap` |
| `.system` | none | none |
| `.offer`, `.figures` | `cardLand` | none |
| `.payTrack` | `step` while dragging, `detent` on a mark | none |
| `.vote` | `tick` per seat, `sealThud` when carried | `stamp` when carried |
| answer chosen | `select` | none |
| outcome good, bad | `outcomeGood`, `outcomeBad` | `outcomeGood`, `outcomeBad` |
| deal signed (hold landed, seal lands) | `holdLand`, then `sealThud` | `stamp` |

Reduce Motion: no stagger, no typing animation: the indicator shows three static dots for 300 ms, then lines cross-fade in 0.15 s; the grow becomes a cross-fade; haptics and sounds stay. Low Power Mode: the thread runs as above (it is feedback) except the dots do not pulse. A chat that is open never shows a toast for its own events.

Accessibility: each bubble is one element, spoken with the sender: "Thomas Reid says: Got a minute on volume?", "You said: Go ahead, Thomas.", "Notice: You chose Take the deal."; an offer card reads as one element ("Offer from Thomas Services. 40 pallets a week, 12 percent under list."); the typing indicator is hidden and the new line is announced when it lands (`AccessibilityNotification.Announcement` with the sender); focus moves to the newest `.theirs` line after it lands; the answer tray follows the thread in reading order; the header is a heading; the escape gesture goes back. Text size: bubbles widen to 88% at `.accessibility1` and larger, the header's status pill moves under the name, answer cards stack their icon badge above the title.

Persistence: a talk is kept in the Inbox. `MBTalkArchive` (`Design/Chat/MBTalkArchive.swift`) stores every talk as Codable JSON in the career's app-side save folder (`talks.json`, written with the save, read at launch; the engine save is unchanged), keyed by `MBTalk.id` and linked to the engine message by `messageID`. The Inbox lists a talk as an `MBRow` (the party's portrait, the title, the last line, its status pill); opening it shows the whole thread, read-only once resolved, with a closing system line ("You chose Take the deal, 3 Feb"). Seen state is stored per message so the badge counts unseen lines. At most 200 talks per career are kept; the oldest resolved ones are dropped first. Only text and figures are stored, no images.

The Home decision card (`MBDecisionCard`, 6.8) is only the entry that opens the chat. A hiring flow starts from a candidate card, a negotiation from the person's portrait, a sale from the company's "Sell" row, a Marketplace talk from a listing: each pushes `MBChatScreen`.

Replaces (and the packages that migrate the call sites delete): `MBPayTalk` as a stand-alone two-figure sheet (it lives on only as the `.payTrack` view above), `SpeechLine` and `SheetSteps` (`Features/Companies/PeopleKit.swift`) and every talk built on them, `MBSpeechLine` and `mbSheetStep` (never created), the opened view of the decision card, and every popup, `GamePopup` and `mbSheet` step flow that is a conversation: `HomeDecisionPopup`, `DecisionPopup`, the hire, offer, negotiate and sell sheets, the executive search and review sheets, the board and joint venture meeting lists, the Marketplace haggle and friend message screens. A `mbConfirm` that confirms a spend outside a conversation stays.

### 6.17 The welcome back screen: `MBWelcomeBack` (`Design/Components/MBWelcomeBack.swift`, with `MBAwayReport`)

Ledger has no idle income: time passes only when the player plays a day. The welcome back screen therefore reports what happened while the player was away in the online world, and what the engine already knows about the days that passed. It is the first screen after launch when the player returns after more than 30 minutes away (`ledger.leftAt` older than 30 minutes). It replaces the return recap popup (`GameStore.showReturnRecap` raising a `Toast` with `style == "recap"`, drawn by the `recap` branch of `NoticePopup`); the engine's `ReturnRecap` and `GameEngine.sinceYouLeft(lastSeenDay:)` stay as one of its sources.

**`MBWelcomeBack(report: MBAwayReport, phase: Phase, onContinue:onOpen:)`** (`enum Phase { loading, ready, offline, nothing }`), reference: the owner's welcome screen (a dark ground with a faint warm gold glow at the top, a crown badge, letter-spaced title, one thin money figure, a pill, a checklist, a thin progress line).

Anatomy, top to bottom, on `MBGround` with the top glow raised to the `.morning` phase (2.9) and no picture field
1. Crown badge: a 40 pt circle (`mbWell` fill, 1.5 pt `MB.brass` @40% ring) with `MBIcon.crown` 18 in `MB.brass`, 72 pt below the safe-area top.
2. Title: "WELCOME BACK, " plus the player's career rank title in capitals (the engine's rank name, for example CEO, Trader; FOUNDER before a first rank), `overline` weight 700 with tracking 0.18 em in `MB.brass`, centred, 16 pt under the badge.
3. Label: "WHILE YOU WERE AWAY" in `overline` in `MB.inkFaint`, centred, 56 pt above the figure.
4. The figure: one very large Light money figure (`displayFigure`, 40 pt, weight 300) through `MBRollingFigure` in `MB.gain` (or `MB.loss` with the U+2212 minus; a zero change shows no figure), centred, with the raised sign. Its source is the net worth change while away: `GameEngine.netWorth` now minus the net worth stored when the player left (`ledger.leftNetWorth`, written beside `ledger.leftAt` by the same call). The day does not advance while the app is closed, so the difference is made only of what the online world credited and revalued: auction proceeds, Marketplace sale proceeds, accepted player deals, friend gifts of money, and the price moves of market holdings. Each of those passes through the engine's cash and holdings in the apply step, so the one subtraction is exact and no part is counted twice.
5. The pill: a capsule (1 pt `MB.brass` outline over `MB.buttonTintSoft`, `caption` weight 600 in `MB.brass`, height 32) with the first action needed, the first that applies in this order: "Offers waiting: 3" (Marketplace and player-deal offers received and still open), "Decisions waiting: 2", "Auctions to collect: 1", "Gifts to open: 2", "Messages: 4". A tap is Continue and then opens that screen by the grow transition. No pill when nothing is waiting.
6. The checklist: three steps, each a row with a 24 pt check circle (1.5 pt `MB.brass` ring; a ring that fills with a `MB.brass` check mark when done; three pulsing dots while pending) and the step in `body` weight 600 in `MB.ink`, 12 pt apart, left-aligned on the page margin. They are real loading steps: "Syncing with the server..." (the online fetches: `MarketplaceService`, `PlayerDealsService`, `FriendPlayService`, `NewsFeedService` and the auction results since `ledger.leftAt`), "Applying what happened..." (the apply step: credits, expired offers, expired decisions, `GameStore.syncPlayerCompanies`), "Preparing your briefing..." (`MBAwayReport.make` combines the engine's `ReturnRecap.lines` with the online lines). A step ticks when its data has arrived.
7. The progress line, 72 pt above the bottom: a 1.5 pt `MB.brass` line over a `MB.hair` track across the page width, filled by `completed steps / 3` (and, within the sync step, by the share of fetches answered) on `MBMotion.gauge`; under it "PROCESSING" at the left (`overline`, `MB.inkFaint`; "DONE" once finished) and the percentage at the right (`overline`, `MB.brass`, monospaced, rolling).
8. The motto: one short line in `caption` in `MB.inkFaint`, centred, 24 pt under the labels, taken from the twelve in `MBWelcomeBack.mottos` by the day number ("Discipline beats hype." is one).
9. Continue: when all three steps are done the motto fades out and `MBPrimaryButtonStyle(.large)` "Continue" takes its place (the one main action of the screen). The report's lines are kept for the Inbox: auction results, Marketplace sales, offers received or expired, expired decisions, friend gifts and messages, market and rival moves and the weekly server news become one "While you were away" Inbox entry, and offers and decisions arrive as the usual cards (10.1). The screen itself shows no list.

`struct MBAwayReport: Equatable` holds `awaySeconds`, `netWorthChange: Double?` (nil while offline), `lines: [MBAwayLine]` (`kind`, `text`, `route: NavRoute?`), `firstAction: MBAwayAction?` and `isEmpty`. `MBAwayReport.make(engine:online:leftAt:leftNetWorth:)` builds it off the main thread from the engine's `sinceYouLeft` lines and the online results; nothing calls the engine in `body` (14.1).

Beats (about 2.4 s when the data is fast; the screen never waits for an animation that the data has already outrun)

| At | What happens |
|---|---|
| 0.00 | The screen fades in from the launch line (7.2 `launchLine`) in 0.25 s; haptic `cardLand` |
| 0.10 | Crown badge, title and label rise 12 pt and fade in (`enter`), 35 ms apart; the three steps appear pending |
| as data arrives | Each step ticks (the ring fills, the check draws in with `trim`, 0.2 s) in a 120 ms stagger when several arrive together; haptic `tick` per tick; the progress line fills and the percentage rolls |
| step 2 done | The figure rolls from 0 to its value (0.9 s `easeOut`); haptic `figureLand` and sound `figureLand` when it stops; the pill fades in 150 ms later |
| step 3 done | "PROCESSING" becomes "DONE"; the motto cross-fades into Continue (`cardIn`) |
| Continue | The screen leaves with a fade (0.25 s) into Home, which assembles as in `launchLine` |

Reduce Motion: no rise and no roll: the figure cross-fades to its value, the checks appear together with a 0.15 s cross-fade, the line jumps with a fade; haptics and sounds stay. Low Power Mode: unchanged (it is feedback), except the pending dots do not pulse.

States
- Loading: the beats above; the screen can be left by no gesture until it is ready (at most 8 s). After 8 s the first step reads "Still syncing..." and a quiet `MBQuietButtonStyle` "Skip" appears; after 15 s the screen takes the offline state.
- Offline (the server did not answer): the first step shows a `MB.caution` warning mark and "You are offline", the figure is hidden, the label reads "ONLINE RESULTS ARRIVE WHEN YOU RECONNECT", the engine's own lines (days passed, decisions that expired) are still applied and kept for the Inbox, and Continue appears. A quiet "Try again" repeats the sync.
- Nothing happened (no lines and no change): the short variant, about 0.9 s: crown, the title, the line "Nothing changed while you were away" in `body` in `MB.inkSoft`, and Continue. No checklist, no progress line.
- Ready: the full screen with the figure.
- It is shown once per return. The key `ledger.leftAt` is cleared when the screen is first shown, as the recap's was.

Accessibility: one heading (the title); the figure and label are one element ("While you were away, up 45,872 pounds"); the pill is a button; each step is an element with its state ("Syncing with the server, done"); progress is announced at each step through `AccessibilityNotification.Announcement`; Continue is the default focus when it appears. The screen is modal over Home. Dynamic Type: the figure scales down to 60%, the checklist wraps, the progress labels stack.

Replaces: `GameStore.showReturnRecap()` (rewritten to raise this screen), the 15 minute `recapAfterAway` threshold (now 30 minutes), the `recap` branch of `NoticePopup` and `Toast.style == "recap"`, deleted by the package that builds `MBWelcomeBack` (15.3).

### 6.18 Card skins and screen backgrounds (cosmetics)

Bank cards and screen backgrounds are two cosmetic kinds in the same system as the existing backdrop, flair, name plate and theme cosmetics (`Features/Cosmetics`, `docs/cosmetics_catalog.md`, the Store, the Season Pass, `private.store_cosmetics`). A card skin changes the face of `MBBankCard`; a background changes the darkened picture field behind every screen (5.1).

Catalogue structure. A row of `private.store_cosmetics` (`id`, `kind`, `rarity`, `source`, `price`, `theme`, `bound`) with `kind` `cardskin` or `backdrop` (a background is a backdrop with `backdrop_use` `screen`, the third value beside `profile` and `company`). The app-side `struct MBCardSkin: Identifiable, Equatable` (`id`, `name`, `rarity: MBRarity`, `stops: [Color]` (three, top-left to bottom-right), `ink: Color`, `chip: Color`, `pattern: Pattern` (`.guilloche`, `.facets`, `.lines`, `.picture(MBArtKey)`), `sheen: Bool`, `theme: String`, `source: Source`, `price: Int?`, `level: Int?`) and `struct MBGroundSkin` (`id`, `name`, `rarity`, `art: MBArtKey`, `theme`, `source`, `price`, `level`). `enum Source { free, level(Int), pass(season: Int, tier: Int, premium: Bool), store(gold: Int), box, eventBox(String) }`. The catalogue is data: `MBCardSkinCatalog` and `MBGroundCatalog` (`Design/Cosmetics/`) are generated from the server rows, so the app and `private.store_cosmetics` cannot disagree.

Sources, one per item: unlocked at a player level (the existing `store_level_cards (level, card_id)` table); a Season Pass tier reward, free or premium, following the season theme (`store_pass_rewards`); bought in the Store for gold (rarity prices as the catalogue: common 15, rare 35, epic 80; legendary is chest-only); dropped from normal chests (the pool of its rarity, minus items already owned); dropped from a themed event chest (`store_event_items` of that event).

The 12 card skins at launch (all drawn in code; the three gradient stops and the chip colour come from the dominant colours of the existing `artifact.card.c.*` pictures through a script that writes them into the catalogue, so no image is loaded at runtime; four event skins add a 22% engraved pattern from a darkened crop of an existing event backdrop):

| Id | Name | Rarity | Source | Face |
|---|---|---|---|---|
| `card.gold` | Gold | common | free (the default) | `MB.bankGold`, guilloche |
| `card.graphite` | Graphite | common | level 5 | `artifact.card.c.charcoal` stops, lines |
| `card.navy` | Navy | common | level 12 | `artifact.card.c.navy` stops, guilloche |
| `card.forest` | Forest | rare | level 20 | `artifact.card.c.forest` stops, guilloche |
| `card.burgundy` | Burgundy | common | Season pass tier 10, free | `artifact.card.c.burgundy` stops, lines |
| `card.platinum` | Platinum | rare | Season pass tier 30, premium | `artifact.card.c.silver` stops, sheen kept |
| `card.copper` | Copper | rare | Store, 35 gold | `artifact.card.c.copper` stops, lines |
| `card.diamond` | Diamond | epic | Store, 80 gold | `artifact.card.c.diamond` stops, facets |
| `card.regatta` | Regatta | common | normal chests | `artifact.card.c.regatta` stops, lines |
| `card.alpine` | Alpine | rare | alpine event chest | dark blue stops, `backdrop.ev.alpine.summitridge` pattern |
| `card.lantern` | Lantern | epic | lunar event chest | deep red stops, `backdrop.ev.lunar.lanternstreet` pattern |
| `card.neon` | Neon | epic | neon event chest | near-black stops, `backdrop.ev.neon.retrowavegrid` pattern |

The 12 screen backgrounds at launch (existing art, darkened in code under the `MB.ground` @78% scrim of 5.1; no new art):

| Id | Name | Rarity | Source | Art |
|---|---|---|---|---|
| `ground.fog` | Fog | common | level 3 | `gold.backdrop.fog` |
| `ground.paperwhite` | Paper white | common | level 8 | `gold.backdrop.paperwhite` |
| `ground.slate` | Slate | common | level 15 | `gold.backdrop.slate` |
| `ground.dawn` | Dawn | common | Season pass tier 5, premium | `backdrop.dawn` |
| `ground.harbour` | Harbour | common | Season pass tier 21, premium | `backdrop.harbour` |
| `ground.sand` | Sand | common | Season pass tier 23, free | `backdrop.sand` |
| `ground.brickloft` | Brick loft | common | Store, 15 gold | `gold.backdrop.brickloft` |
| `ground.harbourdusk` | Harbour at dusk | common | Store, 15 gold | `gold.backdrop.harbourdusk` |
| `ground.greenhouse` | Greenhouse | common | normal chests | `gold.backdrop.greenhouse` |
| `ground.summit` | Summit ridge | rare | alpine event chest | `backdrop.ev.alpine.summitridge` |
| `ground.lanterns` | Lantern street | rare | lunar event chest | `backdrop.ev.lunar.lanternstreet` |
| `ground.vault` | Velvet vault | epic | heist event chest | `backdrop.ev.heist.velvetvault` |

New art needed: none. The skins are code-drawn and every background reuses a shipped file, so nothing counts against the budget of 30 paintings (11). A later season adds its own skin and background by adding rows and, at most, one new backdrop picture; that picture is generated only after the owner confirms the cost.

How a skin renders in `MBBankCard`: `mbBankSurface(radius:skin:)` (5.8) takes the skin. Surface: a `LinearGradient` of `stops` from `.topLeading` to `.bottomTrailing` (the default skin's stops are `MB.bankGold1` to `MB.bankGold3`); ink: `skin.ink` replaces `MB.inkBright` for all printed text and is chosen so every stop has at least 4.6 : 1 contrast; chip: `skin.chip` replaces the chip gradient base; pattern: the engraved layer of 5.8 layer 2 (`.guilloche`: concentric ellipses; `.facets`: a seeded field of triangles at 6% white; `.lines`: 1 pt diagonal lines at 5% white, 9 pt apart; `.picture`: the artwork at 22% opacity, `blendMode(.softLight)`, masked to the card shape and drawn once into a cached image); sheen: the static specular band always, the moving sheen (7.8) only when `skin.sheen` is true (the rarity-frame rule: rare and above). A skin never changes the layout, sizes or the 4.6 : 1 rule.

Equipping. Profile, "Customise card and background" (an `mbScreen` reached from the profile's founder card): `MBCustomiseScreen` shows the equipped `MBBankCard` large at the top, an `MBSegmented(.tabs)` "Card" and "Background", and under it a grid of owned and locked items (`MBSkinTile`: a 40 pt-badge preview, the name, the rarity pill). Tapping an item previews it live on the card above (or on a small phone mockup for a background) without equipping; a secondary button "Equip" (the main action "Equip" when the previewed item is owned) saves it. One card and one background are equipped at a time. The founder card (6.11), Home's bank card and every `MBBankCard` show the equipped skin; the equipped background is the picture field of Home and every company screen that has no company backdrop of its own (5.1). The equipped state is saved per player on the server (the existing equipped-cosmetics row gains `card_skin` and `ground`) and cached locally; it is visible to friends: a friend's profile card shows that player's card skin and background.

Locked states. A locked item is a tile at saturation 0 and opacity 0.5 under a lock badge and the exact condition in `caption` in `MB.loss`: "Reach level 12", "Season pass tier 30, premium", "35 gold in the Store", "Alpine chest" (an `MBLockedCard` with a progress ring for level conditions, "Level 9 of 12"). Tapping a Store item opens the Store row; tapping a level item shows the distance. A previewed locked item shows its face with a "Preview" tag and cannot be equipped.

Winning one. A skin or background won from a chest, a pass tier or a level arrives as a reward reveal in the chest and pass flows of stage 9 (the reveal card shows the new skin on a small `MBBankCard`), with the haptic `rewardRise` and sound `reward`; a rare or better one also posts a `.trophy`-layout moment (10.4 "Reward"). The reveal ends with a secondary button "Equip" and a quiet "Later".

Server side. `private.store_cosmetics` gets rows of `kind` `cardskin` and `backdrop` (`backdrop_use` `screen`) with `source`, `price`, `theme`, `bound` as every row; `store_level_cards`, `store_pass_rewards` and `store_event_items` reference them by id; the box pools include them by rarity; the equipped row stores the two ids, validated against ownership; the profile read returns them to friends (`ProfileVisibility` rules apply).

---

## 7. Motion kit

Files in `Design/Motion/`. Character: Weighted (decision 2.1). Only `scaleEffect`, `offset`, `opacity`, `rotationEffect`, `trim` and `contentTransition` are animated, plus the listed colour flashes.

### 7.1 Named curves: `enum MBMotion` (NEW, `MBMotion.swift`)

| Name | Value | Used for |
|---|---|---|
| `MBMotion.enter` | `spring(0.40 / 0.94)` | Anything arriving; grid moves; sheet step changes |
| `MBMotion.exit` | `spring(0.32 / 1.0)` | Anything leaving |
| `MBMotion.pressDown` | `easeOut(0.09)` | Press sinks to 0.97 |
| `MBMotion.release` | `spring(0.30 / 1.0)` | Press releases |
| `MBMotion.zoom` | `spring(0.42 / 0.86)` | Travelling parts of the grow transition; rewards travelling to a balance |
| `MBMotion.pill` | `spring(0.38 / 0.92)` | Tab pill, segmented thumb, switch knob |
| `MBMotion.tabContent` | `spring(0.40 / 0.90)` | Tab content cross-zoom |
| `MBMotion.roll` | `spring(0.50 / 0.82)` | Rolling figures |
| `MBMotion.gauge` | `spring(0.60 / 0.90)` | Gauges, bars and tallies settling |
| `MBMotion.reward` | `spring(0.45 / 0.65)` | Real rewards only: seal landing, claim lift, badge bump, crest pop, box card. The only curve that overshoots |
| `MBMotion.flashIn` | `easeOut(0.12)` | Gain or loss colour arriving |
| `MBMotion.flashOut` | `easeInOut(0.48)` | Gain or loss colour leaving |
| `MBMotion.delta` | `easeOut(0.90)` | Delta label rise and fade |
| `MBMotion.draw` | `easeOut(0.60)` | Lines drawing on (charts, thread, underline, signature) |
| `MBMotion.fade` | `easeInOut(0.15)` | Every Reduce Motion replacement; small cross-fades |
| `MBMotion.stagger` | 0.035 s | Delay between row contents (constant, not a curve) |

- Every curve is read through `MBMotion.resolved(_ curve:, context:)`, which multiplies durations by `1 / MBMotion.speed` (`MBMotion.speed` is `1 / TestHooks.shared.slow`: default 1, set by the gallery and by the launch argument `-ui-slow <1...20>`), and returns `MBMotion.fade` when `context.reduceMotion` is true and the curve is not `flashIn`, `flashOut`, `pressDown` or `release`.
- `struct MBMotionContext` (NEW) holds `reduceMotion: Bool` (`TestHooks.shared.reduceMotion ?? UIAccessibility.isReduceMotionEnabled`: forced by the launch argument `-ui-reduce-motion YES|NO` and by the gallery switch) and `lowPower: Bool` (from `ProcessInfo.processInfo.isLowPowerModeEnabled`, updated on `NSProcessInfoPowerStateDidChange`). It is one `@Observable` object in the environment (`\.mbMotion`). It replaces `PowerMode` and `Motion.still(_:)`.
- The two global kills in `Features/Root/RootView.swift` (`t.animation = nil` at line 31 and `disablesAnimations` at line 46) are deleted.
- Dead helpers deleted with the old kit: `GoldPulse`, `goldPulse(_:)`, `PulseOnce`, `pulseOnce(when:)`, `StoreFloat`, `StoreSheen`, `CountingNumber`, `OrgMotion.fill`, `OrgMotion.chart`, `AnyTransition.orgNode`, `Motion.count`, `Motion.settleSeconds`, `DrawInOnce`, `drawsItself(duration:)` (replaced by the draw-on built into the charts), `StaggerReveal`, `staggerReveal(_:)` (replaced by `mbStagger(_:)`).

### 7.2 Named animations

Each is a function or modifier in `Design/Motion/MBAnimations.swift` and has a row in the gallery. "RM" is the Reduce Motion version.

| Name | Recipe | RM |
|---|---|---|
| `press` | Scale 1 to 0.97 on `pressDown`; back on `release` | Same (it is feedback) |
| `pressLit` | `press` plus the glass tint of a main action rising from `MB.buttonTint` to brass @18% in 90 ms (no band, nothing crosses the button) | Scale only |
| `rowStagger` | `mbStagger(index)`: each line opacity 0 to 1 and offset y 8 to 0 on `enter`, delayed `index x 0.035` s, index capped at 12 | All lines fade together, 0.15 s |
| `cardIn` / `cardOut` | In: opacity 0 to 1, offset y 24 to 0, scale 0.96 to 1 on `enter`. Out: the reverse on `exit` | Fade 0.15 s |
| `sheetIn` / `sheetOut` | In: offset y from its own height to 0 on `enter`, scrim 0 to 60% in 0.2 s. Out: offset to its height on `exit`, scrim to 0 in 0.2 s | Fade 0.15 s, no offset |
| `toastIn` / `toastOut` | In: offset y -24 to 0, scale 0.96 to 1, opacity on `enter`. Out: offset y 0 to -16, opacity to 0 on `exit` | Fade 0.15 s |
| `fold` | A decision card's height animates to 56 on `enter` while its question fades out (0.15 s) and the outcome line fades in (0.15 s, delayed 0.12 s) | Cross-fade 0.15 s; height jumps |
| `gaugeSettle` | Trim or width from the old value to the new on `gauge` (from 0 on first appearance) | Jumps; number cross-fades |
| `drawOn` | `trim(from: 0, to: p)` with p 0 to 1 on `draw` | Fade in 0.15 s |
| `sealLand` | Scale 1.3 to 1.0 and opacity 0 to 1 on `reward`; at the landing frame 8 dust specks burst 24 pt outward and fade (0.4 s); haptic `sealThud`, sound `stamp` | Fade in 0.15 s; haptic and sound kept |
| `crestPop` | Each crest: offset x 40 (from its own side) to 0, scale 0.8 to 1 on `reward`, then one ring (radius 32 to 50, opacity 0.5 to 0, 0.5 s) | Fade in |
| `edgeFlash` | A card's meaning-coloured edge: opacity 0 to 1 on `flashIn`, hold 0.2 s, to 0 on `flashOut` | Same |
| `shake` | Offset x 0, 6, -6, 4, 0 over 0.3 s (keyframes, linear) | Opacity 1, 0.5, 1 over 0.3 s |
| `chatBeat` | The beats of a conversation (6.16): typing indicator 600 ms before a line, lines 35 ms apart, the answer tray rising 120 ms after the last line | Lines cross-fade 0.15 s; the indicator is three static dots for 300 ms |
| `momentRise` | The beat sheet below | Below |
| `alarmStrike` | 0.00 the grid loses colour (`saturation` 1 to 0, 0.3 s); 0.10 the affected card's edge pulses `MB.alarm` twice (0.25 s each) and the card moves to the top (grid reorder); 0.70 the stage fades in (0.2 s) and the card arrives with `cardIn`; 0.95 haptic `alarm`, sound `alarm` as it settles; 1.10 the cost figure rolls down (0.7 s) | Stage and card fade in together 0.15 s; figure shows its final value; haptic and sound kept |
| `powerDown` (game over) | Home's cards, bottom to top, 90 ms apart: each `saturation` to 0 and `brightness` -0.5 in 0.25 s with haptic `powerDown` (one pattern spanning the sequence); then the net worth bank card scales to the centre (0.42 s `zoom`) and its figure rolls to the final value in 1.4 s; then the career summary rises with `cardIn`; total about 3.2 s | All cards fade to the dim state together 0.3 s; figure shows final value; summary fades in |
| `launchLine` (decision 6.1) | A return after more than 30 minutes shows `MBWelcomeBack` (6.17) in place of the Home assembly of this sequence. 0.00 black (`MB.groundDeep`); 0.05 a 2 pt gold line draws the Ledger mark (`trim`, 0.55 s, `draw`); 0.60 the mark blooms (shadow `MB.brassHi` 0 to 60% radius 20, 0.2 s) then fades (0.2 s) while 0.70 the Home grid's cards arrive with `cardIn`, 60 ms apart, top to bottom; 1.20 done. If the save is not ready at 0.60 the mark breathes (opacity 0.7 to 1.0, 1.2 s cycle) until it is | Mark fades in 0.15 s; Home fades in 0.15 s |

`momentRise`, beat by beat (about 2.4 s; a tap skips to the last frame):

| At | What happens |
|---|---|
| 0.00 | Scrim 0 to full `MB.groundDeep` in 0.25 s; dust starts; haptic `momentRise`; sound `momentRise` |
| 0.15 | `MBTag` drops in (offset y -10, `enter`); title rises 12 pt and fades in (`enter`) |
| 0.35 | The card: scale 0.94 to 1, offset y 24 to 0 (`enter`); the gold edge draws around it from the top centre in both directions (`trim`, 0.5 s `draw`); the top flare fades in |
| 0.60 | `crestPop` for both crests |
| 0.85 | The thread draws from each crest to the middle (0.25 s `draw`); when the ends meet, `sealLand` |
| 1.10 | The figure rolls from 0 to its value over 0.7 s (`MBRollingFigure`, fixed duration here) with haptic ticks from `moneyIn` at the event's size |
| 1.80 | The underline draws left to right (0.2 s), the glint riding its tip; haptic `figureLand`, sound `figureLand` as it stops |
| 2.00 | Bottom well contents appear in sequence (`MBTermCapsules`, 35 ms apart) |
| 2.20 | Copy fades in (0.2 s); Continue arrives with `cardIn` and starts to breathe |
| Idle | Rays turn, dust drifts, seal and underline tip shimmer (7.8) |
| RM | One 0.15 s cross-fade straight to the final frame: no count-up, no dust drift, no rays turning; the haptics `momentRise` and `sealThud` and the sounds `momentRise` and `stamp` still play, 0.15 s apart |

### 7.3 Entrance and exit pairs per container

| Container | Entrance | Exit | Notes |
|---|---|---|---|
| Card inserted into a grid | `cardIn` | `cardOut` | Neighbours move by matched geometry on `enter` |
| `MBSheet` | `sheetIn` | `sheetOut` | Drag-dismiss continues from the dragged position |
| `MBToast` | `toastIn` | `toastOut` | |
| `MBMorningCard` | `sheetIn` with scrim 40% | `sheetOut` | |
| `MBMomentStage` | `momentRise` | Card scale 1 to 0.96, offset y 0 to 24, opacity to 0 on `exit`; stage fades 0.2 s | The exit mirrors the entrance of the card |
| `MBAlarmCard` | `alarmStrike` | `cardOut`; the grid regains colour in 0.3 s | |
| `MBReceipt` | `cardIn` + `sealLand` | Fade to 0 and scale 0.96 in place on `MBMotion.fade` (it never travels) | |
| `mbConfirm` | `sheetIn` | `sheetOut` | |
| `MBChatScreen` | Grow (7.4) | Shrink (7.4) | Its answer tray uses `sheetIn` / `sheetOut`; each line `cardIn`; the beats are `chatBeat` |
| Pushed screen | Grow (7.4) | Shrink (7.4) | A push with no source uses the system slide |
| Tab content | Cross-zoom (7.5) | Cross-zoom | |
| `MBSpotlight` | Scrim fades 0.2 s; the hole scales from 1.3 to 1 on `enter` | Fade 0.2 s | |
| Box-opening stage | Fade to black 0.25 s | Fade 0.25 s | The opening itself is `Features/Store/LootReveal.swift` |

A container that is waiting in a queue is not in the view tree. Entrances, haptics, sounds and timers start in `onAppear` of the visible container only.

### 7.4 The grow transition (decision 2.2)

Applies to: a company card opening its company, an app icon opening its app, a World tile opening its room, a saved-career card opening, an object card opening its detail, a Store offer opening.

iOS 18 API, exactly:

- The tab root owns `@Namespace private var zoomNS` and passes it down with `.environment(\.mbZoomNamespace, zoomNS)` (NEW environment key).
- Source (the card or icon): `.matchedTransitionSource(id: route.key, in: zoomNS) { $0.clipShape(.rect(cornerRadius: MB.Radius.control)).background(MB.cardBottom) }`, where `route` is the `NavRoute` being pushed and `key` is the existing `NavRoute.key`.
- Destination (the pushed screen's root view, inside `CompanyRouteDestination`): `.navigationTransition(.zoom(sourceID: route.key, in: zoomNS))`.
- The push itself stays `store.push(route)` on the existing `NavigationStack`. The system drives the container zoom and the interactive shrink on back-swipe; its curve is the system's and is not set by us.
- Delete `ZoomSwitch` and the `ledger.zoomOn` check (`Features/Root/CompanyRouteDestinations.swift:75-112`), and `AppLaunchSplash`.

What we add on top, all on `MBMotion.zoom` and all in `Design/Motion/MBGrow.swift`:

- Travelling name and figure. `MBTravelLayer` (NEW) is an overlay at the root. The source marks its name and figure with `mbTravelSource(id: "name-" + route.key)` and `mbTravelSource(id: "figure-" + route.key)`; the destination marks its title and hero figure with `mbTravelTarget(id:)`. Both report their global frames with `onGeometryChange`. On push, the layer draws one copy of each text, moving and scaling from the source frame to the target frame in 0.42 s, while the real source and target texts are hidden (`opacity(0)`); at the end the copy is removed and the target shown. On pop it runs in reverse. The copies use the target's text role; scaling is a `scaleEffect` on a rasterised text, not a font-size animation.
- Colour flood. The destination's header flood layer (5.2) starts as a full-screen `Rectangle` of the source colour (an app: `mbAccent.color`; a company: `MB.cardBottom`; a room: its accent). Opacity: 1.0 from 0 to 40% of the 0.42 s, then linear to 0 at 85% (keyframes at 0.168 s and 0.357 s). For an app, the flood settles into the header flood instead of clearing.
- The page under: the tab root content gets `.scaleEffect(depth > 0 ? 1.04 : 1)` and an overlay of black at `depth > 0 ? 0.3 : 0`, animated on `MBMotion.zoom`, where `depth` is the count of the tab's stack in the store.
- Corner: the source clip is 12 pt (`MB.Radius.control`) and the system takes it to 0.
- Haptics: `open` when the destination's `onAppear` fires plus 0.38 s (the spring passing 90%); `close` when a pop completes. No sound.
- RM: no `.navigationTransition`; the push is replaced by a 0.15 s cross-fade (`.transaction { $0.disablesAnimations = true }` on the stack plus an opacity transition on the destination root); no travelling copies, no flood, no scale of the page under.
- Cost rules: the destination root must be opaque (`MBGround`), carry no shadow on its outermost view, and not use `drawingGroup`.

### 7.5 The tab change

- All five tabs stay alive in a `ZStack` inside `MBTabHost` (NEW, replaces `TabPager`); hidden tabs have `opacity(0)`, `allowsHitTesting(false)` and `accessibilityHidden(true)`. With per-field observation (decision 3.1) a hidden tab does not redraw. A tab is first built when first selected.
- Pill: the selected capsule of `MBTabBar` glides with `matchedGeometryEffect` on `MBMotion.pill`.
- Content: outgoing tab opacity 1 to 0 and scale 1 to 0.96; incoming tab opacity 0 to 1 and scale 1.04 to 1; both on `MBMotion.tabContent`.
- `store.selectTab` no longer pops the target tab to its root on a plain switch (only a tap on the already selected tab does).
- Haptic `select` and sound `select` on the tap, not on settle.
- RM: content cross-fades in 0.15 s; the pill jumps.

### 7.6 Rolling figures (decision 2.4): `MBRollingFigure`

- Text: `Text(value, format: ...)` built by `MBMoneyFormat`, with `.contentTransition(.numericText(value: value))` and monospaced digits, laid out as in 3.4 (the sign run and the digits run are separate; only the digits run carries the content transition).
- Change: the new value is set inside `withAnimation(MBMotion.roll)`. `numericText` rolls only the digits that changed, from the right; the 30 ms stagger from the right is what `numericText` produces under this spring and is not coded by hand.
- First appearance: the view holds `@State shown: Double`; `onAppear` sets it from the start value (the previous value, or 0 inside moments, recaps and game over) to `value` in the same `withAnimation`. Inside a moment or recap the roll uses `.easeOut(duration: 0.7)` (1.4 s at game over) instead of the spring so it lands on the beat.
- Colour flash: when the value changes by a non-zero amount, the digits' `foregroundStyle` goes to `MB.gain` (up) or `MB.loss` (down) on `MBMotion.flashIn`, then back to its rest colour on `MBMotion.flashOut` after the roll has started (total 600 ms). A figure whose rest colour is already gain or loss flashes to `MB.inkBright` instead.
- Delta label: `MBDeltaLabel` appears at the figure's top-right with the signed change, rises 12 pt and fades over 900 ms on `MBMotion.delta`. Shown for `heroFigure`, `bigFigure` and `cardFigure` roles only. Several changes inside 300 ms are summed into one label.
- Feedback: the caller passes `feedback: true` for player-caused and event-caused changes: haptic `moneyIn` or `moneyOut` and sound `coinIn` or `coinOut` at the size of the change (8.3). List rows pass `false`.
- RM: no roll; the digits cross-fade in 0.15 s; the colour flash stays; the delta label fades in and out in place (no rise).
- Low Power: unchanged (it is feedback).
- The old money chip is deleted (see `MBDeltaLabel`, 6.4).

### 7.7 The day turning on Home (decision 4.1)

1.4 s from the tap. Runs in `Features/Home` driven by `MBDayTurn` (NEW, `Design/Motion/MBDayTurn.swift`), an `@Observable` phase machine with the phases `idle, dusk, night, posting, dawn`. The engine's next day is computed in the background from 0.00 (decision 3.2); `store.isAdvancing` is true from 0.00 to 1.40.

| At (s) | Beat |
|---|---|
| 0.00 | Tap on the Next day bar (`pressLit`). Haptic `dayTurn` starts; sound `dayTurn`. Day phase to `night`: the night overlay (`MB.scrimNight`) fades in over the grid in 0.25 s `easeOut`; ground glows cross-fade to the night tint in 0.25 s. All ambient loops pause. Toasts on screen leave |
| 0.10 | The day dial on the bar: the current arc fills (`trim`, 0.30 s `easeInOut`), turning from `MB.brass` @22% to `MB.brassHi`. "Day 2 of 7" rolls to "Day 3 of 7" (`numericText`). The week dots advance one |
| 0.35 | Gate. If the background result is ready, it is swapped in now with no animation of layout. If not, the night holds: the bar's outline breathes on a 1.2 s cycle and every later beat waits; when the result arrives the sequence resumes from 0.40 |
| 0.40 | Posting. Company cards, in grid order, 60 ms apart (at most 6 staggered; any others post with the sixth): the profit figure rolls (`MBMotion.roll`), `edgeFlash` in gain or loss, the sparkline grows one point (0.5 s), the status pill cross-fades if it changed |
| 0.75 | This-week card: today's slot fills from 0 (`gaugeSettle`); the week figure rolls |
| 0.85 | Net worth bank card: the figure rolls with its delta label and the change capsules update; the chart card grows one point and its end dot moves (0.5 s `easeInOut`) |
| 1.05 | Dawn. The night overlay fades out in 0.35 s; ground glows go to the `dawn` tint in 0.35 s. The grid reorders and resizes (6.6) on `MBMotion.enter`. Buffered event cards and decision cards enter with `cardIn`, 60 ms apart |
| 1.25 | The second part of haptic `dayTurn` (the dawn tick); the sound's chime tail |
| 1.40 | Done. `isAdvancing` false. Day phase to `morning` (2 s cross-fade). Ambient loops resume. Buffered alarms fire now (10.2). If none: at 1.55 the morning card rises (6.8), or at week end the recap takes over the screen |

- Skip: a tap anywhere between 0.40 and 1.40 jumps every figure, gauge and tint to its final state with a 0.15 s fade and goes straight to 1.40. A tap before the result is ready does nothing.
- The Next day bar shows no spinner; while the night holds past 1.0 s its label reads "Closing the books".
- One haptic and one sound cover the turn. Figures rolling during the turn pass `feedback: false`.
- RM: 0.00 overlay to 30% in 0.15 s; at the gate all values swap with a 0.15 s cross-fade, the dial arc jumps, the grid reorders with a cross-fade; overlay out in 0.15 s; total 0.6 s. Haptic and sound kept.
- Low Power: the full sequence runs (it is feedback); only the breathing outline is replaced by a static outline.
- The fake 350 ms sleep in `GameStore.advanceOneDay` and the ring animation in `Features/Home/NextDayDock.swift` are removed.

### 7.8 Ambient loops (decision 2.5)

`@Observable final class MBAmbient` (NEW, `Design/Motion/MBAmbient.swift`), in the environment as `\.mbAmbient`. It exposes `isRunning: Bool` and `phase: MBDayPhase`. Every loop below is written with `phaseAnimator` or `TimelineView` gated by `isRunning` and by the view's own visibility.

| Loop | What moves | Cadence |
|---|---|---|
| `breathe` | The gold outline of the screen's main action (not a fill): opacity 0.85 to 1.0 and back | 4.2 s, `easeInOut`, forever |
| `endDotPulse` | The chart end-dot halo: scale 1 to 1.35, opacity 1 to 0.5 and back | 2.8 s, `easeInOut` |
| `liveDot` | The dot of an `MBStatusPill(.live)` and a claimable season node rim: opacity 1 to 0.4 and back | 1.6 s |
| `sheen` | The sheen band of `MBBankCard` and of a rarity frame (the legendary frame; a cabinet niche or reward card that wears a rarity edge) crosses the surface (x from -40% to 140% of the width) | Crossing 1.2 s `easeInOut`, then rest; one crossing every 6 s (3 s in the Store). At most one sheen runs per screen at a time; the cards take turns in reading order. No button, seal, feature card or founder card has one |
| `twinkle` | Opacity of the ground's speck layer, 1.0 to 0.6 and back | 6 s |
| `sparkDraw` | A sparkline draws on (`drawOn`) the first time its card is on screen in a session | Once |
| `activity` | Company cards: when the summary says the company is open, a 3 pt `MB.brassSpark` dot travels once along the bottom edge of the picture band (1.2 s) to show a customer served; closed companies show the `.closed` pill and no dot | One card at a time, a different card every 2.5 s, in grid order |
| `dust` | `MBGoldDust` drift | Far 14 s, front 9 s, alternate |
| `rays` | `MBRays` rotation | 140 s per turn, linear |
| `sealShimmer` | `MBSeal` outline brightness 1.0 to 1.12 and back; underline tip scale 1 to 1.35 | 3.6 s; 2.2 s |
| `dayTint` | The ground glows follow `MBDayPhase` (2.9) | On phase change |

Rules that pause them. `isRunning` is false, and every loop above is still at its rest value, when any of these holds:

1. Reduce Motion is on.
2. Low Power Mode is on.
3. The scene phase is not `.active`.
4. A sheet, moment, alarm, morning card or spotlight covers the screen (the loops of the covering container itself keep running).
5. The day is turning (from 0.00 to 1.40 in 7.7).
6. The player is scrolling (`onScrollPhaseChange` not `.idle`), until 400 ms after it stops.

A loop on a view that is off screen is stopped by the view itself: it starts in `onScrollVisibilityChange(threshold: 0.2)` when visible and stops when not. `dayTint` still applies under rules 1 and 2 but changes with a 0.15 s cross-fade. There is no device-motion input and no tilt.

### 7.9 Reduce Motion and Low Power Mode, in one place

- Reduce Motion: every movement becomes the `MBMotion.fade` cross-fade listed as RM in 7.2 to 7.7. Nothing snaps without a fade and nothing is silently removed. Kept as they are: `press` scale, colour flashes, haptics, sounds. Removed: ambient loops, stagger, parallax of dust, rays.
- Low Power Mode: decoration stops (all of 7.8, the sheen sweeps, dust, rays, `MBSkeletonCard`'s shimmer becomes the pulse). Feedback motion stays: press, entrances and exits, the grow transition, tab change, rolling figures, gauges, the day turning, moments (without dust and rays), alarms.
- Both are read from `\.mbMotion` only. No view reads `accessibilityReduceMotion` or `isLowPowerModeEnabled` directly.

### 7.10 Per-frame cost rules

In a list or grid row that can scroll, these may animate: `opacity`, `scaleEffect`, `offset`, a `trim` on a shape with fewer than 64 path elements, `contentTransition(.numericText)`, and a colour change of text or of one stroke.

These may not animate in a row, and may not animate anywhere per frame: a `.shadow` radius or colour, a `.blur`, a `mask` whose shape moves, a gradient's stops, layout (frame width or height) other than the `fold` and grid moves on `MBMotion.enter`, `rotation3DEffect`, an image being decoded.

Further rules:

1. A glow that breathes animates the `brightness` or `opacity` of an already drawn layer. It never animates a shadow.
2. Static blurred layers (the gold edge glow of a moment card, the chart end-dot halo) are rasterised once per size or per data change and reused. `glassEffect` surfaces are never animated in size while visible.
3. `Canvas` + `TimelineView` particle layers run at 30 fps (`minimumInterval: 1.0 / 30`); there is at most one such layer per screen, two on a stage.
4. At most 6 views start an entrance in the same frame; further ones join the sixth.
5. No `TimelineView(.animation)` without a `minimumInterval`, and none inside a row.
6. `drawingGroup()` is used on no view that contains text.
7. Timers and `Task.sleep` loops never drive a visible value. Counting uses `numericText`; sequences use `keyframeAnimator` or `withAnimation` completion.
8. The app runs at the display's rate: `CADisableMinimumFrameDurationOnPhone` is set (3.1).

---

## 8. Haptics

`enum MBFeel` (NEW) and `@MainActor enum MBHaptics` (NEW), files `Design/Feel/MBFeel.swift` and `Design/Feel/MBHaptics.swift`. One `CHHapticEngine`, started on first use, restarted in its `resetHandler` and `stoppedHandler`; `playsHapticsOnly = true`. Each `MBFeel` builds one `CHHapticPattern`, cached as a `CHHapticPatternPlayer`. Call: `MBHaptics.play(.tick)`. The Settings switch stays the `UserDefaults` key `hapticsEnabled` (default true). On a device without Core Haptics support (`CHHapticEngine.capabilitiesForHardware().supportsHaptics == false`) nothing plays.

Notation: `T @t i s` is a transient event at time t (seconds) with intensity i and sharpness s. `C @t d i s` is a continuous event of duration d. "ramp" is a `CHHapticParameterCurve` on `.hapticIntensityControl`.

### 8.1 Control feels (12; decision 2.3)

| `MBFeel` | Fires when | Recipe |
|---|---|---|
| `.tick` | A small control is released: chip, round button, stepper button, card press, quiet button, a board seat voting | `T @0 0.35 0.55` |
| `.select` | A selection changes: tab, segmented thumb, switch, range | `T @0 0.45 0.80` |
| `.press` | A secondary button is released | `T @0 0.55 0.45` |
| `.pressMain` | A primary (lit) button is released | `T @0 0.85 0.40`, `T @0.045 0.30 0.85` |
| `.holdClimb` | While an `MBHoldButton` is held (stopped when released) | `C @0 1.10 1.0 0.30` with intensity ramp 0.20 at 0 to 1.0 at 1.10 and sharpness ramp 0.2 to 0.7; plus `T` ticks at 0.30, 0.52, 0.70, 0.84, 0.95, 1.03 each `0.5 0.9`. For another duration, scale all times by duration / 1.10 |
| `.holdLand` | The hold completes | `T @0 1.0 0.35`, `C @0 0.12 0.6 0.15`, `T @0.14 0.4 0.9` |
| `.holdCancel` | The hold is released early | `T @0 0.25 0.20` |
| `.detent` | A slider crosses a mark (cost, market price), a drag-dismiss passes its threshold | `T @0 0.60 0.95` |
| `.step` | A slider or stepper moves one step (at most 20 a second) | `T @0 0.20 0.60` |
| `.open` | A grown screen or a sheet settles | `T @0 0.50 0.20` |
| `.close` | A shrink lands back in its card; a sheet is dismissed | `T @0 0.30 0.90` |
| `.refuse` | A disabled or refused action; a locked card; an invalid field | `T @0 0.60 0.30`, `T @0.09 0.60 0.30` |

### 8.2 Event patterns (23; decision 1.4)

| `MBFeel` | Fires when | Recipe |
|---|---|---|
| `.dayTurn` | Next day (7.7) | `C @0 0.50 0.5 0.10` ramp 0.2 to 0.6; `T @0.55 0.90 0.30` (night falls); `T @1.25 0.50 0.75` (dawn) |
| `.moneyIn(size)` | Money arrives (8.3) | S: `T @0 0.35 0.7`. M: `T @0 0.35 0.6`, `T @0.07 0.50 0.7`. L: `T @0 0.35 0.5`, `T @0.07 0.50 0.6`, `T @0.14 0.70 0.7`. XL: the L ticks then `T @0.24 0.90 0.4` |
| `.moneyOut(size)` | Money leaves | S: `T @0 0.40 0.4`. M: `T @0 0.55 0.4`, `T @0.08 0.35 0.3`. L: `T @0 0.70 0.4`, `T @0.08 0.50 0.3`, `T @0.160 0.30 0.2`. XL: the L ticks then `C @0.22 0.15 0.5 0.1` |
| `.bigPayment` | A gold-edged payment card lands | `T @0 0.4 0.8`, `T @0.06 0.5 0.8`, `T @0.12 0.6 0.8`, `T @0.22 1.0 0.3` |
| `.cashLow` | The cash figure turns amber; played twice 0.5 s apart when it turns red | `C @0 0.18 0.5 0.2`, `C @0.28 0.18 0.5 0.2` |
| `.cardLand` | An event card or decision card enters the grid; the morning card settles | `T @0 0.50 0.30` |
| `.outcomeGood` | A decision resolves well; a goal completes | `T @0 0.45 0.60`, `T @0.10 0.70 0.80` |
| `.outcomeBad` | A decision resolves badly; a decision expires | `T @0 0.70 0.30`, `T @0.12 0.45 0.20` |
| `.personJoin` | A hire's portrait lands in the team | `T @0 0.40 0.50`, `T @0.12 0.60 0.50`, `C @0.12 0.20 0.3 0.2` |
| `.personLeave` | A portrait greys and slides out | `C @0 0.30 0.5 0.15` ramp 0.5 to 0.0 |
| `.sealThud` | An `MBSeal` lands; a receipt; a vote carried | `T @0 1.0 0.25`, `C @0 0.10 0.7 0.10`, `T @0.11 0.35 0.9` |
| `.dealLost` | A deal is lost or withdrawn | `T @0 0.50 0.90`, `C @0.03 0.22 0.4 0.6` ramp 0.4 to 0.0 |
| `.momentRise` | A moment's stage appears | `C @0 0.60 0.6 0.20` ramp 0.1 to 0.6; `T @0.60 0.5 0.6` (crests) |
| `.figureLand` | A big roll or the underline finishes; game-over figure rests | `T @0 0.45 0.90` |
| `.alarm` | An alarm card lands | `T @0 1.0 0.20`, `C @0 0.14 0.9 0.10`, `T @0.26 1.0 0.20`, `C @0.26 0.14 0.9 0.10` (the heavy double thud) |
| `.powerDown` | Game over, across the card sequence | `T` at 0, 0.09, 0.18, 0.27, 0.36, 0.45 with intensity 0.9 falling by 0.12 each and sharpness 0.3; then `C @0.55 0.60 0.4 0.05` ramp 0.4 to 0.0 |
| `.rewardRise` | A reward is claimed; level up; rank; a trophy moment's badge | `T @0 0.40 0.60`, `T @0.08 0.55 0.70`, `T @0.160 0.80 0.85` |
| `.stamp` | A goal is stamped; servicing completes; the founder card is stamped | `T @0 0.90 0.50`, `T @0.05 0.30 0.90` |
| `.crack` | Something breaks: breakdown, fire, leak, ransomware card | `T @0 1.0 1.0`, `C @0.02 0.25 0.5 0.8` ramp 0.5 to 0.0 |
| `.gavel` | Law and authority events: a ruling, a fine, an investigation | `T @0 0.90 0.50`, `T @0.18 0.90 0.50` |
| `.rumble` | Weather and economy shocks | `C @0 0.50 0.45 0.05` ramp 0.2 up to 0.45 at 0.25 then to 0.0 |
| `.bell` | Market close; a listing moment's seal | `T @0 0.80 1.0`, `C @0 0.35 0.3 0.9` ramp 0.3 to 0.0; repeat once at 0.45 |
| `.boxBurst(rarity)` | The lid of a box bursts: always `.boxBurst(.common)` (the build-up is `.holdClimb` scaled to the hold). The card's face plays `.boxBurst(rarity)` for rare, epic and legendary only (decision 9.2 holds the rarity back until the face shows) | common (the lid): `T @0 0.7 0.5`. rare (the face): `T @0 0.8 0.7`. epic: `T @0 0.8 0.7`, `T @0.08 0.9 0.8`. legendary: the epic ticks, then `C @0.12 0.30 0.8 0.4` and `T @0.44 1.0 0.9` |

### 8.3 Money size

`enum MBMoneySize { case s, m, l, xl }` (NEW). Size of a change relative to the player's net worth before it: under 0.1% is `s`; 0.1% to under 1% is `m`; 1% to under 5% is `l`; 5% or more is `xl`. A change under 0.01% of net worth, and any change inside the day turning, plays no money haptic and no money sound. `xl` money in also posts a gold-edged `MBEventCard` (decision 5.2).

### 8.4 Rules

1. One haptic per frame. `MBHaptics.play` collects every request made in the same run-loop turn and plays only the one with the highest priority.
2. Priority, highest first: `alarm`, `powerDown`, `dayTurn`, `sealThud`, `holdLand`, `momentRise`, `bigPayment`, `boxBurst`, `rewardRise`, `stamp`, `crack`, `gavel`, `bell`, `rumble`, `outcomeBad`, `outcomeGood`, `personJoin`, `personLeave`, `dealLost`, `cashLow`, `moneyOut`, `moneyIn`, `figureLand`, `cardLand`, `refuse`, `pressMain`, `press`, `detent`, `select`, `open`, `close`, `tick`, `step`, `holdCancel`.
3. While a pattern longer than 0.3 s is playing (`dayTurn`, `holdClimb`, `momentRise`, `alarm`, `powerDown`), requests of lower priority are dropped, not queued. `holdClimb` is stopped by `holdLand` and `holdCancel`.
4. Silent on purpose: touch-down; Back and every pop gesture's start; scrolling; a toast that is not a refusal; programmatic tab changes; popups waiting in a queue; figures rolling in list rows; ambient loops; the appearance of a container whose event already played a pattern (no "appear cue").
5. A call site never plays a haptic and then opens a container that plays another. The event's row in 10.4 names the one pattern.
6. Wrong weights corrected: a hire is `personJoin` (not a selection tick); a loan approval is `sealThud`; paying a bill is `moneyOut`; closing or selling a company is `holdLand` then `sealThud`; "not enough cash" is `refuse`.

---

## 9. Sound

`enum MBSoundCue` (NEW) and `@MainActor enum MBSound` (NEW), files `Design/Sound/MBSoundCue.swift` and `Design/Sound/MBSound.swift`. Call: `MBSound.play(.coinIn(.m))`. Files live in `native/App/Ledger/Resources/Sounds/` as 48 kHz, 16-bit, mono, linear PCM `.caf`, each normalised so its peak is at the level in the table, with 5 ms fades at both ends and no silence at the start.

### 9.1 The cues (34 files)

Level is the peak in dBFS; `tap` at -20 is the reference. Material and character describe one family: small brass, felt and paper objects on a wooden desk, close-miked, dry (no reverb tail over 150 ms), warm, nothing synthetic or 8-bit, no voice, no melody longer than three notes.

| Cue | File | Fires when | What it is | Length | Level |
|---|---|---|---|---|---|
| `.tap` | `ui_tap.caf` | Secondary and small controls release | A fingertip on a felt desk pad: soft, round, about 180 Hz body, no click | 40 ms | -20 |
| `.tapMain` | `ui_tap_main.caf` | Primary button release | A brass key pressed home: `tap` plus a short metallic tick near 2.5 kHz | 70 ms | -16 |
| `.select` | `ui_select.caf` | Tab, segment, switch change | A brass bead sliding one notch: a 1.8 kHz tick with a 30 ms slide into it | 50 ms | -20 |
| `.holdRise` | `ui_hold_rise.caf` | While a hold button is held (stopped on release, 40 ms fade) | A felt mallet roll on a low brass bowl rising from 110 Hz to 220 Hz, growing brighter | 1100 ms | -18 rising to -12 |
| `.refuse` | `ui_refuse.caf` | Refused or locked action | Two dull knocks on wood, 90 ms apart, about 140 Hz, no ring | 160 ms | -16 |
| `.toast` | `ui_toast.caf` | A toast or an event card arrives | A single soft glass-on-brass ping at 1.2 kHz with a 120 ms decay | 150 ms | -22 |
| `.coinIn(.s)` | `coin_in_s.caf` | Money in, size S | One small coin set on wood: bright, 3 kHz ring | 120 ms | -20 |
| `.coinIn(.m)` | `coin_in_m.caf` | Money in, size M | Two coins, 70 ms apart, a tone lower (2.4 kHz) | 220 ms | -18 |
| `.coinIn(.l)` | `coin_in_l.caf` | Money in, size L and XL | A short stack of heavy coins settling: three hits, 1.6 kHz, with a low wooden thump | 380 ms | -14 |
| `.coinOut(.s)` | `coin_out_s.caf` | Money out, size S | One coin slid off the desk: a short scrape then a soft drop, 2 kHz | 140 ms | -20 |
| `.coinOut(.m)` | `coin_out_m.caf` | Money out, size M | Two coins slid away, lower (1.5 kHz), falling pitch | 240 ms | -18 |
| `.coinOut(.l)` | `coin_out_l.caf` | Money out, size L and XL | A handful of coins swept into a drawer: a falling cascade ending in a low thud at 90 Hz | 420 ms | -14 |
| `.till` | `till.caf` | A receipt; a big payment card | A mechanical till: one bell stroke at 2 kHz and the drawer sliding open | 450 ms | -12 |
| `.cashLow` | `cash_low.caf` | The cash figure turns amber or red | Two low marimba-like wooden notes a minor second apart (220 Hz, 208 Hz) | 400 ms | -14 |
| `.dayTurn` | `day_turn.caf` | Next day | A heavy ledger page turning (300 ms of paper), a low clock-case knock at 0.55 s, and a single small bell at 1.25 s (1.6 kHz, soft). The two later parts sit on the haptic's beats | 1400 ms | -14 |
| `.weekClose` | `week_close.caf` | The week recap opens | A ledger cover closing (a soft leather thump at 100 Hz) and a three-note rising brass chime (C5, E5, G5), 120 ms apart | 900 ms | -12 |
| `.closingBell` | `closing_bell.caf` | The market's day close | A brass bell struck twice, 450 ms apart, 880 Hz, 400 ms ring each | 1000 ms | -12 |
| `.signature` | `signature.caf` | A signature draws (founder card, contract) | A fountain pen on heavy paper: one flowing stroke with a small flick at the end | 600 ms | -18 |
| `.stamp` | `stamp.caf` | A seal lands; a hold completes; a goal is stamped | A rubber stamp on a paper pad: a damped 120 Hz thud with a faint ink squeak | 180 ms | -10 |
| `.momentRise` | `moment_rise.caf` | A moment's stage appears | A soft brass swell (a bowed cymbal or singing bowl) rising over 600 ms into a warm chord (D4, A4), with fine gold-dust shimmer on top | 1200 ms | -12 |
| `.figureLand` | `figure_land.caf` | The moment figure's underline finishes; game-over figure rests | One crystal glint: a 4 kHz ping with a 250 ms tail | 300 ms | -18 |
| `.reward` | `reward.caf` | A claim; level up; rank; trophy | Three rising brass chime notes (G5, B5, D6), 80 ms apart, bright, short | 450 ms | -12 |
| `.outcomeGood` | `outcome_good.caf` | A decision resolves well; a goal completes | Two rising soft chime notes (E5, A5), 100 ms apart | 300 ms | -18 |
| `.outcomeBad` | `outcome_bad.caf` | A decision resolves badly or expires | Two falling muted wooden notes (A3, F3), 120 ms apart | 350 ms | -16 |
| `.personJoin` | `person_join.caf` | A hire joins the team | A warm two-note rise on a felt piano (C4, G4) with a chair being pulled in underneath | 450 ms | -16 |
| `.personLeave` | `person_leave.caf` | A person leaves | The same two notes falling (G4, C4), slower, with a door closing softly | 550 ms | -16 |
| `.dealLost` | `deal_lost.caf` | A deal is lost | A sheet of heavy paper torn once, quickly | 300 ms | -16 |
| `.crack` | `crack.caf` | Something breaks | A sharp metallic snap followed by a short low clatter | 350 ms | -10 |
| `.gavel` | `gavel.caf` | Law and authority events | Two knocks of a wooden gavel on a block, 180 ms apart | 400 ms | -10 |
| `.thunder` | `thunder.caf` | Weather and economy shocks | A distant low rumble (60 to 120 Hz), swelling then fading, no crack | 900 ms | -14 |
| `.alarm` | `alarm.caf` | An alarm card lands | Two heavy low drum-like thuds (70 Hz) 260 ms apart on the haptic's beats, under a single low brass tone (A2) that holds 600 ms | 900 ms | -6 |
| `.powerDown` | `power_down.caf` | Game over | Six descending relay clunks 90 ms apart (matching the cards going dark), then a low tone falling an octave from A2 over 600 ms | 1300 ms | -8 |
| `.boxBuild` | `box_build.caf` | A box's hold to open (looped while held) | A chest creaking and rattling with rising pressure hiss, loopable at 800 ms | 800 ms loop | -16 |
| `.boxBurst` | `box_burst.caf` | A box bursts | A lid thrown open: a low boom at 80 Hz, a burst of sparks, a bright chord on top. Played at rate 1.0; the rarity adds `reward` (rare), `reward` + `figureLand` (epic), `reward` + `momentRise` (legendary) 150 ms later | 700 ms | -8 |

`enum MBSoundCue` cases: `tap, tapMain, select, holdRise, refuse, toast, coinIn(MBMoneySize), coinOut(MBMoneySize), till, cashLow, dayTurn, weekClose, closingBell, signature, stamp, momentRise, figureLand, reward, outcomeGood, outcomeBad, personJoin, personLeave, dealLost, crack, gavel, thunder, alarm, powerDown, boxBuild, boxBurst`. `coinIn(.xl)` and `coinOut(.xl)` play the `l` file.

Silent on purpose: navigation (push, pop, grow, shrink), sheets opening and closing, scrolling, sliders and steppers, card presses, quiet buttons other than `tap`, ambient loops. There is no music.

### 9.2 Audio session and playback

- Session: `AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])`, set once on first play and activated. `.ambient` is silenced by the ring/silent switch and by the screen locking, and mixes with the player's music without ducking it.
- Playback: one `AVAudioPlayer` pool, two players per cue (so a cue can overlap itself once), created on first use of the cue, `prepareToPlay()` called at creation. `tap`, `tapMain`, `select`, `toast`, `coinIn(.s)` and `coinOut(.s)` are preloaded at launch on a background task. `holdRise` and `boxBuild` are stopped with `setVolume(0, fadeDuration: 0.04)` then `stop()`.
- The seven `AudioServicesPlaySystemSound` IDs in `Design/SoundCues.swift` are deleted.
- At most 3 cues sound at once; a fourth request drops the quietest playing cue whose level in the table is below the new one's, or is itself dropped.
- The same cue is not restarted within 60 ms.
- A sound and a haptic for one event start in the same run-loop turn.

### 9.3 The Sounds switch and volume

- `UserDefaults` key `soundsEnabled` (existing key): the default becomes `true`. Players who never touched it get sound on.
- `UserDefaults` key `soundVolume` (NEW): 0.0 to 1.0, default 0.7. Every `AVAudioPlayer.volume` is set to `soundVolume`. The files already carry their relative levels, so no per-cue gain is applied in code.
- Settings shows one card "Sounds" with an `MBSwitch` and, when on, an `MBSlider` (0 to 100%, step 10%). Moving the slider plays `coinIn(.m)` at the new volume on each step; turning the switch on plays `reward`. The "Haptics" card's switch fires `pressMain` when turned on (decision 6.5).
- There is no separate music or effects switch.

### 9.4 How the owner approves each cue

Nothing about sound can be judged on the build machine. The process:

1. Each cue is sourced or synthesised to its row in 9.1 and added as its `.caf`. Until a cue's file exists, `MBSound` plays nothing for it (no placeholder, no system sound).
2. A TestFlight build goes to the owner. In the gallery's Sounds page (6.14) each row plays its cue on tap, shows the row's "Fires when" text, and has a three-way control: Not heard, Approved, Redo. Choosing Redo opens an `MBField` for a short note.
3. The choices are stored in `UserDefaults` under `gallery.sound.<file name>` and `gallery.soundNote.<file name>`. A "Copy report" button at the bottom puts a plain-text list (file name, state, note) on the pasteboard for the owner to send.
4. The Haptics page has the same three-way control per feel, stored under `gallery.feel.<case name>`.
5. A cue ships only when it is Approved. At the final proof (decision 10.4) every row must be Approved, or the cue's file is removed and its uses stay silent.

---

## 10. Events

Files in `Design/Events/`. The engine's type `GameEvent` (`native/Engine/Sources/Events/EventLibrary.swift`) is not touched; the app's presentation type is `MBEvent`.

### 10.1 The four levels (decision 5.1)

`enum MBEventLevel: Int { case toast, card, moment, alarm }` (NEW).

| Level | Component | Blocks play | Lasts | Default haptic | Default sound | For |
|---|---|---|---|---|---|---|
| `.toast` | `MBToast` | Never | 2.0 to 4.0 s | none (`refuse` for a refusal) | `toast` (`refuse` for a refusal) | Routine results; every result of a player action that needs no answer |
| `.card` | `MBEventCard` or `MBDecisionCard` in the Home grid | Never | Until answered, dismissed, or the second day turn after it arrived | `cardLand` | `toast` | Notable events; every decision (a decision card is the entry that opens its chat, 10.5) |
| `.moment` | `MBMomentStage` + `MBMomentCard` | Yes, until Continue | About 2.4 s of choreography, then the player's tap | `momentRise`, then `sealThud` when a seal lands | `momentRise`, then `stamp` | Milestones |
| `.alarm` | `MBAlarmCard` | Yes, until answered | Until answered | `alarm` | `alarm` | Crises and the end of a career |

`struct MBEvent: Identifiable, Equatable` (NEW) carries: `id: String`, `level: MBEventLevel`, `family: MBEventFamily`, `title: String`, `text: String`, `amount: Double?`, `currencyCode: String?`, `companyID: Int?`, `face: FaceKey?`, `crest: String?` (art name), `layout: MBMomentLayout?`, `seal: String?`, `painting: String?`, `feel: MBFeel?`, `sound: MBSoundCue?`, `link: NavRoute?`, `choices: [MBEventChoice]`, `messageID: Int?` (the engine message it came from).

`@MainActor @Observable final class MBEventCenter` (NEW, `MBEventCenter.swift`), in the environment. API: `post(_ event: MBEvent)`, `toasts: [MBEvent]` (visible, at most 2), `cards: [MBEvent]` (for the Home summary), `stage: MBEvent?` (the visible moment or alarm), `resolve(_ id: String, choice: Int?)`.

Routing: `MBEventRouter.event(for message: Message, in state:) -> MBEvent?` (NEW, `MBEventRouter.swift`) maps each engine message, celebration and store notice to one row of 10.4. It replaces the view side of `MessageRoutes.classify` (the engine function stays; its `report` and `drop` routes no longer mean "show nothing"). `GameStore.show(_:tone:)` and `GameStore.tell(_:_:tone:)` call `MBEventCenter.post` with level `.toast`; no message is dropped any more (today the `default` branch of `show` at `Core/GameStore.swift:670-671` only records the text into `outcomeCapture`, which is nil outside a confirmed action).

A toast's leading mark is its tone dot, or an `MBPortrait(.xs)` when the event has a `face`, or an `MBCrestWell` at 28 pt when it has a `crest`.

### 10.2 Queue rules

Order of presentation, highest first. A lower line waits for every higher line to be clear. Before the first line: the welcome back screen (6.17), which is the first screen after a launch that follows more than 30 minutes away; nothing else shows until it is dismissed.

1. A running day turn (7.7). Nothing interrupts it.
2. Alarms, oldest first.
3. A task the player has open (`MBSheet`, `mbConfirm`, the box stage, a founding flow). It is never interrupted by lines 4 to 7; an alarm waits for it to close unless the alarm is game over.
4. The week recap, or the morning card.
5. Moments, in this order: founding and sale and listing first, then thresholds and trophies, then rank and level; oldest first inside each group.
6. Cards entering the grid.
7. Toasts.

What may interrupt what

- An alarm removes visible toasts at once (`toastOut`) and holds back waiting moments. It does not cut a moment that is on screen: it shows as soon as that moment is dismissed.
- A moment does not interrupt a moment, a sheet, or the morning card. It waits.
- Game over clears every queue (toasts, cards, moments, other alarms, any open sheet) and plays `powerDown`.
- A toast never interrupts anything and is never interrupted except by an alarm.
- Cards are inserted without interrupting: if the player is not on Home, the Home tab shows an `MBBadge` and the card is there on return.

Toasts

- At most 2 visible, the newer below the older. A third waits until one leaves.
- More than 4 waiting: the waiting ones are replaced by a single toast "N more updates" that opens the Inbox.
- Two toasts with the same text within 3 s are one toast.
- Toasts are not shown over a moment or an alarm; they wait.

Cards

- At most 2 decision cards and 3 event cards are shown in the grid; the rest collapse into a strip card (6.6).
- An event card leaves by itself at the second day turn after it arrived. A decision card stays until answered or expired.
- Every card is also written to the Inbox history.

Moments and alarms

- One on screen at a time. More than 3 moments waiting after a day: the first 2 play in full; the others are shown together as one recap page "Also today" of `MBEventCard`s behind a single Continue.
- A queued moment or alarm is not in the view tree until its turn. Its entrance, haptic, sound and timers start when it becomes visible.
- Alarms are kept in the save (the engine message's `alertShown` flag is set when the alarm is answered), so quitting before an alarm is answered does not lose it.

Events that arrive during the day turning (between 0.00 and 1.40 in 7.7)

- They are buffered in `MBEventCenter.pending`.
- `.card` events enter the grid at the dawn beat (1.05 s).
- `.toast` events from the day itself are not shown as toasts. They become content of the morning card (its tiles and its "what happened" lines) or, at week end, lines of the recap. Money amounts among them are already in the figures that rolled.
- `.alarm` events fire at 1.40 s, before the morning card. The morning card follows after the last alarm is answered.
- `.moment` events play after the morning card or recap is dismissed.
- Toasts from player actions that were still on screen at 0.00 leave at 0.00 and are not shown again.

One haptic and one sound per event, as named in its row of 10.4. The container adds none of its own.

### 10.3 Families

`enum MBEventFamily` (NEW): one case per row. Tone is the colour of an event card's leading glyph and accent line. Glyph names are `MBIcon` cases (12.2).

| Case | Meaning | Tone | Glyph | Card lead | Painting for the family |
|---|---|---|---|---|---|
| `.decision` | A question is asked, answered or expires | `MB.brass` | `.question` | Sender portrait | none |
| `.moneyIn` | Money arrives | `MB.gain` | `.coinIn` | Glyph well | `moment.windfall` |
| `.moneyOut` | Money is lost | `MB.loss` | `.coinOut` | Glyph well | `moment.levy` |
| `.personJoins` | A person joins | `MB.gain` | `.personPlus` | Portrait | none (decision 5.3) |
| `.personLeaves` | A person leaves | `MB.loss` | `.personMinus` | Portrait, greyed | none (decision 5.3) |
| `.dealSigned` | A deal is offered or signed | `MB.brassHi` | `.signature` | Other party's crest | `moment.contract` |
| `.dealLost` | A deal is lost | `MB.inkSoft` | `.tornPaper` | Crest, greyed | `moment.deallost` |
| `.breaks` | Something breaks or is attacked | `MB.caution` | `.wrench` | Object picture | `moment.fire` |
| `.law` | Law, courts and authorities | `MB.info` | `.gavel` | Glyph well | `moment.law` |
| `.debt` | Debt, creditors and the end | `MB.loss` | `.bank` | Glyph well | `moment.debt` |
| `.rival` | A rival moves | `MB.caution` | `.flag` | Rival crest | `moment.rival` |
| `.weather` | Weather | `MB.info` | `.storm` | Glyph well | `moment.storm` |
| `.economy` | Economy and world | `MB.info` | `.globe` | Glyph well | `moment.economy` |
| `.reward` | Rank and reward | `MB.brassHi` | `.trophy` | Glyph well or reward art | `moment.trophy` |
| `.board` | Board and shareholders | `MB.brass` | `.boardTable` | Portrait of the caller | `moment.board` |

A family painting is used two ways: as the picture band (2 : 1 crop) of that family's event cards when the row in 10.4 says "band", and behind the card of that family's moments and alarms when the row names it in the Painting column.

### 10.4 Every event: level, family, component, haptic, sound, painting

Rows follow `map/game-events.md` section B in order. "D-card" is `MBDecisionCard` (the entry card that opens the decision's chat); "E-card" is `MBEventCard`; "Moment(x)" is `MBMomentCard` with layout x; "Alarm" is `MBAlarmCard`. A size in brackets after a haptic or sound means it takes the money size of 8.3. "(turn)" means the event is carried by the day turning and plays no cue of its own.

Decisions (B1)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Company event with options | card | decision | D-card | `cardLand` | `toast` | none |
| Pack event with options (severity 1 and 2) | card | decision | D-card; the insurance line is its `caption` | `cardLand` | `toast` | none |
| Daily Beat filler | card | decision | D-card, quiet form: no expiry ring, never above a company card with score 30 or more | none | none | none |
| Strategic decision | card | decision | D-card with edge `MB.brassEdge` | `cardLand` | `toast` | none |
| Misconduct temptation | card | decision | D-card; each option is its own answer card with its own consequence line in the chat (the numbered paragraph is split) | `cardLand` | `toast` | none |
| Aftermath follow-up | card | decision | D-card with the `caption` "Follow-up" above the question | `cardLand` | `toast` | none |
| Decision answered | card | decision | The D-card folds into its outcome line (good or bad) | `outcomeGood` or `outcomeBad` | `outcomeGood` or `outcomeBad` | none |
| Decision expired unanswered | card | decision | The D-card folds into a loss line; if it had collapsed into the strip, an E-card | `outcomeBad` | `outcomeBad` | none |

Money arriving (B2)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| A day's sales | toast | moneyIn | No toast: the day turning and the morning card's "Profit today" tile | (turn) | (turn) | none |
| Big payment from customers | card | moneyIn | Gold-edged E-card; the cash figure rolls | `bigPayment` | `till` | `moment.windfall` (band) |
| Good automatic company event | toast | moneyIn | `MBToast` with amount | `moneyIn` (size) | `coinIn` (size) | none |
| Dividend, profit share, fund distribution | toast | moneyIn | `MBToast` with amount; in the Boardroom the split on `MBBoardTable` | `moneyIn` (size) | `coinIn` (size) | none |
| Quarterly results of a listed company | card | moneyIn | E-card with the exchange glyph and an `MBPill` (tone loss when the results are bad) | `cardLand` | `toast` | none |
| Company sold by you | moment | dealSigned | Moment(`.sale`), seal "Sold" | `momentRise`, `sealThud` | `momentRise`, `stamp` | `moment.sold` |
| Startup exit | moment | moneyIn | Moment(`.exit`), seal "Exit" | `momentRise`, `sealThud` | `momentRise`, `stamp` | `moment.exit` |
| Private equity fund closes | card | moneyIn | E-card with amount | `moneyIn` (size) | `coinIn` (size) | none |
| Deferred sale money arrives | toast | moneyIn | `MBToast` with amount | `moneyIn` (size) | `coinIn` (size) | none |
| Box prize, money pack, goal cash | toast | reward | `MBToast`; the balance pill rolls | `rewardRise` | `reward` | none |

Money lost (B3)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Bad automatic event (fuel, materials, payout, bad debt) | toast | moneyOut | `MBToast` with amount | `moneyOut` (size) | `coinOut` (size) | none |
| Tax audit result | card | law | E-card with the penalty (tone gain and `outcomeGood` when no issues) | `gavel` | `gavel` | `moment.levy` (band, when there is a penalty) |
| Inspection fine, food safety fine | card | law | E-card with the fine | `gavel` | `gavel` | `moment.levy` (band) |
| Delivery damaged, held, customs, spoiled, shelves short | toast | moneyOut | `MBToast` | `moneyOut` (size) | `coinOut` (size) | none |
| Stock fire, water damage, theft | card | breaks | E-card with the loss and the insurer's line | `crack` | `crack` | `moment.fire` (band) |
| Supplier raised prices or ran out | toast | moneyOut | `MBToast` with the supplier's crest | none | `toast` | none |
| Supplier ended the deal | card | dealLost | E-card with the supplier's crest, greyed | `dealLost` | `dealLost` | `moment.deallost` (band) |
| Payroll short | alarm | debt | Alarm, title from the message, glyph `.coinOut`, choices: Open the bank, Open the company | `alarm` | `alarm` | `moment.debt` |

Debt, creditors and the end (B4)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Missed loan payment, covenant breached, bank calls the loan | alarm | debt | Alarm, glyph `.bank` | `alarm` | `alarm` | `moment.debt` |
| Loan back on track | toast | debt | `MBToast`, tone good | `outcomeGood` | `outcomeGood` | none |
| Lenders want cash back | alarm | debt | Alarm, glyph `.bank` | `alarm` | `alarm` | `moment.debt` |
| Overdraft limit exceeded; final warning | alarm | debt | Alarm, glyph `.hourglass`, the weeks left as a thinning ring | `alarm` | `alarm` | `moment.debt` |
| A company is about to be sold | alarm | debt | Alarm with the message's own title, glyph `.forSale`, the company's picture band | `alarm` | `alarm` | `moment.debt` |
| Company bankrupt, sold by creditors, chain bankrupt | alarm | debt | Alarm with `MBSeal(tone: .alarm)` "Bankrupt" or "Seized" | `alarm` | `alarm` | `moment.bankrupt` |
| Credit rating cut | card | debt | E-card, tone loss, with the new rating | `outcomeBad` | `outcomeBad` | none |
| Year-end tax may exceed cash | alarm | debt | Alarm, glyph `.gavel`, choices: Open the bank, Set money aside | `alarm` | `alarm` | `moment.levy` |
| Account frozen (first year) | alarm | debt | Alarm with the bank's answers as choices | `alarm` | `alarm` | `moment.debt` |
| Game over | alarm | debt | `powerDown` (7.2), then the career summary, then New career | `powerDown`, `figureLand` | `powerDown`, `figureLand` | `moment.gameover` |

People (B5)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Worker quits after an event answer | card | personLeaves | E-card led by `MBPortrait(.m)` in the leaving state | `personLeave` | `personLeave` | none |
| Rival tries to hire your best person; headhunt | card | personLeaves | D-card led by `MBPortrait(.l)` with the rival's crest overlapping it | `cardLand` | `toast` | none |
| Manager resigns | card | personLeaves | E-card led by `MBPortrait(.l)`, greying | `personLeave` | `personLeave` | none |
| Manager or executive appointed | card | personJoins | E-card led by `MBPortrait(.l)`; headcount and wage cost roll | `personJoin` | `personJoin` | none |
| Long service, promotion stories | toast | personJoins | `MBToast` led by the portrait | none | `toast` | none |
| Retirement | card | personLeaves | E-card led by `MBPortrait(.l)` | `personLeave` | `personLeave` | none |
| Strike after refused wage talks | alarm | personLeaves | Alarm with a row of greyed portraits, glyph `.personMinus`, the daily cost | `alarm` | `alarm` | none |
| Partner joins a joint venture | card | personJoins | E-card led by the partner's portrait | `personJoin` | `personJoin` | none |
| Partner leaves a joint venture | card | personLeaves | E-card led by the partner's portrait, greyed | `personLeave` | `personLeave` | none |

Deals (B6)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Offer for your company or a stake | card | dealSigned | D-card with the buyer's crest and the offer in `bigFigure` | `cardLand` | `toast` | none |
| Buyer walked away, outbid, could not pay | card | dealLost | E-card with the crest greyed | `dealLost` | `dealLost` | `moment.deallost` (band) |
| Big meeting offer (25 to 49% of a group) | card | dealSigned | D-card with edge `MB.brassEdge`, the group's crest, a 3-week expiry ring | `cardLand` | `toast` | `moment.contract` (band) |
| Bought a stake or a rival | moment | dealSigned | Moment(`.contract`), seal "Acquired" | `momentRise`, `sealThud` | `momentRise`, `stamp` | `moment.acquire` |
| Volume contract offer | card | dealSigned | D-card with the client's crest and the yearly value | `cardLand` | `toast` | none |
| Volume contract signed | moment | dealSigned | Moment(`.contract`), seal "Signed" | `momentRise`, `sealThud` | `momentRise`, `signature`, `stamp` | `moment.contract` (only for the first contract of a career and for size XL) |
| Volume contract renewed or extended | card | dealSigned | E-card with a small `MBSeal` "Renewed" | `stamp` | `stamp` | none |
| Volume contract penalty | toast | moneyOut | `MBToast` with amount | `moneyOut` (size) | `coinOut` (size) | none |
| Volume contract cancelled; buyer went under | card | dealLost | E-card with the crest greyed | `dealLost` | `dealLost` | `moment.deallost` (band) |
| Tender won | moment | dealSigned | Moment(`.tender`), seal "Won" | `momentRise`, `sealThud` | `momentRise`, `stamp` | `moment.tender` |
| Tender not awarded | card | dealLost | E-card | `dealLost` | `dealLost` | none |
| Listed on the stock exchange | moment | dealSigned | Moment(`.listing`), seal "Listed" | `momentRise`, `bell` | `momentRise`, `closingBell` | `moment.listed` |

Breakage and attack (B7)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Machine or vehicle breakdown | card | breaks | D-card led by the object's picture with its gauge dropped | `crack` | `crack` | none |
| Ransomware | alarm | breaks | Alarm, glyph `.lockedScreen`, the ransom as the cost | `alarm` | `alarm` | `moment.cyber` |
| Fire at the premises | alarm | breaks | Alarm, glyph `.flame`, the premises picture band | `alarm` | `alarm` | `moment.fire` |
| Health scare sends customers home | alarm | economy | Alarm, glyph `.cross`, the lost sales as the cost | `alarm` | `alarm` | `moment.economy` |
| Customer data leaked; hid a leak | alarm | breaks | Alarm, glyph `.lockedScreen`, one button "Understood" and a link to the company | `alarm` | `alarm` | `moment.cyber` |
| Frozen pipes, roof leak, fridge fails | card | breaks | D-card led by the premises picture | `crack` | `crack` | none |

Law, authorities, courts (B8)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Lawsuit begins | card | law | D-card with glyph `.gavel` in the lead well | `gavel` | `gavel` | none |
| Court ruling: won | card | law | E-card, tone gain | `outcomeGood` | `outcomeGood` | none |
| Court ruling: lost, or lost by default | alarm | law | Alarm, glyph `.gavel`, the award as the cost, one button "Understood" | `alarm` | `alarm` | `moment.law` |
| Sued by a former employee, supplier or competitor | alarm | law | Alarm with the answers as choices | `alarm` | `alarm` | `moment.law` |
| Misconduct investigation | alarm | law | Alarm, glyph `.magnifier` | `alarm` | `alarm` | `moment.law` |
| Political scandal | alarm | law | Alarm, glyph `.newspaper`, one button "Understood" | `alarm` | `alarm` | `moment.law` |
| Rules shift in your favour | card | law | E-card, tone gain | `outcomeGood` | `outcomeGood` | none |
| Competition authority: collusion, dominant position | alarm | law | Alarm, glyph `.scales` | `alarm` | `alarm` | `moment.law` |
| Antitrust review | alarm | law | Alarm with the answers as choices | `alarm` | `alarm` | `moment.law` |
| Licence review or warning | alarm | law | Alarm with the answers as choices, glyph `.licence` | `alarm` | `alarm` | `moment.law` |
| Dirty trick traced; audit (politics) | alarm | law | Alarm, glyph `.magnifier` | `alarm` | `alarm` | `moment.law` |
| Trade association warning, fine, removal | card | law | E-card | `gavel` | `gavel` | none |

Rivals and the market (B9)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Rival opens next to your company | card | rival | E-card with the rival's crest beside the company's | `cardLand` | `toast` | `moment.rival` (band) |
| Rival cuts prices; price war | card | rival | E-card; a D-card when it has answers | `cardLand` | `toast` | none |
| Rival bankrupt or out of money | card | rival | E-card with the rival's crest greyed | `cardLand` | `toast` | none |
| Rival group wants your company or your manager; bought your supplier | card | rival | D-card for a bid; E-card otherwise | `cardLand` | `toast` | none |
| Outvoted: company sold to a group | alarm | board | Alarm with the vote tally bar and `MBSeal(tone: .alarm)` "Sold", one button "Understood" | `alarm` | `alarm` | `moment.board` |
| Market events (competitor launch, supplier price change, major contract and the rest) | toast | rival | `MBToast`, tone info; inside the Market app a row on the ticker band instead | none | `toast` | none |
| Market crash warning | alarm | economy | Alarm, glyph `.chartDown`, choices: Open the Market, Hold | `alarm` | `alarm` | `moment.economy` |

Weather, economy, world (B10)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Storm coming next week | card | weather | D-card (prepare or not) with glyph `.storm` | `rumble` | `thunder` | `moment.storm` (band) |
| Storm damaged your company | alarm | weather | Alarm, glyph `.storm`, the damage as the cost, one button "Understood" | `alarm` | `alarm` | `moment.storm` |
| Weather next week; tourism change | toast | weather | `MBToast`, tone info | none | `toast` | none |
| Big weather warning | card | weather | E-card | `rumble` | `thunder` | `moment.storm` (band) |
| Country event | card | economy | D-card when it has answers; E-card otherwise | `rumble` | `thunder` | none |
| Inflation above normal | toast | economy | `MBToast`, tone info | none | `toast` | none |
| Macro shock (recession, energy crisis, trade war, crash, housing slump) | alarm | economy | Alarm, glyph `.chartDown`, the answers as choices when it has them | `alarm` | `alarm` | `moment.economy` |

Progress, rank and reward (B11)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Trophy earned | moment | reward | Moment(`.trophy`), seal "Won", the trophy's own art in the well | `momentRise`, `rewardRise` | `momentRise`, `reward` | `moment.trophy` |
| Net worth passed a threshold | moment | reward | Moment(`.threshold`) | `momentRise`, `figureLand` | `momentRise`, `figureLand` | `moment.million` |
| Profitable weeks streak | card | reward | E-card with edge `MB.brassEdge` and the streak count in `bigFigure` | `rewardRise` | `reward` | `moment.record` (band) |
| Player level up | moment | reward | Moment(`.rank`) with the level number in the well and the level reward as the figure | `momentRise`, `rewardRise` | `momentRise`, `reward` | none |
| Feature unlocked by level | card | reward | E-card "Unlocked" with a "Take me there" button; the unlocked tab or app icon gets a `MB.brassHi` rim until first opened | `rewardRise` | `reward` | none |
| Company feature unlocked (board, research) | card | reward | The same E-card, led by the company's crest | `rewardRise` | `reward` | none |
| New career rank | moment | reward | Moment(`.rank`) with the rank glyph and title | `momentRise`, `rewardRise` | `momentRise`, `reward` | `moment.rank` |
| Career goal reached | toast | reward | `MBToast`; the goal card is stamped where it is shown | `stamp` | `outcomeGood` | none |
| Ladder goal reached | toast | reward | `MBToast`; the goal card is stamped where it is shown | `stamp` | `outcomeGood` | none |
| Ambition milestone; ambition level complete | card | reward | E-card with edge `MB.brassEdge` (one card; no extra mail or headline) | `rewardRise` | `reward` | none |
| On the rich list (top 100) | moment | reward | Moment(`.threshold`), the rank as the figure ("No. 87"), tag "Rich list" | `momentRise`, `figureLand` | `momentRise`, `figureLand` | `moment.richlist` |
| Top ten on the rich list | moment | reward | Moment(`.threshold`), seal "Top ten" | `momentRise`, `sealThud` | `momentRise`, `stamp` | `moment.richlist` |
| Business awards of the year | moment | reward | Moment(`.trophy`), one page per award, at most 3, then a list | `momentRise`, `rewardRise` | `momentRise`, `reward` | `moment.awards` |
| The Top 50 of the year | card | reward | E-card | `rewardRise` | `reward` | none |
| Company finished its first year | moment | reward | Moment(`.threshold`) with the company's crest and the first-year profit | `momentRise`, `figureLand` | `momentRise`, `figureLand` | `moment.firstyear` |
| Weekly record | card | reward | The records card of the week recap, with a gold flare (one gold flash of the card edge) | `rewardRise` | `reward` | `moment.record` (band) |
| Annual report ready | card | reward | E-card that opens the year recap; the recap's cover is the painting | `cardLand` | `toast` | `moment.yearend` |
| Startup founded or launched | moment | dealSigned | Moment(`.contract`), one crest, seal "Founded" or "Launched" | `momentRise`, `sealThud` | `momentRise`, `stamp` | `moment.launch` |

Board and shareholders (B12)

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Emergency board meeting called | alarm | board | Alarm, glyph `.boardTable`, the hours left as a thinning ring, choices: Vote now (opens `MBBoardTable`), Later | `alarm` | `alarm` | `moment.board` |
| Item put to the weekly meeting | toast | board | `MBToast`, tone info, links to the meeting | none | `toast` | none |
| Meeting result | toast | board | `MBToast`; when the Boardroom is open, the vote on `MBBoardTable` instead | none | `toast` | none |
| Dividend vote, shareholder wants to sell, outvoted, blocked | card | board | D-card for a question; E-card for a result | `cardLand` | `toast` | none |

Events the plan adds that the map does not list as engine events

| Event | Level | Family | Component | Haptic | Sound | Painting |
|---|---|---|---|---|---|---|
| Cash running low (decision 5.2) | toast | debt | The cash figure turns `MB.caution`, then `MB.loss` at the second stage, wherever it is shown, with one `MBToast`, tone warn | `cashLow` | `cashLow` | none |
| First company founded (decision 6.3) | moment | dealSigned | The struck company card: Moment(`.contract`) with one crest, seal "Founded", then the card travels into the Home grid | `holdLand`, `sealThud` | `signature`, `stamp` | `moment.founding` |
| A later company founded | moment | dealSigned | The same without a painting | `holdLand`, `sealThud` | `signature`, `stamp` | none |
| Hire signed (decisions 5.3 and 7.2) | card | personJoins | Not a card in the grid: on the Team screen the portrait slides into the wall while headcount and wage cost roll; from elsewhere an E-card led by the portrait | `personJoin` | `personJoin` | none |
| Loan approved (decision 8.2) | moment | dealSigned | Moment(`.contract`) with the bank's crest, seal "Approved"; the amount rolls into the balance | `momentRise`, `sealThud` | `momentRise`, `stamp` | `moment.loan` |
| Luxury item acquired | moment | reward | Moment(`.trophy`) with the item's own picture in the well, seal "Acquired" | `momentRise`, `sealThud` | `momentRise`, `stamp` | none |
| Purchase paid in a phone app (decision 8.3) | toast | moneyOut | `MBReceipt` (in place of a toast) | `sealThud` | `till` | none |
| Order filled on the Market (decision 8.4) | toast | moneyOut | `MBSeal` "Filled" on the order ticket, then `MBToast` | `sealThud` | `stamp` | none |
| Season tier or goal reward claimed (decision 9.4) | toast | reward | In place on `MBSeasonTrack` or the goal card; no toast | `rewardRise` | `reward` | none |
| Box opened (decision 9.2) | moment | reward | The box stage in `Features/Store` (not `MBMomentCard`) | `holdClimb`, `boxBurst(.common)` at the lid, `boxBurst(rarity)` at the face (rare and above) | `boxBuild`, `boxBurst` | none |
| Action refused (not enough cash, locked, invalid) | toast | decision | `MBToast`, tone warn or bad | `refuse` | `refuse` | none |
| Save or load error | toast | decision | An `.fit` `MBSheet` titled "Not saved" with Try again (the one case where the player did not start the sheet) | `refuse` | `refuse` | none |

### 10.5 Conversations

A conversation is not a fifth event level: it is what an entry opens. Every talk in the game is the one chat of 6.16, a full screen the player chose to enter, and every conversation starts from an entry that already exists in this section's levels or from a control on a screen:

| Talk (`MBTalkKind`) | Entry | Who speaks | Where it is answered |
|---|---|---|---|
| `decision` (advisers, rivals, the board's questions) | `MBDecisionCard` on Home (level card), a row of the Inbox | The adviser or rival | The answer cards of the chat |
| `hiring` | A candidate card in the hiring stack (7b) | The candidate | Hire, Counter, Pass; Hold to sign |
| `pay` | The person's portrait on the team wall | The employee | The pay track and answer cards |
| `review` (manager reviews, executive search) | The manager's portrait, the "Find an executive" row | The manager or the headhunter | Promote, Keep, Replace, Search |
| `board` (board meetings, owner reviews) | The boardroom row of a company or group | The chair and the members | The vote card and answer cards |
| `tender` (tenders and volume contracts) | A tender or contract row | The buyer or awarding body | Bid, Counter, Walk away |
| `supplier` | The supplier row | The supplier | Accept, Counter, Switch |
| `franchise` | The franchise row | The franchisee or franchisor | Accept, Counter, Decline |
| `buyer` (selling a company) | The company's "Sell" row | The buyer | Accept, Counter, Wait; Hold to sell |
| `jointVenture` | The venture row | The partner | The vote card and answer cards |
| `advisor` (accountant, banker) | The Bank app and Reports rows | The accountant or banker | Take it, Ask for better, Decline |
| `haggle` (Marketplace) | A listing | The other player | Composer and answer cards |
| `friend` (messages, gift notes) | The friend's row | The friend | Composer |
| `deal` (player to player) | A deal row or an Inbox invitation | The other player | Composer and answer cards |

Rules
- An open chat is a task the player has open (`MBEventCenter.beginTask`, queue rule 3 of 10.2): toasts, cards and moments wait behind it, and an alarm waits unless it is game over.
- The outcome of a chat is posted after it closes by the row of 10.4 that names it (a good or bad outcome folds the decision card, a signed deal plays its moment). The chat itself plays only the feedback of 6.16.
- No conversation uses `mbSheet`, `GamePopup`, a speech-line sheet or a stand-alone pay sheet. Where a chat needs a spend confirmation it uses the answer card's hold (6.16), not `mbConfirm`.
- Every talk is kept in the Inbox (6.16 persistence); the Inbox history of a decision is its thread.

---

## 11. Paintings

Decisions 1.3, 5.4, 5.5 and 6.3. Thirty paintings, generated only after the owner confirms the tool and the cost. None show a person's face (people events use portraits, decision 5.3).

### 11.1 Format

- Aspect 9 : 16, portrait. Master size 1440 x 2560 px.
- Shipped as JPEG, quality 88, chroma subsampling 4:4:4, sRGB, at `native/App/Ledger/Resources/Content/art/moment.<name>.jpg`, loaded as `MBArtKey.painting("moment.<name>")`.
- Composition rules, the same for all: the subject sits inside a 1000 x 1000 px square whose centre is at x = 720, y = 970 (38% of the height). Nothing important is outside that square. The band crop used on cards is the 1440 x 720 px rectangle centred on the same point, so the subject must read in that crop. The area below y = 1540 (the lower 40%) falls away to plain #090807 with no detail, because the moment card and the copy sit there. The top 220 px is dark and plain for the status bar and the tag. One warm key light from the upper left. No text, letters, numbers, logos, flags or faces.
- After generation each painting is graded to the palette: black point #090807, highlights no brighter than #FFF1CC, saturation of anything that is not gold reduced by 30%.

### 11.2 The style, used unchanged in every prompt

`STYLE` = "Hand-painted key art in the style of polished gold-trimmed game props. Rich oil-paint brushwork with crisp edges and fine detail. One warm key light from the upper left and a soft golden rim light. Deep near-black background, colour #090807, with a faint warm brown haze. Polished brass and gold-leaf trim on every object. A restrained palette of black, charcoal, brass gold and ivory, with the single accent colour named below used sparingly. Fine gold dust floating in the light. Subject centred in the upper middle of a vertical 9:16 frame; the lower forty percent of the frame fades to plain near-black. No people's faces, no text, no letters, no numbers, no logos, no watermark, no border."

A prompt is: `STYLE` + " Subject: " + the subject text of the row + " Accent colour: " + the row's accent.

### 11.3 The list

| # | Id | Shown | Subject text | Accent |
|---|---|---|---|---|
| 1 | `moment.founding` | Behind the struck company card for the first company (6.3) | A brass shop key resting on a freshly signed founding deed with a gold wax seal, on a dark walnut desk, a small brass door plate blank beside it, dawn light across the desk | warm ivory |
| 2 | `moment.sold` | Company sold (5.4) | A brass auction gavel resting beside a closed leather deed folder tied with a gold ribbon, a ring of old shop keys laid on top, on a dark desk | deep green |
| 3 | `moment.listed` | Listed on the stock exchange | A great polished brass exchange bell hanging in a dark hall, its rope swinging, ticker tape curling down past it in the light | ivory |
| 4 | `moment.million` | Net worth thresholds | An open black steel strongbox on a desk overflowing with stacked gold coins and gold bars, lit from inside | none |
| 5 | `moment.richlist` | Rich list top 100 and top ten | A tall dark podium of polished black marble steps with a single brass laurel wreath on the highest step, spotlit from above | none |
| 6 | `moment.awards` | Business awards of the year | Three ornate gold trophies of different heights on a black velvet table, a brass laurel behind them, stage light from above | deep red velvet |
| 7 | `moment.firstyear` | Company finished its first year | A brass desk calendar with all its leaves turned, beside a small gold medal on a ribbon and a brass oil lamp, on a shopkeeper's dark counter | ivory |
| 8 | `moment.bankrupt` | Company bankrupt or seized (5.5) | A shuttered shopfront at night with a heavy brass padlock and chain across its doors, a blank paper notice pasted to the shutter, one street lamp | cold red |
| 9 | `moment.gameover` | Game over (5.5) | A closed, heavy leather ledger with gold-edged pages and a brass clasp, alone on an empty dark desk, a snuffed brass candlestick beside it with a thin line of smoke | cold red |
| 10 | `moment.exit` | Startup exit | A brass model rocket on a launch stand lifting off the corner of a desk in a burst of gold sparks, a signed contract beneath it | ivory |
| 11 | `moment.launch` | Startup founded or launched | A brass drawing compass and rolled blueprints on a dark workbench beside a small glowing brass lamp, the first prototype gear set gleaming | pale blue |
| 12 | `moment.trophy` | Trophy earned | A single tall gold cup trophy on a black plinth in a dark cabinet of lit niches, the neighbouring niches empty | none |
| 13 | `moment.rank` | New career rank | A brass and enamel medal of rank on a black velvet cushion, a folded ivory sash beneath it | ivory |
| 14 | `moment.contract` | First contract of a career; contracts of size XL; band of deal cards | A gold fountain pen resting across a heavy cream contract page beside a brass inkwell and a round gold wax seal, on a dark leather desk pad | cream |
| 15 | `moment.tender` | Tender won | A rolled set of blueprints tied with a gold ribbon and stamped with a round gold seal, beside a brass spirit level and a hard hat with brass trim | ivory |
| 16 | `moment.acquire` | Bought a stake or a rival | Two ornate brass keys of different designs joined on a single gold ring, lying on a signed deed | none |
| 17 | `moment.loan` | Loan approved (8.2) | A round black steel bank vault door standing half open, warm gold light spilling from inside across a marble floor | none |
| 18 | `moment.windfall` | Band of big payment cards; family image for money in | A cascade of gold coins pouring from above into a brass till drawer, coins caught mid-air in the light | none |
| 19 | `moment.levy` | Band of fines, audits and tax cards; year-end tax alarm | An official brass stamp and ink pad beside a stack of grey paper forms held under a heavy brass paperweight, a few coins set aside in a small tray | grey-blue |
| 20 | `moment.fire` | Fire alarm; band of fire, flood and theft cards | A dark shop interior seen through its window with embers and a low orange glow inside, a brass fire bell on the wall outside | ember orange |
| 21 | `moment.cyber` | Ransomware and data leak alarms | A dark brass-cased desktop terminal on a desk, its screen glowing a single flat colour, wrapped once in a heavy brass chain with a padlock | cold red |
| 22 | `moment.law` | Law alarms | A pair of brass scales and a wooden gavel on a dark judge's bench, a sealed envelope leaning against the scales | grey-blue |
| 23 | `moment.debt` | Debt alarms | A tall stack of sealed envelopes tied with red string beside an hourglass with gold sand almost run out, on a bare dark desk | cold red |
| 24 | `moment.rival` | Band of the rival-opens card | Two shopfronts side by side on a night street, one dark with brass trim, the other newly lit with fresh bunting and a blank bright sign | rival red |
| 25 | `moment.storm` | Storm alarm; band of weather cards | A row of shop awnings and a brass weather vane bending under a dark storm sky, rain streaking through one shaft of gold light | storm blue |
| 26 | `moment.economy` | Economy alarms | A brass ticker-tape machine under a glass dome spilling a long tangle of tape onto a dark floor, a toppled stack of coins beside it | grey-blue |
| 27 | `moment.board` | Board alarms | A long dark boardroom table seen from one end, empty high-backed chairs with brass studs, one brass voting urn at the centre under a single lamp | deep green |
| 28 | `moment.record` | Band of streak and weekly record cards | A brass abacus with every bead pushed to one side beside a tall single stack of gold coins higher than the others around it | none |
| 29 | `moment.yearend` | Cover of the annual report (4.3) | A thick book bound in black leather with gold-leaf edges and blank gold-tooled panels on its cover, standing upright on a desk between brass bookends | none |
| 30 | `moment.deallost` | Band of deal-lost cards | A contract page torn cleanly in two on a dark desk, a capped gold pen laid across the halves, an unbroken wax seal still on one half | grey |

### 11.4 Art repairs (PLAN stage 1; batch work, not painting)

Done by scripts rewritten under `native/tools/` (decision 3.3). Each line is one job.

| Defect | Files | Repair |
|---|---|---|
| Captions burned into item cells | 140 cells in `Resources/art/cells/items` (400 x 369) | Crop 28 px from the bottom of every item cell (all 140 cells, `items/*.jpg`; the caption strip starts at row 343, 344 or 347), leaving 400 x 341; `manifest.json` needs no change (it holds file names, not sizes) |
| Baked grey drop shadows on cut-outs | Transparent PNGs under `Resources/Content/art` with a light-grey shadow to the lower right (`box.*`, `trade.*`, `artifact.*`, `icon.*`, `world.*`, `gold.*`, `moneypack.*`, `reward.*`) | Remove pixels whose colour is within 12% of neutral grey and whose alpha is under 60% outside the object's main silhouette; the app draws its own shadow |
| 8-bit banding | 533 palette PNGs | Re-export from the palette file to 8-bit-per-channel RGBA with a 1 px gaussian dither on gradients; opaque images become JPEG quality 88 |
| Opaque photos stored as PNG | `premises.*` (92), `backdrop.*` (143) | Re-encode as JPEG quality 88 |
| Avatar layer seams | `avatar.hair.*`, `avatar.body.*`, `avatar.face.*` (hard cuts at shoulder height, square shoulders, blurred neck rectangles) | Feather the cut edges by 6 px in alpha; extend each face's neck mask so the fade runs from row 350 to row 390 of 563 (`AvatarArt.faceFade = (350/563, 390/563)`); flatten each head once per look into a cached 256 px image (14.3) |
| Rival logos on cream squares | 309 cells in `Resources/art/cells/logos` (192 x 192) | Key out the cream background to alpha, recolour the navy mark to `MB.brassPale`, show it in `MBCrestWell` |
| Mixed-style trade icons | `trade.*` (75) | Do not repaint. Every trade icon is shown inside `MBCrestWell` with `saturation(0.85)` and the warm grade of 5.7. No trade icon has a white background to key: the 19 square photo icons are shown by `MBCrestWell.photoTrades`, `scaledToFill`, clipped to the inner circle at 6% inset |
| Blurred lake photo behind every screen | `Assets.xcassets/HomeBackdrop.imageset` | Delete; `MBGround` replaces it |
| Dead sets | `Assets.xcassets/Store` (`store.band.*`), the nine empty `Assets.xcassets/Art/*` folders, `avatar.av.*` (18), unused `icon.*` (14), `event.*` (8), `city.*` (8) | Delete, with the `UIImage(named: "art.<cat>.<id>")` lookup in `Design/ItemArt.swift` |
| Coins and reward cut-outs with a painted floor shadow | about 26 images (`gold.*`, `moneypack.*`, `goldpack.*`, `reward.*`) | Re-export without the floor shadow. There is no coin sprite: the one picture of gold is `MBCoin(size:)`, drawn in code (16.4.2) |
| Legendary item loops with no clips | `AnimatedClip`, `LoopingPlayer`, `ArtLibrary.animationURL` in `Design/AnimatedArt.swift` | Remove the feature (no `*.anim.mp4` exists); the `sheen` loop on legendary frames replaces it |
| Placeholder app icon | `Assets.xcassets/AppIcon.appiconset` | 12.4 |

---

## 12. Icons

### 12.1 One icon language

- Icons are SF Symbols, outline variants, single colour. One access point: `enum MBIcon` (NEW, `Design/Icons/MBIcon.swift`) and the view `MBIconView(_ icon: MBIcon, size: CGFloat, color: Color)`. No view calls `Image(systemName:)`, `LedgerGlyph`, `GlyphView` or `LedgerIcon` directly.
- Configuration: `Image(systemName: icon.symbol).font(.system(size: size, weight: size >= 22 ? .light : .regular)).symbolRenderingMode(.monochrome)`. Sizes are `MB.Icon.s` 14, `MB.Icon.m` 18 (the standard size), `MB.Icon.l` 22 (the tab bar). (`Font.system` is allowed in this one file.)
- Filled variants are never used alone. The selected tab draws the `.fill` variant at 16% opacity under the outline (6.1).
- Default colour: `MB.ink` @66% in chrome, the family tone in event cards, `MB.brass` only for the main action and the selected state.
- State changes animate with `symbolEffect`: `.bounce` on a count rise of a badge's icon, `.replace` when an icon swaps (lock to unlocked). Both stop under Reduce Motion.
- A unit test (`LedgerTests`) asserts `UIImage(systemName: icon.symbol) != nil` for every SF-backed `MBIcon` case, so a wrong name fails CI and not on a player's phone.
- Painted `icon.*` art is not used as an icon. The two in use (`icon.gift`, `icon.xpstar` in `Design/RewardThumb.swift`) are kept as reward pictures only.

### 12.2 The registry: replacing the 28 path glyphs

`MBIcon` cases and their SF Symbol names. The left column lists the existing `Glyph` constant it replaces (`Design/NewLook.swift:39-67`).

| `Glyph.` | `MBIcon` case | SF Symbol |
|---|---|---|
| `edit` | `.edit` | `pencil` |
| `home` | `.home` | `house` |
| `team` | `.team` | `person.2` |
| `group` | `.group` | `square.stack.3d.up` |
| `projects` | `.projects` | `hammer` |
| `phone` | `.phone` | `iphone` |
| `bank` | `.bank` | `building.columns` |
| `inbox` | `.inbox` | `tray` |
| `news` | `.newspaper` | `newspaper` |
| `stats` | `.stats` | `chart.bar` |
| `goals` | `.flag` | `flag` |
| `world` | `.globe` | `globe` |
| `luxury` | `.diamond` | `diamond` |
| `ventures` | `.rocket` | drawn (12.3) |
| `richList` | `.crown` | `crown` |
| `reports` | `.document` | `doc.text` |
| `achievements` | `.trophy` | `trophy` |
| `settings` | `.settings` | `gearshape` |
| `hire` | `.plus` | `plus` |
| `market` | `.chartUp` | `chart.line.uptrend.xyaxis` |
| `invest` | `.chartUp` | `chart.line.uptrend.xyaxis` |
| `person` | `.person` | `person` |
| `warning` | `.warning` | `exclamationmark.triangle` |
| `back` | `.back` | `chevron.left` |
| `chevron` | `.chevron` | `chevron.right` |
| `gym` | `.gym` | `dumbbell` |
| `cafe` | `.cafe` | `cup.and.saucer` |
| `shopBag` (used by `AppTab.custom`) | `.store` | `bag` |

Further cases used by this document: `.close` `xmark`, `.minus` `minus`, `.arrowRight` `arrow.right`, `.arrowUpRight` `arrow.up.right`, `.lock` `lock`, `.info` `info.circle`, `.check` `checkmark`, `.question` `questionmark.circle`, `.personPlus` `person.badge.plus`, `.personMinus` `person.badge.minus`, `.signature` `signature`, `.wrench` `wrench.and.screwdriver`, `.storm` `cloud.bolt.rain`, `.flame` `flame`, `.cross` `cross.case`, `.magnifier` `magnifyingglass`, `.hourglass` `hourglass`, `.calendar` `calendar`, `.bell` `bell`, `.cart` `cart`, `.shield` `shield`, `.gift` `gift`, `.star` `star`, `.play` `play.fill` (the day dial only), `.sound` `speaker.wave.2`, `.haptic` `iphone.radiowaves.left.and.right`.

The other `extension Glyph` constants in `Features/` (`Features/World/WorldKit.swift`, `Features/Phone/PhoneApps.swift`, `Design/FinanceKit.swift`, `Design/PhoneKit.swift`, `Design/OverviewKit.swift`, `Design/ListingKit.swift`) are each replaced by an `MBIcon` case when their screen is rebuilt: an SF Symbol where one exists with the same meaning, a drawn glyph from 12.3 where it does not. No new path string is written outside `MBGlyph`.

### 12.3 Glyphs that must be drawn

SF Symbols has no symbol with these meanings. Each is a 24-unit path in `enum MBGlyph` (NEW, `Design/Icons/MBGlyph.swift`), stroked at `MB.Stroke.icon` with round caps and round joins, no fill, drawn by the existing path parser (`SVGPathData` moves from `Design/NewLook.swift` into this file). An `MBIcon` case backed by a drawn glyph renders through the same `MBIconView`, so call sites cannot tell the difference. Line weight must match SF Symbols light at the same size.

| `MBIcon` case | What it shows | Start from |
|---|---|---|
| `.contactless` | The contactless payment mark: four quarter-arcs opening to the right (the bank card, 6.15) | new |
| `.ledgerMark` | The game's mark: a capital L whose foot extends into a long underline; one continuous stroke (it is the line drawn at launch, 7.2) | new |
| `.rocket` | Startups tab | the tab's path in `board/world-brass.html` (`<nav class="tabs">`, fourth item) |
| `.coin` | One coin, three-quarter view | new |
| `.coinIn` | A coin with a small arrow down into a tray | new |
| `.coinOut` | A coin with a small arrow up out of a tray | new |
| `.crest` | A blank heraldic shield (placeholder crest) | new |
| `.gavel` | A gavel and block | `Glyph.gavel` (`Features/World/WorldKit.swift`) |
| `.scales` | Balance scales | new |
| `.ballotBox` | A ballot box with a paper | `Glyph.ballotBox` (same file) |
| `.podium` | A podium | `Glyph.podium` (same file) |
| `.dome` | A civic dome | `Glyph.civicDome` (same file) |
| `.boardTable` | A table seen from above with six seats | new |
| `.handshake` | Two hands clasped, simplified to two interlocking cuffs | new |
| `.stamp` | A rubber stamp | new |
| `.till` | A cash register | new |
| `.forSale` | A sign board on a post | new |
| `.lockedScreen` | A screen with a padlock on it | new |
| `.tornPaper` | A page torn in two | new |
| `.licence` | A certificate with a ribbon | new |
| `.chartDown` | A falling line with an arrow head | mirror of `Glyph.invest` |
| `.factory` | A saw-tooth roof with a chimney | new |
| `.emptyTray`, `.brokenLink` | The shared empty-state drawings (6.12), 120 x 80 versions | new |

The four tab icons other than Startups and the day-dial play shape use SF Symbols. The roughly 40 per-screen empty-state drawings (decision 10.1) are also `MBGlyph` paths, each named `empty<ScreenName>`, specified in the stage that owns the screen.

### 12.4 The phone app icon family (decision 8.1) and the game's own icon

`MBAppIcon(app:size:badge:)` (`Design/Components/MBAppIcon.swift`):

- Shape: rounded square, radius `MB.Radius.control` (12) at 52 pt, scaled in proportion at other sizes (size x 0.233). Sizes: 52 (the phone home grid), 40 (headers, receipts, widgets: the picture badge), 28 (rows).
- Layers: (1) `mbGlass(RoundedRectangle, tint: accent @14%)` (below iOS 26 the flat fill `MB.glassFill` over the opaque `MB.cardBottom`); (2) edge `MB.cardEdge` 1 pt; (3) inner top-left line `MB.cardTopLight`; (4) the glyph: `MBIconView` at size x 0.40, weight light, flat accent colour, no shadow. No white glyphs, no flat colour tiles, no painted icons.
- Label under it on the home grid: `micro` in `MB.inkSoft`, one line.
- Live badge: `MBBadge` at the top-right, centre on the corner, for counts; a 6 pt `MB.brassHi` dot for "something new" with no count.
- States: rest; pressed (0.94 on `MBMotion.pressDown`); locked (saturation 0, opacity 0.5, a 14 pt `.lock` icon at the bottom-right; tap shakes and plays `refuse`); opening (it is the `matchedTransitionSource` of 7.4; its accent floods the app's header).
- Glyph per app (`PhoneApp` case to `MBIcon`): `bank` `.bank`, `stats` `.stats`, `atlas` `.shield`, `market` `.chartUp`, `luxury` `.diamond`, `marketplace` `.cart`, `auctions` `.gavel`, `airStay` a bed (`bed.double`, case `.bed`), `techPro` a laptop (`laptopcomputer`, case `.laptop`), `store` `.store`, `competition` `.flag`, `rankings` `.crown`, `world` `.globe`, `inbox` `.inbox`, `news` `.newspaper`, `desk` `.calendar`, `profile` `.person`, `season` `.star`, `settings` `.settings`, `admin` `.lockedScreen`.
- Accessibility: a button, label = the app's title, value "N new" when badged, hint "Locked" plus the reason when locked.
- Replaces: `AppIconTile`, the `phoneicon.*` lookup, `PhoneApp.tint`, `AppLaunchSplash`.

The game's own icon (`Assets.xcassets/AppIcon.appiconset`, decision 6.1): the `.ledgerMark` glyph as a gold line (stroke 6% of the icon width, round caps, flat `MB.brass`) with a soft `MB.brassHi` bloom (the icon's one glow), centred on `MB.groundDeep` with the top ground glow of 5.1; no text, no border. Rendered by a script to 1024 x 1024 and the sizes iPhone needs; the iPad sizes are removed (`TARGETED_DEVICE_FAMILY` is 1).

---

## 13. Accessibility (decision 10.2: full parity)

### 13.1 Reduce Motion

1. Every animation named in section 7 has its RM version in that section, and the gallery plays both. A new animation is not finished until its RM version is written.
2. RM is a 0.15 s cross-fade (`MBMotion.fade`), never a hard cut and never the removal of the content that the animation revealed.
3. Kept under RM: press scale, colour flashes, haptics, sounds, the final state of every moment.
4. Removed under RM: ambient loops, stagger, dust drift, rays turning, travelling copies, the colour flood, count-ups (figures show their final value).
5. Views read `\.mbMotion` only.

### 13.2 Text size

1. Every text uses an `MBTextRole`, so everything scales. Caps per role are in 3.3.
2. At `.accessibility1` and larger: `MBCardGrid` is one column and its fixed heights become `.fit`; `MBHeroFigure` drops its unit to a second line; `MBMorningCard` tiles stack in one column; every `MBSheet` is `.full`; `MBTabBar` hides its labels and keeps the icons at 24 with the label as the accessibility label; `MBSegmented(.tabs)` scrolls; the buttons of `MBDecisionCard` and the answer cards of a chat stack vertically, full width; chat bubbles widen to 88%.
3. Nothing truncates a figure. A figure may scale down to 60% (`heroFigure`, `displayFigure`) or 70% (others), then wraps its unit, then abbreviates through `MBMoneyFormat` ("16.3m").
4. Fixed-size parts that hold text (`MBPill`, `MBStatusPill`, `MBBadge`, `MBSeal`, `MBTag`) grow in height with the text; their heights in section 6 are minimums.
5. Every screen is checked in the gallery and in CI screenshots at `.large`, `.accessibility1` and `.accessibility5`.

### 13.3 VoiceOver

1. Every control has a label; every figure has one spoken label (3.4). The initialisers of `MBRoundButton`, `MBAppIcon`, `MBIconView` used as a button, and `MBRingGauge` require the label.
2. A card is one element with a composed label unless it holds more than one action; then the card's summary is the first element and each action follows.
3. Decorative layers are hidden: `MBGround`, `MBGoldDust`, `MBRays`, sheen, glows, `MBDeltaLabel`, sparklines beside a figure that says the same thing.
4. Changes are announced with `AccessibilityNotification.Announcement`: a toast's text; a rolled figure's change when it follows a player action ("Cash down 400 pounds, now 12,300 pounds"); the day turning ("Day 3 of 7. Profit today 1,240 pounds."); a card inserted on Home ("New decision from Maria Lopez").
5. Moments, alarms, the morning card, sheets and the spotlight are modal (`.isModal`), move focus to their title, and support the escape gesture where dismissal is allowed (not on alarms).
6. Hold-to-confirm has a VoiceOver and Switch Control path (6.3). Swipe-to-dismiss surfaces offer a "Dismiss" custom action. Sliders and steppers are adjustable.
7. Charts conform to `AXChartDescriptorRepresentable`. `MBBoardTable` and `MBNetworkMap` expose their data as list elements.
8. Reading order equals visual order. After a grid reorder, focus stays on the same card.
9. Ambient motion and timed dismissals (toast, morning card, receipt) double their time or stop when VoiceOver is running.

### 13.4 Contrast and colour

1. Text meets 4.5 : 1 against the darkest and the lightest point of its surface; text of 24 pt and above and icons meet 3 : 1. The token pairs in section 2 meet this: `MB.ink`, `MB.inkSoft`, `MB.inkFaint`, `MB.brass`, `MB.brassHi`, `MB.gain`, `MB.loss`, `MB.caution`, `MB.info` on `MB.cardTop` and `MB.cardBottom`; `MB.brassInk` on `MB.brassPale` (the coin glyph and chip engraving, at least 9 : 1); `MB.brass` on `MB.buttonTint` over `MB.ground` (the outline button label, at least 9 : 1); `MB.inkBright` on each stop of `MB.bankGold` (at least 4.6 : 1, the bank card); `MB.ink` on the gold feature tint over the ground; each accent's `ink` on its `color`; each rarity's `ink` on its `color` and `vivid`.
2. Not allowed for text: `MB.brassLo`; any ink under 50% opacity; `MB.brassInk` on the feature tint (its text is `MB.ink`); an accent colour on its own @20% wash under 14 pt.
3. Meaning never depends on hue alone: gain and loss carry a sign or arrow; status pills carry a word; rarity carries its name in the accessibility label and a frame shape step (1, 1.5, 2, 2 pt double) in addition to colour.
4. Increase Contrast (`\.colorSchemeContrast == .increased`): hairlines use `MB.hairStrong` x 2 opacity (28%); `MB.inkSoft` becomes 78% and `MB.inkFaint` 66%; card edges use a flat `MB.edgeHi`.
5. Reduce Transparency: `mbGlassCard` uses `MB.cardBottom` at 100%; `MB.statusPillFill`, chrome fills and the glass layer of every outline button go to their opaque fills.
6. Differentiate Without Colour: the gain and loss edge flash adds a 12 pt arrow at the card's top-right for its duration.
7. There are no in-game accessibility settings; the system settings drive everything.

### 13.5 Touch

Every tappable has a hit area of at least 44 x 44 (`MB.Space.touch`), and at least 8 pt between two hit areas. The top-right close button and the back button are 44 hit areas around 30 pt circles.

---

## 14. Performance rules every screen follows (decisions 3.1 to 3.4)

### 14.1 No engine calls in `body`

1. A view's `body`, and any computed property or function it calls, does not call `GameEngine`, does not sort, filter or reduce a collection of engine data, does not format money, and does not build a path or decode an image.
2. A view reads either tokens, its own `@State`, or one summary struct (14.2).
3. `GameStore` is `@Observable` (decision 3.1), read with `@Environment(GameStore.self)`; `@Bindable` where a control binds to it. A view reads only the stored properties it shows. `@EnvironmentObject var store: GameStore` and `ObservableObject` do not appear in new code.
4. Slider drags, steppers and typed fields that need an engine forecast (price, salary, contract) compute it in a debounced `Task` off the drag path (one result per 50 ms at most) and write it into the screen's `@State` summary; `body` shows the last result.
5. No store write in `onAppear` before a push; no `act()` call that changes nothing.

### 14.2 The summary-struct pattern

Each screen rebuilt in stages 4 to 9 has one `Equatable` value type that holds everything the screen draws, already formatted. It is built outside `body`, only when its inputs change, and is `Equatable` so SwiftUI skips the redraw when nothing changed.

Naming: `<Screen>Summary`, in the same file as the screen or in `<Screen>Summary.swift` beside it. Building: a `static func make(...)` that takes the engine and returns the struct. Holding: `@State private var summary` on the screen, refreshed by `.task(id: store.revision)` (`revision` is a NEW stored `Int` on `GameStore`, increased by one each time the engine state is replaced) or kept in a small `@Observable` model for screens that also hold interaction state.

```swift
// Everything the Home company card draws. Built once per engine change, never in body.
struct CompanyCardSummary: Equatable, Identifiable {
    let id: Int
    var name: String
    var kindLine: String            // "Café · London"
    var picture: MBArtKey
    var crest: MBArtKey
    var status: MBStatusPill.State
    var statusText: String
    var weekProfit: Double
    var weekProfitSpoken: String
    var currencyCode: String
    var spark: [Double]             // at most 30 points
    var attention: Int              // the grid score of 6.6
    var isOpen: Bool

    static func make(_ c: Company, in engine: GameEngine) -> CompanyCardSummary { /* reads the engine here */ }
}

struct HomeSummary: Equatable {
    var netWorth: Double
    var netWorthDelta: Double
    var chart: [Double]
    var week: [Double?]             // seven slots, nil for days to come
    var rewardsReady: Int
    var companies: [CompanyCardSummary]
    var decisions: [DecisionCardSummary]
    var events: [MBEvent]
    var grid: [MBGridItem]          // order and sizes, computed here

    static func make(_ engine: GameEngine, events: MBEventCenter) -> HomeSummary { /* ... */ }
}

struct HomeScreen: View {
    @Environment(GameStore.self) private var store
    @Environment(MBEventCenter.self) private var eventCenter
    @State private var summary = HomeSummary.placeholder

    var body: some View {
        MBCardGrid(items: summary.grid) { item in HomeCard(item: item, summary: summary) }
            .mbScreen(title: "")
            .task(id: store.revision) {
                guard let engine = store.engine else { return }
                let next = HomeSummary.make(engine, events: eventCenter)   // off body
                if next != summary { summary = next }
            }
    }
}

struct CompanyCard: View, Equatable {           // Equatable view: skipped when its summary is unchanged
    let summary: CompanyCardSummary
    var body: some View { /* reads summary only */ }
}
```

Rules: a summary holds no reference types and no closures; its `make` may run on a background task when it takes more than 2 ms (measure with the signposts of 14.5); during the day turning the new summary is built from the background result before the gate at 0.35 s (7.7); child views are `Equatable` and take the sub-summary, not the store.

### 14.3 The image loader

One loader for every picture. File `Design/Art/MBArtLoader.swift` (NEW). It replaces `ArtLibrary.droppedImage` and `ArtLibrary.image` being called from `body`, the unbounded `NSCache`s in `Design/ItemArt.swift` and `Design/ArtLibrary.swift`, the whole-sheet decode in `Design/FaceSheet.swift`, and the six-layer `AvatarHead` composite.

```swift
enum MBArtKey: Hashable, Sendable {
    case file(String)                         // a name in Resources/Content/art, without extension: "premises.cafe.1"
    case cell(sheet: String, cell: String)    // Resources/art/cells/<sheet>/, by manifest name
    case face(String)                         // a face key as used by FaceSheet
    case avatarHead(lookHash: Int)            // a player's flattened head for one look
    case painting(String)                     // "moment.sold"
}

actor MBArtLoader {
    static let shared = MBArtLoader()
    /// Decodes at exactly the pixel size asked for, off the main thread. Returns nil when the file is missing.
    func image(_ key: MBArtKey, pixelSize: CGSize) async -> CGImage?
    /// A cache hit only; never decodes. Safe to call from body.
    nonisolated func cached(_ key: MBArtKey, pixelSize: CGSize) -> CGImage?
    /// Decodes ahead of need (the next screen's hero, a moment's painting while its entrance plays).
    func prewarm(_ keys: [MBArtKey], pixelSize: CGSize) async
    func removeAll()
}

/// The only view that shows art. Asks for the size it is laid out at, times the display scale.
struct MBArt: View {
    init(_ key: MBArtKey, contentMode: ContentMode = .fill)
}
```

- Decode: `CGImageSourceCreateThumbnailAtIndex` with `kCGImageSourceThumbnailMaxPixelSize` = the larger side of `pixelSize`, `kCGImageSourceCreateThumbnailFromImageAlways: true`, `kCGImageSourceShouldCacheImmediately: true`, `kCGImageSourceCreateThumbnailWithTransform: true`. Sizes are rounded up to the next of 64, 128, 256, 512, 1024, 2048 px so the cache holds few variants.
- Cache: one `NSCache<NSString, CGImage>` with `totalCostLimit` 96 MB (48 MB when `ProcessInfo.processInfo.physicalMemory` is under 4 GB); cost = `bytesPerRow x height`; emptied on a memory warning.
- Faces: each face is cropped from its sheet once, written as a 256 px PNG into `Caches/faces/`, and loaded from there afterwards; a sheet is never kept decoded.
- Avatar heads: the six layers are composited once per look into a 256 px image, written to `Caches/heads/<lookHash>.png`, and loaded like any picture.
- `MBArt` body: shows `cached(...)` at once when present; else the brass placeholder (a `shape` of `MB.well` with a 1 pt `MB.hairFaint` edge and, at 64 pt and above, a faint `MBIcon.crest` at 20% opacity), then starts `image(...)` in `.task(id: key)` and cross-fades the result in over 0.15 s. The size comes from `onGeometryChange`. No `UIImage(named:)`, `UIImage(contentsOfFile:)` or `preparingForDisplay()` anywhere else.
- Each decode is inside a signpost interval "ImageDecode".

### 14.4 Lists and lazy building

1. Any vertical run of more than 8 items of one kind is a `LazyVStack` inside `MBScroll`, with stable `id`s from the data, never an index.
2. `List` is not used (its stock rows, separators and swipe actions show through).
3. `MBCardGrid` is not lazy and is capped at 14 items (6.6).
4. Rows in a lazy stack use `mbCard(lift: .flat)` or sit inside one card; a row has no shadow, no blur and no `GeometryReader`.
5. Sub-tab pages build lazily: the visible page and its two neighbours.
6. The five tabs are built on first visit and kept (7.5).
7. Sheet, moment and alarm content is built when shown, once.
8. No `AnyView` in rows or cards. Component slots are generic `@ViewBuilder` parameters.
9. No `GeometryReader` inside a row or card; sizes come from `onGeometryChange`, `containerRelativeFrame` or a `Layout`.

### 14.5 Measuring (decision 3.4)

- `enum MBSignpost` (NEW, `Design/Perf/MBSignpost.swift`) wraps one `OSSignposter(subsystem: "Ledger", category: "Perf")`, in Release builds too. Intervals: "DayAdvance", "ScreenOpen" (argument: screen name; begun in `mbScreen`'s `onAppear` of the pushing tap and ended on the destination's first `onAppear`), "PopupShow" (sheets, moments, alarms), "ImageDecode", "Launch", "SummaryBuild" (argument: struct name). It replaces `TabSwitchTimer`.
- Budgets: "ScreenOpen" under 100 ms; "SummaryBuild" under 8 ms on the main thread (else move it to a background task); "PopupShow" under 50 ms; "DayAdvance" under 900 ms on an iPhone 12; zero hitches during the grow transition, the tab change and the day turning in the CI hitch test.
- The gallery's Meter page shows frame time and dropped frames from a `CADisplayLink` (its `preferredFrameRateRange` set to 80 to 120, preferred 120).

---

## 15. Code layout

### 15.1 Where the system lives

Everything new is under `native/App/Ledger/Design/` in these folders (subfolders are picked up by the existing `sources: - path: Ledger` entry; `createIntermediateGroups` is already on).

| Folder | Files |
|---|---|
| `Design/Tokens/` | `MBColor.swift` (the `MB` colours, gradients, `Color(hex:)`, `MB.tone`, `MB.change`), `MBMetrics.swift` (`MB.Space`, `MB.Radius`, `MB.Stroke`, `MB.Icon`, `MB.windowInsets`), `MBRarity.swift`, `MBAccent.swift`, `MBDayPhase.swift` |
| `Design/Type/` | `MBTextRole.swift`, `MBFont.swift`, `MBText.swift` (`mbText`), `MBMoneyFormat.swift` |
| `Design/Surfaces/` | `MBGround.swift`, `MBGoldDust.swift`, `MBRays.swift`, `MBCardSurface.swift` (`mbCard`, `mbWell`), `MBFeatureCard.swift`, `MBGlassCard.swift` (with `MBGlassCache`), `MBPictureBand.swift`, `MBBankSurface.swift`, `MBLift.swift`, `MBHairline.swift` |
| `Design/Components/` | `MBScreen.swift` (with `MBHeader`, `MBScroll`), `MBTabBar.swift`, `MBTabHost.swift`, `MBSegmented.swift`, `MBRow.swift`, `MBButtons.swift` (the five button styles), `MBHoldButton.swift`, `MBChips.swift` (`MBChip`, `MBPill`, `MBStatusPill`, `MBTag`, `MBSeal`, `MBBadge`, `MBNewDot`), `MBMoney.swift` (with `MBHeroFigure`, `MBDeltaLabel`), `MBCardGrid.swift`, `MBPortrait.swift`, `MBCrestWell.swift`, `MBBankCard.swift` (with `MBCardChip`, `MBCardSheen`), `MBWelcomeBack.swift` (with `MBAwayReport`), `MBCustomiseScreen.swift` (with `MBSkinTile`), `MBObjectCard.swift`, `MBTradeHero.swift`, `MBPayTalk.swift`, `MBDecisionCard.swift`, `MBSheet.swift`, `MBSheetHost.swift`, `MBConfirm.swift`, `MBReceipt.swift`, `MBFounderCard.swift`, `MBSeasonTrack.swift`, `MBBoardTable.swift`, `MBNetworkMap.swift`, `MBStates.swift` (`MBEmptyState`, `MBSkeletonCard`, `MBLockedCard`), `MBControls.swift` (`MBSlider`, `MBSwitch`, `MBStepper`, `MBField`), `MBAppIcon.swift`, `MBSpotlight.swift`, `WrapRow.swift` (moved) |
| `Design/Chat/` | `MBChatScreen.swift`, `MBChatHeader.swift`, `MBChatThread.swift`, `MBChatMessage.swift` (with `MBChatOffer`, `MBChatFigure`, `MBChatVote`, `MBChatOption`), `MBChatBubble.swift`, `MBChatOfferCard.swift`, `MBChatFiguresCard.swift`, `MBChatVoteCard.swift`, `MBChatAnswerCards.swift`, `MBChatComposer.swift`, `MBChatTyping.swift`, `MBTalk.swift` (with `MBTalkKind`, `MBTalkParty`, `MBTalkStatus`), `MBTalkRouter.swift`, `MBTalkArchive.swift` |
| `Design/Cosmetics/` | `MBCardSkin.swift`, `MBCardSkinCatalog.swift`, `MBGroundSkin.swift`, `MBGroundCatalog.swift` |
| `Design/Charts/` | `MBGlowChart.swift`, `MBSparkline.swift`, `MBRingGauge.swift`, `MBBarSlots.swift` (with `MBTermCapsules`) |
| `Design/Motion/` | `MBMotion.swift` (with `MBMotionContext`), `MBAnimations.swift`, `MBRollingFigure.swift`, `MBGrow.swift` (with `MBTravelLayer`), `MBDayTurn.swift`, `MBAmbient.swift` |
| `Design/Feel/` | `MBFeel.swift`, `MBHaptics.swift` |
| `Design/Sound/` | `MBSoundCue.swift`, `MBSound.swift` |
| `Design/Events/` | `MBEvent.swift` (with `MBEventLevel`, `MBEventFamily`, `MBEventChoice`), `MBEventCenter.swift`, `MBEventRouter.swift`, `MBToast.swift` (with `MBToastHost`), `MBEventCard.swift`, `MBMorningCard.swift`, `MBMoment.swift` (`MBMomentStage`, `MBMomentCard`, `MBMomentLayout`), `MBAlarm.swift` |
| `Design/Icons/` | `MBIcon.swift` (with `MBIconView`), `MBGlyph.swift` |
| `Design/Art/` | `MBArtLoader.swift` (with `MBArtKey`, `MBArt`) |
| `Design/Navigation/` | `SwipeBack.swift` (moved from `Motion.swift`), `NavigationRoutes.swift` (moved; `ReturnBar` and `SidebarLabel` removed) |
| `Design/Perf/` | `MBSignpost.swift` |
| `Design/Gallery/` | `MBGallery.swift`, `MBSample.swift` |
| `Resources/Fonts/` | `PlusJakartaSans-Variable.ttf`, `OFL-PlusJakartaSans.txt` |
| `Resources/Sounds/` | the 34 `.caf` files of 9.1 |
| `Resources/Content/art/` | the 30 `moment.*.jpg` paintings of 11.3 |

### 15.2 Naming rules

1. Types: `MB` + a noun (`MBCard` is not a type; the card is the modifier `mbCard`). Views that are a whole component are types; surface recipes are modifiers.
2. Modifiers: `mb` + lower camel case (`mbCard`, `mbText`, `mbSheet`, `mbLift`, `mbStagger`).
3. Tokens: `MB.<name>` for colours, `MB.Space.<name>`, `MB.Radius.<name>`, `MB.Stroke.<name>`, `MB.Icon.<name>`.
4. Enums of choices are nested in their component when only it uses them (`MBStatusPill.State`), top level when shared (`MBRarity`, `MBMoneySize`, `MBTextRole`).
5. A summary struct is `<Screen>Summary`; its builder is `static func make`.
6. Names are stable. A stage specification that needs something this file does not define adds it here first, under the same rules, and does not invent a local variant.
7. Comments in code say what and why in one or two lines and never mention this plan, a stage or a decision number.
8. A type that replaces another is introduced together with the deletion of the old one (15.3); no file in this document describes a rule that another file contradicts.
9. Outside `Design/`, these do not appear (the CI guard of decision 10.3 checks them): `Color(hex:`, `Color(red:`, `Color.white`, `Color.black`, `.font(.system`, `Font.system(`, `design: .serif`, `cornerRadius: <number>`, `.padding(<number>`, `spacing: <number other than 0>`, `.shadow(`, `.blur(`, `Material`, `Image(systemName:`, `UIImage(named:`, `UIImage(contentsOfFile:`, `withAnimation(.` (a literal curve instead of an `MBMotion` name), `UIImpactFeedbackGenerator`, `UINotificationFeedbackGenerator`, `UISelectionFeedbackGenerator`, `AudioServicesPlaySystemSound`, `Toggle(`, `Picker(`, `Menu(`, `Stepper(`, `Slider(`, `ProgressView(`, `List(`, `.sheet(`, `confirmationDialog(`, `accessibilityReduceMotion`, `isLowPowerModeEnabled`, `@EnvironmentObject`, a `Capsule` or `RoundedRectangle` filled with `MB.brass`, `MB.litBrass` or `MB.brassHi` as a button, chip, seal or card background (gold is an outline, a tint of at most 18 percent, text, an icon, a line or a mark of 12 pt or less), and every name in the deletion list (15.3).

### 15.3 The deletion list: what is deleted, and by which package

"Delete" means the file is removed. "Trim" means the file stays and the named types go. The rule (spec README rule 9): the package that introduces a replacement migrates every call site and deletes the old type in the same package. Where a replacement is introduced in one stage and the old type is used by screens that stage rebuilds, a forwarding shim may live until the end of that stage; that stage's closing package (1-T, 2-L, 4-O, 5-X, 6-O, 7a-Z, 7b-J, 7c-K, 8a-P, 8b-H, 8c-N, 9-J) migrates the last call sites and deletes the shim and the old type. Stage 10 deletes only what no earlier stage can: dead code the reports name. The CI design guard (package 10-F1) fails when any file or type in this list still exists after its package. A type is deleted in the package named in the last column and in no other.

Whole files deleted from `Design/` (with every type in them):

| File | Types that go | Replaced by | Deleted by |
|---|---|---|---|
| `Theme.swift` | `Theme` (with `Space`, `Radius`, `Icon`, `Elevation`, `Shadow`), `TextStep`, `TextStepStyle`, `TextStepSizes`, `CapsLabelStyle`, `Hairline`, `Color.inPalette`, `containerInk`, `textStyle`, `capsLabel`, `elevation`, `Font.figure`, `Font.hero`, `Font.serifTitle`, `Font.heading`, `Font.label`, `Font.bodyText`, `Font.caps`, `Font.step`. `Color(hex:opacity:)` and `windowInsets` move to `Tokens/` | Sections 2, 3, 4 | 1-T |
| `OutsidePalettes.swift` | `OutsidePalette`, `\.outsidePalette`, `PhoneApp.outsidePalette`, `PhoneApp.splashPalette` | `MBAccent` | 1-T |
| `AccountPalettes.swift` | `OutsidePalette.passport`, `.control`, `LedgerSeal` | `MBAccent`, `MBCrestWell` | 1-T |
| `NewLook.swift` | `LedgerIcon`, `GlyphView`, `Glyph`, `RedBubble`, `IconCircle`, `AppIconTile`, `RoundBackButton`, `AppHeader`, `AppScreen`, `ReturnLine`, `StatStrip`, `CardRow`, `ActionTile`, `ChoiceCard`, `SegmentedPill`, `TableColumn`, `SharpTable`, `TableHeader`, `TableRow`, `QuietButton`, `SmallOutlineButton`, `PillTabItem`, `PillTabBar`, `appScreen`. `SVGPathData` moves to `Icons/MBGlyph.swift` | 6.1 to 6.4, 12 | 1-T |
| `ButtonSystem.swift` | `LedgerButtonSize`, `LedgerButtonMetrics`, `PrimaryButtonStyle`, `SecondaryButtonStyle`, `TertiaryButtonStyle`, `PrimaryAction`, `PlainTextButtonStyle`, `ImportantButtonStyle`, `PopupFooter`, `PopupActionBar`, `InlineMessage` | 6.3, 6.10 | 1-T |
| `Glass.swift` | `LiquidGlass`, `liquidGlass`, `liquidGlassCircle`, `liquidGlassCapsule`, `GlassGroup` | 5.3, 5.4 | 1-T |
| `Components.swift` | `Card`, `LedgerSection`, `ListRow`, `GoldButtonStyle`, `QuietButtonStyle`, `Sparkline`, `Chip`, `Stat`, `KeyFigures`, `LedgerBackdrop`, `GlassSurface`, `GlassCapsule`, `LedgerBackground`, `LedgerScreen`, `ValueRow`, `AmountField`, `SectionTabs`, `Meter`, `RateBar`, `SmallOutlineButtonStyle`, `SegmentedChoice`, `confirmAction`. `WrapRow`, `PendingAction`, `ConfirmThreshold`, `KeyboardDismiss` and `keyboardDismissable` move to `Components/` unchanged | Section 6 | 1-T |
| `Motion.swift` | `Motion`, `PowerMode`, `PressableStyle`, `MoneyFlash`, `LiveFigure`, `PulseOnce`, `moneyFlash`, `pulseOnce`. `SwipeBackDelegate`, `SwipeBackSteps`, `swipeBackEnabled`, `noSidewaysDrag` move to `Navigation/SwipeBack.swift` | Section 7 | 2-L |
| `MotionFinance.swift` | `DrawInOnce`, `GoldPulse`, `StaggerReveal`, `ChipFlight`, `MotionOverlay`, `TransferChipView`, `MoneyBurst`, `MoneyTravel`, `GoldReveal`, `GoldRingMark`, and their modifiers | 7.2, 7.6 | 2-L |
| `OrgMotion.swift` | `OrgMotion`, `OrgArrivals`, `OrgEdge`, `OrgConnectorShape`, `OrgConnector`, `OrgPin` | `MBNetworkMap` | 7c-G |
| `Haptics.swift` | `Haptics`, `PopupCue` | Section 8 | 2-C (`PopupCue`: 5-X) |
| `SoundCues.swift` | `SoundCue`, `SoundCues` | Section 9 | 2-C |
| `PopupStyle.swift` | `PopupRole`, `PopupVariant`, `PopupSpace`, `PopupRadius`, `PopupRow`, `PopupBody`, `PopupSection`, `popupText`, `popupField`. The `extension HireFeedback` moves beside `HireFeedback` | `MBSheet`, `MBRow` | 5-X |
| `PopupSystem.swift` | `PopupCategory`, `PopupTone`, `PopupLayout`, `PopupGlass`, `PopupIconRing`, `PopupPrimaryCapsuleStyle`, `PopupTextActionStyle`, `HoldToConfirmButton` | `MBSheet`, `MBHoldButton` | 5-X |
| `CenterSheet.swift` | `CenterSheetSize`, `PopupHeaderRow`, `PopupCloseButton`, `CenterSheetFrame`, `centerSheet`, `centerSheetTitle`, `popupFooter`, `centerSheetLocked` | `MBSheet` | 5-X |
| `PopupHost.swift`, `PopupQueue.swift`, `PopupEntrance.swift`, `PopupSizing.swift`, `PopupStack.swift`, `PopupKit.swift`, `GamePopup.swift`, `ConfirmPopup.swift`, `PopupGallery.swift` | `PopupDraw`, `PopupEntry`, `PopupHost`, `PopupHostLayer`, `PopupRegistration`, `PopupHostModifier`, `PopupCarriedEnvironment`, `HostedPopupModifier`, `PopupPriority`, `PopupQueue`, `PopupEntrance`, `PopupSizing`, `PopupStep`, `PopupStack`, `InfoPopoverButton`, `PopupPrimaryButtonStyle`, `PopupQuietButtonStyle`, `PopupOptionButton`, `LedgerField`, `GamePopup`, `ConfirmPopup`, `PopupGallery` | `MBSheetHost`, `MBEventCenter`, `MBConfirm`, `MBField`, `MBGallery` | 5-X (`ConfirmPopup.swift`: 2-H) |
| `Celebration.swift` | `ConfettiPiece`, `ConfettiBurst`, `confettiBurst`, `ClaimButton`, `FullScreenCelebration` | `MBMomentStage` | 5-X |
| `ScreenKit.swift` | `ScrollScreen`, `FixedScreen`. The `GameStore.popupOpen` extension is deleted with the popup queue | `mbScreen`, `MBScroll` | 1-T |
| `ScreenBackdrop.swift` | `ScreenBackdropFill`; `ScreenBackdropKey` moves into `Surfaces/MBGround.swift` | `MBGround` | 1-T |
| `AppLaunchSplash.swift` | `AppLaunchSplash` | 7.4 | 2-J |
| `CountedFigure.swift`, `HeldValue.swift`, `ArrowAmount.swift` | `CountingText`, `CountKey`, `CountedFigure`, `HeldValue`, `RollingMoney`, `RevealOnChange`, `StockTriangle`, `StockArrow`, `ArrowAmount`, `OptionalFont`, `ChangeNote` | `MBRollingFigure`, `MBPill` | 2-L (`ArrowAmount.swift`: 1-T) |
| `LiveSparkline.swift`, `LedgerCharts.swift` | `LiveSparkline`, `ChartKey`. `SeriesStep` and `SeriesShape` move into `Charts/MBSparkline.swift` | 6.5 | 4-O |
| `LedgerSlider.swift`, `StepperPill.swift`, `ShopControls.swift`, `BudgetControls.swift`, `TypedPriceField.swift`, `InfoSheetButton.swift` | `LedgerSlider`, `LedgerSwitch`, `LedgerToggleStyle`, `StepperPill`, `ShopQuantity`, `BudgetChip`, `BudgetMenu`, `BudgetPicker`, `TypedPriceField`, `InfoSheetButton`, `InfoLine` | 6.13, `MBSheet` | 1-T (`InfoSheetButton.swift`: 2-H) |
| `FinanceKit.swift`, `PhoneKit.swift`, `MoreKit.swift`, `OverviewKit.swift`, `SystemKit.swift`, `SettingsTable.swift`, `GroupComponents.swift`, `StructureKit.swift`, `ListingKit.swift`, `TeamComponents.swift` | `FinanceColor`, `AcctPressStyle`, `AcctPanel`, `AcctDivider`, `AcctLabel`, `AcctRow`, `AcctPill`, `AcctPrimaryButton`, `AcctSecondaryButton`, `AcctNotice`, `AcctSearchField`, `IvoryPanel`, `CardSection`, `CardLine`, `FigureCard`, `HeroFigure`, `NoteCard`, `RowLine`, `LinkLabel`, `GreyOutlineButtonStyle`, `PhonePageScroll`, `MoreHeader`, `MoreBlock`, `EntityCard`, `MoreChevron`, `FigureStrip`, `TinyButtonStyle`, `OverviewCaps`, `OverviewFigureCard`, `OverviewMenuItem`, `OverviewRowData`, `OverviewRow`, `OverviewTable`, `LedgerGlyph`, `LedgerRow`, `CombinedElement`, `OptionalIdentifier`, `Figure`, `FigureRow`, `ProgressLine`, `EmptyState`, `LoadingState`, `ChartPalette`, `ChartFrame`, `SegmentTrack`, `SettingOpens`, `SettingsTableRow`, `OverviewSettingsCard`, `SettingsTable`, `SettingsPage`, `GroupLinkRow`, `StructureAvatar`, `StructureHealthPill`, `StructureSplitBar`, `StructureRow`, `StructureCrumb`, `StructureCrumbs`, `ListingPill`, `ListingHero`, `ListingPanel`, `ListingStats`, `ListingCountdown`, `RoleScopeBadge`, `ManagementRow`, `PeopleSheet`. `StructureWords` and `HireFeedback` (text and logic) move to the feature folders that use them | `MBRow`, `MBCardGrid`, `MBMoney`, section 6 | 8a-P (`OverviewKit.swift`: 7a-Z; `SystemKit.swift`: 4-O; `SettingsTable.swift`: 6-O; `GroupComponents.swift`, `StructureKit.swift`, `ListingKit.swift`: 7c-K; `TeamComponents.swift`: 7b-J; `PhoneKit.swift`, `MoreKit.swift`: 8a-P) |
| `SegmentPager.swift`, `TabPager.swift` | `SegmentPager`, `PageSwipeGate`, `TabPager` | `MBSegmented`, `MBTabHost` | 1-T (`SegmentPager.swift`), 2-I (`TabPager.swift`) |
| `CoachMarks.swift`, `GuideMarks.swift` | `CoachMark`, `CoachMarks`, `CoachAnchorKey`, `GuideMarkView`, `GuidePointer`, `GuideHint`, `GuideTiming`. `FirstRunFlags`, `CoachStop`, `CoachTrigger`, `CoachRoute`, `CoachTour`, `CoachTours` (the tour data) move to `Features/Home/` and feed `MBSpotlight` | `MBSpotlight` | 6-H |
| `NewMarker.swift` | `NewMarkerStyle`, `NewMarkerShape`, `NewMarker`, `NewGroupMarker`. `MarkerBudget`, `MarkerBudgetKey`, `MarkerPageActiveKey`, `MarkerBudgetScope` move into `Components/MBChips.swift` beside `MBNewDot` | `MBNewDot` | 1-T |
| `PlayerCard.swift`, `ProfileBadges.swift` | `PlayerCardFigure`, `CardPart`, `PlayerCard`, `AddChip`, `ProfileBadgeMark`, `ProfileBadgeRow`. `PlayerCardData` and `ProfileBadge` (data) move to `Features/Profile/` | `MBFounderCard` | 9-E1 |
| `UnlockKit.swift` | `UnlockPopup`, `LockedBlock`, `ThinProgress`. `UnlockPrompt` (data) moves to `Core/` | `MBEventCard`, `MBLockedCard` | 5-X |
| `DocumentViewer.swift` | `DocumentView` | An `.full` `MBSheet` built from `mbText` roles | 2-H |
| `PerfLog.swift` | `TabSwitchTimer` | `MBSignpost` | 3-L1 |
| `BrandWords.swift` | `BrandBar` goes; `BrandWords` (text) moves to `Features/Companies/` | none | 7a-Z |

Files trimmed or kept in `Design/`:

| File | What happens | Trimmed by |
|---|---|---|
| `AnimatedArt.swift` | Keep `OpeningClip`, `ClipLook`, `ClipGrade`, `OneShotClip`, `OneShotView`, `ArtLibrary.openingClip` (the box opening). Delete `AnimatedClip`, `LoopingPlayer`, `PlayerView` and `ArtLibrary.animationURL`. `ClipGrade` takes its tints from `MBRarity.vivid` | 9-J |
| `ArtLibrary.swift` | Keep the manifest lookup; every image read goes through `MBArtLoader`; the `NSCache` goes. Moves to `Design/Art/` | 3-E3 |
| `ItemArt.swift` | Keep `ArtAsset` and `EquipmentTradeKey` (name resolution). Delete `ItemArt`, `SlotImage`, `LogoBadge` as views and the `UIImage(named:)` path; call sites use `MBArt`. Moves to `Design/Art/` | 3-E3 |
| `ThumbnailView.swift` | Delete `ThumbnailView`, `ThumbShape`, `ThumbSpec`; keep `ThumbKind` only if a feature still needs the name mapping, else delete the file | 3-E3 |
| `FaceSheet.swift` | Keep the crop table; decoding moves into `MBArtLoader`. Moves to `Design/Art/` | 3-E3 |
| `EmblemCatalog.swift`, `EmblemView.swift` | Keep (code-drawn fallbacks for items with no picture). `EmblemFrame` colours come from `MBRarity.color`; fonts and radii come from tokens | 9-J |
| `RewardThumb.swift` | Keep the data and logic types (`Unlockable`, `Wearing`, `RewardStage`, `RewardPlace`, `RewardReveal`, `RewardUse`). The views (`RewardPicture`, `RewardThumb`, `RewardChip`, `RewardUseBar`, `RewardFacts`, `RewardRevealCard`) are rebuilt in stage 9 on `mbCard`, `MBArt` and `MBRarity` | 9-J |
| `NavigationRoutes.swift` | Keep `NavRoute`. Delete `ReturnBar` and `SidebarLabel`. Moves to `Design/Navigation/` | 2-L |
| `Words.swift` | Keep (text helpers) | none (kept) |

Also deleted outside `Design/` because this system replaces them:

| What | Where | Deleted by |
|---|---|---|
| `outsideScreen` | `Features/Phone/OutsideChrome.swift` (the file) | 8b-H |
| The six palettes and the `extension Glyph` | `Features/World/WorldKit.swift` | 8c-N |
| `StoreColors`, `BoxRarity.storeTint`, `StorePriceLabel` | `Features/Store/StoreLook.swift` | 9-J |
| `StoreFloat`, `StoreSheen`, `CountingNumber` | `Features/Store/StoreFx.swift` | 2-L |
| `StoreAppear`, `StoreRays` | `Features/Store/StoreFx.swift` | 9-J |
| `PhoneBackdrop` | `Features/Phone/PhoneAppScreen.swift` | 8a-P |
| `PhoneApp.tint` | `Features/Phone/PhoneApps.swift` | 8a-P |
| `AppTab.accent`, `AppTab.glyph`, `AppTab.symbol` (replaced by `AppTab.mbIcon: MBIcon`) | `Core/GameStore.swift` | 2-I |
| `ZoomSwitch` | `Features/Root/CompanyRouteDestinations.swift` | 2-J |
| `NoticePopup`, `OutcomePopup`, `DecisionPopup`, `RedAlertPopup`, `ErrorPopup` | `Features/Root/GamePopups.swift` | 5-X |
| `HomeAlertPopup` | `Core/GameStore+Popups.swift` | 5-X |
| `HomeDecisionPopup` | `Features/Home/HomeDecisionButtons.swift` | 4-F |
| `DecisionChoices`, `DecisionAnswerButton` | `Features/Root/DecisionAnswerKit.swift` | 4-F |
| `DailyReportPopup`, `DayCloseView` | `Features/Reports/MorningBriefing.swift` | 4-G |
| `CelebrationPopup` | `Features/Reports/ReportPrompt.swift` | 5-X |
| `GameStore.showReturnRecap()` as a popup raiser, the `recap` branch of `NoticePopup`, `Toast.style == "recap"`, the 15 minute `recapAfterAway` | `Core/GameStore.swift`, `Features/Root/GamePopups.swift` | 6-Q |
| The net worth hero card, the group value card and the Bank balance hero (`HeroFigure`, `OverviewFigureCard` on those screens) | `Features/Home`, `Features/Companies/GroupView.swift`, `Features/Phone/BankView.swift` | 4-H (Home), 7c-K (Group), 8a-P (Bank), each migrating to `MBBankCard` (created by 1-S) in the same package |
| Every conversation built as a popup, a sheet of steps or a speech line: the decision popups above, the hire, offer, negotiate and sell sheets, executive search and review sheets, board and joint venture meeting lists, `SpeechLine` and `SheetSteps`, the Marketplace haggle and friend message screens | `Features/Companies`, `Features/Phone`, `Features/World`, `Features/Online` | 4-F and 4-N (decisions), 5-12 and 5-15 (board and decision events), 7b-C to 7b-G (people talks), 7c-B to 7c-K (board, tender, supplier, franchise, joint venture, sale), 8a-C and 8a-F (banker and accountant), 8b-F and 8b-G (Marketplace), 8c-K (friends and player deals); each package migrates its talks to `MBChatScreen` (6.16) and deletes the old flow in the same package |
| The image sets `HomeBackdrop` and `Store`, the empty `Art` folders | `Assets.xcassets` | 1-T (`HomeBackdrop`), 9-J (`Store`, `Art`) |
| The unit tests `PopupHostTests`, `PopupQueueTests`, `PopupSizingTests` (replaced by tests of `MBEventCenter`'s queue rules in 10.2) | `native/App/LedgerTests` | 5-X |

## 16. Resolutions: parameters, final spellings and the register of extra names

The stage specifications depend on this section for parameters and names that sections 2 to 15 summarise. Rules:

- The extension rule. A later stage may add a defaulted parameter, a case or a modifier to a component that an earlier stage created, but only in the package named here as the extension owner, and never by re-creating the file or changing an existing signature. A component is created by exactly one package (the register in 16.R).
- Names the specs use that are not in sections 2 to 15 are listed in 16.R with their file and creating package. A type marked "private" there is internal to that package and is not part of the vocabulary.

### 16.A Names that differ from the summaries in sections 6 to 15 (final spelling)

| Topic | Final rule |
|---|---|
| Images (14.3) | Two layers, both public. Stage 3 (3-E1) builds `ArtSource`, `ArtIndex`, `ArtLoader` (`Design/ArtLoader.swift`), `ArtLoaded` and `ArtImage(source:size:shape:fallback)`. Stage 1 (1-E) builds `MBArtKey` and `MBArt(_ key: MBArtKey)` in `Design/Art/MBArt.swift`; 3-E1 changes only `MBArt`'s body to call `ArtLoaded`. `MBArtKey` maps to `ArtSource`: `.cell(sheet:cell:)` to `ArtLibrary.cellSource`, `.file(name)` to `ArtAsset.source(name)`, `.face(key)` to `ArtSource.face`, `.painting(id)` to `ArtIndex.url("moment.<id>")`. Screens use `MBArt` when they hold a key and `ArtImage` when they hold an `ArtSource`. Every `MBArtLoader` in 14.3 and 15 reads `ArtLoader`. Prewarm is `ArtLoader.shared.prewarm(_ sources: [ArtSource], pixels: Int)` (added by 3-E1). `MBCrestWell(art:)` takes `MBArtKey?`. |
| Summaries (14.2) | The pattern is stage 3's: every `<Screen>Summary` conforms to `protocol ScreenSummary` (`Core/ScreenSummary.swift`, 3-B) and a screen reads it with `store.summary(_:_:)`. The `.task(id: store.revision)` example in 14.2 is the same call spelled out. |
| Spotlight (6.13) | The scrim never takes a touch; only the advice capsule and the Skip button do. Signature: `MBSpotlight(targets: [MBSpotlightTarget], index: Binding<Int>, onSkip: () -> Void)`; `MBSpotlightTarget` is `(anchor: CoachAnchor, line: String)`. `CoachAnchorKey`, `coachAnchor(_:enabled:)` and `coachTopStrip(_:height:)` are kept and move to `Features/Home/TutorialTours.swift` (15.3 does not delete them). |

### 16.B Tokens, type and money (sections 2 to 4)

1. `MB.portraitWell` = #241E17 (the face background of `MBPortrait`; used by `MBCrestWell` too). Added to `MBColor.swift` by 1-A.
2. `MB.cover(_ name: String) -> Color` in `MBColor.swift` (1-A): sage #86B4A0, clay #C8706A, slate #7F9BC4, ink #9A94C4, sand #D0A86F, moss #86B890, default `MB.brass`. Used only as the Desk notebook tint and cover dot; it is cosmetic, not a meaning colour.
3. `MBMoneyFormat` additions (1-B): `MBMoneyParts.symbolTrails: Bool` (currencies printed after the digits: kr, zł, three-letter codes); the currency word table for `spoken` ("pounds", "euros", "dollars" and the rest, listed in 1-B step 6); the suffix keeps the engine's `k`, `M`, `bn`; `price(_ value: Double, _ currencyCode: String) -> MBMoneyParts` and `priceDecimals(_ value: Double, _ currencyCode: String) -> Int` (two decimals under 100 local units, none above; symbol behind for three-letter codes, `kr` and `zł`).
4. Currency in summaries. `MBMoney`, `MBRollingFigure`, `MBDeltaLabel`, `MBMoneyFormat` and every summary struct take `currency: String` (the code, never the engine `Currency`), resolved through one cached table built from the engine at each summary change (`MBCurrencyTable.shared`, 1-B). `currency: nil` is allowed on `MBRollingFigure` and `MBDeltaLabel` for plain numbers (gold, percentages, counts, shares, multiples); the spoken form of a gold change is "up 120 gold".
5. `MBMoneySize.of(_ amount: Double, netWorth: Double) -> MBMoneySize?` (8.3, owner 2-B): nil under 0.01% of net worth, else the size by the table. `MBHaptics.money(_:netWorthBefore:duringDayTurn:)` uses it.
6. `MBFont.custom(size:weight:figure:relativeTo:type:)` and `MBFont.uiFont(_:_:)` (3.3, 1-B): a raw-size font for the shims (`Font.hero(_:)`, `Font.figure(_:weight:)`, `TextStep`) and the `UIFont` for the type test. `custom` clamps the weight to at least 400 below 24 pt.
7. Heights and bands for the guard (4.1, 4.2): when a view's role is not obvious, spacing snaps to the nearest `MB.Space` value and radii to the nearest `MB.Radius` value by the bands of stage 10 R3.3 and R3.4 (copied there as tables; they are the fallback, not a licence).
8. Dynamic Type screenshots (13.2): CI uses the launch argument `-UIPreferredContentSizeCategoryName` with `UICTContentSizeCategoryAccessibilityM` and `UICTContentSizeCategoryAccessibilityXXXL` (sets X and Y of 10-G1).

### 16.3 Surfaces and containers (section 5, 6.1 to 6.4, 6.10, 6.13)

1. `MBGlass.swift` (`mbGlass`, 1.3) and `MBGlassCache` are created by 1-E; `MBGlassEdge { case gold, alarm }` by 1-E.
2. `mbScreen` parameters, final: `mbScreen(title:subtitle:accent:showsBack:isTabRoot:titleVisible:app:travelID:pinned:trailing:)`. `titleVisible: Bool = true` (the title fades on `MBMotion.fade` so a page whose hero shows the name can show it in the header only after the hero scrolls away), `app: PhoneApp? = nil` (draws `MBAppIcon(app:size: 28)` left of the title block), `travelID: String? = nil` (marks the header title as the `mbTravelTarget`, 7.4), `pinned` (a view drawn under `MBHeader`, pinned while content scrolls, on `MB.ground` with the header's fade). Created by 1-J; the added parameters are made by 2-J (`titleVisible`, `travelID`), 8b-A (`app`) and 8c-A (`pinned`) as defaulted parameters.
3. `MBHeader(home:)` takes `MBHomeHeaderInfo`, `onProfile` and `onGold`. Its gold pill is drawn inside `MBHeader` (5.2) until 9-A replaces it by `MBGoldPill(id: "home")` (16.4.15); in both forms it reads `StoreSession.shared.gold` and never calls `StoreSession.load()` on appear. `MBHeaderHelp { title, text, key }` and `\.mbHeaderHelp` (8a-A): the header then shows `MBRoundButton(icon: .info, label: "What this app does")` with a first-visit ring that pulses its opacity (the `liveDot` loop) and opens a `.fit` sheet.
4. `MBTabBar` initialiser: `init(selection:badges:locked:onSelect:onReselect:)`; `AppTab.mbIcon`: `.custom` is `.store`, `.group` is `.group`, `.company` is `.home`, `.projects` is `.rocket`, `.phone` is `.phone`. `MBTabHost` clears `CoachAnchorKey` for hidden tabs. `MBTabBar.Item` exists for `PillTabBar` to forward.
5. `MBSegmented`: `init(selection:items:title:style:label:)` (2-I) and, added by 7c-E, `badges: [T: Int] = [:]` (an `MBBadge` at the item's top-right: centre + 4 pt x, top -6 pt); added by 8a-B, `identifier: ((T) -> String)? = nil` as the last parameter (sets each item's accessibility identifier; UI tests rely on `bank-tab-*`, `news-section-*`, `board-kind-*`).
6. `MBHoldButton` (created by 1-J; behaviour 2-D). Final initialiser: `MBHoldButton(title:doneTitle:tone:duration:identifier:riseSound:landSound:awaits:onPhase:action:)`. `identifier: String? = nil` (UI tests use `confirm-go`); its accessibility activation confirms directly when it already sits inside a confirm sheet. `riseSound: MBSoundCue = .holdRise`, `landSound: MBSoundCue? = .stamp`, `onPhase: ((MBHoldPhase) -> Void)? = nil` with `enum MBHoldPhase { case began(Date, duration: Double), cancelled, landed }` (extension owner 9-B, so the box hold plays `boxBuild`). `awaits: Bool = false` makes `action` `() async -> Bool` (extension owner 7c-A): landing plays haptic `holdLand` only (no sound), the label becomes three 6 pt dots pulsing, the fill stays full; true gives label `doneTitle` and sound `stamp`; false drains the fill in 0.2 s `easeOut` with haptic and sound `refuse`; accessibility value "Working" while waiting.
7. `MBSeal(text:tone:feel:cue:)`. `feel: MBFeel? = .sealThud` is the haptic and `cue: MBSoundCue? = .stamp` the sound; `nil` plays nothing. A seal that lands right after a hold landing is created with `cue: nil`; a receipt seal passes `cue: .till`; a goal stamp passes `feel: .stamp`. Seal words: Signed, Sold, Listed, Won, Filled, Approved, Paid, Closed, Elected, Filed, Quashed, Guilty, Member, Covered, Founder; `Bankrupt`, `Seized` and `Guilty` use `tone: .alarm`. Creator 1-H, with both parameters; no later package adds them.
8. `mbSheet`: forms `mbSheet(isPresented:title:detent:bleed:onDismiss:content:)` and `mbSheet(item:title:detent:bleed:onDismiss:content:)` where for the item form `title` is `(Item) -> String`. `bleed: Bool = false` (content sets its own side margins); `onDismiss` is called after `sheetOut` completes; modifiers `mbSheetTitle(_:)`, `mbSheetFooter { }`, `mbSheetLocked(_:)`. The scrim is drawn once by the host for every popup and sheet (one steady dim across a chain). Until stage 5 `mbSheet` registers through the existing `HostedPopupModifier` into `PopupHost` with `PopupDraw.sheet(title:detent:bleed:)` (NEW, 2-F) and `PopupHostLayer` draws `MBSheet`; in stage 5 `PopupHostLayer` becomes `MBSheetHost` and `PopupHost` becomes `MBSheetCenter` (public `var isPresenting: Bool`). Reason: a `PreferenceKey` carrying view content is not `Equatable`.
9. `mbConfirm`: `PendingAction` gains `goldPrice: Int?` (9-D): the confirm shows `MBCoin`, the price in `bigFigure`, "gold" and "You have X gold, Y after."
10. `MBRow(title:subtitle:leading:trailing:trailingCaption:chevron:isNew:action:)`: `trailingCaption: String?` is a `micro` line in `MB.inkFaint` under the trailing figure (running balance, "Left £X"); extension owner 8a-E.
11. `MBField(text:placeholder:prefix:suffix:message:keyboard:isAmount:lines:limit:)`: `placeholder: String = ""`, `keyboard: UIKeyboardType = .default`, `lines: ClosedRange<Int> = 1...1` (the field grows from `lowerBound` to `upperBound` lines of `body` text; height 48 is the minimum), `limit: Int? = nil` (a `micro` counter in `MB.inkFaint` at the bottom-right). One package adds all of them: 7c-A (it is the first user).
12. `MBStepper(value:range:step:unit:decimals:label:format:)`: `step: Double = 1`, `unit: String = ""`, `decimals: Int = 0`, `format: ((Double) -> String)? = nil`. One package adds them: 7c-A.
13. `MBLockedCard(title:requirement:progress:progressText:onTap:preview:)` with an optional `@ViewBuilder preview` drawn under the frost.
14. `MBEmptyState`: the one initialiser is `init(drawing: MBEmptyDrawing, title: String, actionTitle: String? = nil, action: (() -> Void)? = nil, kind: Kind = .normal)` with `enum MBEmptyDrawing: Equatable { case nothingYet, nothingFound, error, glyph(MBIcon) }` (`.glyph` draws the icon at 48 pt in `MB.brass` @70%) and static constructors `nothingYet(title:actionTitle:action:)`, `nothingFound(title:actionTitle:action:)`, `error(title:retry:)`. Creator 1-J; stage 10 (10-A) adds the 40 per-screen drawings as `MBIcon` cases. First time: the first time one of the 40 main screens shows its empty state on a device, the drawing draws on (0.6 s, `drawOn`), the text rises and the action arrives (`cardIn`, 300 ms); later visits show the finished state (`MBEmptySeen`, `UserDefaults` key `mb.emptySeen`).
15. `MBSkeletonCard(kind: MBSkeletonKind)` with `enum MBSkeletonKind { case hero, half, wide, strip, row }` (created by 1-J). `MBGridItem.Kind` (4-B) has `var skeleton: MBSkeletonKind` (`.fit` maps to `.row`).
16. `MBSpotlight`: see 16.A.
17. `MBSheet` and `MBToast` take their fill from `mbGlass` (1.3); the toast keeps `MB.brassEdge`.

### 16.4 Buttons, chips, figures (6.3, 6.4)

1. `MBButtonSize { case large, regular, small }`, `MBLoadingDots` (three 6 pt dots; used by every loading button, `\.mbButtonLoading`), `mbBlockedReason(_:)` and `mbCardTint(_:)` are created by 1-H.
2. `MBCoin(size:)`: the one picture of gold, drawn in code: a disc of `MB.litBrass`, a `MB.Stroke.rim` ring in `MB.brassLo`, and the `.ledgerMark` glyph in `MB.brassInk` @55%. A coin is an object picture, not a surface or a control: it is the only brass-filled disc besides marks of 12 pt or less. Used by the gold pill, `StoreCoin`, `GoldAmount` and the Home gold chip. Creator 1-H.
3. `MBRollingFigure` final initialiser: `MBRollingFigure(value:currency:role:kind:from:unit:decimals:flash:start:duration:feedback:netWorthBefore:delta:)`. `enum Start { case previous, zero, value(Double) }` (`from: Double?` is the same as `.value`); `unit: String = ""`; `decimals: Int = 0`; `flash: Flash = .byDirection` with `.inverted` (down flashes `MB.gain`: a price the player pays) and `.none` (auction prices); `netWorthBefore: Double? = nil` sizes the money haptic (8.3); the stage 2 bridge `init(value:format:tint:delta:start:duration:feedback:netWorthBefore:)` stays for the migrated call sites. The delta label uses the same unit and decimals. Creator 2-E; extension owners 8b-A (`flash`), 8c-A (`from`, `unit`, `decimals`).
4. `MBDeltaLabel(amount:currency:)` with `currency: nil` (16.B.4).
5. `MBRingGauge(value:label:tone:size:style:centre:showsValue:)`: `enum Tone { case brass, gain, caution, loss }`; `enum Style { case fill, segments(Int), thinning }`; `centre: String? = nil` replaces the centre text and the accessibility value (the trade hero shows "7" with "of 12 spaces"; at 36 it is `smallFigure`); `showsValue: Bool = true` (false draws nothing in the centre; the Atlas shield draws a glyph). Creator 1-I (with these parameters; 4-A and 7a-B do not re-create it).
6. `MBGlowChart(points:range:labels:valueLabels:emptyText:negativeFill:reference:referenceLabel:accessibilityValue:)`: `points: [Double]` oldest first; `range: MBGlowChart.Range` (`enum Range: String, CaseIterable { case week = "7D", month = "30D", year = "1Y" }`; it is the identity of the cross-fade); `labels: [String]` four x-axis labels, the last "Today"; `valueLabels: [String]` four value labels; `emptyText: String?` (default "Your chart starts tomorrow"); `negativeFill: Bool = false` (the area under zero in `MB.loss` @22%); `reference: Double? = nil` with `referenceLabel: String = ""` (a dashed 1 pt `MB.inkFaint` line, 3 on 3 off, with a `micro` label at its right end, drawn in the same `Canvas`; the y-range includes it). A chart that has no range switch passes `.month`. Creator 1-I.
7. `MBSparkline(points:tone:spoken:)`: `enum Tone { case neutral, gain, loss }`. Creator 1-I.
8. `MBBarSlots(values: [Double?], labels:currentIndex:spoken:)`, `MBTermCapsules(total:done:)`: for a term over 12 months it draws one capsule per year (`total = ceil(months / 12)`) with the label "3-year term". Creator 1-I.
9. `MBDonut(slices:centre:centreCaption:)` (`Design/Charts/MBDonut.swift`, 8a-E): 132 pt, 18 pt arcs, 1.5 degree gaps, series colours of 2.5 plus `MB.inkFaint` for "Other", `drawOn` sweep 0.6 s, accessible values.
10. `MBStarRow(rating:size:animated:)` (`Design/Components/MBStarRow.swift`, 8a-L): `star.fill` is allowed inside `MBStarRow` only, always over the outline (12.1 exception).
11. `MBTicker(items: [MBTickerItem], onTap:)` and `MBTickerItem { id, label, value, currencyCode, ... }` (`Design/Components/MBTicker.swift`, 8c-A; exact in 8c-A step 12). The ticker row moves left at 28 pt/s, one Core Animation linear offset repeating; it stops under the pause rules of 7.9 and is then a static scrollable row. Loop row `ticker` in 7.8.
12. `MBPayTalk` (`Design/Components/MBPayTalk.swift`, 4-P): the `.payTrack` view inside a chat thread (6.16): two figures sliding toward each other along a track, with the offer marker a 20 pt `MB.ground` disc with a 2 pt `MB.brass` ring. It exists only inside `MBChatThread`; the thread kit that hosts it is created by 4-P (16.R).
13. `MBOrderTicket` (`Design/Components/MBOrderTicket.swift`, 7c-K): the one order ticket of decisions 7.x and 8.4. API in 7c-K step 1. 8c-C supplies its content; it does not draw a second ticket (see 8c-C).
14. `MBReceipt`, `MBReceiptSummary`, `MBReceiptLine`, `MBReceiptCenter`, `MBReceiptHost` and `mbReceiptTarget(_ id:)` (`Design/Components/MBReceipt.swift`, 8b-A). The receipt is a glass card (`mbGlassCard`, no gold edge) that stays in place: it never travels. Its exit is a fade to 0 with scale 0.96 over 0.25 s on `MBMotion.fade`; the target view named by `mbReceiptTarget` then plays one `edgeFlash`. (Decision 2.4: no flying receipts.) `MBCashPill(label:amount:currencyCode:spokenOwner:)` is the header pill a brand app spends from (the Home gold pill without the coin and plus button); it replaces `MarketGoldPill` and `LuxuryHeader`'s cash line.
15. `MBGoldPill(id:showsPlus:)` (`Design/Components/MBGoldPill.swift`, 9-A): the gold balance pill of 5.2 as a component, used by `MBHeader(home:)` and every screen that shows gold: the figure rolls, the pill bumps on gain (`MBMotion.reward`, 1.0 to 1.08) and shows a delta label (`currency: nil`).
16. The reward kit. `MBRewardFlight` and `MBRewardFlightHost` (`Design/Motion/MBRewardFlight.swift`, 9-A) lift a reward item off its track and carry it to its home. They carry only items (cosmetics, boxes, trophies, collectibles) and only to the Store tab or the cabinet: lift offset -24 and scale 1.15 on `MBMotion.reward`, travel on `MBMotion.zoom`, scale 0.3, fade in the last 30%, at most 8 in the air, 80 ms cascade spacing; Reduce Motion fades in place. Gold and cash rewards never fly (decision 2.4): the `MBGoldPill` or the cash figure rolls with a delta label while the reward chip fades out in place. 9-A, 9-H and 9-I are written to this rule. Added to 7.3 and 7.8 as "Reward flight".
17. Haptics for the box (8.2): the lid plays `.boxBurst(.common)`; the card's face plays `.boxBurst(rarity)` for rare and above (recipes in the 8.2 row). The rarity layer of the `boxBurst` sound (9.1: `reward`, `figureLand`, `momentRise`) moves from 150 ms after the lid to the card's face. 10.4 row "Box opened": haptic `holdClimb`, `boxBurst(.common)`, `boxBurst(rarity)`; the burst takes the one colour `MB.brassHi` for every rarity (decision 9.2 holds the rarity back); `ClipGrade` takes `MB.brassHi`. No `MBFeel` case is added.
18. Store exceptions (2.6, 1.1): the Store price labels are outline pills in the secondary button recipe (`StorePricePill`: 1 pt `MB.brass` outline over `MB.buttonTintSoft`, label in `MB.brass`). `rotation3DEffect` (7.10) is allowed on the box stage's card flip (`FlipFaces`), once per card, never in a scrolling row.
19. `MBNiche` (6.7, `Design/Components/MBNiche.swift`, built by 9-E2 under this name): recess `mbWell` radius 20, top spotlight a flat `MB.brass` @12% ellipse or the rarity colour @18%, picture 0.62 x width over a floor ellipse, plate capsule 18 high with `MB.brassEdge` and `micro` `MB.brass` text, rarity edge 1.5 pt, new state with `MBNewDot` and one sheen, locked outline at saturation 0 and opacity 0.25.
20. `MBSeasonTrack` (6.11, `Design/Components/MBSeasonTrack.swift`): two lanes, the premium reward above the rail and the free reward below, the tier number on the rail; 50 tiers of 180 XP (`SeasonPass.tierCount`, `SeasonPass.xpPerTier`); accessibility example "Tier 11 of 50, 120 of 180 XP".
21. Skins (6.18). `MBBankCard(summary:style:onTap:)` and `mbBankSurface(radius:)` are created by 1-S with the default gold face; the defaulted parameters `skin: MBCardSkin = .gold` and `mbBankSurface(radius:skin:)` are added by 9-E3, the extension owner, together with `MBCardSkin`, the catalogues and `MBCustomiseScreen`.

### 16.5 People and objects (6.7)

1. `MBPortrait(face:name:look:mood:size:ring:reaction:onNotice:label:)`, one component created by 1-K and extended in place by the packages named:
   - Initialisers: `init(face: MBArtKey?, name: String = "", mood: Double?, size: Size, label: String)` and `init(look: AvatarLook, mood: Double?, size: Size, label: String)` (draws `AvatarHead(look:size:)` until 3-F, then `.avatarHead`). `enum Size: CGFloat { case xs = 24, s = 32, m = 48, l = 80, hero = 128 }`.
   - `ring: Ring = .mood` with `enum Ring { case mood, thinning(Double), none }` (`.thinning` draws the expiry ring: `MB.brassHi`, `MB.caution` under 0.25). Extension owner 4-B.
   - `state: State` with `rest`, `leaving` (saturation 0, opacity 0.5) and `new` (the ring flashes `MB.brassHi` once, 0.6 s), `count: Int?`.
   - `face == nil` and no look: initials: a `MB.well` disc with the first letters of up to two words of `name` in weight 700, `MB.brass`, at 0.36 x the size, the mood ring as usual (shareholders, board guests and franchise applicants have no face). When `name` is empty: `MBIconView(.person, size: size x 0.43, color: MB.inkSoft)` on `MB.well`. Extension owner 7c-A.
   - `reaction: Reaction = .none` with `enum Reaction { case none, warm, doubtful, offended, agreed }`: the ring is drawn full in the reaction colour (`warm` `MB.gain` @70%, `doubtful` `MB.caution`, `offended` `MB.loss`, `agreed` `MB.gain`), arriving on `MBMotion.flashIn`; `offended` plays `shake` once; `agreed` plays the `new` flash in `MB.gain` (0.6 s); `.none` returns to the mood ring; accessibility value adds "pleased", "unsure", "offended", "agreed". `onNotice: Bool = false` runs the `liveDot` loop on the mood ring's opacity (7.8 row `noticeRing`, 1.6 s). `static func vacant(size:) -> some View`: a `MB.well` circle with a 1.5 pt dashed ring (3 on, 3 off) `MB.hairStrong`, `MBIconView(.personPlus, size: 0.4 x diameter, color: MB.inkFaint)`, label "Vacant seat". Extension owner 7b-A.
2. `MBCrestWell(art: MBArtKey?, size: Size, label: String)` and `MBCrestWell(icon: MBIcon, size:)` (an `MBIconView` at size x 0.44 in `MB.brassPale`, for institutions with no crest). Sizes 40 and 64 (cases `s44` and `s78`, stable identifiers). Created by 1-K; the `icon:` initialiser is added by 8a-D. For `MBMomentLayout.contract` with no company, the left well shows the player's flattened head (`MBArtKey.avatarHead`) with the role line "You".
3. `MBTradeHero(summary:style:)` with `enum Style { case full, strip }` (the strip is 56 pt: crest 40, name, status pill, ring 24) and `MBTradeHeroSummary` (7a-B step 3). `GameEngine.tradeGauge(companyID:)` (built by 7a-A) is the one source of the gauge label and value in 6.7.
4. `MBObjectCard(picture: MBArtKey?, icon: MBIcon, name:detail:gauge:status:action:)`: with no picture an `MBIconView` in a 44 pt `mbWell` circle is drawn (licences, protection, club hub links, oil fields). `MBObjectGauge { value, label, tone }`.
5. `MBBoardTable`, `MBBoardSeat`, `MBBoardTableSummary`, `MBDividendSplit`, `MBBoardTallyBar` (`Design/Components/MBBoardTable.swift`, 7c-B) and `MBNetworkMap`, `MBNetworkMapSummary`, `MBNetworkLayout` (`Design/Components/MBNetworkMap.swift`, 7c-G) are the components of decisions 7.4 and 7.5. `MBBoardTallyBar` is reused by name by the World votes (8c-H).
6. `MBFounderCard(summary:stage:)`: `MBFounderCard.Summary` (6-E step 1) and `MBFounderCard.Stage { blank, filling, signed, stamped, live }`. Profile parameters (extension owner 9-E1): `backdrop`, `badges`, `badgeTexts` (as `MBPill(.flat)`), `supporter`, `hallOfFame`, `strip: [Unlockable]` (up to 6: showcase pieces first, then newest trophies), `levelProgress`, `onName`. The card is a flat `mbCard` (6.11) with a guilloche of 24 concentric `MB.brass` @6% ellipses.
7. `MBLetterSet` (`Design/Motion/MBLetterSet.swift`, 6-D): `mbLetterSet(_:)`, a `TextRenderer` setting text letter by letter, 30 ms a letter, at most 0.72 s. `FoundingMoment` (`Features/Founding/FoundingMoment.swift`, 6-D) is the founding layout of the moment stage: the name sets letter by letter and the card travels into the Home grid by matched geometry.
8. Conversations. Talks are `MBChatScreen` threads (6.16, created by 4-P); there is no speech-line type, no sheet-steps type and no stand-alone pay-talk sheet. A package that needs a conversation builds an `MBTalkStep` mapper (6.16) and uses the kit.
9. Empty-state drawings. Paths in a 120 x 80 unit box, stroked `MB.Stroke.icon`, round caps and joins; `MBIcon.emptyDrawings` lists them, `MBIcon.viewBox` gives each case's box, `MBGlyphShape` draws any case in its own box (10-A); the 24-unit icon test skips them. The 40 drawings of stage 10 R1 are the five of 7b-A (`emptyTeam`, `emptyApplicants`, `emptyContracts`, `emptyProjects`, `emptyLicences`, paths in 7b-A) and the 35 of R2, which include the five of 7a (`emptyCompanyGone`, `emptyEquipment`, `emptyShowroom`, `emptyYard`, `emptyPens`) and the three of 7c (`emptyBoardroom`, `emptyNetwork`, `emptyStartups`). Until stage 10 draws them the packages use `.nothingYet` and `.nothingFound` as written in each package.

### 16.6 Events, moments and alarms (section 10, 6.8 to 6.10)

1. `MBEvent` fields, final: `id, level, family, title, text, tone: MBEvent.Tone (good, bad, warn, info, neutral), isLarge: Bool, face: MBArtKey?, crest: MBArtKey?, layout: MBMomentLayout?, painting`, then (all defaulted) `row: EventRow?, action: MBEventAction?, lead: MBEventLead?, goldEdge, caption, moment: MBMomentContent?, alarm: MBAlarmContent?, team: MBTeamStrip?, pill: MBEventPill?, size, arrivedDay, persists, cueTwice, well: MBEventWell?`. `MBEventWell { left: String, right: String, capsules: (total: Int, done: Int)? }` is the bottom well of the `.sale` and `.contract` layouts. `layout` is `MBMomentLayout?` (created by 5-B). A painting is drawn as the 2 : 1 band on a card and behind the card on a moment or alarm.
2. `MBEventCenter` API, final: `post(_:)`, `dismissToast`, `dismissCard`, `hold()`, `releaseCards()`, `takeHeldToasts()`, `endHold()`, `setCovered(_:)`, `toastDuration(_:voiceOver:)` (4-C); `stage`, `resolve(_:)` (the chosen action runs in `GameStore.perform`), `beginTask(_ id: String)` / `endTask(_ id: String)` / `openTasks` (a set of open task ids; queue rules 4 to 7 of 10.2 wait while it is not empty: sheets, the founding flow, the box stage), `alarmPending`, `gridEffect`, `cashStage` / `setCashStage(_:)`, `homeBadge` / `onHome`, `heroFrame`, `beginGameOver()`, `resetAll()`, per-save stored alarms (5-B); `divert(_ family: MBEventFamily, to: @escaping (MBEvent) -> Void) -> MBDivertToken` (toasts of that family go to the sink while the token lives; the Market ticker, 8c-A). An event whose `id` was posted in the last 10 s is ignored. In 10.2 "buffered in `MBEventCenter.pending`" reads `hold()` / `releaseCards()` / `endHold()`. Note-based cards (worker quit, deal fell through, decision expired outside Home) have no Inbox message and stay in the weekly report lines (exception to "every card is also written to the Inbox history").
3. Event table 10.4: add `managerHandled` (toast, decision, no haptic, `toast`), `playerNotice` (toast, as "Action refused" but the tone from the line), `lockedNotice` (toast, no haptic, no sound: the locked control already played `refuse`; this holds for `MBAppIcon`, `MBTabBar` and `MBLockedCard`), `returnRecap` (the welcome back screen of 6.17, `cardLand`, no sound; its lines wait in the Inbox), `otherNews` (toast, info), `moreUpdates` (toast, opens the Inbox), `alsoToday` (moment page of folded moments). "Hire signed", "First company founded" and "Loan approved" are posted by 7b-C, 6-D and 8a-D. "Luxury item acquired": a purchase in the Luxury app ends with `MBReceipt` like every app; the `.trophy` moment applies only when a piece arrives any other way. Rows added by stage 8c (the table of 8c-A step 1 gives them in full): vote cast, candidacy filed, election result first seen, new rates signed, donation given, crime route started, order placed to wait for the close, day's close on the Market, friend request accepted, gift sent, account link reward, conviction recorded or quashed. Gift sent: the gift piece travels to the friend's avatar as an item (not money) and is allowed by decision 8.5.
4. 6.9: `MBMomentContent` (the fields of 5-B step 1) is the data of `MBMomentCard`, with `MBMomentContent.plain(_:)` for events posted without it and `MBMomentFigure { money, rank, count, none }`; `MBAlarmContent` is the data of `MBAlarmCard` (the tally bar is drawn inside the alarm until `MBBoardTallyBar` exists); `MBGameOverStage` is the travelling figure over the dimmed Home (5-K step 5) with the career summary's anatomy (tag, title, figure, four `mbCard`s, trophy strip, pinned New career).
5. 6.8 `MBEventCard`: the six `MBEventLead` leads, the band, the seal, the pill, the team strip and the arrival motions of 5-D step 9; identifier `event-card`. `MBToast`: the 56 pt money form with a `cardFigure` amount; identifier `event-toast`; a toast whose style is "locked" plays no haptic and no sound. `MBDecisionCard` carries `MBDecisionLook` (lead, caption, gold edge, band) so rows of 10.4 whose lead is not the sender have a place; the per-option lines are the `consequence` of each `MBChatOption` in the chat (6.16). `MBMorningCard`: under the tiles at most 3 "what happened" lines (`MBHairline`, a 6 pt flat `MB.brass` dot and `caption`, `mbStagger`); a `cashLow` day replaces the `cardLand` haptic with `cashLow` and plays the `cashLow` sound; the scrim has a tap target with the identifier used by tests.
6. 6.9a The recap: `MBRecapStage` and `MBRecapCard` (`Design/Events/MBRecap.swift`, 4-J). Full-screen stage on `MB.groundDeep`, a vertical scroll. Head: `MBTag` range, `momentTitle`, `MBHeroFigure` rolling from 0 on `.easeOut(0.7)`, the story in `body` `MB.inkSoft`. Result cards are `mbCard` `.half` (`MBRecapCard`: title `caption`, figure `cardFigure`, line `caption`, optional crest 28); a record card is `mbFeatureCard` with one gold edge flash. Chapters are headed by `momentTitle`. Foot: the main action `MBPrimaryButtonStyle(.large)` "Finish" and "or swipe up to finish" in `micro`; finish by the bar or an 80 pt overscroll. Entrance: stage fades 0.25 s, head `enter`, cards `cardIn` 35 ms apart; exit: stage fades 0.25 s. Feedback: sound `weekClose` on open, haptic `figureLand` when the headline stops, `rewardRise` and `reward` on the record card, `close` on finish.
7. 6.10 `MBErrorSheet` (`Design/Events/MBErrorSheet.swift`, 5-15): title "Not saved" or "Could not open", Try again, Close; `refuse` on appear. 6.10 receipts: see 16.4.14.
8. Money events: `MBCashStage { ok, low, critical }` and `mbCashTint(rest:)` (5-2) turn the cash figure amber then red.
9. `MBEventCenter` stays one object; `MBEventRouter` (5-R) is the only place that maps engine messages to events (it replaces the styled popups listed in 5-X).

### 16.7 Motion, haptics, sound (sections 7 to 9)

1. 7.1: `MBMotion.sleep(_:)` and `MBMotion.elapsed(_:since:)` (the slow-motion-aware pause and clock; stage 0 `Motion.sleep` and `Motion.elapsed` move here) are part of `enum MBMotion`. `MBMotion.resolved(_:context:)` reads `MBMotionContext`.
2. 7.2: the transitions are `AnyTransition.mbCard`, `.mbReward`, `.mbSheet`, `.mbToast` (the `cardIn`/`cardOut`, reward entrance, `sheetIn`/`sheetOut`, `toastIn`/`toastOut` pairs); `MBPressEffect` is the press modifier; `MBDrawOn` is `drawOn`; `MBCardShift` carries the card move. `sealLand` takes `feel` and `cue` from the seal (16.3.7).
3. 7.4: `mbGrowSource(_ route: NavRoute, slot: String = "")`, `mbGrowDestination(_ route: NavRoute)`, `mbPageUnder(_ tab:)`, `MBGrowRegistry` (a destination zooms only when its source registered; otherwise the system slide), `mbTravelSource(id:text:)`, `mbTravelTarget(id:font:)`, `\.mbTravelKey`, `MBTravelLayer`. `slot` lets a second control open the same route (phone widgets): `GameStore.zoomSlots: [String: String]` is read by `mbGrowDestination` to pick `route.key` or `route.key + "#" + slot`. Flood colour for apps until stage 8 is `PhoneApp.tint`, replaced by the app's `MBAccent` colour in stage 8. Added route keys: `NavRoute.box(BoxKind)` (key `box.<kind>`) and `NavRoute.trophies`.
4. 7.8 helpers: `mbBreathe()`, `mbAmbientPulse(scale:opacity:period:)`, `mbLiveDot()`, `mbSheen(cornerRadius:period:)`, `mbTwinkle()`, `mbSealShimmer()`, `mbScrollPausesAmbient()`, `MBSheenTurns`; `MBAmbient.covered`, `.dayTurning`, `.scrolling`, `.sceneActive`, and the three phase calls `dayTurnBegan()` (phase `.night`), `dawn()` (phase `.dawn`) and `dayTurned()` (phase `.morning`, then `.day` after 45 s and `.evening` after 180 s of foreground time); 4-E calls them in that order. There is no `setPhase`. New loop rows: `noticeRing` (the mood ring of a person working their notice, 1.6 s), `weatherSky` (the condition layer behind the weather card: rain fall, cloud drift, sun breathing, storm flash every 6 s; 30 fps `Canvas`, paused by the same rules; Reduce Motion and Low Power draw one still frame), `ticker` (16.4.11). `mbSheen` is motion only (1.3).
5. 7.11 Reward flight: see 16.4.16.
6. 8: `MBHaptics.play(_:duration:)` (only `holdClimb` scales), `stop(_:)`, `startHold(duration:)`, `stopHold(landed:)`, `preview(_:)`, `money(_:netWorthBefore:duringDayTurn:)`, `static var isEnabled: Bool`; `MBFeel.name`, `MBFeel.priority` (2-B step 1); `MBHapticEvent`, `MBHapticGate` (private to 2-B); the flush point is a run-loop observer at `beforeWaiting` after SwiftUI's update, so "one per run-loop turn" holds for a style's release feel and the action's feel together; `boxBurst`, `boxReveal` (16.4.17). 9: `MBSound.play(_:)`, `stop(_:)`, `preview(_:)`, `static var isEnabled: Bool`, `static var volume: Double` (1-G).
7. Hold and seal sounds follow 16.3.6 and 16.3.7: one landing plays one sound.
8. `MBHapticsTests`, `MBMotionTests`, `MBRollingFigureTests`, `MBSoundTests`, `MBFeelTests`, `MBTypeTests`, `MBIconTests`, `MBStatesTests` are test files of the packages that create the thing they test.

### 16.8 Icons (section 12)

1. `MBIcon` cases added, with SF Symbol names: `.pin` (`pin`), `.unpin` (`pin.slash`), `.list` (`list.bullet`), `.emptySearch` (a magnifier drawing, path in 1-D), `.exchange` (`building.columns`), `.unlock` (`lock.open`), `.eye` (`eye`), `.cloudOff` (`icloud.slash`), `.sun` (`sun.max`), `.cloud` (`cloud`), `.rain` (`cloud.rain`), `.snow` (`snowflake`), `.bed` (`bed.double`), `.laptop` (`laptopcomputer`), `.building` (`building.2`), `.storefront` (`storefront`), `.truck` (`box.truck`), `.sort` (`arrow.up.arrow.down`), `.filter` (`line.3.horizontal.decrease`), `.more` (`ellipsis`), `.tag` (`tag`). `.ledgerMark` path `M7 3.5 V17.5 Q7 19.5 9 19.5 H21`; `.handshake` is a drawn glyph (12.3). `.factory`, `.emptyTray`, `.trophy`, `.inbox` exist. `MBIcon.init?(legacyGlyph:)`, `extension PhoneApp { var mbIcon: MBIcon }`, `extension MBAccent { var glyph: Color }` exist for the migration shims.
2. `MBRarity.title`, `edgeWidth`, `glowOpacity`, `glowRadius` exist (1-A); the glow of a rarity frame is drawn only on its own card and counts as that screen's one glow only on the box stage and the cabinet; on every other screen a rarity frame has its edge width and no glow.
3. `MBDayPhase.topGlowOpacity` and `MBDayPhase.fade(from:)` (1-A).

### 16.9 Accessibility, performance, layout (sections 13 to 15)

1. 13.4: the contrast numbers use the tokens of 2.4: `MB.brass` on `MB.buttonTint` over `MB.ground` at least 9 : 1; `MB.inkBright` on each stop of `MB.bankGold` at least 4.6 : 1; the alarm seal is 9.17 : 1 (6.4).
2. 15.2 rule 9: the list of forbidden patterns is `native/tools/ci/design-guard.py` (10-F1) with the table of stage 10 R4 copied in; the allowed exceptions live in `Design/Tokens`, `Design/Surfaces/MBGlass.swift` and the files named in that table. The guard allows `glassEffect` and `GlassEffectContainer` only in `Design/Surfaces/` and `Design/Components/`.
3. 15.1: `Design/Art/MBArt.swift` (not `MBArtLoader.swift`); `Design/ArtLoader.swift` (3-E1); `Design/Feel/` and `Design/Motion/` hold the stage 2 files; 30 paintings are `moment.*.jpg`.
4. `ScreenSummary` (14.2): the protocol every `<Screen>Summary` conforms to; `GameStore.summary(_:_:)` reads one.

### 16.R Register of names that sections 2 to 15 do not list

One row per name the specifications use. "Created by" is the one package that creates it. A name described as private is internal to that package. Test classes are not listed.

| Name | Created by | What it is |
|---|---|---|
| `MBAlarmContent` | 5-B | data of `MBAlarmCard` (16.6.4) |
| `MBAlarmStage` | 5-F | full-screen host of the alarm card |
| `MBArrivalKey` | 6-B | private key of `\.mbArrival` |
| `MBAwayAction` | 6-Q | the first action needed, shown in the pill |
| `MBAwayLine` | 6-Q | one line of the away report |
| `MBAwayReport` | 6-Q | what happened while the player was away |
| `MBBankCard` | 1-S | the bank card of Home, Group, Bank and a company page (6.15) |
| `MBBankCardSummary` | 1-S | data of `MBBankCard` |
| `MBBoardEvents` | 5-12 | event family file |
| `MBBoardSeat` | 7c-B | one seat of `MBBoardTable` (16.5.5) |
| `MBBoardTableSummary` | 7c-B | summary of `MBBoardTable` |
| `MBBoardTallyBar` | 7c-B | yes/no tally bar, reused by World votes |
| `MBBreakEvents` | 5-7 | event family file |
| `MBButtonSize` | 1-H | `.large`, `.regular`, `.small` (16.4.1) |
| `MBCardChip` | 1-S | EMV chip drawing of the bank card |
| `MBCardSheen` | 1-S | static specular layer of the bank card |
| `MBCardShift` | 2-A | card move transition (16.7.2) |
| `MBCardSkin` | 9-E3 | a bank card face (6.18) |
| `MBCardSkinCatalog` | 9-E3 | the card skins, generated from the server rows |
| `MBCashPill` | 8b-A | header pill a brand app spends from (16.4.14) |
| `MBCashStage` | 5-B | cash ok, low, critical (16.6.8) |
| `MBCashTint` | 5-2 | `mbCashTint(rest:)` amber and red cash figure |
| `MBChartEndDot` | 4-A | private end dot of `MBGlowChart` |
| `MBChatAnswerCards` | 4-P | the answer tray |
| `MBChatBubble` | 4-P | theirs and yours bubbles |
| `MBChatComposer` | 4-P | free-text composer for real-player chats |
| `MBChatFigure` | 4-P | one figure cell of a figures card |
| `MBChatFiguresCard` | 4-P | figures card inside a thread |
| `MBChatHeader` | 4-P | chat header with round badge, role and status pill |
| `MBChatMessage` | 4-P | one message; kinds theirs, yours, system, offer, figures, payTrack, vote |
| `MBChatOffer` | 4-P | data of an offer card |
| `MBChatOfferCard` | 4-P | offer card inside a thread |
| `MBChatOption` | 4-P | one answer of the tray |
| `MBChatScreen` | 4-P | the chat screen of every conversation (6.16) |
| `MBChatThread` | 4-P | the scrolling thread of messages |
| `MBChatTyping` | 4-P | typing indicator |
| `MBChatVote` | 4-P | data of a vote card |
| `MBChatVoteCard` | 4-P | vote card inside a thread |
| `MBCoin` | 1-H | the one picture of gold (16.4.2) |
| `MBConfirmCard` | 2-F | private card inside `mbConfirm` |
| `MBCustomiseScreen` | 9-E3 | Profile, Customise card and background |
| `MBDealLostEvents` | 5-6 | event family file |
| `MBDealSignedEvents` | 5-5 | event family file |
| `MBDebtEvents` | 5-14 | event family file |
| `MBDecisionEvents` | 5-15 | event family file |
| `MBDecisionLook` | 5-15 | look of a decision card (16.6.5) |
| `MBDivertToken` | 8c-A | token returned by `MBEventCenter.divert` |
| `MBDividendSplit` | 7c-B | dividend split data of `MBBoardTable` |
| `MBDonut` | 8a-E | donut chart (16.4.9) |
| `MBDrawOn` | 2-A | the `drawOn` modifier |
| `MBEconomyEvents` | 5-11 | event family file |
| `MBEmptyDrawing` | 8c-A | drawing choice of `MBEmptyState` (16.3.14) |
| `MBEmptySeen` | 10-A | first-time memory of empty states |
| `MBErrorSheet` | 5-15 | error sheet (16.6.7) |
| `MBEventAction` | 5-B | action of an event |
| `MBEventCatalog` | 5-B | the catalogue of 10.4 as data |
| `MBEventContext` | 5-B | inputs of an event builder |
| `MBEventKit` | 5-B | shared builders of the family files |
| `MBEventLead` | 5-B | the six leads of an event card |
| `MBEventPhase` | 5-B | day, action or restore |
| `MBEventPill` | 5-B | pill of an event card |
| `MBEventSample` | 5-B | one gallery sample per event row |
| `MBEventSource` | 5-B | engine source of an event |
| `MBEventSpec` | 5-B | level, family and component of one event row |
| `MBGameOverStage` | 5-K | game over stage (16.6.4) |
| `MBGlassEdge` | 1-E | `.gold`, `.alarm` |
| `MBGlassGroup` | 1-E | wraps neighbouring glass views in one `GlassEffectContainer` on iOS 26 and later (1.3) |
| `MBGlyphShape` | 10-A | draws an `MBIcon` in its own box |
| `MBGoldPill` | 9-A | gold balance pill (16.4.15) |
| `MBGridEffect` | 5-B | alarm strike, power down: effects on the Home grid |
| `MBGridPacer` | 4-B | 600 ms reorder pacing of `MBCardGrid` (part of 6.6) |
| `MBGroundCatalog` | 9-E3 | the screen backgrounds, generated from the server rows |
| `MBGroundSkin` | 9-E3 | a screen background |
| `MBGrowRegistry` | 2-J | registry of grow sources (16.7.3) |
| `MBHapticEvent` | 2-B | private haptic event of 2-B |
| `MBHapticGate` | 2-B | private one-per-frame gate of 2-B |
| `MBHeaderHelp` | 8a-A | help line of an app header (16.3.3) |
| `MBHoldPhase` | 9-A | phases of `MBHoldButton` (16.3.6) |
| `MBHomeHeaderInfo` | 1-J | data of `MBHeader(home:)` |
| `MBLawEvents` | 5-8 | event family file |
| `MBLetterSet` | 6-D | letter-by-letter text renderer (16.5.7) |
| `MBLoadingDots` | 1-M | three-dot loading view (16.4.1) |
| `MBMomentContent` | 5-B | data of `MBMomentCard` (16.6.4) |
| `MBMomentFigure` | 5-B | figure of a moment |
| `MBMomentRise` | 5-E | private rise of the moment stage |
| `MBMoneyInEvents` | 5-1 | event family file |
| `MBMoneyOutEvents` | 5-2 | event family file |
| `MBMoneyParts` | 1-B | parts of a formatted amount (3.4) |
| `MBNegativeButtonStyle` | 1-S | red outline button (6.3) |
| `MBNetworkLayout` | 7c-G | seeded layout of `MBNetworkMap` |
| `MBNetworkMapSummary` | 7c-G | summary of `MBNetworkMap` |
| `MBObjectGauge` | 7a-B | gauge data of `MBObjectCard` |
| `MBOrderTicket` | 7c-K | the one order ticket (16.4.13) |
| `MBPayTalk` | 4-P | the pay-track view inside a chat thread (16.4.12) |
| `MBPayTrackModel` | 4-P | data of the pay-track view |
| `MBPeopleJoinEvents` | 5-3 | event family file |
| `MBPeopleLeaveEvents` | 5-4 | event family file |
| `MBPostponeButtonStyle` | 1-S | soft blue outline button (6.3) |
| `MBPressEffect` | 2-A | press modifier (16.7.2) |
| `MBRecap` | 4-J | file of the recap components |
| `MBRecapCard` | 4-J | a result card of the recap (16.6.6) |
| `MBRecapStage` | 4-J | the recap stage (16.6.6) |
| `MBReceiptCenter` | 8b-A | presenter of receipts (16.4.14) |
| `MBReceiptHost` | 8b-A | root host of receipts |
| `MBReceiptLine` | 8b-A | one receipt line |
| `MBReceiptSummary` | 8b-A | data of a receipt |
| `MBRewardEvents` | 5-13 | event family file |
| `MBRewardFlight` | 9-A | reward item travel (16.4.16) |
| `MBRewardFlightHost` | 9-A | overlay that draws reward flights |
| `MBRivalEvents` | 5-9 | event family file |
| `MBRowStack` | 1-K | `VStack` helper that puts `MBHairline` between rows |
| `MBScrolledKey` | 1-J | private preference key: scrolled more than 4 pt |
| `MBSeriesShape` | 1-I | animatable series shape (copy of `SeriesShape`) |
| `MBSeriesStep` | 1-I | series step (copy of `SeriesStep`) |
| `MBSheenTurns` | 2-K | counter of sheen crossings |
| `MBSkeletonKind` | 1-J | `hero, half, wide, strip, row` (16.3.15) |
| `MBSkinTile` | 9-E3 | one tile of the customise grid |
| `MBStarRow` | 8a-L | star rating row (16.4.10) |
| `MBTalk` | 4-P | the thread model engine talk results map into |
| `MBTalkArchive` | 4-P | persistence of talks in the career's app-side save |
| `MBTalkKind` | 4-P | the fourteen kinds of talk (10.5) |
| `MBTalkParty` | 4-P | the other person or institution of a talk |
| `MBTalkRouter` | 4-P | maps engine results and messages to talks and steps |
| `MBTalkStatus` | 4-P | needsAnswer, waiting, resolved, closed |
| `MBTalkStep` | 4-P | one round of a talk: messages, next options, new status |
| `MBTeamStrip` | 5-B | team strip of a people event card |
| `MBTextModifier` | 1-B | the modifier behind `mbText` |
| `MBTicker` | 8c-A | market ticker band (16.4.11) |
| `MBTickerItem` | 8c-A | item of the ticker |
| `MBTradeHeroSummary` | 7a-B | summary of `MBTradeHero` |
| `MBTravel` | 2-J | travelling name and figure (16.7.3) |
| `MBWeatherEvents` | 5-10 | event family file |
| `MBWelcomeBack` | 6-Q | the welcome back screen (6.17) |
