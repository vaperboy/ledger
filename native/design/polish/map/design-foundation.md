# Design foundation map

Scope: the 29 files listed for this slice under `native/App/Ledger/Design`, all read in full, plus the files they lean on (`Motion.swift` PressableStyle, `AppLaunchSplash.swift`, `PopupStyle.swift` text tokens, `ItemArt.swift` art lookup, `Features/Phone/OutsideChrome.swift`, `Features/World/WorldKit.swift` palettes, `Engine/.../MonetisationCosmetics.swift` and its JSON).
Screens sampled in full: `Home/HomeView.swift`, `Companies/CompaniesView.swift`, `Companies/CompanyOverview.swift`, `Phone/PhoneHome.swift` with `PhoneApps.swift` and `PhoneAppScreen.swift`, `Inbox/InboxView.swift`, `Phone/NewsView.swift`, `World/ElectionScreen.swift`, `Store/StoreLook.swift`, `Reports/ReportsView.swift`, `Market/MarketApp.swift`.
Counts are `grep` counts over `App/Ledger/Features` (91 KB of Swift, 268 files) unless stated.

---

## 1. Tokens

### 1.1 Game palette colours (`Theme.swift:5-25`)

| Token | Value | Role |
|---|---|---|
| `page` | #0F1011 | Screen ground, near-black with no hue |
| `pageLift` | #1A1813 | Bottom of the page gradient (warm brown-black) |
| `surface` | #151617 | Card fill (drawn at 65 % opacity on game screens, `Components.swift:19`) |
| `surfaceRaised` | #1A1B1D | Raised panels, tab bar, "glass" |
| `inset` | #F1EBDD @ 5 % | Search fields, segment tracks, steppers |
| `line` | rgb(.937,.914,.875) @ 9 % | Every hairline and card edge |
| `lineStrong` | #3A3B3D | Secondary button edge, unselected radio |
| `ink` | #F1EBDD | Primary text (warm ivory) |
| `inkSoft` | #A19B8F | Secondary text, captions |
| `inkFaint` | #8A857C | Tertiary text, chevrons, labels in tables |
| `accent` | #D6B889 | Champagne gold: every icon, label, primary button, selection |
| `accentInk` | rgb(.09,.075,.055) | Text on gold |
| `accentWash` | #D6B889 @ 14 % | Selected row/choice fill |
| `gain` | #7FC79B | Up / good |
| `loss` | #E58B78 | Down / bad |
| `warn` | #E0B064 | Caution |
| `alert` | #E5584B | Red badge (`RedBubble`) |
| `focus` | = accent | Field focus line |
| `scrim` | black 55 % | Unused (0 uses) |
| `slateBlue` | rgb(.322,.451,.682) | Chart series 2, structure split bar |
| `roseGold` | rgb(.851,.682,.384) | 1 use |
| `goldDeep` | rgb(.722,.600,.427) | Button success flash (also on light palettes) |
| `goldLight` | rgb(.863,.753,.592) | Role badge variant |

Chart series (`SystemKit.swift:315`): accent, slateBlue, gain, #C97B5A, #9B86C4; grid = line, axis = inkFaint, area 10 %, line 1.5 pt, axis font system 11.

28 alias names sit on top (`Theme.swift:27-52`): walnut, leather, ivory, cream, gold, onGold, goldWash, etc. Usage in the whole app: `gold` 156, `ivoryMuted` 74, `ivoryFaint` 73, `ivory` 71, `caution` 69, `border` 10, `ivoryDim` 10; zero uses for `walnut`, `leather`, `surfaceTable`, `pill`, `pillOn`, `cream`, `onGold`, `goldWash`, `goldGradient`, `background`, `focus`, `scrim`. `goldGradient` and `background` are "gradients" of one colour (`Theme.swift:51-52`). Two vocabularies (gold/ivory vs accent/ink) are in live use side by side.

Hard-coded colours inside the Design layer itself: `AppIconTile` glyph tile #17181A / #303134 (`NewLook.swift:303-305`), `FinanceColor` forest #0F2B23 / ivory #F0EADA / champagne #D1B27A (`FinanceKit.swift:9-13`), `LedgerBackdrop` none, `ListingKit` white/black pills (`ListingKit.swift:15-19, 43-47`), `RedBubble` white text on `Theme.alert` with a `Theme.page` ring regardless of palette (`NewLook.swift:225-232`).

### 1.2 Type (`Theme.swift:107-203, 266-274`)

Typeface: the system face only. SF Pro for UI, New York (`design: .serif`) for display/title/figure. No bundled font file exists in the app (no .ttf/.otf anywhere under `native/App`).

| Step | Size | Weight | Design | Notes |
|---|---|---|---|---|
| display | 34 | medium | serif | numeric (monospaced digits) |
| title | 24 | medium | serif | screen titles in `AppHeader` |
| figure | 20 | medium | serif | numeric |
| headline | 15 | medium | sans | row titles |
| body | 14 | regular | sans | |
| caption | 12 | regular | sans | ink = inkSoft by default |
| label | 11 | semibold | sans | UPPERCASE, tracking 1.2, ink = **accent** by default |

All steps scale with Dynamic Type through `UIFontMetrics` (floor 11 pt, `Theme.swift:169`). Extra helpers: `Font.hero(size)` serif medium (used at 40-42 pt by `@ScaledMetric` for net worth, inbox count, report profit), `Font.figure` sans semibold, `Font.serifTitle`, `Font.label` 12 medium, `Font.caps` 11 semibold, `Font.bodyText` = `.subheadline`. Popups reuse the same steps through `popupText` (`PopupStyle.swift:79-102`).

Body at 14 pt and headline at 15 pt are 2-3 pt below iOS defaults (17/15): everything reads small and dense.

### 1.3 Spacing (`Theme.swift:54-58`)
xxs 2, xs 4, s 8, m 12, l 16, xl 24, xxl 32; page margin 20 (`page` and `margin` duplicate). `ScrollScreen` top 6, bottom 24, max width 760.

### 1.4 Radii (`Theme.swift:59-63`, `ButtonSystem.swift:6`)
small 9, medium 13, large 17, card 14, row 13, hero 17, table 9, appIcon 15 (0 uses); buttons 12. Short aliases contradict the long ones: `Radius.m` = 9 while `Radius.medium` = 13, `Radius.l` = 13 while `Radius.large` = 17. `liquidGlass()` defaults to `Radius.m` (9). Store tiles 4 (`StoreLook.swift:18`), World ballot 2-6.

### 1.5 Shadows, elevation, materials
- `Theme.Shadow` (black 32 %, r16, y8) has 1 use (`Phone/MarketCards.swift:145`, with its own radius 8).
- `elevation(_:)` returns `self` (`Theme.swift:263`): it is a no-op, kept at 4 call sites that think they raise a panel (`CompanyOverview.swift:168`, `MarketApp.swift:257`, `HomeInsights.swift:47`).
- `LiquidGlass` (`Glass.swift:5-18`) is a flat fill of `walnutRaised` at 88 % plus a 1 pt white 12 % edge; `interactive` is ignored, `GlassGroup` is an empty wrapper. Doc comment says no live blur anywhere.
- The one live material is the game-screen header: `.ultraThinMaterial` plus a page gradient (`NewLook.swift:414-415`).
- `Card` (`Components.swift:6-54`) = surface @ 65 % + white 5 % top-down sheen + 0.8 pt hairline. That sheen is the only "lighting" in the system.
- Shadows in Features: 12, all in Store, NextDayDock, AdGoldBubble, LinkRewardBanner.

---

## 2. Palettes ("colour themes")

There is no single set of ten colour themes. There are three unrelated mechanisms.

### 2.1 Outside palettes (22 `OutsidePalette` values)
Each palette is a full token set (ground, ground2, card, cardDeep, line, lineStrong, divider, hairline, ink, inkSoft, inkFaint, inkDim, accent, accent2, onAccent, gain, loss, caution, isLight, raised). Carried in the environment (`\.outsidePalette`, default `.game`). `Color.inPalette` (`Theme.swift:85-97`) remaps a Theme colour to the palette only when it is one of ten exact Theme values; anything else passes through untouched.

| Palette | Ground / card / accent | Light? | Where |
|---|---|---|---|
| game | #0F1011 / #151617 / #D6B889 | dark | everything by default |
| news | #F1EBDC / #F8F4E8 / #9A3B32 oxblood | light | News app |
| luxury | #0A0B0E / #171A22 / #C5A059 | dark | Luxury vault |
| forest | #0D1F1A / #132A22 / #D1B27A | dark | Bank |
| accounting (= bank) | #F2EDE0 / #FBF8EF / #1F4A3A | light | `IvoryPanel` only (2 uses); bank maps to forest |
| inbox | #0F1618 / #1A2528 / #7DB89A | dark | **only the 0.5 s launch splash**: `InboxView` forces `.game` (`InboxView.swift:10, 126`) |
| airStay | #F7F4F1 / #FFF / #D2384A | light | AirStay |
| techPro | #F2F6F3 / #FFF / #1E6B45 | light | TechPro |
| atlas | #F1F4F9 / #FFF / #1F4B8F | light | Insurance |
| marketplace | #F6F2EA / #FFFDF8 / #0E7C7B | light | Marketplace |
| 4 x splash | brand-colour grounds with white ink | dark | launch splash for the four light brand apps |
| passport | #15121A / #201B28 / #EDA98A | dark | TermsView, LinkRewardBanner |
| control | #0A0E13 / #121921 / #F2B84B | dark | Admin |
| civic | #0D1424 / #141D33 / #CBAA6B | dark | World (in `WorldKit.swift`) |
| pledge | #F5EEE0 / #FBF7EC / #7A2E3A | light | Donate |
| ballot | #F4F4EF / #FFF / #1D3F8A | light | Election |
| oval | #1B0F13 / #2A1920 / #D6B26B | dark | World |
| shadow | #0A0A0B / #161516 / #E2A53A | dark | World |
| docket | #E8EAED / #F7F8FA / #A8322B | light | World |

Applied by `.outsideScreen(p)` (`OutsideChrome.swift:6-19`: hides nav bar, `ledgerBackground`, sets palette, colour scheme, status bar) on 18 screens, or by `.environment(\.outsidePalette, …)` (39 sites). Six of these palettes are defined outside `Design/` (World).

### 2.2 Cosmetic accent themes (6, engine JSON)
`badges_themes.json`: Champagne (gold, default, = #D6B889), Emerald, Sapphire, Rose, Violet, Ember (5 premium). `CosmeticKeys.theme` is read in exactly one place, `HomeInsights.swift:10-16`, to colour three chart lines inside the Pro-only Insights sheet. Nothing in the app writes `cosmetics.theme`: there is no picker. Five premium themes are defined and gated but cannot be chosen or seen. Unfinished.

### 2.3 Item look themes (7, engine JSON)
`item_themes.json`: classic, harbour, market, archive, founder, spring, riviera. These group cosmetic items (cards, plates, backdrops) and are not colour themes.

### 2.4 Company backdrops
`ScreenBackdropFill` (`ScreenBackdrop.swift:38-75`): the chosen backdrop picture (143 `backdrop.*` jpgs in `Resources/Content/art`) under its tint→deep gradient at 50 %, then a black scrim 68 % → 62 % → page 92 %, masked to fade out from 60 % to 100 % of a box w x 1.25w, pinned to the top of the screen. Inherited by every screen under a company via `\.screenBackdropID`; only on the game palette.

---

## 3. Background treatment

- Game screens: `LedgerBackdrop` (`Components.swift:185-221`) = `page`→`pageLift` gradient plus `HomeBackdrop`, a 268 x 479 JPEG of a lake at dusk shipped pre-blurred to mush, overlaid by a gradient that is 80 % page at the top, clear from 30-55 %, and 78 % page at the bottom. Net effect on device: a black screen with a faint blue-grey band behind the middle third. Same picture behind every screen in the game.
- Optional company backdrop on top (2.4).
- Header: frosted strip on game screens; flat palette ground on outside screens; transparent fade when a company backdrop is present (`NewLook.swift:408-421`).
- Phone home: its own `PhoneBackdrop`, a radial #1B1C1F→page gradient, no photo (`PhoneAppScreen.swift:6-12`).
- Outside screens: flat `palette.ground`, nothing else.
- `ledgerBackground()` is applied twice on many screens: `appScreen` already calls it (`NewLook.swift:402`), yet 17 call sites add `.ledgerBackground()` right before `.appScreen`/`.outsideScreen` (e.g. `InboxView.swift:124-125`, `NewsView.swift:284-285`), stacking two full backdrops with the photo.

### Light outside screens vs dark game screens
Game screens: near-black, warm ivory text, gold line icons, translucent 65 % cards, a frosted header, the floating pill tab bar. Outside screens: opaque light or tinted ground, opaque white cards, a brand accent (red, green, blue, teal, oxblood), system light status bar, same `AppHeader` and same 24 pt serif title, same `LedgerRow`, same 12 pt-radius buttons, same 1.5 pt line icons. Some outside apps add a bespoke layer by hand (News masthead and two-column grid, Election ballot box, World civic pages); others (Bank, TechPro, AirStay) are the game components recoloured. The light apps are meant to feel like other people's apps on your phone; in practice they share the game's row and type grammar, so they read as themed settings pages rather than different products, and the game screens read as the dark version of the same app.

---

## 4. Shared components (what each draws)

Layout and chrome
- `AppScreen`/`appScreen()` (`NewLook.swift:379-425`): hides nav bar, backdrop, top inset header = back chevron (44 pt) + 24 pt serif title + 12 pt caption subtitle + trailing slot. Used 86 times.
- `AppHeader`, `RoundBackButton`, `ReturnLine` ("Back to X" gold text bar).
- `ScrollScreen` (vertical stack, 20 pt sides, 760 max), `FixedScreen` (scales content down to 0.8 to avoid scrolling, then falls back to scroll; 1 use, Phone home), `PhonePageScroll`, `SettingsPage`.
- `PillTabBar` (`NewLook.swift:709-779`): 66 pt capsule of flat 88 % surfaceRaised with 1 pt white 12 % edge; each item a 20 pt gold glyph over an 11 pt label; selected item gets a 14 % accent capsule and 35 % accent ring; reselect flashes 28 %.
- `SectionTabs` (`Components.swift:379-493`): text tabs with a 1.5 pt gold underline, overflow into a system `Menu` "More"; sub variant uses label caps and an inset pill.
- `SegmentTrack`/`SegmentedPill`/`SegmentedChoice`: iOS-style segmented control on `inset`, 9 pt radius, selected = ink 12 %.
- `LedgerSection` (caps label over hairline), `CardSection` (caps label above a `Card`; 77 uses), `MoreBlock`, `MoreHeader` (38 pt icon + 20 pt serif title), `PageGroup`, `OverviewSettingsCard`.

Surfaces
- `Card` (see 1.5). Inside a popup it becomes a hairline-topped strip; inside another card it is nothing.
- `AcctPanel`, `EntityCard`, `NoteCard` (info glyph + body), `HeroFigure`, `FigureCard`, `IvoryPanel` (light accounting panel), `ListingPanel` (inset fill), `glassSurface`/`glassCapsule`/`liquidGlass` (flat fills).

Rows and figures
- `LedgerRow` (`SystemKit.swift:13-113`): the backbone. Leading glyph/SF symbol/initials/thumb/avatar, 15 pt title + 12 pt subtitle, trailing 15 pt value (or `ArrowAmount`), pill, note, red badge, 16 pt chevron. 12 pt vertical padding. Wrapped by `AcctRow`, `ListRow`, `RowLine`, `CardRow`.
- Near-duplicates drawn by hand with the same anatomy: `OverviewRow` (`OverviewKit.swift:71-122`), `SettingsTableRow` (two looks, `SettingsTable.swift:41-76`), `GroupLinkRow`, `ManagementRow`, `StructureRow`, `MarketBarRow`, `CompanyRow`, `TableRow`. At least nine row types with one shape.
- `Figure`/`FigureRow`/`KeyFigures`/`StatStrip`/`FigureStrip`: label over value in columns split by 0.5 pt hairlines.
- `OverviewFigureCard`, `OverviewTable` (caps title + rows in a 17 pt card).
- `SharpTable`, `TableHeader`, `TableRow`, `SettingsTable` (two-column "Setting / Now" table).
- `ArrowAmount`, `StockArrow` (filled triangle), `ChangeNote` ("up 4.2% on last week").
- `ProgressLine` (4 pt capsule), `Meter`, `RateBar`, `BrandBar` (54 x 3 pt bar), `StructureSplitBar` (8 pt three-colour bar).
- `Sparkline` (1.5 pt line + 10 % area), `ChartFrame`, `ChartPalette`.
- `Chip` (6 pt dot + 12 pt medium text, no fill), `AcctPill` (12 pt text in 14 % tinted capsule), `StructureHealthPill`, `RoleScopeBadge`, `BudgetChip`, `HealthChip`, `StatusChip`, `ListingPill` (white on 55 % black capsule).
- `RedBubble` (red capsule count, bounces 1.1 on increase).
- `EmptyState` (28 pt faint glyph, 15 pt title, caption, compact outline button), `LoadingState` (spinner + redacted rows), `LockedBlock` (0 uses), `AcctNotice`.

Icons
- `GlyphView`/`LedgerGlyph`/`LedgerIcon`: hand-written 24-unit SVG path strings parsed at runtime, stroked at 1.5 pt-equivalent with butt caps, single colour, default accent. About 70 glyphs across `NewLook.swift:39-67`, `PhoneKit.swift:3-28`, `OverviewKit.swift`, `ListingKit.swift`, `PhoneApps.swift`, `FinanceKit.swift`. Simple geometric line drawings (a house, four bars, a pentagon). 134 `LedgerGlyph(` calls in Features against 59 `Image(systemName:)`: two icon families mixed, often in one view (`Chip` takes an SF Symbol, `CompaniesView.swift:136` uses `chevron.up.chevron.down`, Inbox swipe actions, Store `timer`, `info.circle.fill`).
- `IconCircle` (glyph only; despite the name no circle is drawn, `NewLook.swift:247-263`).
- `AppIconTile` (`NewLook.swift:265-307`): for phone apps always a flat tile, tint → tint 78 % gradient, white 0.5 pt edge, white line glyph. The painted-art branch is unreachable for phone icons (line 273 short-circuits on the `phoneicon.` prefix) and no `phoneicon.*` art exists. `LedgerSeal` (double ring with a serif "L").

Controls
- `PrimaryButtonStyle`/`SecondaryButtonStyle`/`TertiaryButtonStyle` (`ButtonSystem.swift:27-136`): 48 pt (32 compact) rounded rect r12; primary = solid gold with dark ink, secondary = 1 pt lineStrong outline, tertiary = gold text. Press: scale 0.97 spring + white 18 %/10 % overlay; success: fill flashes `goldDeep` for 0.6 s. Loading replaces the label with a system spinner.
- Eight alias styles wrap these three: `GoldButtonStyle`, `QuietButtonStyle`, `SmallOutlineButtonStyle`, `ImportantButtonStyle`, `PlainTextButtonStyle`, `GreyOutlineButtonStyle`, `TinyButtonStyle` (50 uses), plus `QuietButton`, `SmallOutlineButton`, `AcctPrimaryButton`, `AcctSecondaryButton`, `PrimaryAction` (button + blocked reason). Popups use a separate `PopupPrimaryCapsuleStyle` (capsule, toned) via `PopupFooter`, so in-popup and on-page primary buttons have different shapes.
- `PressableStyle` (`Motion.swift:44-52`): opacity 0.6 on press. Used for nearly every tappable that is not a button style. `AcctPressStyle`: inset fill + 0.88 opacity.
- `LedgerSlider` (4 pt track, 22 pt ivory thumb, the only drop shadow in the control set), `LedgerSwitch` (38 x 23 capsule), `LedgerToggleStyle`, `StepperPill`, `ShopQuantity`, `AmountField`, `TypedPriceField` (popup text input), `AcctSearchField`, `BudgetMenu`/`BudgetPicker`, `InfoSheetButton`/`InfoLine` ((i) opens a centre sheet), `ChoiceCard` (radio card).
- `UnlockPopup`: an 84 pt accent-wash circle with a trophy line glyph, confetti, "X unlocked" in 20 pt serif.
- `ListingHero`/`ListingStats`/`ListingCountdown` (marketplace listing: photo, pills, HH:MM:SS boxes).

Dead or near-dead in this slice: `ActionTile` 0 uses, `LockedBlock` 0, `ThinProgress` 0, `GlassGroup` 0, `Radius.appIcon` 0, `elevation()` no-op, empty `extension View {}` (`ButtonSystem.swift:24-25`), `Theme.Shadow` 1 use, `.passport` 2 uses, `IvoryPanel` 2, `StructureCrumbs` 1, `LedgerSeal` 1, `OverviewFigureCard` 1, `FixedScreen` 1. `Words.swift` and `BrandWords.swift` are text helpers, not visual (except `BrandBar`).

---

## 5. What the game looks like today (art-director read)

A near-black page with a faint blur of dusk in the middle. Across the top, a 24 pt serif title. Below, columns of text: an 11 pt gold caps label, a 15 pt ivory row title, a 12 pt grey caption, a right-aligned number, a thin chevron. Rows are separated by 9 %-alpha hairlines. Some groups sit in a translucent charcoal card with a 14 pt corner and a barely visible edge. Every icon is the same thin gold outline. Money uses a 40 pt New York serif. At the bottom, a dark capsule tab bar with gold outline icons. Buttons are gold slabs or grey outlines.

Home (`HomeView.swift`, `CompaniesView.swift`): avatar, date in caps, name in serif, a gold chip and inbox button; "NET WORTH" label, a 42 pt serif figure, two lines of green/red arrow amounts, three small columns ("Your account / A week ago / A month ago"), a 32 pt sparkline; then goal, pass and world strips drawn as hairline rows; then "COMPANIES" with up to five 48 pt rows (28 pt logo, name, coloured status dot and word, weekly profit). It is a portfolio summary screen.

Company (`CompanyOverview.swift`): "WORTH" label, 42 pt serif figure, a chart, six key figures in a 3 x 2 hairline grid, then a "Fix this first" panel with a line icon, text and a full-width gold button. A business dashboard.

Reports (`ReportsView.swift`): text tabs, a period stepper, a 40 pt profit figure, a chart, sentences, then two `OverviewTable` cards of P&L rows with chevrons. An accounting app.

Inbox: big serif count, a search field, a plain `List` of chat bubbles. Messages.app.

Phone: a 52 pt serif clock and a 4-column grid of flat colour tiles with white line glyphs. A springboard mock.

Store (`StoreLook.swift`) is the outlier: saturated purple/blue/orange tiles with gradient lighting, 4 pt cut corners, heavy italic caps, yellow price bars and drop shadows, closer to a mobile game shop. It is explicitly fenced off ("the rest of the app keeps its own palette", line 4), so it reads as a different product glued in.

### Why it reads as a settings app or dashboard

1. Typeface: system SF Pro for all UI and stock New York for figures. No display face, no wordmark, no numeral style of its own. Every iOS settings, Stocks and Wallet screen uses the same fonts.
2. Scale and density: body 14, headline 15, caption 12, label 11; most screens are 15 pt + 12 pt pairs in 12 pt padded rows. There is almost no size contrast between "the thing that matters" and "the list under it" beyond the single 40 pt figure.
3. Uniform rows: one row anatomy (icon, title, subtitle, value, chevron) repeated through nine near-identical components. Companies, staff, reports, settings, market positions and messages look the same. Chevrons on everything signal "drill into a page", the settings-app gesture.
4. Flatness by decree: `elevation()` is a no-op, glass is a flat fill, shadows were removed for frame time, cards are 65 % translucent charcoal on near-black (#151617 on #0F1011: a 2 % luminance step). Depth comes only from a 0.8 pt 9 % hairline. Nothing sits above anything.
5. One accent for everything: champagne gold is the label colour, icon colour, selected colour, primary button, link, tab tint, progress fill, chart colour 1. Nothing is reserved for reward, rarity or danger, so gold carries no meaning and no excitement.
6. Lack of art: the game world has 584 painted cells and ~1,300 art files (avatars, trades, premises, equipment, backdrops) but the shell uses a 268 px blurred photo for every screen and thin line icons for every concept. Trade thumbnails appear at 28-40 pt. No hero illustration, no scene, no character on Home or Company.
7. Icons: thin 1.5 pt single-colour outlines (house, bars, pentagon) parsed from path strings; mixed with SF Symbols. They read as a utility icon font, not game iconography.
8. Labels: UPPERCASE 11 pt tracked gold labels over every block ("NET WORTH", "COMPANIES", "PROFIT AND LOSS") are the signature of finance dashboards.
9. Charts: 1.5 pt sparklines with 10 % fill: a stock-ticker vocabulary.
10. Controls: iOS segmented tracks, system `Menu` popovers ("More", sort), system `List` swipe actions, system `Toggle` in the World form, system spinners. The chrome is system chrome tinted gold.
11. Motion in the foundation: press = opacity 0.6; buttons scale 0.97; tab reselect flashes a 28 % capsule; `RedBubble` scales to 1.1. No entrances, no transitions owned by the design system (13 `.transition(` and 1 `matchedGeometryEffect` in all Features).
12. Every phone app opens with the same 0.5 s splash (centred tile + serif name, `AppLaunchSplash.swift`), a web-app loading gesture rather than an in-world transition.

What already points at a game: the serif rolling money (`RollingMoney`, `moneyFlash`), the company backdrops system, the Store tiles, the confetti on unlocks, the News masthead and two-column front page, the Election ballot paper. These are islands, each with its own hand-set fonts and colours, not part of the system.

---

## 6. Inconsistencies and bypasses (counts in Features)

Typography
- `.system(size:` direct fonts: 193 (plus 199 `.font(.system` incl. text-style forms). Sizes used: 11 (27), 17 (17), 16 (15), 12 (12), 13 (11), 20 (10), 15 (9), 24/26/14/13.5 (6 each), 30/19/18/10.5/10 (5 each), 22/12.5/11.5 (4), 9.5 (3), 40/28 (2), 44/15.5 (1). Half-point sizes (9.5, 10.5, 11.5, 12.5, 13.5, 15.5) appear 23 times; 9.5 and 10 sit below the 11 pt floor the system enforces.
- Worst files: `World/OnlineWorldScreens.swift` 20, `World/ElectionScreen.swift` 16, `World/WorldKit.swift` 11, `World/WorldApp.swift` 10, `World/ShadowScreen.swift` 9, `Phone/NewsView.swift` 7, `Store/AdGoldBubble.swift` 7. The World area runs a private type scale (11 bold tracked 2-2.4, 17-28 semibold serif) unrelated to `TextStep`.
- Store uses system text styles with `.heavy`/`.black` weights and italics, a third type language.
- `.textStyle(` 1,919 and `.popupText(` 437: the system is used heavily; bypasses are concentrated in World, News, Store, Inbox bubbles (`InboxView.swift:371-439` uses `.subheadline`, `.caption2`, `.bodyText`).
- Hero figures are set three ways: `.hero()`, `.system(size:…, design: .serif)` (`CompanyOverview.swift:52, 63`, `MarketApp.swift:137`), and `TextStep.display`.
- `PillTabBar` labels hard-code `.system(size: 11)` (`NewLook.swift:731`); `RedBubble` 11.5/10 (`NewLook.swift:224`).
- Serif via `design: .serif` in Features: 63.

Colour
- `Color(hex:` in Features: 105 (WorldKit 30, PhoneApps 20 app tints, StoreLook 11, CabinetView 10, StoreFx 8, AvatarView 8, DeskApp 6). `Color(red:` 4. `Color.white/black` 50.
- Six palettes live outside `Design/` in `WorldKit.swift`.
- Phone app tints (`PhoneApps.swift:127-147`) are 20 hand-picked muted hexes, none from the token set.
- Palette leaks: `inPalette` re-maps only exact matches of ink, inkSoft, inkFaint, accent, gain, loss, warn, line, lineStrong (`Theme.swift:85-97`), and only where a view calls it (`textStyle` tints, `GlyphView`, `Chip`, `ProgressLine`). Views that pass `Theme.*` straight to `.fill`/`.foregroundStyle` stay game-dark on light palettes: `StepperPill` (`Theme.inset`, `Theme.line`, `StepperPill.swift:11, 17`), `BrandBar` (`BrandWords.swift:29-30`), `UnlockPopup` ring (`Theme.accentWash`), `StructureSplitBar` (`Theme.warn`, `Theme.slateBlue`), `RedBubble` ring. Any `.opacity()` variant (e.g. `P.accent.opacity(0.7)` is fine, but `Theme.accent.opacity(…)`) and `goldLight`, `goldDeep`, `slateBlue`, `alert`, `page`, `surface`, `surfaceRaised`, `inset`, `accentWash` never map.
- `ButtonSystem` success flash uses `Theme.goldDeep` on every palette (`ButtonSystem.swift:56, 63`).
- `RedBubble` ring is `Theme.page` (near-black) even on light outside screens.

Spacing and radii
- Raw `.padding(` numbers: 270 vs 532 token paddings. Raw `spacing:` numbers: 886 vs 1,237 token. Values like 6, 7, 9, 10, 11, 14, 18 recur (14 is the house card padding and is not a token).
- Raw `cornerRadius:` numbers: 101 vs 102 token. Values 12 (19), 4 (18), 8 (12), 14 (10), 10 (10), 18 (9), 16 (9), 2 (5), 3 (3), 0 (3), 6 (2), 5, 9, 48. Inbox bubbles use 18; World uses 2-6; Store 4; the token set is 9/13/14/17 plus button 12.
- `Radius.m` 9 vs `Radius.medium` 13 naming trap (see 1.4).

Components
- Nine hand-made row types with the `LedgerRow` anatomy (section 4).
- Two primary-button shapes: rounded rect r12 on pages, capsule in popups.
- 11 button-style aliases on three real styles.
- Two icon systems: 134 `LedgerGlyph` vs 59 SF Symbols.
- `ledgerBackground()` stacked under `appScreen`/`outsideScreen`: 17 adjacent call sites (29 files contain both).
- `OutsidePalette.inbox` is only seen during the splash; the Inbox itself is forced to `.game`.
- Cosmetic colour themes: 5 premium themes with no picker (section 2.2).
- `AppIconTile` painted-art branch unreachable for phone apps; no phone icon art in the bundle.
- `elevation()` no-op still called; `GlassGroup` no-op; `liquidGlass(interactive:)` ignored.
- Effects and depth in Features: `LinearGradient` 32, `Radial/Angular/Mesh` 14, `Canvas`/`TimelineView` 14, `.shadow(` 12, materials 1, `matchedGeometryEffect` 1, `.transition(` 13, concentrated in Store, LootReveal, Celebration.
