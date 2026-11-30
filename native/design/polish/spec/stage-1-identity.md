# Stage 1. Identity: look and sound

## What the player gets (five lines at most)
Every screen sits on the Midnight Brass ground: near-black with two warm glows and gold specks, with no blurred lake photo behind it.
All text is set in Plus Jakarta Sans with fixed-width figures. Cards are lit charcoal with hairline edges, buttons are lit brass capsules, and the tab bar, header, badges and icons belong to one family.
Gold now means only three things: the main action, the selected item and the player's own money. Gain is green, loss is soft red, rarity has one set of colours everywhere, and the Store has the same corners and type as the rest of the game.
Haptics run on Core Haptics with one feel per frame, and sound is on by default with 34 owned sounds that the owner has approved by ear.
Item pictures lose their burned-in captions, rival logos turn into gold marks on dark wells, avatar seams are softened, and the 30 event paintings exist and are approved, ready for the stage 5 moments.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)
- 1.1 The world the game lives in. Chosen: **Midnight Brass** (`board/world-brass.html`, build notes at the end of that file). The card grid, glow and large light numerals of the owner's references in black and gold: near-black ground with a trace of warm brown (#0B0A09), charcoal cards with hairline borders, brass-gold (#D6B889 glowing toward #F0D49A) as the single vivid accent, gains green, losses soft red, ivory text. Gold glows like lit metal: chart line with bloom, gold-gradient feature cards, fine gold hairlines. Not chosen: Violet Pro, Aurora, The Counting House.
- 1.2 The typeface that carries the money. Chosen: **Pro sans**: Plus Jakarta Sans for everything (one variable file, `PlusJakartaSans[wght].ttf`, 176 KB, OFL). Hero figures Light (300 to 400) with the currency sign at about 54% size and raised; labels 500 to 600, sentence case in pills; `.monospacedDigit()` on every figure (the default figures are proportional); Light only at 24 pt and above; each amount needs one accessibility label because the small sign is a separate run. Details: build notes in `board/type.html`. The mock-ups were drawn in Manrope; build in Plus Jakarta Sans.
- 1.3 How much new painted art. Chosen: **Moments only**: about 30 new paintings, one key image per family of game event (stage 5 lists the families). Screens keep code-drawn glow, charts and cards plus the best existing art inside cards. New paintings must match one style (the painted gold-trim props) and are generated only after the owner confirms the cost.
- 1.4 What the game sounds like. Chosen: **A crafted sound set**: a haptic language of about 20 Core Haptics patterns plus about 30 short sounds matched to the look (taps, coins, signature, stamp, till, alert). On by default, silent when the phone is on silent, one Sounds switch plus a volume. The owner approves every sound by ear; nothing is judged from here.

## Depends on, and what depends on it (stage and package ids)

Depends on (all from stage 0; do not start until they are merged on `claude/sleepy-albattani-bibb6n`):
- 0-A: `deploymentTarget.iOS: "18.0"` and `CADisableMinimumFrameDurationOnPhone: true` in `native/App/project.yml`, `native/tools/parse-check.sh` and the Swift toolchain at `/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04`.
- 0-C2: `TestHooks` (`native/App/Ledger/Core/TestHooks.swift`, the `slow` and `reduceMotion` properties), `\.ledgerReduceMotion` (`native/App/Ledger/Design/ReduceMotionSource.swift`), and the `-ui-open gallery:<section>` route.
- 0-D: `native/App/Ledger/Features/Gallery/GalleryScreen.swift`, `GalleryCatalog.swift` (`GallerySection`, `GalleryEntry`) and `SoundCues.preview(_:)`.
- 0-E: `native/App/LedgerUITests/FilmTests.swift`, `film-list.txt` and `native/tools/filmstrip.sh`.
- 0-F: `ScreenShotsTests.extraArguments(for:)` and screenshot set letters A to L.

What depends on this stage:
- Stage 2 extends 1-C (`MBMotion.swift`: it adds `MBAnimations.swift`, `MBRollingFigure.swift`, `MBGrow.swift`, `MBDayTurn.swift`, `MBAmbient.swift`). It swaps the static digits in `MBHeroFigure` (1-H) for `MBRollingFigure`, and the static `MBGround` phase (1-E) for `MBAmbient.phase`. It builds `MBTabHost` around `MBTabBar` (1-J), and it calls `MBHaptics` (1-F) for the twelve control feels.
- Stage 3: 3-E1 backs `MBArt` (1-E, `Design/Art/MBArt.swift`) with its loader, without changing `MBArt`'s initialiser. 3-F reads `AvatarArt.faceFade`, which 1-P changes; it must not hard-code 350 and 374. 3-G re-encodes the pictures only after 1-P is merged. Step 1 of 3-I (the header material) is already done by 1-M, so 3-I skips that step and keeps steps 2 to 5.
- Stages 4 to 9 build every rebuilt screen from the components of 1-H, 1-I, 1-J and 1-K, add their components to the gallery pages of 1-O, and wire the cues of 1-F and 1-G to events. Stage 5 uses the paintings of 1-R. Stage 6 (6.5) builds the Settings "Sounds" card on `MBSound.enabled` and `MBSound.volume` (1-G) and shows `OFL-PlusJakartaSans.txt` (1-B) on the acknowledgements card.
- Stage 10 (10.3) deletes every shim made in 1-L, 1-M and 1-N once no call site is left (the table in 1-M, step 12), then adds the CI guard.

## Work packages

Rules for every package:
- Paths: every path below starts at the repository root `/home/user/ledger`. `Design/...` means `native/App/Ledger/Design/...`.
- Names: use the names in `native/design/polish/DESIGN.md` exactly. A name marked NEW here does not exist yet. A name not marked NEW exists today (or is created by stage 0, which is said each time).
- Values: every colour, size, curve, haptic recipe and sound row comes from DESIGN.md. "Recipe: DESIGN.md 5.3" means build it with every layer and value written in that section, in that order.
- Code comments say what and why in one or two lines. They never name a stage, a package, a plan, a decision or a request.
- Before each local commit, run `native/tools/parse-check.sh` and fix every error it reports. Local commits only, on `polish/s1-<package id>` (for example `polish/s1-1A`). The lead merges and pushes. One `which=build` CI run per merged wave (see "Order and parallel work").
- Old and new types live side by side. No package deletes an old type unless its Build steps say so.

---

### 1-A. Tokens

- Goal: one set of colour, space, radius, stroke and icon-size values exists for the whole game, so gold, gain, loss, caution, information and rarity each have exactly one value.
- Files:
  - Create: `native/App/Ledger/Design/Tokens/MBColor.swift`, `native/App/Ledger/Design/Tokens/MBMetrics.swift`, `native/App/Ledger/Design/Tokens/MBRarity.swift`, `native/App/Ledger/Design/Tokens/MBAccent.swift`, `native/App/Ledger/Design/Tokens/MBDayPhase.swift`
  - Change: `native/App/Ledger/Design/Theme.swift` (only lines 99-104, the `init(hex:opacity:)`)
  - Delete: none
- Build:
  1. `MBColor.swift`: `enum MB` (NEW) with one `static let` per token in DESIGN.md 2.1, 2.2, 2.3, 2.4, 2.5 and 2.8, with the names and values written there. Write each value as `Color(hex: 0x0B0A09)` or `Color(hex: 0xF6EAD4, opacity: 0.10)`. Where DESIGN writes a list (`MB.lit1` `lit2` `lit3` `lit4`), make one `static let` per name. Also add these:
     - Gradients: `MB.cardEdge`, `MB.brassEdge`, `MB.litBrass`, `MB.featureGold`, `MB.thumb`, `MB.alarmEdge`, all as `static let` of type `LinearGradient`, with the stops and directions written in DESIGN.md 2.2, 2.4 and 2.8.
     - `MB.gainInk`, `MB.lossInk`, `MB.cautionInk`, `MB.infoInk` (2.5), and `MB.series4` (#C97B5A) and `MB.series5` (#9B86C4).
     - `static func tone(_ name: String) -> Color` and `static func change(_ v: Double) -> Color`, with the rules in 2.10 ("good", "bad", "warn"; the thresholds of `Theme.change`: above 0.0000001, below -0.0000001).
     - Move `extension Color { init(hex: UInt32, opacity: Double = 1) }` here unchanged from `Theme.swift:99-104`, and delete those six lines from `Theme.swift`. Keep `inPalette` in `Theme.swift`.
  2. `MBMetrics.swift`: `extension MB` with the nested enums `Space`, `Radius`, `Stroke` and `Icon`. Their values: `MB.Space` from DESIGN.md 4.1, `MB.Radius` from 4.2 (the pill is not a token), `MB.Stroke` from 4.3, and `MB.Icon` with `s` 16, `m` 22, `l` 28. All values are `CGFloat`. Also add `static var windowInsets: UIEdgeInsets` with the body of `Theme.windowInsets` (`Theme.swift:77-81`) copied unchanged. `Theme.windowInsets` stays as it is (1-L forwards it).
  3. `MBRarity.swift`: `enum MBRarity: Int, Comparable, CaseIterable` (NEW) with the cases `common, rare, epic, legendary`, and `static func <` comparing raw values. Add:
     - `init(_ box: BoxRarity)`, mapping case to case by name (`BoxRarity` is in `Simulation`, `native/Engine/Sources/Simulation/GoldBoxes.swift:4`).
     - `init(_ frame: EmblemFrame)`: `.plain` and `.common` give `.common`, and the other cases map by name.
     - `var color: Color`, `var vivid: Color`, `var ink: Color`, `var glowOpacity: Double` (0, 0.35, 0.40, 0.50), `var glowRadius: CGFloat` (0, 8, 10, 14) and `var edgeWidth: CGFloat` (1, 1.5, 2, 2), all from the table in DESIGN.md 2.6 and the frame steps in 13.4 rule 3.
     - `var title: String` ("Common", "Rare", "Epic", "Legendary"), for accessibility labels.
  4. `MBAccent.swift`: `struct MBAccent: Equatable` (NEW) with `color`, `ink` and `light` (all `Color`). Add:
     - `static let brass = MBAccent(color: Color(hex: 0xD6B889), ink: Color(hex: 0x1A1308), light: Color(hex: 0xD6B889))`.
     - The seven room statics `civic`, `pledge`, `ballot`, `oval`, `shadow`, `docket` and `passport`, from DESIGN.md 2.7.
     - The environment key `\.mbAccent` (default `.brass`), written exactly like `ScreenBackdropKey` in `Design/ScreenBackdrop.swift:6-14`.
     - `extension PhoneApp { var mbAccent: MBAccent }`, with one `case` per `PhoneApp` case (`Features/Phone/PhoneApps.swift:6-14`, 20 cases) and the values from the table in 2.7.
     - Do not touch `PhoneApp.tint`, `outsidePalette` or `splashPalette`. Stage 8 removes them.
  5. `MBDayPhase.swift`: `enum MBDayPhase: CaseIterable` (NEW) with the cases `morning, day, evening, night, dawn`. Add:
     - `var topGlow: Color` and `var bottomGlow: Color?`, from DESIGN.md 2.9 (`night` has no bottom glow).
     - `var overlay: Color?`: `MB.scrimNight` for `night`, nil for every other phase.
     - `func fade(from old: MBDayPhase) -> Animation`: `.easeInOut(duration: 0.25)` into `night`, `.easeInOut(duration: 0.35)` from `night` to `dawn`, otherwise `.easeInOut(duration: 2.0)`.
     - No timer. Stage 2 (`MBAmbient`) drives the phase.
- Beats: none.
- Reduce Motion: not applicable (values only).
- Do not:
  - Add a token that DESIGN.md does not list.
  - Give any token a second name.
  - Read `Theme` from the new files.
  - Make `MB` a struct or a class.
  - Use `Color(red:green:blue:)` (all values are hex).
  - Put the rarity colours anywhere but `MBRarity.swift`.
- Bugs to fix in passing:
  - `Design/Theme.swift:59-63`: the radius naming trap (`Radius.m` is 9 while `Radius.medium` is 13). The new `MB.Radius` names each value by role. The old names are forwarded in 1-L.
  - `Design/Theme.swift:15-17`: one accent carries every meaning. Meaning colours now exist (`MB.gain`, `MB.loss`, `MB.caution`, `MB.info`, `MB.alarm`).
- Proof: `native/tools/parse-check.sh` passes. Build 1 (see "Order and parallel work") compiles. The colour page of 1-O (shot `M01-colour`) shows every token with its hex.
- Size: M

---

### 1-B. Font and type

- Goal: every word and figure the game sets is in Plus Jakarta Sans, figures never jitter as they change, and text grows with the player's text size.
- Files:
  - Create: `native/App/Ledger/Resources/Fonts/PlusJakartaSans-Variable.ttf`, `native/App/Ledger/Resources/Fonts/OFL-PlusJakartaSans.txt`, `native/App/Ledger/Design/Type/MBTextRole.swift`, `native/App/Ledger/Design/Type/MBFont.swift`, `native/App/Ledger/Design/Type/MBText.swift`, `native/App/Ledger/Design/Type/MBMoneyFormat.swift`, `native/App/LedgerTests/MBTypeTests.swift`
  - Change: `native/App/project.yml`
  - Delete: none
- Build:
  1. Download the font and its licence, in this order:
     - `curl -fsSL -o native/App/Ledger/Resources/Fonts/PlusJakartaSans-Variable.ttf "https://raw.githubusercontent.com/google/fonts/main/ofl/plusjakartasans/PlusJakartaSans%5Bwght%5D.ttf"`
     - `curl -fsSL -o native/App/Ledger/Resources/Fonts/OFL-PlusJakartaSans.txt "https://raw.githubusercontent.com/google/fonts/main/ofl/plusjakartasans/OFL.txt"`
     - Check the font: `sha256sum` must print `89b3fb38aa0d275d7a731d0d817a4f1622b316b4d7fbdedcf02ee9099ff68bc8`, and the size must be 176,288 bytes. If either differs, stop and report to the lead. (Checked on 30 Nov 2026: the PostScript name is `PlusJakartaSans-Regular`, the `wght` axis runs 200 to 800 with default 400, and the font has the `tnum` feature.)
     - Check the licence: it must be 4,402 bytes and its first line must start with `Copyright 2020 The Plus Jakarta Sans Project Authors`.
  2. `native/App/project.yml`, under `targets: Ledger: info: properties:`: add the two lines below, with 8 spaces of indentation (the same level as `GADApplicationIdentifier`), directly after the `CADisableMinimumFrameDurationOnPhone` line that 0-A added. Do not add any source entry: `Resources/Fonts` is already inside `sources: - path: Ledger`.
     ```yaml
             UIAppFonts:
               - PlusJakartaSans-Variable.ttf
     ```
  3. `MBTextRole.swift`: `enum MBTextRole: CaseIterable` (NEW) with the 19 cases of DESIGN.md 3.2, in table order. Add these properties, with the values from that table:
     - `size: CGFloat`, `weight: CGFloat`, `tracking: CGFloat` (in em), `lineHeight: CGFloat`.
     - `uiTextStyle: UIFont.TextStyle`, mapped from the "Scales with" column: `.largeTitle` to `.largeTitle`, `.title` to `.title1`, `.title2` to `.title2`, `.title3` to `.title3`, `.headline` to `.headline`, `.subheadline` to `.subheadline`, `.body` to `.body`, `.footnote` to `.footnote`, `.caption` to `.caption1`, `.caption2` to `.caption2`.
     - `maxDynamicType: DynamicTypeSize` and `isFigure: Bool`, from DESIGN.md 3.3.
     - `defaultColor: Color`, from DESIGN.md 3.3.
  4. `MBFont.swift`: `enum MBFont` (NEW), copied from the code block in DESIGN.md 3.3, plus:
     - The cache: `@MainActor private static var cache: [String: UIFont] = [:]`, keyed by `"\(role)|\(type)"`. `font(_:_:)` is `@MainActor`.
     - NEW `@MainActor static func custom(size: CGFloat, weight: CGFloat, figure: Bool, relativeTo style: UIFont.TextStyle, type: DynamicTypeSize) -> Font`. It builds the same descriptor at a raw size that is scaled with `UIFontMetrics(forTextStyle: style)` and capped at `.accessibility3`, cached by `"\(size)|\(weight)|\(figure)|\(style.rawValue)|\(type)"`. The shims in 1-L use it.
     - Weight rule: `custom` clamps the weight to at least 400 when `size < 24`. Light only at 24 pt and above (decision 1.2).
     - `static func checkInstalled()`: in `#if DEBUG`, `assert(UIFont(name: postScriptName, size: 12) != nil, "Plus Jakarta Sans is not registered")`. Call it from `MBText`'s first use (a `static let` that runs it once). Do not edit `LedgerApp.swift`.
  5. `MBText.swift`: `extension View { func mbText(_ role: MBTextRole, color: Color? = nil) -> some View }` (NEW), through `private struct MBTextModifier: ViewModifier`, which reads `@Environment(\.dynamicTypeSize)` and applies DESIGN.md 3.3 in order:
     - font: `MBFont.font(role, type)`
     - tracking: `role.tracking * scaled`, where `scaled = MBFont.scaledSize(role, type)`
     - line spacing: `max(0, role.lineHeight * scaled / role.size - scaled * 1.26)`
     - text case: uppercase for `.overline`, nil otherwise
     - colour: `color ?? role.defaultColor`
     - `.minimumScaleFactor(0.7)` (DESIGN.md 3.2, last rule)
  6. `MBMoneyFormat.swift`: `enum MBMoneyFormat` (NEW) and `struct MBMoneyParts: Equatable` (NEW). The parts are `sign`, `symbol`, `digits`, `suffix` and `spoken` (all `String`), plus NEW `symbolTrails: Bool` (true for currencies whose sign is printed after the digits). `static func parts(_ amount: Double, currency: Currency, signed: Bool, short: Bool) -> MBMoneyParts` works like this:
     - Text: `short ? currency.tidyShort(abs(amount)) : currency.tidyDisplay(abs(amount))` (`Core/GameStore.swift:978-981`).
     - `sign`: when `signed`, `"+"` for amount > 0, U+2212 for amount < 0, `""` for 0. When not signed, U+2212 for a negative amount only.
     - `symbol`: `currency.country.currencySymbol`. When the text starts with the symbol, remove it from the front (`symbolTrails` false). Otherwise remove `" " + symbol` from the end (`symbolTrails` true).
     - `suffix`: one trailing `k`, `M` or `bn` cut off the digits when `short`.
     - `spoken`: `Currency.grouped(abs(amount) / currency.rate)` with U+00A0 replaced by `","`, then `" "`, then the currency word. Put `"up "` in front when signed and positive, and `"down "` when negative.
     - Currency words by `currency.country.currencyCode` (NEW table, `static let words: [String: String]`): GBP pounds, EUR euros, USD dollars, CAD Canadian dollars, AUD Australian dollars, SGD Singapore dollars, JPY yen, KRW won, CHF francs, SEK kronor, NOK kroner, DKK kroner, PLN zloty, MXN pesos, BRL reais, AED dirhams. For any other code, use the code itself.
  7. `MBTypeTests.swift` (unit test, `@testable import Ledger`, `@MainActor final class MBTypeTests: XCTestCase`):
     - `testFontRegistered`: `UIFont(name: MBFont.postScriptName, size: 12)` is not nil.
     - `testFiguresAreTabular`: for each of `heroFigure`, `cardFigure` and `smallFigure`, build the `UIFont` the same way `MBFont.font` does (expose NEW `static func uiFont(_ role: MBTextRole, _ type: DynamicTypeSize) -> UIFont`, which `font` wraps). `("1111111" as NSString).size(withAttributes: [.font: f]).width` must equal the width of `"8888888"` within 0.5 pt.
     - `testMoneyParts`: `let gbp = Currency(country: try CountryBook.bundled().countries.first { $0.currencyCode == "GBP" }!, rates: ExchangeRates())` (`CountryBook.bundled()`, `native/Engine/Sources/Countries/CountryBook.swift:23`; the same `Currency(country:rates:)` call as `Features/Start/NewPlayerSetup.swift:47`). `parts(-717, currency: gbp, signed: true, short: false)` gives sign U+2212, symbol "£", digits "717", and spoken "down 717 pounds".
- Beats: none.
- Reduce Motion: not applicable.
- Do not:
  - Rename the font file anything other than `PlusJakartaSans-Variable.ttf` (square brackets break the project glob).
  - Add `Font.custom` anywhere. Every font comes from `MBFont`.
  - Use weight 300 below 24 pt.
  - Set text smaller than 11 pt.
  - Use `.monospacedDigit()` inside `MBFont` (the `tnum` feature does it).
  - Edit `InfoPlists/Ledger.plist` by hand (it is generated).
  - Touch `Theme.swift` (1-L does).
- Bugs to fix in passing:
  - `native/App/project.yml`: no `UIAppFonts`, no bundled typeface (map art-audio item "No bundled typeface").
  - `Design/Theme.swift:107-172`: system-only typeface. The forwarding happens in 1-L; this package provides the font.
- Proof:
  - `MBTypeTests` passes in the LedgerTests CI job.
  - Shot `M02-type` (1-O) shows every role in Plus Jakarta Sans. The "1111111" and "8888888" sample lines under the `heroFigure` row end at the same x.
  - Shot `N01-type-ax` (1-O, Accessibility L text size) shows `heroFigure` capped and body text grown.
- Size: M

---

### 1-C. Motion curves

- Goal: every component of this stage moves on the one weighted motion character, and its Reduce Motion version is a short cross-fade.
- Files:
  - Create: `native/App/Ledger/Design/Motion/MBMotion.swift`
  - Change: none
  - Delete: none
- Build:
  1. `@MainActor @Observable final class MBMotionContext` (NEW):
     - `static let shared = MBMotionContext()`.
     - Stored `private(set) var systemReduceMotion: Bool = UIAccessibility.isReduceMotionEnabled`, updated on `UIAccessibility.reduceMotionStatusDidChangeNotification`.
     - Stored `private(set) var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled`, updated on `Notification.Name.NSProcessInfoPowerStateDidChange` (hop to the main actor in the observer).
     - Computed `var reduceMotion: Bool { TestHooks.shared.reduceMotion ?? systemReduceMotion }`. `TestHooks` comes from stage 0, so the gallery switch and `-ui-reduce-motion` both apply.
     - Environment key `\.mbMotion` with default `MBMotionContext.shared`.
  2. `enum MBMotion` (NEW):
     - `enum Curve: CaseIterable { case enter, exit, pressDown, release, zoom, pill, tabContent, roll, gauge, reward, flashIn, flashOut, delta, draw, fade }`, with `var animation: Animation` holding the values of DESIGN.md 7.1. Write springs as `.spring(response:dampingFraction:)` and eases as `.easeOut(duration:)` or `.easeInOut(duration:)`.
     - `static func resolved(_ c: Curve, context: MBMotionContext = .shared) -> Animation`. It returns `Curve.fade.animation` when `context.reduceMotion` is true and `c` is not one of `flashIn`, `flashOut`, `pressDown` or `release`; otherwise it returns `c.animation`.
     - One computed static per curve, named as in DESIGN.md (`static var enter: Animation { resolved(.enter) }`, and so on for all 15).
     - `static let stagger: Double = 0.035`.
     - No speed multiplier. Stage 0's `TestHooks.shared.slow` already stretches every animation at the root (`RootView`).
  3. Top comment: `/// The game's one set of motion curves; Reduce Motion turns movement into a short cross-fade.`
- Beats: the curves themselves (DESIGN.md 7.1).
- Reduce Motion: `resolved` returns `MBMotion.fade` (0.15 s ease in-out) except for colour flashes and press feedback.
- Do not:
  - Read `\.accessibilityReduceMotion` (the CI guard forbids it outside the source file of stage 0).
  - Add named animations (stage 2 writes `MBAnimations.swift`).
  - Touch `Design/Motion.swift`.
  - Use `.bouncy` or `.snappy` presets.
- Bugs to fix in passing: none (new file).
- Proof: compiles. The press and segmented glide in shot `M04-components-buttons` and in filmstrip `testF10_Segmented` (1-O) move on `MBMotion.pill`.
- Size: S

---

### 1-D. Icons

- Goal: every icon in the game comes from one family: light SF Symbols and a small set of drawn glyphs with the same line weight and round caps.
- Files:
  - Create: `native/App/Ledger/Design/Icons/MBIcon.swift`, `native/App/Ledger/Design/Icons/MBGlyph.swift`, `native/App/LedgerTests/MBIconTests.swift`
  - Change: none
  - Delete: none
- Build:
  1. `MBIcon.swift`: `enum MBIcon: String, CaseIterable` (NEW). It has every case of the table in DESIGN.md 12.2, every case in the "Further cases" paragraph, the cases `.bed`, `.laptop`, `.store`, `.cart`, `.shield` and `.diamond` (12.4), and every drawn case of 12.3 plus NEW `.emptySearch`.
     - `var symbol: String?`: the SF Symbol name from 12.2 and 12.4, or nil for a drawn case.
     - `var glyph: String?`: the `MBGlyph` path for a drawn case, or nil.
  2. `struct MBIconView: View` (NEW), `init(_ icon: MBIcon, size: CGFloat, color: Color)`:
     - SF case: `Image(systemName:)` with the configuration of DESIGN.md 12.1 (`Font.system` is allowed in this one file).
     - Drawn case: `LedgerIcon(svg: glyph).stroke(color, style: StrokeStyle(lineWidth: size / 24 * MB.Stroke.icon, lineCap: .round, lineJoin: .round)).frame(width: size, height: size)`.
     - `.accessibilityHidden(true)` on both. A label is given by the button that holds the icon.
  3. NEW `init?(legacyGlyph path: String)` on `MBIcon`. It compares `path` with each `Glyph` constant of DESIGN.md 12.2 (`Glyph.edit` gives `.edit`, and so on, using the left column) and also with `Glyph.lock` (`Design/PhoneKit.swift:27`, gives `.lock`) and `Glyph.shopBag` (`Features/Phone/PhoneApps.swift:117`, gives `.store`). It returns nil for any other string. 1-J and 1-M use it.
  4. `MBGlyph.swift`: `enum MBGlyph` (NEW) with one `static let` per drawn case. Every value is a 24-unit path that the existing parser `SVGPathData` (`Design/NewLook.swift:69`) reads. Use only M, L, H, V, C, A and Z commands, absolute. `SVGPathData` stays in `NewLook.swift` during this stage. The paths, exactly:
     - `ledgerMark`: `M8.5 3.5 V16 C8.5 18.2 9.8 19.5 12 19.5 H21`
     - `rocket`: `M12 3 C14.8 5 16.3 8.2 16.3 11.8 L14.8 16 H9.2 L7.7 11.8 C7.7 8.2 9.2 5 12 3 Z M12 8.3 A1.7 1.7 0 1 0 12 11.7 A1.7 1.7 0 1 0 12 8.3 M9.2 16 L7.5 19.5 L12 18 L16.5 19.5 L14.8 16` (converted from `board/world-brass.html`, the fourth tab)
     - `coin`: `M11 4 A6 8 0 1 0 11 20 A6 8 0 1 0 11 4 M11 4 H13 A6 8 0 0 1 13 20 H11 M11 8.5 V15.5`
     - `coinIn`: `M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 11 V16 M9.5 13.5 L12 16 L14.5 13.5 M4 15 V20 H20 V15`
     - `coinOut`: `M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 16 V11 M9.5 13.5 L12 11 L14.5 13.5 M4 15 V20 H20 V15`
     - `crest`: `M12 3 L19.5 5.5 V11 C19.5 15.8 16.4 19.3 12 21 C7.6 19.3 4.5 15.8 4.5 11 V5.5 Z`
     - `gavel`: `M5 20 H13 M9 20 V15 M6 9 L12 3 L16 7 L10 13 Z M14 9 L19 14` (the value of `Glyph.gavel`, `Features/World/WorldKit.swift:11`)
     - `scales`: `M12 4 V20 M8 20 H16 M5 7 H19 M5 7 L2.5 13 M5 7 L7.5 13 M2.5 13 C3 15.5 7 15.5 7.5 13 Z M19 7 L16.5 13 M19 7 L21.5 13 M16.5 13 C17 15.5 21 15.5 21.5 13 Z`
     - `ballotBox`: the value of `Glyph.ballotBox` (`WorldKit.swift:10`)
     - `podium`: the value of `Glyph.podium` (`WorldKit.swift:14`)
     - `dome`: the value of `Glyph.civicDome` (`WorldKit.swift:9`)
     - `boardTable`: `M8 8 H16 A2 2 0 0 1 18 10 V14 A2 2 0 0 1 16 16 H8 A2 2 0 0 1 6 14 V10 A2 2 0 0 1 8 8 Z M9 3.7 A1.3 1.3 0 1 0 9 6.3 A1.3 1.3 0 1 0 9 3.7 M15 3.7 A1.3 1.3 0 1 0 15 6.3 A1.3 1.3 0 1 0 15 3.7 M9 17.7 A1.3 1.3 0 1 0 9 20.3 A1.3 1.3 0 1 0 9 17.7 M15 17.7 A1.3 1.3 0 1 0 15 20.3 A1.3 1.3 0 1 0 15 17.7 M3.5 10.7 A1.3 1.3 0 1 0 3.5 13.3 A1.3 1.3 0 1 0 3.5 10.7 M20.5 10.7 A1.3 1.3 0 1 0 20.5 13.3 A1.3 1.3 0 1 0 20.5 10.7`
     - `handshake`: `M2.5 9 L6.5 7 L10 10.5 M21.5 9 L17.5 7 L12.5 8.5 L9.5 11.5 C8.8 12.2 9.8 13.6 10.8 13 L13 11.5 M6.5 7 V14.5 L11 18.5 C11.7 19.1 12.8 18.6 12.6 17.7 M17.5 7 V14.5 L13.5 18`
     - `stamp`: `M9 3.5 H15 V7 C15 9 13.5 9.5 13.5 11 H10.5 C10.5 9.5 9 9 9 7 Z M5 11 H19 V15 H5 Z M5 18.5 H19`
     - `till`: `M4 11 H20 V20 H4 Z M6 11 V7 H14 V11 M15 11 V5 H19 V11 M7 14 H9 M11 14 H13 M15 14 H17 M7 17 H17`
     - `forSale`: `M6 21 V4 M6 5 H19 M9 5 V8 M16 5 V8 M8 8 H18 V15 H8 Z M11 11.5 H15`
     - `lockedScreen`: `M3 4.5 H21 V16 H3 Z M9 20 H15 M12 16 V20 M10 9.5 V8.5 A2 2 0 0 1 14 8.5 V9.5 M9 9.5 H15 V13.5 H9 Z`
     - `tornPaper`: `M5 3 H11 L10 7 L12 10 L10.5 14 L12 18 L11 21 H5 Z M14 3 H19 V21 H15 L16 18 L14.5 14 L16 10 L14 7 Z`
     - `licence`: `M10.5 15 H3.5 V4 H20.5 V15 H18.5 M7 8 H17 M7 11 H11 M14.5 11.5 A2.5 2.5 0 1 0 14.5 16.5 A2.5 2.5 0 1 0 14.5 11.5 M13 16 L12 21 L14.5 19.5 L17 21 L16 16`
     - `chartDown`: `M4 6 L9 12 L13 9 L20 18 M15 18 H20 V13`
     - `factory`: `M3 20 V11 L8 14 V11 L13 14 V11 L18 14 V4 H21 V20 Z M7 17 H9 M12 17 H14 M16 17 H18`
     - `emptyTray`: `M3 13 L6 6 H18 L21 13 V19 H3 Z M3 13 H8.5 L10 15.5 H14 L15.5 13 H21`
     - `brokenLink`: `M10 14 L7.5 16.5 A3.2 3.2 0 0 1 3 12 L5.5 9.5 M14 10 L16.5 7.5 A3.2 3.2 0 0 1 21 12 L18.5 14.5 M8 6 L9 3.5 M5 7.5 L3 6 M16 18 L15 20.5 M19 16.5 L21 18`
     - `emptySearch` (NEW): `M10.5 4 A6.5 6.5 0 1 0 10.5 17 A6.5 6.5 0 1 0 10.5 4 M15.3 15.3 L20.5 20.5`
  5. `MBIconTests.swift` (`@MainActor final class MBIconTests: XCTestCase`):
     - `testSymbolsExist`: for every case with a `symbol`, `UIImage(systemName:)` is not nil.
     - `testGlyphsParse`: for every case with a `glyph`, `SVGPathData.parse(glyph).isEmpty == false` and its bounding box lies inside `CGRect(x: 0, y: 0, width: 24, height: 24)` grown by 0.5.
- Beats: none (`symbolEffect` belongs to the components that use icons).
- Reduce Motion: not applicable.
- Do not:
  - Draw a glyph with butt caps.
  - Use filled symbol variants alone.
  - Use `.semibold` or `.bold` symbol weights.
  - Add painted `icon.*` art as an icon.
  - Move `SVGPathData` out of `NewLook.swift` (stage 10 moves it when `NewLook.swift` is deleted).
- Bugs to fix in passing:
  - `Design/NewLook.swift:30`: `GlyphView` strokes with `lineCap: .butt`. New glyphs use round caps; 1-M forwards `GlyphView`.
  - Map items "Thin hand-coded line icons mixed with SF Symbols" and "Three icon languages": one registry now exists.
- Proof: `MBIconTests` passes in CI. Shot `M11-components-icons` (1-O) shows every case in a 6-column grid with its name.
- Size: M

---

### 1-E. Surfaces, ground and the art seam

- Goal: screens stand on a warm black ground with two soft glows and gold specks, and cards look lit (charcoal gradient, inner glow, hairline edge, one soft shadow) instead of flat.
- Files:
  - Create: `native/App/Ledger/Design/Surfaces/MBGround.swift`, `native/App/Ledger/Design/Surfaces/MBGoldDust.swift`, `native/App/Ledger/Design/Surfaces/MBRays.swift`, `native/App/Ledger/Design/Surfaces/MBCardSurface.swift`, `native/App/Ledger/Design/Surfaces/MBFeatureCard.swift`, `native/App/Ledger/Design/Surfaces/MBGlassCard.swift`, `native/App/Ledger/Design/Surfaces/MBLift.swift`, `native/App/Ledger/Design/Surfaces/MBHairline.swift`, `native/App/Ledger/Design/Art/MBArt.swift`
  - Change: none
  - Delete: none
- Build:
  1. `MBLift.swift`: `enum MBLift { case flat, card, chrome, action, stage }` (NEW) and `extension View { func mbLift(_ lift: MBLift) -> some View }`. The shadows come from DESIGN.md 4.4. For `.action`, the ring is a `Capsule().stroke(Color(hex: 0xD6B889, opacity: 0.08), lineWidth: 4)` drawn 4 pt outside the shape. `mbLift` is applied by the surface recipes to their background shape only.
  2. `MBHairline.swift`: `struct MBHairline: View` (NEW): `Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)`, `.accessibilityHidden(true)`.
  3. `MBCardSurface.swift`:
     - `func mbCard(radius: CGFloat = MB.Radius.card, lift: MBLift = .card) -> some View`: recipe DESIGN.md 5.3, layers 1 to 5. The content padding is `MB.Space.l`. Read `\.colorSchemeContrast`: when `.increased`, layer 4 is a flat `MB.edgeHi` stroke (DESIGN.md 13.4 rule 4).
     - `func mbWell(radius: CGFloat = MB.Radius.well) -> some View`: recipe 5.6.
     - NEW `func mbCardTint(_ tone: Color?) -> some View`: the 220 x 130 corner glow of 5.3. Pass nil for none.
     - Layer 2's radial glow is drawn with a fixed `endRadius` taken from `onGeometryChange(for: CGFloat.self) { $0.size.width }`. No `GeometryReader`.
  4. `MBFeatureCard.swift`: `func mbFeatureCard(sheenPhase: CGFloat = -0.4) -> some View`: recipe 5.5, layers 1 to 5.
     - `sheenPhase` is the sheen band's centre as a fraction of the width. It is −0.4 at rest, which puts the band off the card. Stage 2's `sheen` loop animates it.
     - The brushed-line `ImagePaint` tile is a 3 x 1 pt `Image` drawn once into a `static let` with `ImageRenderer`.
  5. `MBGlassCard.swift`: `enum MBGlassEdge { case gold, alarm }` (NEW) and `func mbGlassCard(edge: MBGlassEdge = .gold) -> some View`: recipe 5.4, layers 1 to 7.
     - `@MainActor final class MBGlassCache` (NEW) holds `[String: Image]`, keyed by `"\(Int(w))x\(Int(h))|\(edge)"`.
     - On the first `onGeometryChange` with a new size, it renders layers 4, 6 and 7 at that size with `ImageRenderer` (scale `UIScreen.main.scale`) and stores the image. Until then those layers are not drawn.
     - With `\.accessibilityReduceTransparency`, layer 1 is `MB.cardBottom` at full opacity (DESIGN.md 13.4 rule 5).
  6. `MBGround.swift`: `struct MBGround: View` (NEW), `init(phase: MBDayPhase = .day, accent: MBAccent? = nil, backdropID: String = "")`. Recipe DESIGN.md 5.1, layers 1 to 5:
     - Glow colours come from `phase.topGlow` and `phase.bottomGlow`. When `accent` is set, the top glow is `accent.light` at the phase's top-glow opacity (2.9, last line). Read the opacity from a NEW `MBDayPhase.topGlowOpacity: Double` (0.18, 0.16, 0.14, 0.10, 0.24).
     - Specks: a `@MainActor static let specks: Image` rendered once with `ImageRenderer` from a `Canvas` 390 x 844, with 40 circles from a seeded generator. Write `struct SeededRandom: RandomNumberGenerator` (NEW, SplitMix64, seed 7) inside the file. The image is scaled with `.resizable()` to the screen.
     - Layer 5 reads `\.screenBackdropID` when `backdropID` is empty. When the id is not empty it draws `MBArt(.file("backdrop." + id))` (the same file that `ArtLibrary.catalogueImage(.backdrop, id)` reads for `ScreenBackdropFill.picture`, `Design/ScreenBackdrop.swift:66-73`) at the top, height 0.6 x width, with the fade mask and the `MB.ground` @62% scrim.
     - `.ignoresSafeArea()`, `.allowsHitTesting(false)`, `.accessibilityHidden(true)`.
     - The `overlay` of the phase (`MB.scrimNight`) is drawn above all layers.
     - Twinkle is not drawn here (stage 2 animates the specks' opacity).
  7. `MBGoldDust.swift`: `struct MBGoldDust: View` (NEW), `init(layer: Layer, running: Bool = true)` with `enum Layer { case far, front }`. Recipe DESIGN.md 5.1, "Gold dust":
     - One `Canvas` inside `TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running))`.
     - Specks are seeded: seed 21 for `far`, 22 for `front`.
     - Drift is a horizontal sine offset of amplitude 12 pt with a period of 14 s (`far`) or 9 s (`front`, opposite sign).
     - The soft discs use one `context.resolveSymbol` of a 13 pt blurred circle.
     - Read `\.mbMotion`. When `reduceMotion || lowPower`, draw one static frame (time 0) with `paused: true`.
  8. `MBRays.swift`: `struct MBRays: View` (NEW), `init(turning: Bool = true)`. Recipe DESIGN.md 5.1, "Rays":
     - 40 wedges, seed 9.
     - The static picture is rendered once (`ImageRenderer`, 700 x 700) into a `static let`.
     - Rotation is `rotationEffect(.degrees(t / 140 * 360))`, from a `TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !turning || reduceMotion || lowPower))`.
  9. `MBArt.swift` (the art seam):
     - `enum MBArtKey: Hashable, Sendable` (NEW), with the five cases of DESIGN.md 14.3.
     - `struct MBArt: View` (NEW), `init(_ key: MBArtKey, contentMode: ContentMode = .fill)`.
     - Until stage 3 replaces its internals, `MBArt` resolves synchronously through the existing functions:
       - `.file(n)` → `ArtLibrary.droppedImage(n)`
       - `.cell(sheet, cell)` → `ArtLibrary.Sheet(rawValue: sheet).flatMap { ArtLibrary.image($0, cell) }`
       - `.face(s)` → `FaceSheet.image(s)` (a `CGImage`)
       - `.painting(id)` → `ArtLibrary.droppedImage(id)`
       - `.avatarHead` → always the placeholder (1-K's `MBPortrait(look:)` draws player heads until 3-F)
     - Image: `.resizable().interpolation(.high).aspectRatio(contentMode:)`.
     - Missing picture: the brass placeholder of DESIGN.md 14.3 (`MB.well` fill, 1 pt `MB.hairFaint` edge, and at 64 pt and above `MBIconView(.crest, size: 22, color: MB.brass.opacity(0.2))`). The size comes from `onGeometryChange`.
     - `.accessibilityHidden(true)`.
     - Top comment: `/// The one view that shows game art; the loader behind it may change, its initialiser does not.`
- Beats:

  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 to 14,000 | `MBGoldDust(.far)` drifts 12 pt and back (sine) | none | none |
  | 0 to 9,000 | `MBGoldDust(.front)` drifts 12 pt the other way | none | none |
  | 0 to 140,000 | `MBRays` turns once | none | none |

- Reduce Motion: dust and rays draw one still frame. The ground has no motion in this stage.
- Do not:
  - Use `.blur` on anything larger than 64 x 64 that redraws per frame (the glass bloom is rendered once).
  - Use a material, `glassEffect` or `drawingGroup` on a view with text.
  - Animate a shadow.
  - Put a `GeometryReader` in `mbCard`.
  - Draw the lake photo (`HomeBackdrop`) anywhere.
  - Decode new art in `MBArt` with any API other than the existing `ArtLibrary` and `FaceSheet` functions (stage 3 owns decoding).
- Bugs to fix in passing:
  - `Design/Theme.swift:261-263` (`elevation` is a no-op) and `Design/Glass.swift:5-18` (flat glass): real lifts and lit surfaces now exist. The four `elevation(.raised)` call sites are replaced when their screens are rebuilt (stages 4, 7 and 8).
  - Map item "No screen backdrops in most areas": `MBGround` gives every screen the same warm ground.
- Proof: shot `M03-surfaces` (1-O) shows `mbCard`, `mbFeatureCard`, `mbGlassCard(.gold)`, `mbGlassCard(.alarm)`, `mbWell`, each `MBLift` case, `MBGoldDust` and `MBRays` over `MBGround`. Each phase of `MBDayPhase` is applied with a tap on the colour page (shot `M01-colour`).
- Size: L

---

### 1-F. Haptic kit

- Goal: every haptic in the game plays on Core Haptics with its own pattern, and only one plays per frame.
- Files:
  - Create: `native/App/Ledger/Design/Feel/MBFeel.swift`, `native/App/Ledger/Design/Feel/MBHaptics.swift`, `native/App/LedgerTests/MBFeelTests.swift`
  - Change: `native/App/Ledger/Design/Haptics.swift`
  - Delete: none
- Build:
  1. `MBFeel.swift`:
     - `enum MBMoneySize: Hashable, Sendable { case s, m, l, xl }` (NEW). Add `static func of(_ change: Double, netWorth: Double) -> MBMoneySize?`, which returns nil under 0.01% of `abs(netWorth)` and otherwise follows the thresholds of DESIGN.md 8.3.
     - `enum MBFeel: Hashable` (NEW), with the 12 control cases of 8.1 and the 23 event cases of 8.2. `moneyIn` and `moneyOut` take `MBMoneySize`, and `boxBurst` takes `MBRarity`.
     - `var priority: Int`: the order of 8.4 rule 2, where `alarm` is highest. `holdClimb` sits just above `holdCancel`.
     - `var isLong: Bool`: true for `dayTurn`, `holdClimb`, `momentRise`, `alarm` and `powerDown`.
     - `func pattern(holdDuration: Double = 1.10) throws -> CHHapticPattern`: builds the recipe of 8.1 and 8.2 exactly.
       - `T @t i s` is `CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: i), .init(parameterID: .hapticSharpness, value: s)], relativeTime: t)`.
       - `C @t d i s` is the same with `.hapticContinuous` and `duration: d`.
       - A ramp is a `CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [.init(relativeTime: start, value: a), .init(relativeTime: start + d, value: b)], relativeTime: 0)`. A sharpness ramp uses `.hapticSharpnessControl`.
       - `holdClimb` multiplies every time by `holdDuration / 1.10`.
       - `powerDown` intensities are 0.90, 0.78, 0.66, 0.54, 0.42 and 0.30.
  2. `MBHaptics.swift`: `@MainActor enum MBHaptics` (NEW):
     - `static var enabled: Bool` (UserDefaults key `hapticsEnabled`, default true).
     - One `CHHapticEngine`, created on first `play` when `CHHapticEngine.capabilitiesForHardware().supportsHaptics`. Set `playsHapticsOnly = true`, `isAutoShutdownEnabled = true`, and a `resetHandler` and `stoppedHandler` that set the engine to nil so the next play rebuilds it.
     - `static func play(_ feel: MBFeel)`: returns at once when `!enabled`. It puts the feel into `pending` when `pending` is nil or has a lower priority. On the first request in a run-loop turn, it schedules `DispatchQueue.main.async { flush() }`.
     - `flush()` drops `pending` when a long pattern of higher priority is still playing (`busyUntil > CACurrentMediaTime()`, set to now + pattern duration for `isLong` feels). Otherwise it plays `pending` through a cached `CHHapticPatternPlayer` (`[MBFeel: CHHapticPatternPlayer]`) and clears `pending`.
     - NEW `static func startHold(duration: Double)`: makes a `CHHapticAdvancedPatternPlayer` from `MBFeel.holdClimb.pattern(holdDuration: duration)`, keeps it, starts it, and sets `busyUntil`.
     - NEW `static func stopHold(landed: Bool)`: stops the hold player at `CHHapticTimeImmediate`, clears `busyUntil`, then plays `landed ? .holdLand : .holdCancel`.
     - NEW `static func preview(_ feel: MBFeel)`: plays without the `enabled` check, for the gallery.
  3. `Haptics.swift` (shim; every old function keeps its signature, and only the body changes):
     - `enabled` forwards to `MBHaptics.enabled`.
     - `nextDay()` to `MBHaptics.play(.dayTurn)`; `countDone()` to `.figureLand`; `goalDone()` to `.outcomeGood`; `option()` to `.select`; `cashWarning()` to `.cashLow`.
     - `play(.tap)` to `.tick`; `play(.success)` to `.outcomeGood`; `play(.warning)` to `.refuse`.
     - `tap()` to `.tick`; `choose()` to `.select`; `success()` to `.outcomeGood`; `warning()` to `.refuse`; `failure()` to `.refuse`.
     - Delete the five `UI…FeedbackGenerator` properties, `prepared` and `fire`.
     - Top comment: `/// Old haptic calls, each forwarded to the nearest Core Haptics feel until its call site moves to MBHaptics.`
  4. `MBFeelTests.swift`: for one sample of every case (`moneyIn` and `moneyOut` with all four sizes, and `boxBurst` with all four rarities), `XCTAssertNoThrow(try feel.pattern())`. `CHHapticPattern` builds without hardware.
- Beats: the recipes in DESIGN.md 8.1 and 8.2 are the beats.
- Reduce Motion: unchanged (haptics are kept under Reduce Motion, DESIGN.md 7.9).
- Do not:
  - Keep any `UIImpactFeedbackGenerator`, `UINotificationFeedbackGenerator` or `UISelectionFeedbackGenerator`.
  - Queue dropped feels.
  - Play two feels in one run-loop turn.
  - Change any call site of `Haptics` in `Features/` (each stage moves its own call sites to `MBHaptics`).
  - Create a new engine per call.
- Bugs to fix in passing:
  - `Design/Haptics.swift:11-15`: five stock feels and wrong weights.
  - Up to six haptics in one frame at day close (PLAN finding 5). The one-per-turn rule now applies to all 915 old call sites through the shim.
- Proof:
  - `MBFeelTests` passes in CI.
  - Owner checklist on TestFlight: in the gallery's Haptics page (1-O), each of the 35 rows plays its own feel, and the owner marks each Approved or Redo. Tapping "Next day" on Home gives one feel, not several.
- Size: M

---

### 1-G. Sound kit

- Goal: the game has its own sound player: on by default, silent with the ring switch off, mixing with the player's music, with one volume.
- Files:
  - Create: `native/App/Ledger/Design/Sound/MBSoundCue.swift`, `native/App/Ledger/Design/Sound/MBSound.swift`, `native/App/LedgerTests/MBSoundTests.swift`, `native/App/Ledger/Resources/Sounds/README.txt`
  - Change: `native/App/Ledger/Design/SoundCues.swift`
  - Delete: none
- Build:
  1. `MBSoundCue.swift`: `enum MBSoundCue: Hashable` (NEW) with the cases listed at the end of DESIGN.md 9.1 (`coinIn` and `coinOut` take `MBMoneySize`).
     - `var fileName: String`: the File column without `.caf`. `coinIn(.xl)` gives `coin_in_l` and `coinOut(.xl)` gives `coin_out_l`.
     - `var level: Double`: the Level column in dBFS, used for the drop rule. `holdRise` uses −12.
     - `static var allFiles: [MBSoundCue]`: the 34 cues with distinct files, in table order, for the gallery.
     - `var firesWhen: String`: the "Fires when" text of the table, for the gallery.
  2. `MBSound.swift`: `@MainActor enum MBSound` (NEW):
     - `static var enabled: Bool` (UserDefaults key `soundsEnabled`, default **true**).
     - NEW `static var volume: Double` (key `soundVolume`, default 0.7, clamped 0...1). Setting it updates `volume` on every player in the pool.
     - Session (DESIGN.md 9.2): on first play, `setCategory(.ambient, mode: .default, options: [.mixWithOthers])` then `setActive(true)`, both in `try?`.
     - Pool: `[String: [AVAudioPlayer]]`, two players per file, created on first use from `Bundle.main.url(forResource: fileName, withExtension: "caf")`, with `prepareToPlay()`. A missing file plays nothing and is remembered in a `Set<String>` so the bundle is not searched again.
     - `static func play(_ cue: MBSoundCue)`: returns when `!enabled`. It skips a cue started less than 60 ms ago (`[String: CFTimeInterval]`). When 3 players are already playing, it stops the quietest one whose level is lower than the new cue's level; if there is none, it drops the new cue. Then it plays the first idle player of the two, with `volume = Float(volume)` and `currentTime = 0`.
     - NEW `static func stop(_ cue: MBSoundCue)`: for each playing player of that file, `setVolume(0, fadeDuration: 0.04)`, then `stop()` after 40 ms (`DispatchQueue.main.asyncAfter`). It is used for `holdRise` and `boxBuild`.
     - NEW `static func preview(_ cue: MBSoundCue)`: plays without the `enabled` check.
     - `static func preload()`: on a `Task.detached(priority: .utility)`, creates the players for `tap`, `tapMain`, `select`, `toast`, `coinIn(.s)` and `coinOut(.s)`, then assigns them to the pool on the main actor. It is called from the first `play`. `LedgerApp.swift` is not edited.
     - `boxBuild` players have `numberOfLoops = -1`.
  3. `SoundCues.swift` (shim):
     - `enabled` forwards to `MBSound.enabled`.
     - `play(_:)` maps: `.dayClose` to `.dayTurn`, `.weekReport` to `.weekClose`, `.goal` to `.outcomeGood`, `.paymentOut` to `.coinOut(.m)`, `.record` to `.reward`, `.unlock` to `.reward`, `.warning` to `.cashLow`.
     - `preview(_:)` (made by 0-D) forwards to `MBSound.preview` with the same map.
     - Delete `systemSoundID`, the `AudioToolbox` import, `sessionReady` and the `AudioServicesPlaySystemSound` call.
     - Top comment: `/// Old sound calls, forwarded to the game's own sound set until each call site moves to MBSound.`
  4. `Resources/Sounds/README.txt`: one line: `48 kHz 16-bit mono .caf files named as in MBSoundCue.fileName; made by native/tools/sound_synth.py.`
  5. `MBSoundTests.swift`: for every `MBSoundCue.allFiles` whose file is in the bundle, `AVAudioFile(forReading:)` succeeds, with `fileFormat.sampleRate == 48_000` and `fileFormat.channelCount == 1`. A missing file is not a failure until 1-Q.
- Beats: none in this package (files come in 1-Q).
- Reduce Motion: unchanged (sounds are kept).
- Do not:
  - Play any sound when `enabled` is false (the gallery uses `preview`).
  - Use `AudioServicesPlaySystemSound`.
  - Use `.playback` or `.soloAmbient`, which ignore the silent switch or stop the player's music.
  - Apply a per-cue gain in code.
  - Add a music or effects switch.
  - Change a call site of `SoundCues` in `Features/`.
- Bugs to fix in passing:
  - `Design/SoundCues.swift:23`: sound is off by default.
  - `Design/SoundCues.swift:7-16`: private system sound IDs.
  - `Design/SoundCues.swift:33`: an `.ambient` session set up for a system-sound API, where it has no effect.
- Proof:
  - `MBSoundTests` passes in CI.
  - Owner checklist on TestFlight: with the ring switch off, no sound plays. With music playing, the music continues and is not ducked.
- Size: M

---

### 1-H. Buttons, chips and money

- Goal: actions look like lit brass or dark pills and answer the finger; small facts sit in pills and seals; money shows its small raised sign and is read as one phrase.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBButtons.swift`, `native/App/Ledger/Design/Components/MBChips.swift`, `native/App/Ledger/Design/Components/MBMoney.swift`
  - Change: none
  - Delete: none
- Build:
  1. `MBButtons.swift`, with anatomy, states and feedback from DESIGN.md 6.3:
     - `enum MBButtonSize { case large, regular, small }` (NEW).
     - `MBPrimaryButtonStyle(size:)`, `MBSecondaryButtonStyle(size:onGold:)`, `MBQuietButtonStyle(role:)` (`role: ButtonRole? = nil`), `MBRoundButton(icon:label:size:lit:action:)` (`size` 30 or 44, `lit: Bool = false`) and `MBPressStyle`.
     - Press scale uses `MBMotion.pressDown` while pressed and `MBMotion.release` after.
     - The light under the finger of the primary style: read the touch point with `.simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { touch = $0.location })` on the label, stored in `@State var touch: CGPoint`. Draw the `RadialGradient` centred at `touch`, fading in over 90 ms while pressed.
     - On release: the sheen offset animates from 0.25 to 1.2 of the width over 0.45 s `easeOut`, then jumps back.
     - Feedback is fired from `onChange(of: configuration.isPressed)` going from true to false while enabled: `MBHaptics.play(.pressMain)` with `MBSound.play(.tapMain)` (primary), `.press` with `.tap` (secondary), `.tick` with `.tap` (quiet and round), `.tick` and no sound (`MBPressStyle`).
     - Loading: NEW environment value `\.mbButtonLoading: Bool`. When true, the label is replaced by three 6 pt dots pulsing opacity 0.3 to 1.0 over 0.9 s, 150 ms apart, with `phaseAnimator`.
     - Disabled with a reason: NEW `func mbBlockedReason(_ text: String?) -> some View`. A tap on a disabled button with a reason plays `.refuse` with sound `.refuse`. It does not show a toast in this stage, because `MBToast` is built in stage 5. Stage 5 adds the toast at this call.
     - Breathing (7.8) is not drawn here (stage 2).
  2. `MBChips.swift`, with anatomy, states and accessibility from DESIGN.md 6.4 and 6.13 (`MBNewDot`):
     - `MBChip(title:icon:isSelected:action:)`
     - `MBPill(text:direction:spoken:)` with `enum Direction { case up, down, flat }`. Up and down draw the 7 x 6 triangle as a `Path`.
     - `MBStatusPill(text:state:overPicture:)` with `enum State { case ok, tight, bad, closed, live }`. The `.live` dot does not pulse in this stage.
     - `MBTag(text:)`
     - `MBSeal(text:tone:)` with `enum Tone { case gold, alarm }`. It has no entrance in this stage; stage 2 adds `sealLand`.
     - `MBBadge(count:)`: when the count rises, it scales 1.0 to 1.18 to 1.0 with `keyframeAnimator` on `MBMotion.reward`.
     - `MBNewDot`
     - Every fixed height in these components is a `minHeight`, so the pills grow with text (DESIGN.md 13.2 rule 4).
  3. `MBMoney.swift`:
     - `MBMoney(amount:currency:role:kind:)` with `enum Kind { case amount, change, cost }`. The three runs follow DESIGN.md 3.4, through `MBMoneyFormat.parts`. When `symbolTrails`, the symbol run goes after the digits at full size and is not raised. The digit 1 tightening of 3.4 applies to `displayFigure` and `heroFigure`. There is one accessibility element with `spoken` as its label.
     - `MBHeroFigure(label:amount:currency:unit:delta:deltaCaption:)`: anatomy DESIGN.md 6.4. In this stage the figure is a static `MBMoney(role: .heroFigure)`; stage 2 replaces that one line with `MBRollingFigure`. `delta` is shown as an `MBPill`.
     - NEW `MBCoin(size:)`: the one picture of gold. The layers:
       - A `Circle` filled with `MB.litBrass`.
       - A 2 pt rim: an `AngularGradient` from 200° with the stops of `MBCrestWell`'s rim (DESIGN.md 6.7).
       - An inner circle stroke of `MB.brassLo` @60%, 1 pt, at 78% of the diameter.
       - `MBIconView(.ledgerMark, size: size * 0.5, color: MB.brassInk.opacity(0.55))`.
       - A shadow of `MB.brassHi` @35% with radius `size * 0.15`.
       - `.accessibilityHidden(true)`.
- Beats:

  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | Finger down on a primary button: scale to 0.97 (`pressDown`, 90 ms); light under the finger fades in over 90 ms | none | none |
  | release | Scale back (`release` spring 0.30 / 1.0); sheen crosses the button in 450 ms | `pressMain` | `tapMain` |
  | release | Secondary button: scale back, overlay #FFFFFF @6% fades out | `press` | `tap` |
  | count rise | `MBBadge` scales 1.0, 1.18, 1.0 on `reward` | none | none |

- Reduce Motion: the press scale stays. No sheen sweep. The badge bump becomes a 0.15 s opacity blink, from 1 to 0.6 to 1.
- Do not:
  - Use `ProgressView` for loading.
  - Use a rounded rectangle for buttons (every button is a capsule).
  - Use uppercase text outside `MBTag`, `MBSeal` and the overline.
  - Play feedback on touch-down.
  - Put the currency sign and digits in one `Text` on hero and display roles.
  - Hard-code any colour that is not an `MB` token (the hex values in DESIGN.md 6.3 to 6.4 that have no token, such as `#FFF0CD @8%`, are written as `Color(hex:opacity:)` inside these component files, which is allowed in `Design/`).
- Bugs to fix in passing:
  - `Design/ButtonSystem.swift:89`: `ProgressView` in loading buttons. The new styles use dots; 1-M forwards the old styles.
  - `Design/NewLook.swift:224-232`: `RedBubble` set at 11.5/10 pt in `Color.white`. `MBBadge` replaces it; 1-M forwards it.
  - The map's three pictures of gold (`Features/Store/StoreFx.swift:75`, `Features/Store/StoreParts.swift:43`, `Features/Profile/HomeProfileControls.swift:42`): `MBCoin` is the one picture, swapped in by 1-N.
- Proof: shots `M04-components-buttons` and `M05-components-chips` (1-O) show every style in every state (rest, pressed, disabled, loading, selected). Filmstrip `testF11_PrimaryPress` (1-O) shows the sheen crossing in about 450 ms. On TestFlight the owner feels `pressMain` on a primary button and `tick` on a chip.
- Size: L

---

### 1-I. Charts and gauges

- Goal: the net worth line glows like lit metal, sparklines and rings draw on, and every chart is read aloud as one sentence.
- Files:
  - Create: `native/App/Ledger/Design/Charts/MBGlowChart.swift`, `native/App/Ledger/Design/Charts/MBSparkline.swift`, `native/App/Ledger/Design/Charts/MBRingGauge.swift`, `native/App/Ledger/Design/Charts/MBBarSlots.swift`
  - Change: none
  - Delete: none
- Build:
  1. `MBGlowChart(points:range:labels:spoken:)`: anatomy, states, motion and accessibility from DESIGN.md 6.5.
     - `points: [Double]`, `range: String` (shown nowhere; it is the identity of the cross-fade), `labels: [String]` (x-axis), `spoken: String` (the value text of the accessibility element).
     - One `Canvas` draws the grid, area, line, glow strokes and rings. The glow is drawn with `context.drawLayer { $0.addFilter(.blur(radius: 8)) ... }`, so it is redrawn only when `points` changes.
     - The monotone cubic: write NEW `static func monotonePath(_ pts: [CGPoint]) -> Path` (Fritsch–Carlson tangents) inside the file. `MBSparkline` uses it too.
     - The end dot and halo are a separate small `ZStack` positioned with `.position`. The halo pulse is stage 2's `endDotPulse`.
     - Draw-on: a `@State var drawn: CGFloat = 0` mask over the plot, from 0 to 1 width with `MBMotion.draw` on the first `onAppear`.
     - Fewer than 2 points: the empty state of 6.5.
     - Conformance `AXChartDescriptorRepresentable` with one `AXDataSeriesDescriptor` named "Net worth".
  2. `MBSparkline(points:tone:)` with `enum Tone { case brass, gain, loss }`: anatomy 6.5.
     - Move `SeriesStep` and `SeriesShape` from `Design/LiveSparkline.swift` into this file by copying them under the NEW names `MBSeriesStep` and `MBSeriesShape`. The originals stay until stage 10 deletes `LiveSparkline.swift`.
     - Draw-on 0.6 s on first appearance with `MBMotion.draw`.
  3. `MBRingGauge(value:label:tone:size:style:)`: anatomy 6.5.
     - `enum Style { case plain, segments(Int), thinning }`.
     - `tone: MBRingGauge.Tone` with the cases `brass, gain, caution, loss`.
     - `size` is one of 28, 44, 64 or 96.
     - `label` is required.
     - The fill settles on `MBMotion.gauge` on first appearance (from 0) and on change.
  4. `MBBarSlots(values:labels:currentIndex:spoken:)` and `MBTermCapsules(total:done:)`: anatomy 6.5. The fills grow 35 ms apart (`MBMotion.stagger`) on `MBMotion.gauge`.
- Beats:

  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 to 600 | `MBGlowChart` line and area reveal left to right (`draw`) | none | none |
  | 0 to 600 | `MBSparkline` draws on | none | none |
  | 0 to about 900 | `MBRingGauge` fill settles from 0 (`gauge` spring 0.60 / 0.90) | none | none |
  | 0, 35, 70 … | Each `MBBarSlots` fill grows, 35 ms apart | none | none |

- Reduce Motion: the lines fade in over 0.15 s with no reveal. Gauges and bars take their final value with a 0.15 s cross-fade of the number.
- Do not:
  - Use Swift Charts (the build notes mention it; DESIGN.md 6.5 uses `Canvas`).
  - Animate the blur or the gradient stops.
  - Use `GeometryReader` (read sizes with `onGeometryChange` or `Canvas`'s own size).
  - Compute points from the engine in these views (callers pass arrays).
- Bugs to fix in passing:
  - `Design/Components.swift:109-139` (`Sparkline`, 1.5 pt with a 10% area) and `Design/SystemKit.swift:315` (`ChartPalette`): the stock-ticker look. These are replaced when screens move to `MBSparkline` and `MBGlowChart` (stages 4, 7 and 8).
- Proof: shot `M09-components-charts` (1-O) shows a 30-point `MBGlowChart`, a 1-point chart in its empty state, the three sparkline tones, all four gauge sizes and three styles, `MBBarSlots` with today at index 1, and `MBTermCapsules(total: 12, done: 1)`. Filmstrip `testF12_ChartDraw` shows the draw-on spanning about 600 ms.
- Size: M

---

### 1-J. Screen, tabs and controls

- Goal: one header, one tab bar, one segmented switch, one set of controls and one set of empty, loading and locked cards exist, all dark with brass, and no stock iOS control or spinner shows through.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBScreen.swift`, `native/App/Ledger/Design/Components/MBTabBar.swift`, `native/App/Ledger/Design/Components/MBSegmented.swift`, `native/App/Ledger/Design/Components/MBHoldButton.swift`, `native/App/Ledger/Design/Components/MBControls.swift`, `native/App/Ledger/Design/Components/MBStates.swift`
  - Change: none
  - Delete: none
- Build:
  1. `MBScreen.swift`:
     - `extension View { func mbScreen(title: String, subtitle: String = "", accent: MBAccent = .brass, showsBack: Bool = true, isTabRoot: Bool = false, trailing: ... ) -> some View }` (generic `@ViewBuilder` trailing, with an overload without it).
     - Body, in order:
       - `.background(MBGround(accent: accent == .brass ? nil : accent))`
       - `.environment(\.mbAccent, accent)`
       - `.toolbar(.hidden, for: .navigationBar)` and `.navigationBarBackButtonHidden(true)`
       - `.swipeBackEnabled()` (the existing modifier, `Design/Motion.swift:148`)
       - `.safeAreaInset(edge: .top, spacing: 0) { MBHeader(...) }`
       - `.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: isTabRoot ? MB.Space.tabBarClearance : 0) }`
     - The back action reads `\.dismiss`.
     - `struct MBHeader: View` (NEW): recipe DESIGN.md 5.2.
       - The hairline: `MBHeader` takes `scrolled: Bool`. `MBScroll` writes it through NEW preference key `MBScrolledKey`, set from `onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 }`.
       - The Home variant `MBHeader(home:)` takes NEW `struct MBHomeHeaderInfo: Equatable { name: String; level: Int; levelProgress: Double; date: String; gold: Int; look: AvatarLook }`. The avatar is drawn as `AvatarHead(look:size: 46)` inside the level ring. The plus button is `MBRoundButton(icon: .plus, label: "Get gold", size: 30, lit: true)`. Its action is passed in.
     - `struct MBScroll<Content: View>: View` (NEW): DESIGN.md 6.1 (the `LazyVStack`, spacing `MB.Space.gutter`, side padding `MB.Space.page`, top `MB.Space.m`, max width 560, hidden indicators).
     - States: `mbScreen` has NEW `loading: Bool = false` and `error: (() -> Void)? = nil` parameters. When loading, the content is replaced by three `MBSkeletonCard(kind: .half)` in an `MBScroll` (step 6). When `error` is set, the content is replaced by `MBEmptyState.error(retry: error)` centred in the space below the header.
  2. `MBTabBar.swift`: `struct MBTabBar: View` (NEW), `init(items: [Item], selection: Binding<String>, onReselect: @escaping (String) -> Void = { _ in }, onLongPress: @escaping (String) -> Void = { _ in })`. NEW `struct Item: Identifiable, Equatable { id, title: String; icon: MBIcon?; glyph: String; badge: Int; changeable: Bool; locked: Bool }`, where `glyph` is the fallback path when `icon` is nil.
     - Anatomy, selected item, badge, states and accessibility: DESIGN.md 6.1.
     - One selected capsule with `matchedGeometryEffect(id: "tabPill", in: ns)`. The change of `selection` is wrapped in `withAnimation(MBMotion.pill)`.
     - Keep the behaviour of `PillTabBar` (`Design/NewLook.swift:709-779`): the long-press gesture for `changeable` items, `onReselect`, the accessibility identifier `"tab-\(item.title)"`, the custom action "Change destination", and `.coachAnchor(item.id == AppTab.custom.rawValue ? CoachStop.customTab : CoachStop.tabItem(item.id))` (stage 6 replaces the coach anchors).
     - Feedback: haptic `select` and sound `select` on a player tap of an unselected item; haptic `tick` on reselect; `refuse` with sound `refuse` on a locked item.
     - Height constant `static let height: CGFloat = 62`.
  3. `MBSegmented.swift`: `MBSegmented<T: Hashable>(selection:items:style:accessibilityLabel:)` with `items: [(value: T, title: String)]` and `enum Style { case range, tabs }`. Anatomy, sizes, states and feedback: DESIGN.md 6.1. The thumb uses `matchedGeometryEffect` on `MBMotion.pill`. With more than 5 items, it uses a horizontal `ScrollView` with `scrollPosition(id:)` centring the selected item.
  4. `MBHoldButton.swift`: `MBHoldButton(title:doneTitle:tone:duration:action:)` with `enum Tone { case gold, danger }` and `duration: Double = 1.1`. Anatomy, timing, states and accessibility: DESIGN.md 6.3.
     - Drive the fill with a `@State var progress: Double` animated `.linear(duration: remaining)` to 1 on press.
     - Use a `LongPressGesture(minimumDuration: duration)` with `.onChanged` (start) and `.onEnded` (land), plus a `DragGesture(minimumDistance: 0).onEnded` that cancels when progress is below 1.
     - Start: `MBHaptics.startHold(duration:)` and `MBSound.play(.holdRise)`.
     - Land: `MBSound.stop(.holdRise)`, `MBHaptics.stopHold(landed: true)`, `MBSound.play(.stamp)`, the scale 0.96 to 1.0 on `MBMotion.reward`, the label becomes `doneTitle`, then `action()`.
     - Cancel: `MBSound.stop(.holdRise)`, `MBHaptics.stopHold(landed: false)`, and progress drains in 0.2 s `easeOut`.
     - VoiceOver: when `UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning`, the element is a plain button whose activation shows `.alert(title, isPresented:)` with "Confirm" and "Cancel". This is the one allowed system alert until stage 5 builds `mbConfirm`; replace it there.
  5. `MBControls.swift`: `MBSlider(value:range:step:marks:)`, `MBSwitch(isOn:label:)`, `MBStepper(value:range:label:)` and `MBField(text:prefix:suffix:message:isAmount:)`. Anatomy, states, feedback and traits: the table in DESIGN.md 6.13.
     - Slider steps are rate-limited to 20 per second for the `step` haptic.
     - The stepper repeats after 0.4 s, every 80 ms, using a `Task` loop that stops on release. This is the one allowed timer, because it changes a value and does not animate one.
     - The field shake is the `shake` keyframes (DESIGN.md 7.2), written inline with `keyframeAnimator`.
  6. `MBStates.swift`:
     - `MBEmptyState(drawing:text:actionTitle:action:kind:)`. `drawing` is an `MBIcon` drawn case, shown 80 x 80 centred in a 120 x 80 frame. `kind` has the cases `normal` and `error`; `.error` draws in `MB.loss` @70% and the action title is "Try again".
     - The three shared drawings are NEW static constructors: `MBEmptyState.nothingYet(text:actionTitle:action:)` (`MBIcon.emptyTray`), `.nothingFound(text:actionTitle:action:)` (`MBIcon.emptySearch`) and `.error(retry:)` (`MBIcon.brokenLink`, text "Something went wrong.").
     - The drawing draws on over 0.6 s with `trim` on `MBMotion.draw` on first appearance.
     - `MBSkeletonCard(kind:)` takes NEW `enum MBSkeletonKind { case hero, half, wide, strip, row }` with heights 238, 140, 168, 64 and 52. `MBGridItem.Kind` arrives in stage 4, which maps it onto this enum. The shimmer is a `LinearGradient` band (clear, #FFFFFF @6%, clear, 40% of the width) moved left to right with a 1.4 s linear `repeatForever`. When `\.mbMotion` reports Reduce Motion or Low Power, the blocks pulse opacity 0.6 to 1.0 over 1.4 s instead.
     - `MBLockedCard(title:requirement:progress:progressText:content:)`: DESIGN.md 6.12, with `MBRingGauge(size: 28)` from 1-I for progress. A tap plays `MBHaptics.play(.refuse)` and `MBSound.play(.refuse)` and runs the `shake` keyframes.
     - Accessibility of all three: DESIGN.md 6.12.
- Beats:

  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | Tap an unselected tab: pill glides to it (`pill` spring 0.38 / 0.92) | `select` | `select` |
  | 0 | Hold begins: fill and ring start, linear | `holdClimb` (scaled to `duration`) | `holdRise` |
  | 300, 520, 700, 840, 950, 1,030 | Ticks inside `holdClimb` at 1.1 s | (in pattern) | (in sound) |
  | 1,100 | Hold lands: scale 0.96 to 1.0 on `reward`, label becomes `doneTitle` | `holdLand` | `stamp` |
  | release early | Fill drains in 200 ms | `holdCancel` | `holdRise` fades out in 40 ms |
  | 0 | Switch flipped: knob slides (`pill`) | `select` | `select` |
  | 0 to 600 | Empty-state drawing draws on (`draw`) | none | none |
  | every 1,400 | Skeleton shimmer band crosses left to right | none | none |
  | 0 to 300 | Locked card tap: shake 6 pt twice | `refuse` | `refuse` |

- Reduce Motion: the tab pill and segmented thumb jump with a 0.15 s cross-fade. The hold fill still advances (it is feedback). The switch knob cross-fades. The empty-state drawing fades in over 0.15 s; the skeleton pulses opacity instead of shimmering; the locked shake becomes an opacity blink 1, 0.5, 1 over 0.3 s (the `shake` RM of 7.2).
- Do not:
  - Use `Toggle`, `Picker`, `Menu`, `Stepper`, `Slider`, `TextField` styling from the system (`TextField` inside `MBField` with `.textFieldStyle(.plain)` is allowed), or `ProgressView`.
  - Use `.ultraThinMaterial` in `MBHeader`.
  - Delete `PillTabBar` or `TabPager` (1-M forwards `PillTabBar`; stage 2 replaces `TabPager`).
  - Change `RootView.swift`.
  - Make a hold that fires on touch-down.
  - Use `redacted(reason:)` or `ProgressView` for loading.
- Bugs to fix in passing:
  - `Design/NewLook.swift:731`: tab labels hard-coded `.system(size: 11)`. `MBTabBar` uses the `micro` role.
  - `Design/NewLook.swift:414-415`: the live-blur header. `MBHeader` has none; 1-M forwards the old header.
- Proof: shots `M06-components-header`, `M07-components-controls` and `M10-components-states` (1-O) show the header (plain and Home variants), the tab bar with a badge and a locked item, both segmented styles, every control in every state, the three shared empty states, the five skeleton kinds and a locked card at "Level 9 of 12". Filmstrip `testF10_Segmented` shows the thumb gliding. Filmstrip `testF13_Hold` (`press(forDuration: 1.3)`) shows the fill reaching the end at about 1,100 ms and the label changing.
- Size: L

---

### 1-K. People, rows and pictures

- Goal: people, crests, rows, app icons and picture bands share one look, and trade icons of six styles read as one set of medallions.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBRow.swift`, `native/App/Ledger/Design/Components/MBPortrait.swift`, `native/App/Ledger/Design/Components/MBCrestWell.swift`, `native/App/Ledger/Design/Components/MBAppIcon.swift`, `native/App/Ledger/Design/Surfaces/MBPictureBand.swift`
  - Change: none
  - Delete: none
- Build:
  1. `MBRow(title:subtitle:leading:trailing:chevron:isNew:)`: anatomy, states and accessibility from DESIGN.md 6.2.
     - `leading` and `trailing` are generic `@ViewBuilder` slots.
     - The trailing figure is passed by the caller as `MBMoney(role: .rowFigure)` (stage 2 lets callers pass `MBRollingFigure`).
     - Separator: `MBHairline` inset to the title's leading edge, drawn by NEW `MBRowStack` (a `VStack(spacing: 0)` helper that inserts separators between children through `Group(subviews:)` on iOS 18).
  2. `MBPortrait` (anatomy, sizes, states and accessibility from DESIGN.md 6.7) has two initialisers:
     - `init(face: String, mood: Double?, size: Size, label: String)` draws `MBArt(.face(face))`.
     - NEW `init(look: AvatarLook, mood: Double?, size: Size, label: String)` draws `AvatarHead(look:size:)` until 3-F flattens heads.
     - `enum Size { case xs, s, m, l, hero }` with the diameters 28, 36, 56, 96 and 160.
     - `state: State` with the cases `rest`, `leaving` and `new`, plus `count: Int?`.
     - The `.new` ring flash is one 0.6 s opacity animation on `MBMotion.enter`.
  3. `MBCrestWell(art:size:label:)`, with `size` 44 or 78: anatomy DESIGN.md 6.7.
     - The crest image is `MBArt` inset 13%.
     - When `art` is `.file(n)` with `n` starting `trade.`, apply `.saturation(0.85)` and the warm grade of 5.7 (`colorMultiply(Color(hex: 0xFFF1DC))`).
     - NEW `static let photoTrades: Set<String>`, holding these 19 file stems, which are square photos (measured: over 60% of their pixels are opaque, and the background is a photo, not white): `trade.acctfirm`, `trade.airline`, `trade.cafe`, `trade.carclean`, `trade.casino`, `trade.dental`, `trade.fund`, `trade.gamestudio`, `trade.kiosk`, `trade.law`, `trade.nightclub`, `trade.oilgas`, `trade.pets`, `trade.power`, `trade.resrent`, `trade.startup`, `trade.taxi`, `trade.webdev`, `trade.wh3pl`. These are drawn `scaledToFill`, clipped to the inner circle with an inset of 6% instead of 13%, so they read as medallions.
  4. `MBAppIcon(app:size:badge:dot:locked:)`: anatomy, states and accessibility from DESIGN.md 12.4.
     - The glyph per app comes from the list in 12.4, through NEW `extension PhoneApp { var mbIcon: MBIcon }`.
     - "Accent lightened 20%" is computed once: NEW `extension MBAccent { var glyph: Color }`, mixing `color` 80% with #FFFFFF 20% through `Color.Resolved`.
  5. `MBPictureBand(art:kind:status:height:)` with `status: (text: String, state: MBStatusPill.State)?`: recipe DESIGN.md 5.7, steps 2 to 5. The callers supply the height (66, 84 or 0.42 x width).
- Beats:

  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 to 600 | New portrait: ring flashes `MB.brassHi` once | none | none |

- Reduce Motion: the new-portrait ring flash stays (it is a colour flash, DESIGN.md 7.9).
- Do not:
  - Key or repaint trade icons in code.
  - Use `ThumbnailView` or `ItemArt` inside these components (only `MBArt`).
  - Give rows a shadow or a `GeometryReader`.
  - Show a chevron on rows that do not push.
- Bugs to fix in passing:
  - `Design/NewLook.swift:247-263`: `IconCircle` draws no circle. `MBRow`'s leading icon sits in a real `mbWell` circle.
  - `Design/NewLook.swift:265-307`: the phone icon art branch is unreachable. `MBAppIcon` draws one family, and stage 8 wires it.
  - Map items "Trade icons mix styles in one list" and "Six clashing art styles": the crest well with the warm grade, and the photo-trade crop, unify them on screen without repainting.
- Proof: shot `M08-components-people` (1-O) shows `MBPortrait` at all five sizes and three moods, `MBCrestWell` 44 and 78 with a heraldic trade (`trade.bank`), a photo trade (`trade.airline`) and a repaired rival logo (`logos/l001`), all 20 `MBAppIcon`s, two `MBPictureBand`s and three `MBRow`s.
- Size: M

---

### 1-L. Old names forward: tokens, type and glass

- Goal: every existing screen takes the Midnight Brass colours, Plus Jakarta Sans and lit chrome at once, without its layout code changing.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Design/Theme.swift`, `native/App/Ledger/Design/OutsidePalettes.swift`, `native/App/Ledger/Design/Glass.swift`, `native/App/Ledger/Features/Home/HomeInsights.swift`, `native/App/Ledger/Assets.xcassets/AccentColor.colorset/Contents.json`, `native/App/Ledger/Assets.xcassets/LaunchBackground.colorset/Contents.json`
  - Delete: none
- Build:
  1. `Theme.swift`, colours: each `static let` becomes the new token named in DESIGN.md 2.10. The aliases stay as they are (they point at the primaries). Exactly:
     - `page = MB.ground`; `pageLift = MB.ground`
     - `surface = MB.cardTop`; `surfaceRaised = MB.chromeTop`
     - `inset = MB.well`
     - `line = MB.hair`; `lineStrong = MB.hairStrong`
     - `ink = MB.ink`; `inkSoft = MB.inkSoft`; `inkFaint = MB.inkFaint`
     - `accent = MB.brass`; `accentInk = MB.brassInk`; `accentWash = MB.selectedTop`
     - `gain = MB.gain`; `loss = MB.loss`; `warn = MB.caution`; `alert = MB.loss`
     - `focus = MB.brassHi`; `scrim = MB.scrim`; `slateBlue = MB.info`; `roseGold = MB.brass`
     - `goldDeep = MB.lit4`; `goldLight = MB.brassPale`
     - `goldGradient = MB.litBrass`; `background = LinearGradient(colors: [MB.ground, MB.ground], startPoint: .top, endPoint: .bottom)`
     - Add the comment `/// Old colour names, each forwarded to its Midnight Brass token until its call sites move to MB.`
  2. `Theme.Space`: `page` and `margin` become `MB.Space.page` (16). The others equal `MB.Space` already: write them as `MB.Space.xxs` and so on.
  3. `Theme.Radius`:
     - `small`, `s`, `m` and `table` become `MB.Radius.thumb` (11).
     - `medium`, `l`, `row` and `appIcon` become `MB.Radius.control` (14).
     - `large` and `hero` become `MB.Radius.well` (20).
     - `card` becomes `MB.Radius.card` (26).
  4. `Theme.Icon`: `small = MB.Icon.s`, `medium = MB.Icon.m`, `large = MB.Icon.l`, `stroke = MB.Stroke.icon`.
  5. `Theme.windowInsets` returns `MB.windowInsets`.
  6. `TextStep` maps to a role through NEW `var role: MBTextRole`: `display` → `.heroFigure`, `title` → `.screenTitle`, `figure` → `.cardFigure`, `headline` → `.name`, `body` → `.body`, `caption` → `.caption`, `label` → `.caption`.
     - `size` returns `role.size`.
     - `weight` keeps its `Font.Weight` type and returns the role weight: 300 → `.light`, 400 → `.regular`, 500 → `.medium`, 600 → `.semibold`, 700 → `.bold`, 800 → `.heavy`.
     - `design` returns `.default`.
     - `tracking` returns `role.tracking * role.size`.
     - `ink(_:)`: `.label` returns `p.inkSoft` (sentence case, not gold; DESIGN.md 2.10).
     - `font(size:numeric:weight:)` returns `MBFont.custom(size: max(11, s), weight: <w mapped to a number: .ultraLight/.thin/.light 300, .regular 400, .medium 500, .semibold 600, .bold 700, .heavy/.black 800>, figure: numeric || isNumeric, relativeTo: uiTextStyle, type: .large)`. `TextStepStyle` passes its `typeSize` through: change the call at `Theme.swift:224` to `MBFont.custom(..., type: typeSize)` with the size from `TextStepSizes.size`.
  7. `TextStepStyle.body` (line 226): `.textCase(nil)` for every step, so labels become sentence case (DESIGN.md 1.2 rule 4).
  8. `Font` helpers (`Theme.swift:266-274`):
     - `figure(size, weight)` → `MBFont.custom(size:weight:figure: true, relativeTo: .body, type: .large)`
     - `hero(size)` → `MBFont.custom(size: size, weight: 300, figure: true, relativeTo: .largeTitle, type: .large)`
     - `serifTitle(size)` → weight 600, `figure: false`, `.title3`
     - `heading` → `MBFont.custom(size: 14, weight: 700, figure: false, relativeTo: .subheadline, type: .large)`
     - `label` → size 12, weight 500, `.caption1`
     - `bodyText` → size 15, weight 400, `.body`
     - `caps` → size 11, weight 600, `.caption2`
     - These are `static var` (computed), because `MBFont` is main-actor; mark the extension `@MainActor`.
  9. `Hairline` (`Theme.swift:289-292`): height `MB.Stroke.hair` (1). The colour stays `palette.hairline`.
  10. `OutsidePalettes.swift`, `.game` (lines 41-46): `ground2` becomes `MB.groundDeep`, `card` becomes `MB.cardTop`, `cardDeep` becomes `MB.cardBottom`, and `accent2` becomes `MB.brassHi`. The rest already reads `Theme`. Leave every light palette and the World palettes untouched (stage 8 deletes them).
  11. `Glass.swift`, `LiquidGlass.body`: the background becomes `shape.fill(tint.map { AnyShapeStyle($0.opacity(fill)) } ?? AnyShapeStyle(LinearGradient(colors: [MB.chromeTop, MB.chromeBottom], startPoint: .top, endPoint: .bottom)))`, and the overlay becomes `shape.strokeBorder(reduceTransparency ? AnyShapeStyle(MB.hairStrong) : AnyShapeStyle(MB.cardEdge), lineWidth: MB.Stroke.hair)`. The default `cornerRadius` of `liquidGlass` stays `Theme.Radius.m` (now 11).
  12. `HomeInsights.swift`: delete line 10 (`@AppStorage(CosmeticKeys.theme) ...`) and line 16 (`let accent: Color = Cosmetics.resolvedTheme(themeID, pro: pro).accent`), and insert `let accent: Color = MB.brassHi` where line 16 was. The engine JSON `badges_themes.json` is not touched (DESIGN.md 2.11, last paragraph).
  13. `AccentColor.colorset/Contents.json`: components red `0.839`, green `0.722`, blue `0.537` (#D6B889). `LaunchBackground.colorset/Contents.json`: red `0.043`, green `0.039`, blue `0.035` (#0B0A09).
- Beats: none.
- Reduce Motion: not applicable.
- Do not:
  - Rename or delete any `Theme`, `TextStep` or `Font` helper (call sites must keep compiling).
  - Change `Color.inPalette`.
  - Change light palettes.
  - Add `Font.system` anywhere.
  - Touch `Components.swift`, `NewLook.swift` or `ButtonSystem.swift` (1-M).
  - Edit `CosmeticKeys` or the engine.
- Bugs to fix in passing:
  - `Design/Theme.swift:27-52`: two vocabularies (gold and ivory against accent and ink). All forward to one token set, and stage 10 deletes the aliases.
  - `Design/Theme.swift:59-63`: the radius naming trap.
  - `Design/Theme.swift:226`: uppercase tracked gold labels (map finding "Labels").
  - `Features/Home/HomeInsights.swift:10-16`: the cosmetic theme read, with no picker.
  - `Assets.xcassets/AccentColor`: #E6CF9A becomes #D6B889.
- Proof:
  - The stage's `which=screens` run (after wave 6, sets A to H) shows Home, a company page, Reports, Inbox and Phone in Plus Jakarta Sans and the new colours, with no label in uppercase gold capitals.
  - `N02-home-ax` (1-O, Accessibility L) shows no clipped text on Home: every line wraps or scales down to 70%. Any screen that clips is listed in the wave report for the stage that rebuilds it.
- Size: M

---

### 1-M. Old names forward: chrome, cards, buttons, ground

- Goal: the lake photo, the frosted header, the flat tab bar, the slab buttons and the flat translucent cards are gone from every screen at once.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Design/Components.swift`, `native/App/Ledger/Design/NewLook.swift`, `native/App/Ledger/Design/ButtonSystem.swift`
  - Delete: `native/App/Ledger/Assets.xcassets/HomeBackdrop.imageset` (folder)
- Build:
  1. `Components.swift`, `Card.body`, outer branch (lines 30-51): when `palette == .game && fill == nil && stroke == nil`, draw `content().environment(\.insideCard, true).frame(maxWidth: .infinity, alignment: .leading).mbCard(radius: radius, lift: .card)`. `mbCard` pads by `MB.Space.l`, which replaces `padding`. Otherwise keep the existing code (light palettes and custom fills). The `insideCard` and `insidePopup` branches stay unchanged.
  2. `LedgerBackdrop.body` (lines 189-200): when `palette == .game`, draw `MBGround()`. Otherwise draw `palette.ground`. Delete `private var photo` (lines 202-220).
  3. `LedgerBackground` (lines 241-256):
     - Remove `ScreenBackdropFill` from the `ZStack`, because `MBGround` draws the company picture (layer 5) from `\.screenBackdropID`.
     - Make the modifier idempotent: NEW `private struct BackdropDrawnKey: EnvironmentKey { static let defaultValue = false }` with `var backdropDrawn: Bool`. When it is already true, `LedgerBackground` applies only `.ledgerScreen()`, `.foregroundStyle` and the colour scheme, and draws no backdrop. Otherwise it draws the backdrop and sets `\.backdropDrawn` true for `content`.
  4. `TopStrip` (lines 293-302), `.game`: `LinearGradient(colors: [MB.ground, MB.ground.opacity(0)], startPoint: .top, endPoint: .bottom)`.
  5. `NewLook.swift`, `GlyphView.body`: when `MBIcon(legacyGlyph: glyph)` is non-nil, draw `MBIconView(icon, size: size, color: ink)`. Otherwise stroke the path as today, but with `lineCap: .round` and `lineWidth: size / 24 * MB.Stroke.icon`.
  6. `RedBubble.body`: when `count > 0`, draw `MBBadge(count: count)`, scaled 0.8 for `size == .small`. Delete its own text, bounce and `Task.sleep`.
  7. `RoundBackButton.body`: `MBRoundButton(icon: .back, label: label, size: 30) { action() }`. Delete the `Haptics.tap()` call, because the round button plays `tick`.
  8. `AppScreen.body`, header background (lines 409-420):
     - The `palette == .game` branch becomes one line: `LinearGradient(stops: [.init(color: MB.ground, location: 0), .init(color: MB.ground, location: 0.75), .init(color: MB.ground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom).padding(.bottom, -16).ignoresSafeArea(edges: [.top, .horizontal])`.
     - Delete the `.ultraThinMaterial` line and the comment above it.
     - The `pageFill` branch and the light-palette branch stay.
  9. `PillTabBar.body`: `MBTabBar(items: items.map { MBTabBar.Item(id: $0.id, title: $0.title, icon: $0.locked ? .lock : MBIcon(legacyGlyph: $0.glyph), glyph: $0.glyph, badge: $0.badge, changeable: $0.changeable, locked: $0.locked) }, selection: $selection, onReselect: onReselect, onLongPress: onLongPress).padding(.horizontal, MB.Space.l).padding(.bottom, MB.Space.s)`.
     - `PillTabBar.height` becomes `MBTabBar.height + 8`.
     - Delete `selectedPill`, `flash`, `longPressed` and `flashing`, because `MBTabBar` holds the long press.
     - `PillTabItem.accent` stays in the struct and is ignored (tabs are brass; DESIGN.md 2.10 `AppTab.accent`).
  10. `ButtonSystem.swift`, `LedgerButtonBody` (restyled in place; its API, loading and success counter are kept):
      - Shape: `Capsule()`.
      - Primary fill: `MB.litBrass` when `tint == nil` and enabled; `tint` when set; `MB.well` when disabled.
      - Primary text: `MB.brassInk`, or `MB.lossInk` when `destructive`.
      - Secondary: fill `LinearGradient([MB.pillTop, MB.pillBottom])` and edge `MB.brassEdge`. The edge is `MB.loss.opacity(0.6)` when `destructive`, and `MB.hair` when disabled or `passive`.
      - Tertiary: text `MB.brass` and no fill.
      - Text: `.mbText(compact ? .buttonS : .button, color: textColor)` replaces `.textStyle(step, ...)`.
      - Heights: 36 (compact) and 48 (regular).
      - The pressed overlay is `Color.white.opacity(0.06)`.
      - Press scale: 0.97 on `MBMotion.pressDown`, and back on `MBMotion.release`.
      - Loading: the three-dot view from 1-H (expose it as NEW `struct MBLoadingDots: View` in `MBButtons.swift`) replaces `ProgressView`.
      - Success flash: on light palettes, `P.accent` instead of `Theme.goldDeep`.
      - Delete the empty `extension View {}` (lines 24-25).
  11. Delete the folder `native/App/Ledger/Assets.xcassets/HomeBackdrop.imageset`. Before deleting, `grep -rn '"HomeBackdrop"' native/App` must list only `Components.swift`, and that line is removed in step 2.
  12. Migration table. Put it in a comment block at the top of `Components.swift`, three lines, saying that the old names forward to `MB` until stage 10's sweep. The full table belongs here, in this specification, not in code:

      | Old name (file) | Forwards to | Deleted when |
      |---|---|---|
      | `Theme` colours, `Space`, `Radius`, `Icon`, `TextStep`, `Font.hero` and the other helpers (`Theme.swift`) | `MB`, `MBFont` (1-L) | stage 10, after the last screen is rebuilt (stage 9) |
      | `OutsidePalette.game` (`OutsidePalettes.swift`) | `MB` tokens (1-L) | stage 8 deletes `OutsidePalette` (DESIGN.md 2.11) |
      | `LiquidGlass`, `glassSurface`, `glassCapsule` (`Glass.swift`, `Components.swift`) | chrome gradient and `MB.cardEdge` (1-L) | stage 10 |
      | `Card` (`Components.swift`) | `mbCard` (1-M) | stage 10 |
      | `LedgerBackdrop`, `LedgerBackground` (`Components.swift`) | `MBGround` (1-M) | stage 10, when `mbScreen` has replaced every `appScreen` |
      | `GlyphView`, `LedgerGlyph`, `IconCircle` (`NewLook.swift`, `SystemKit.swift`) | `MBIconView` (1-M) | stage 10 |
      | `RedBubble` (`NewLook.swift`) | `MBBadge` (1-M) | stage 10 |
      | `RoundBackButton`, `AppScreen` header (`NewLook.swift`) | `MBRoundButton`, `MBHeader` recipe (1-M) | stage 10 |
      | `PillTabBar` (`NewLook.swift`) | `MBTabBar` (1-M) | stage 2, when `MBTabHost` calls `MBTabBar` directly |
      | `PrimaryButtonStyle`, `SecondaryButtonStyle`, `TertiaryButtonStyle` and the 8 aliases (`ButtonSystem.swift`, `Components.swift`) | capsule recipe of `MBPrimaryButtonStyle` and `MBSecondaryButtonStyle` (1-M) | stage 10 |
      | `Haptics` (`Haptics.swift`) | `MBHaptics` (1-F) | stage 10, after stages 2 to 9 move their call sites |
      | `SoundCues`, `SoundCue` (`SoundCues.swift`) | `MBSound` (1-G) | stage 10 |
      | `StoreColors`, `BoxRarity.storeTint`, `BoxRarity.tint`, `StoreCoin` (`Features/Store/`) | `MBRarity`, `MB.litBrass`, `MBCoin` (1-N) | stage 9 |

- Beats:

  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | Tap a tab (old call site now on `MBTabBar`): pill glides | `select` | `select` |
  | 0 | Back button released | `tick` | `tap` |
  | 0 | Old primary button released: scale back from 0.97 | none from the style (the old call sites keep their own `Haptics` calls) | none |

- Reduce Motion: the tab pill cross-fades. Button press scale stays.
- Do not:
  - Change any file in `Features/`.
  - Change `RootView.swift` or `TabPager.swift`.
  - Add a haptic or sound to `LedgerButtonBody` (old call sites already play one, and the shim would double it).
  - Delete the type `ScreenBackdropFill` (after step 3 it has no caller; stage 10 deletes `ScreenBackdrop.swift`), or touch `HeaderBackdropFill` (`Features/Store/CabinetView.swift:303`, still used by `NewLook.swift:419` and `CompanyRouteDestinations.swift:218`).
  - Remove `appScreen`.
  - Use a material anywhere.
- Bugs to fix in passing:
  - `Design/NewLook.swift:414`: live blur on 89 headers.
  - `Design/Components.swift:185-221`: the 268 x 479 blurred lake photo behind every screen.
  - `Features/Inbox/InboxView.swift:124-125` and `Features/Phone/NewsView.swift:284-285` (17 sites): the double backdrop, fixed by the idempotent `LedgerBackground`.
  - `Design/ButtonSystem.swift:24-25`: an empty extension.
  - `Design/ButtonSystem.swift:56,63`: `goldDeep` flash on light palettes.
  - `Design/NewLook.swift:731`: the 11 pt system tab label.
  - `Design/NewLook.swift:224`: badge fonts below 11 pt.
- Proof:
  - The stage's `which=screens` run (after wave 6, sets A to L).
  - Each game screen shows `MBGround`: warm black, two glows, specks, no blue-grey band.
  - Headers are opaque, not frosted. In shot `D` of the Bank or any long page, rows scrolled under the title are hidden.
  - The tab bar matches the bar in `board/shots/world-brass.png`: brass selected capsule and light icons.
  - Primary buttons are lit brass capsules.
  - Copy six representative shots (Home, a company overview, Phone, Store, Inbox, Reports) to `native/design/polish/proof/stage-1/shots/`.
- Size: L

---

### 1-N. One rarity, one gold, and the Store in the same world

- Goal: a rare item is the same blue on the shelf, in the burst and on its card; gold is one coin everywhere; and the Store keeps its energy but uses the game's corners, type and gold.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Store/StoreLook.swift`, `native/App/Ledger/Features/Store/StoreParts.swift`, `native/App/Ledger/Features/Store/StoreFx.swift`, `native/App/Ledger/Features/Store/LootReveal.swift`, `native/App/Ledger/Design/EmblemView.swift`, `native/App/Ledger/Features/Profile/HomeProfileControls.swift`
  - Delete: none
- Build:
  1. `StoreLook.swift`, `StoreColors`:
     - `purple` → `MBRarity.epic.vivid`; `violet` → `MBRarity.epic.vivid`; `blue` → `MBRarity.rare.vivid`; `cyan` → `MB.info`; `green` → `MB.gain`; `orange` → `MBRarity.legendary.vivid`; `red` → `MB.loss`; `pink` → `MBRarity.epic.color`.
     - `yellow` → `MB.brassHi`; `priceInk` → `MB.brassInk`; `night` → `MB.groundDeep`.
     - `corner` → `MB.Radius.card`.
     - Replace the comment on line 4 with `/// Store colours, drawn from the game's rarity and brass tokens.`
  2. `BoxRarity.storeTint` returns `MBRarity(self).vivid`.
  3. `StorePriceLabel`:
     - Background: `Capsule().fill(MB.litBrass)`.
     - Text: `.mbText(small ? .buttonS : .button, color: MB.brassInk)` in place of `.font(...heavy).foregroundStyle(StoreColors.priceInk)`.
     - `StoreCoin` becomes `MBCoin(size: small ? 15 : 20)`.
  4. Type in `StoreLook.swift`: every `.font(... .heavy)` or `.font(... .black)` with `.italic()` or `.uppercased()` becomes:
     - `.mbText(.cardTitle)` for tile titles, and the `.uppercased()` is removed;
     - `.mbText(.momentTitle)` for the `StoreHero` title (line 290; remove `.italic()` and `.uppercased()`);
     - `.mbText(.smallFigure, color: MB.brassHi)` for fact lines;
     - `.mbText(.pill)` for tags and timers ("ENDS IN" becomes "Ends in" in both branches of `StoreTimer`);
     - `.mbText(.micro)` for the `StoreTileBar` left text.
     - The two `.font(.system(size: 10/11, weight: .black))` tags (lines 254, 318) become `.mbText(.pill, color: MB.brassInk)` on `Capsule().fill(MB.litBrass)`.
     - `Rectangle()` tag and timer backgrounds become `Capsule()`.
  5. `StoreParts.swift`:
     - `BoxRarity.tint` (lines 4-13) returns `MBRarity(self).color`.
     - `GoldAmount` (line 43): `Circle().fill(Theme.gold).frame(width: 10, height: 10)` becomes `MBCoin(size: 16)`.
  6. `StoreFx.swift`, `StoreCoin.body`: `MBCoin(size: size)`. Delete the gradient and the two strokes. Keep the struct, because 14 call sites use it.
  7. `LootReveal.swift`, `LootGlow.init` (lines 220-231): keep the `strength`, `power` and `flashy` values per rarity. Replace the hex switch with:
     - `let c = MBRarity(r).vivid.resolve(in: EnvironmentValues())`
     - `color = MBRarity(r).vivid`
     - `red = Double(c.red)`; `green = Double(c.green)`; `blue = Double(c.blue)`
     - Delete `let hex: UInt32` and the three shifts.
  8. `EmblemView.swift`:
     - `frameLayer` (lines 286-301): `.common` strokes `MBRarity.common.color.opacity(0.75)`.
     - `.rare` strokes a `LinearGradient` of `MBRarity.rare.color` to `MBRarity.rare.color.opacity(0.55)`.
     - `.epic` and `.legendary` use the same rule with their own colour.
     - The inner second ring of `.epic` and `.legendary` uses `MBRarity.<case>.color.opacity(0.35)` and `.opacity(0.45)`.
     - `glowColor` (lines 245-247): `MBRarity.legendary.color.opacity(0.5)` and `MBRarity.epic.color.opacity(0.32)`.
     - Line 227: `Color(hex: 0xFFE9A0)` becomes `MB.brassSpark`.
  9. `HomeProfileControls.swift:42`: `Circle().fill(Theme.gold).frame(width: 10, height: 10)` becomes `MBCoin(size: 18)`.
- Beats: none (palette and type only; Store motion is stage 9).
- Reduce Motion: not applicable.
- Do not:
  - Change Store layout, flows, prices or `StoreFx` motion helpers (stage 9).
  - Change `ClipGrade` code (its tint comes from `LootGlow`).
  - Change the opening clips.
  - Use `MBRarity.vivid` outside `Features/Store` and the box opening.
  - Leave any `.italic()` in `StoreLook.swift`.
- Bugs to fix in passing:
  - `Features/Store/StoreLook.swift:17-18`: the 4 pt corners.
  - `Features/Store/StoreLook.swift:290`: italic capitals.
  - Three rarity palettes: `Features/Store/StoreParts.swift:4-13`, `Features/Store/StoreLook.swift:25-35` and `Features/Store/LootReveal.swift:223-226`, plus the frame colours in `Design/EmblemView.swift:286-301`.
  - Three pictures of gold: `Features/Store/StoreFx.swift:75`, `Features/Store/StoreParts.swift:43` and `Features/Profile/HomeProfileControls.swift:42`.
- Proof:
  - The stage's `which=screens` run: the Store shots (set C, `-showcase-gold`) show rounded 26 pt tiles, no italic capitals, and brass price capsules with the coin.
  - The Home shot shows the same coin in the gold chip.
  - The cabinet shot shows legendary frames in #FFA94D.
- Size: M

---

### 1-O. Gallery pages and proof shots

- Goal: the owner, and CI, can see every token, type role, surface, component and icon on one screen, feel every haptic, hear every sound and approve or reject each sound and painting.
- Files:
  - Create: `native/App/Ledger/Design/Gallery/MBGallery.swift`, `native/App/Ledger/Design/Gallery/MBSample.swift`, `native/App/LedgerUITests/ScreenShotsIdentity.swift`
  - Change: `native/App/Ledger/Features/Gallery/GalleryScreen.swift`, `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`, `native/App/LedgerUITests/ScreenShotsTests.swift`, `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`
  - Delete: none
- Build:
  1. `MBSample.swift`: `enum MBSample` (NEW) holds static fixtures with no engine:
     - `static let currency: Currency = Currency(country: (try! CountryBook.bundled()).countries.first { $0.currencyCode == "GBP" }!, rates: ExchangeRates())` (the same call as `MBTypeTests`; the gallery is debug and TestFlight only).
     - `chart`: 30 doubles from 16,280,000 rising to 16,307,103 in the shape of the mock-up.
     - `week`: `[1200, 3283, nil, nil, nil, nil, nil]`.
     - `faces`: `["c12", "m7"]`, the face keys used in the existing showcase (check two with `FaceSheet.image(_:)` not nil in a debug run; if either is nil, pick the first two keys from `Design/FaceSheet.swift`'s table).
     - `look`: `AvatarLook` default.
     - `trades`: `["trade.bank", "trade.airline", "trade.bakery"]`.
     - `logo`: `.cell(sheet: "logos", cell: "l001")`.
  2. `MBGallery.swift`: `enum GalleryPage: String { case colour, type, surfaces, components, haptics, sounds, paintings }` (NEW) and `struct MBGalleryPage: View` (NEW), `init(_ page: GalleryPage)`. All seven pages scroll in `MBScroll` and are built from `MBSample`.
     - colour: one `MBRow` per token of DESIGN.md 2.1 to 2.8, with a 36 pt swatch as leading, the name as title and the hex as subtitle; then the rarity table (both sets); then the 20 app accents and 7 room accents; then the five `MBDayPhase` chips. Tapping a chip applies the phase to an `MBGround` shown behind a 200 pt sample card.
     - type: one row per `MBTextRole`, showing "Net worth 16,307,103" set in the role with its name, size and weight in `caption`. Under `heroFigure`, add the lines "1111111" and "8888888". Then one `MBMoney` per figure role (`kind: .change` for −717).
     - surfaces: the contents listed in 1-E's proof.
     - components: sections with the accessibility identifiers `gallery-comp-buttons`, `gallery-comp-chips`, `gallery-comp-header`, `gallery-comp-controls`, `gallery-comp-people`, `gallery-comp-charts`, `gallery-comp-states` and `gallery-comp-icons`. Each shows every component of its package in every state (a disabled state through `.disabled(true)`, loading through `\.mbButtonLoading`). The icons section is a 6-column grid of every `MBIcon` case with its name in `micro`.
     - haptics: one `MBRow` per `MBFeel` sample (35 rows; `moneyIn` and `moneyOut` as `.m`, `boxBurst` as `.epic`), each with the "Fires when" text of DESIGN.md 8.1 and 8.2 as subtitle. A tap calls `MBHaptics.preview`. A trailing three-way `MBSegmented(.range)` (Not felt, Approved, Redo) is stored under `gallery.feel.<case name>`.
     - sounds: one `MBRow` per `MBSoundCue.allFiles` (34), with title the file name, subtitle `firesWhen`, and a trailing "missing" `MBStatusPill(.closed)` when the file is not in the bundle. A tap calls `MBSound.preview`. A three-way `MBSegmented(.range)` (Not heard, Approved, Redo) is stored under `gallery.sound.<file name>`. Choosing Redo shows an `MBField` under the row for a note, stored under `gallery.soundNote.<file name>`. At the bottom, a "Volume" `MBSlider` bound to `MBSound.volume`, and a "Copy report" `MBSecondaryButtonStyle(.regular)` button that copies one line per file to `UIPasteboard.general.string`: `<file name>\t<state>\t<note>`.
     - paintings: one card per id of DESIGN.md 11.3 (30), each `MBArt(.painting(id))` at 9:16 in a 2-column grid. Below each, the id and the "Shown" text, with the same three-way control stored under `gallery.painting.<id>` and a note under `gallery.paintingNote.<id>` on Redo. "Copy report" at the bottom, as for sounds.
  3. `GalleryCatalog.swift` (from 0-D):
     - Add NEW `var page: GalleryPage? = nil` to `GallerySection`.
     - Replace the `haptics` and `sounds` sections with `GallerySection(id: "haptics", title: "Haptics", entries: [], page: .haptics)` and `GallerySection(id: "sounds", title: "Sounds", entries: [], page: .sounds)`.
     - Append `colour`, `type`, `surfaces`, `components` and `paintings` in that order, each with `entries: []` and its page.
  4. `GalleryScreen.swift` (from 0-D): when the selected section has a `page`, show `MBGalleryPage(page)` in place of the entry buttons. Leave the rest of the screen as 0-D made it.
  5. `ScreenShotsTests.swift`, `extraArguments(for:)`:
     - `"M"` gives `["-ui-open", "gallery:colour"]`.
     - `"N"` gives `["-ui-open", "gallery:type", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]`.
  6. `ScreenShotsIdentity.swift` (NEW), `extension ScreenShotsTests`:
     - `testM_Identity`, using `screen`, `tapID` and `seekID`, in this order:
       - `colour`: wait for `gallery-screen`
       - `type`: `tapID("gallery-section-type")`
       - `surfaces`
       - `components-buttons`: `seekID("gallery-comp-buttons")`
       - `components-chips`, `components-header`, `components-controls`, `components-people`, `components-charts`, `components-states`, `components-icons`
       - `haptics`, `sounds`, `paintings`
     - That writes `M01-colour` to `M14-paintings`.
     - `testN_IdentityLarge`: `type`, then `home` (route `home` with `app.open(URL(string: "ledger://test/open?route=home")!)`), giving `N01-type-ax` and `N02-home-ax`.
  7. `FilmTests.swift`: add four methods. All open with `-ui-open gallery:components -ui-slow 4`.
     - `testF10_Segmented` [4]: tap the second item of the sample segmented (id `gallery-seg-1`).
     - `testF11_PrimaryPress` [4]: tap `gallery-primary-large`.
     - `testF12_ChartDraw` [4]: tap `gallery-replay-chart`. This button re-creates the chart with a new `.id`.
     - `testF13_Hold` [6]: `app.buttons["gallery-hold-gold"].press(forDuration: 1.3)`, with `-ui-slow 1`.
     - Add the matching lines to `film-list.txt`: `testF10_Segmented 4 4`, `testF11_PrimaryPress 4 4`, `testF12_ChartDraw 4 4`, `testF13_Hold 6 1`.
- Beats: each row plays its own component's beats.
- Reduce Motion: the gallery's own Reduce Motion control (0-D) forces the RM path for every sample.
- Do not:
  - Call the engine from any gallery page.
  - Store approvals anywhere but `UserDefaults`.
  - Show the gallery outside debug and TestFlight builds (0-D's gate stays).
  - Add the motion, events or meter pages (stages 2, 5 and 3).
- Bugs to fix in passing: none (new pages).
- Proof:
  - One `which=screens` run writes `M01` to `M14`, `N01` and `N02` with no `SKIPPED-` file. Copy them to `native/design/polish/proof/stage-1/shots/`.
  - One `which=proof` run films `testF10` to `testF13`. Cut them with `native/tools/filmstrip.sh <run> native/design/polish/proof/stage-1`.
  - Check with the Read tool: the segmented glide spans about 380 ms of real time, the sheen about 450 ms, the draw-on about 600 ms, and the hold landing at about 1,100 ms.
- Size: M

---

### 1-P. Art repairs

- Goal: item pictures lose their burned-in captions, rival logos become gold marks on dark wells, avatar shoulders and hair have no hard cut lines, and pictures that nothing shows leave the bundle.
- Files:
  - Create: `native/tools/art_repair.py`, `native/design/polish/art/repair-report.txt`
  - Change:
    - the 140 `native/App/Ledger/Resources/art/cells/items/*.jpg`
    - `native/App/Ledger/Resources/art/cells/logos/manifest.json`
    - every `native/App/Ledger/Resources/Content/art/avatar.hair.*.png` and `avatar.body.*.png` that has a straight cut (the script lists them)
    - `native/App/Ledger/Features/Cosmetics/AvatarView.swift` (line 21 only)
    - `native/App/Ledger/Design/ItemArt.swift`
    - `native/App/Ledger/Design/AnimatedArt.swift`
    - `native/App/Ledger/Features/Store/CabinetView.swift` (line 242 only)
    - `MISSING.md`
  - Delete:
    - the 308 `native/App/Ledger/Resources/art/cells/logos/l*.jpg` (replaced by `.png`)
    - `native/App/Ledger/Assets.xcassets/Store` (folder)
    - the nine folders `native/App/Ledger/Assets.xcassets/Art/{Themes,Artifacts,Flair,Plates,Backdrops,Trades,Rewards,Boxes,Avatars}` and `Art/Contents.json` (the whole `Art` folder)
    - `native/App/Ledger/Resources/Content/art/avatar.av.*.png` (18 files)
    - `event.*.png` (8), `city.*.png` (8), and every `icon.*.png` except `icon.gift.png` and `icon.xpstar.png` (14)
- Build:
  1. `art_repair.py` uses Python 3 with Pillow and numpy only. Run it as `python3 -I native/tools/art_repair.py <command> [--apply]`; without `--apply` it only reports. It has these commands:
     - `items`: for each `art/cells/items/*.jpg`, crop to `(0, 0, 400, 341)`, removing the bottom 28 rows, and save as JPEG quality 90, subsampling 0. Measured on 30 Nov: the caption strip starts at row 343 (47 cells), 344 (22) or 347 (53). Four cells have no strip (`ferry`, `plane_s`, `ship_l`, `ship_s`) and are cropped the same way so every cell keeps one aspect. Skip a file that is already 341 rows high.
     - `logos`: for each `art/cells/logos/l*.jpg`:
       - `bg` is the median RGB of the outer 8-pixel ring.
       - `L` is luminance (0.2126 R + 0.7152 G + 0.0722 B).
       - `Lbg = L(bg)`, and `Lmark` is the 5th percentile of `L` over the image.
       - `t = clip((Lbg − L) / max(Lbg − Lmark, 1), 0, 1)`.
       - Write RGBA PNG `lNNN.png` with RGB = (246, 226, 178) (`MB.brassPale`) and alpha = `round(255 * t)`, then delete the `.jpg`.
       - In `manifest.json`, replace every `"logos/lNNN.jpg"` with `"logos/lNNN.png"` (same key order, `indent=1`).
     - `seams`: for each `Content/art/avatar.hair.*.png` and `avatar.body.*.png`, find straight cuts.
       - A horizontal cut is a row `y` with a run of at least 40 consecutive columns where `alpha[y] ≥ 200` and `alpha[y+1] == 0`.
       - A vertical cut is the same rule with columns and rows swapped.
       - For each cut run, feather the 6 pixels on the opaque side: multiply alpha at distance `k` (0 at the cut edge, up to 5) by `(k + 1) / 7`, only for the run's columns (or rows).
       - Never touch a pixel more than once (take the minimum factor).
       - Report each file with its cut count.
     - `deadsets`: delete the files and folders listed under Delete above, after `grep` over `native/App` and `native/Engine` (Swift and JSON) confirms that no literal `store.band`, `avatar.av.`, `event.`, `city.` or `icon.` name other than `icon.gift` and `icon.xpstar` appears. If any reference is found, stop and list it.
     - `sheet --out native/tools/out/`: before and after contact sheets (6 x 10 tiles of 160 px on #0B0A09) of the items, logos and seam files, for review.
     - Every command appends its lines to `native/design/polish/art/repair-report.txt`: file, action, size before and after.
  2. Run `items`, `logos`, `seams` and `deadsets` without `--apply`, then with `--apply`, then `sheet`. Open three item sheets, two logo sheets and every seam sheet with the Read tool:
     - No item picture may lose its subject (the crop removes floor only).
     - Every logo must read as a clean gold mark with no cream halo.
     - No avatar layer may gain a visible hole.
     - Restore from git and skip any file that fails (`--skip <name>`), and list it in the report.
  3. `AvatarView.swift:21`: `static let faceFade: (CGFloat, CGFloat) = (350.0 / 563.0, 390.0 / 563.0)`. The fade reaches further down the neck, so the face photo's blurred neck melts into the body base.
  4. `ItemArt.swift:12-24`, `catalogueImage`: remove `UIImage(named: catalogueName(category, id)) ??` from line 17. The empty `Art` catalogue folders are deleted, and the lookup cost a failed catalogue search per picture. Keep `catalogueName` (other code may print it).
  5. Legendary loops (`AnimatedArt.swift`):
     - Delete `ArtLibrary.animationURL` (lines 18-22), `struct AnimatedClip` (lines 47-70), `private struct LoopingPlayer` and `PlayerView`, if `PlayerView` is used only by `LoopingPlayer` (check with grep; if `OneShotView` uses it, keep it).
     - Delete the overlay at `ItemArt.swift:131`.
     - `CabinetView.swift:242`: replace `AnimatedClip(category: .backdrop, id: reward.id, fill: true).frame(width: g.size.width, height: g.size.height).clipped()` with nothing. Delete the line and keep the surrounding `ZStack`.
     - Keep `OpeningClip`, `ClipLook`, `ClipGrade`, `OneShotClip`, `OneShotView` and `ArtLibrary.openingClip`.
     - Stage 2's `sheen` loop gives legendary frames their life.
     - Delete `ItemArt.loopMinSize` if nothing else reads it.
  6. `MISSING.md`, section "## Assets":
     - Replace the first bullet with `- Pictures: about 1,300 files in Resources/Content/art and Resources/art/cells; categories without a picture fall back to code-drawn emblems (EmblemView).`
     - Replace the fourth bullet ("Sounds are seven system sounds…") with `- Sounds: 34 own .caf cues in Resources/Sounds (MBSound); each ships only after the owner approves it in the gallery.`
     - Replace the whole "## Assets to draw" section (lines 39-72) with one line: `## Assets to draw` followed by `- 30 event paintings (moment.*), generated after the owner confirms the cost; nothing else is planned.`
- Beats: none.
- Reduce Motion: not applicable.
- Do not:
  - Resize or recolour any picture other than as written.
  - Touch `premises`, `luxury`, `cars` or `trophies` cells.
  - Run shadow removal or debanding (stage 3, 3-G, owns both, on the files this package leaves).
  - Re-encode `Content/art` PNGs to another format (3-G does).
  - Touch the face sheets.
  - Commit `native/tools/out/`.
  - Repaint the 75 trade icons (DESIGN.md 11.4: "Do not repaint").
- Bugs to fix in passing:
  - `Resources/art/cells/items` (140 cells; the map says 141, measured 140 plus the manifest): burned-in captions.
  - `Resources/art/cells/logos` (308): navy marks on cream squares.
  - `Features/Cosmetics/AvatarView.swift:61-121`: avatar layer seams (curly hair cuts, square blazer shoulders, blurred neck).
  - `Assets.xcassets/Store` (`store.band.*`): unreferenced.
  - `avatar.av.*` (18): never drawn (`AvatarCatalog.swift:145-198`).
  - `event.*`, `city.*` and 14 `icon.*`: no references.
  - `Assets.xcassets/Art/*`: nine empty folders with a dead lookup at `Design/ItemArt.swift:17`.
  - `Design/AnimatedArt.swift:18-22,47-68`: a `fileExists` call on every body pass of every large `ItemArt`, for clips that do not exist.
  - `MISSING.md:21-72`: out-of-date asset notes.
- Proof:
  - `repair-report.txt` lists 140 items cropped, 308 logos converted, N seam files feathered, and the deleted sets with their total size.
  - Contact sheets reviewed (say which in the commit message body).
  - The stage's `which=screens` run: a company equipment page shows item pictures with no caption strip, and shot `M08-components-people` shows the rival logo as a gold mark in a dark crest well.
- Size: L

---

### 1-Q. The sound files

- Goal: every sound in the game is an owned, warm, dry sound from one family (brass, felt, paper and wood on a desk), and each one is approved by the owner's ear before it ships.
- Files:
  - Create:
    - `native/tools/sound_synth.py`
    - the 34 files `native/App/Ledger/Resources/Sounds/<file>.caf` named in DESIGN.md 9.1
    - `native/design/polish/sound/approvals.txt`
  - Change: none
  - Delete: none
- Build:
  1. `sound_synth.py` uses Python 3 and numpy only. It writes 48 kHz mono float arrays, then a 16-bit WAV with the `wave` module, then converts with `ffmpeg -loglevel error -y -i <wav> -ar 48000 -ac 1 -c:a pcm_s16le -f caf <out>.caf` (checked here: ffmpeg writes `pcm_s16le`, 48,000 Hz, 1 channel CAF). Run it as `python3 -I native/tools/sound_synth.py all|<file name> [--out native/App/Ledger/Resources/Sounds]`.
  2. Building blocks, all in the script. `t` is time in seconds and `rng` is `numpy.random.default_rng(seed)`:
     - `partials(f, ratios, gains, taus, d)`: the sum of `g * sin(2π f r t) * exp(−t / tau)`.
     - `COIN = ([1, 2.76, 5.40, 8.93], [1, .5, .25, .12], [.09, .05, .03, .02])`
     - `WOOD = ([1, 1.58, 2.24], [1, .4, .2], [.03, .02, .015])`
     - `MARIMBA = ([1, 4, 10], [1, .3, .1], [.25, .05, .02])`
     - `CHIME = ([1, 2.0, 3.01], [1, .3, .1], [.35, .2, .1])`
     - `BELL = ([0.5, 1, 1.19, 1.5, 2.0, 2.5], [.4, 1, .6, .5, .35, .2], [1.2, .9, .7, .6, .4, .3])`
     - `BOWL = ([1, 2.71, 4.95], [1, .35, .15], [1.5, .8, .4])`
     - `FELT = ([1, 2, 3, 4], [1, .45, .2, .1], [.5, .35, .25, .15])`, with an 8 ms linear attack.
     - Taus scale with a factor `k` written as `×k`.
     - `noise(d, seed)`, `lp(x, fc)` and `hp(x, fc)`: one-pole filters.
     - `bp(x, fc, q)`: an RBJ biquad in a plain loop.
     - `at(x, ms)`: offset in time.
     - `glide(f0, f1, d)`: a sine with exponential frequency glide.
     - `env(a, s, r)`: linear attack, sustain and release, in ms.
     - Finishing for every file: trim leading samples below −60 dBFS, cut to the Length column, apply 5 ms fades at both ends, normalise so the peak equals the Level column.
  3. First-pass recipes. Length and level always follow DESIGN.md 9.1:
     - `ui_tap`: WOOD at 180 Hz, plus `lp(noise(4 ms), 600)` × 0.3.
     - `ui_tap_main`: `ui_tap`, plus COIN at 2,500 Hz with taus ×0.4 × 0.5, `at` 10 ms.
     - `ui_select`: `glide(1500, 1800, 30 ms)` × 0.3, plus COIN at 1,800 Hz with taus ×0.3, `at` 30 ms.
     - `ui_hold_rise`: BOWL with the frequency gliding from 110 to 220 Hz over 1.1 s, plus `bp(noise, 400→1600 glide, 2)` × 0.15 amplitude-modulated at 12 Hz. The whole gain rises linearly from −6 dB to 0 dB.
     - `ui_refuse`: WOOD at 140 Hz, at 0 and 90 ms.
     - `ui_toast`: CHIME at 1,200 Hz with taus `[.12, .06, .03]`.
     - `coin_in_s`: COIN at 3,000 Hz.
     - `coin_in_m`: COIN at 2,400 Hz, at 0 and 70 ms (× 1, × 0.8).
     - `coin_in_l`: COIN at 1,600 Hz, at 0, 90 and 170 ms (× 1, 0.8, 0.9), plus WOOD at 90 Hz × 0.8, `at` 170 ms.
     - `coin_out_s`: `bp(noise(40 ms), 2000, 3)` with a falling envelope, then COIN at 2,000 Hz with taus ×0.6 × 0.7, `at` 60 ms.
     - `coin_out_m`: the scrape at 1,500 Hz, then COIN at 1,500 Hz `at` 70 ms and COIN at 1,300 Hz `at` 150 ms.
     - `coin_out_l`: 8 COIN hits from 1,800 Hz falling to 900 Hz (exponential), spread over 0 to 300 ms (seed 4), gains 0.9 falling to 0.5, plus WOOD at 90 Hz `at` 330 ms.
     - `till`: BELL with its 1.0 partial at 2,000 Hz, taus ×0.5; then `bp(noise(200 ms), 300, 1)` `at` 150 ms; then WOOD at 120 Hz `at` 360 ms.
     - `cash_low`: MARIMBA at 220 Hz `at` 0 and at 208 Hz `at` 200 ms.
     - `day_turn`: paper is `lp(hp(noise(300 ms), 800), 5000)` × 0.6 with env(60, 0, 240) and a 25 Hz flutter from smoothed noise (seed 2); a knock is WOOD at 110 Hz `at` 550 ms; a bell is CHIME at 1,600 Hz with taus ×0.5, × 0.5, `at` 1,250 ms.
     - `week_close`: `lp(noise(60 ms), 200)`, plus a sine of 100 Hz with tau 0.08 at 0; then CHIME at 523.25, 659.25 and 783.99 Hz `at` 200, 320 and 440 ms.
     - `closing_bell`: BELL at 880 Hz with taus scaled so the 1.0 partial rings for 400 ms, `at` 0 and 450 ms.
     - `signature`: `bp(noise, 3000, 1.5)` with env(40, 440, 60) amplitude-modulated at 6 Hz, plus a flick `bp(noise(30 ms), 5000, 2)` `at` 520 ms.
     - `stamp`: `glide(120, 80, 60 ms)` with tau 0.05, plus `lp(noise(20 ms), 400)`, plus `glide(2400, 2900, 30 ms)` × 0.08 `at` 40 ms.
     - `moment_rise`: BOWL at 293.66 Hz and at 440 Hz under env(600, 0, 600), plus `hp(noise, 6000)` × 0.05, plus 12 COIN hits at 6,000 Hz × 0.1 at random times (seed 3).
     - `figure_land`: a 4,000 Hz sine plus an 8,000 Hz sine × 0.2, tau 0.25.
     - `reward`: CHIME at 783.99, 987.77 and 1,174.66 Hz `at` 0, 80 and 160 ms.
     - `outcome_good`: CHIME at 659.25 and 880 Hz `at` 0 and 100 ms.
     - `outcome_bad`: MARIMBA with taus ×4 at 220 and 174.61 Hz `at` 0 and 120 ms, then `lp` at 2,000 Hz.
     - `person_join`: FELT at 261.63 Hz `at` 0 and at 392 Hz `at` 150 ms, plus `bp(noise(120 ms), 250, 1)` × 0.3 `at` 50 ms.
     - `person_leave`: FELT at 392 Hz `at` 0 and at 261.63 Hz `at` 220 ms, plus WOOD at 90 Hz and `lp(noise(80 ms), 150)` `at` 430 ms.
     - `deal_lost`: `bp(noise(220 ms), 1800, 0.8)`, gated by random 400 Hz on/off steps (seed 6), env(5, 60, 150).
     - `crack`: COIN at 3,200 Hz with taus ×0.4, plus `hp(noise(8 ms), 3000)`, plus 5 WOOD hits between 300 and 500 Hz in 80 to 300 ms (seed 5), gains 0.5 falling to 0.2.
     - `gavel`: WOOD at 160 Hz with taus ×1.5, plus a 90 Hz sine with tau 0.06, `at` 0 and 180 ms.
     - `thunder`: `lp(noise, 120) + lp(noise, 60)` (seeds 7 and 8) with env(350, 0, 550).
     - `alarm`: `glide(90, 70, 50 ms)` with tau 0.12 `at` 0 and 260 ms, plus A2 at 110 Hz built as harmonics 1 to 6 with gains `1/n`, then `lp(900)`, with env(30, 570, 100).
     - `power_down`: 6 clunks (WOOD at 250 Hz plus COIN at 1,200 Hz × 0.2) `at` 0, 90, 180, 270, 360 and 450 ms, gains 1 falling to 0.5; then harmonics 1 to 4 gliding from 110 to 55 Hz over 600 ms `at` 550 ms, with env(20, 400, 180).
     - `box_build`: `bp(noise, 700, 8)` amplitude-modulated at 18 Hz with random depth (seed 9), plus WOOD hits at 400 Hz every 60 to 120 ms (seed 10) × 0.4, plus `hp(noise, 4000)` rising from 0 to 0.3. Make it loopable: crossfade the last 40 ms into the first 40 ms.
     - `box_burst`: `glide(120, 80, 250 ms)` with tau 0.25, plus `lp(noise(50 ms), 200)`, plus 20 COIN hits between 4,000 and 7,000 Hz in 0 to 400 ms (seed 11) × 0.3, plus CHIME at 587.33, 739.99 and 880 Hz × 0.6 `at` 30 ms.
  4. Run `python3 -I native/tools/sound_synth.py all`. Check each file with `ffprobe -v error -show_entries stream=codec_name,sample_rate,channels -of csv` (`pcm_s16le`, 48,000, 1). Check its length within ±5 ms of the table and its peak within ±0.5 dB of the level, with `ffmpeg -i <f> -af volumedetect -f null -`. Commit the 34 `.caf` files and the script.
  5. Owner approval loop (decision 1.4: nothing is judged from here):
     - The lead asks the owner for a TestFlight build (stage 0 rule 4). The owner opens the gallery's Sounds page, plays each row, marks Approved or Redo with a note, and sends the "Copy report" text.
     - Paste the report into `native/design/polish/sound/approvals.txt`.
     - For each Redo: change only that recipe according to the note (pitch, length, brightness, level), regenerate that one file, and add a line `<file> pass 2: <what changed>` to `approvals.txt`.
     - If the owner supplies a recording instead, put it at `native/design/polish/sound/source/<file>.wav` and run `sound_synth.py import <file>`, which trims, fades and normalises it to the row and writes the `.caf`.
     - Repeat until every row is Approved.
  6. A cue still not approved at stage 10's final proof has its `.caf` removed, and `MBSound` stays silent for it (DESIGN.md 9.4, rule 5).
- Beats: each file follows its row (the `day_turn` knock at 550 ms and bell at 1,250 ms sit on the `dayTurn` haptic's beats; the `alarm` thuds at 0 and 260 ms sit on the `alarm` haptic's beats).
- Reduce Motion: not applicable (sounds are kept).
- Do not:
  - Add reverb tails over 150 ms, a voice, a melody longer than three notes, or anything 8-bit or synth-lead in character.
  - Use any sample of unknown licence.
  - Declare any sound approved without the owner's report.
  - Add music.
- Bugs to fix in passing:
  - Map item "Audio is 7 iOS system sounds, off by default": replaced (with 1-G).
  - Map item "Big moments are silent": cues exist for every moment; stages 4 to 9 wire them (stage 9 wires `boxBuild` and `boxBurst` to the box opening).
- Proof:
  - `MBSoundTests` passes with all 34 files present.
  - `native/design/polish/sound/approvals.txt` shows every file Approved, in the owner's report.
  - Shot `M13-sounds` shows no "missing" pill.
- Size: L

---

### 1-R. The paintings

- Goal: the 30 biggest moments of the game have a painting of their own, in one style (polished gold-trim props on near-black), each approved by the owner.
- Files:
  - Create:
    - `native/tools/painting_grade.py`
    - the 30 files `native/App/Ledger/Resources/Content/art/moment.<name>.jpg` (ids from DESIGN.md 11.3)
    - `native/design/polish/art/paintings.txt`
  - Change: none
  - Delete: none
- Build:
  1. Cost first. Stop at the end of this step until the owner answers.
     - Use the image tool available in the session (the OpenArt connector: `openart_account_get`, `openart_model_list`, `openart_model_cost`).
     - Find a model that produces a portrait 9:16 image at 1440 x 2560 or larger, or 720 x 1280 or larger with the tool's own 2x upscale.
     - Compute the cost: 30 images, times 3 candidates each, plus 20% for retries.
     - Write in the reply to the lead, in plain words: the tool, the model, the cost per image, the total, the credits the account has, and one sample prompt (`STYLE` + row 1).
     - The lead passes this to the owner. Generate nothing until the owner's own message says yes to that tool and that cost (PLAN open point 2).
     - Ask the owner in that same message which project and folder in the tool to save into.
  2. After the yes: for each row of DESIGN.md 11.3, the prompt is exactly `STYLE + " Subject: " + subject + " Accent colour: " + accent` (11.2). Where the accent is "none", leave out `" Accent colour: none"`.
     - Generate 3 candidates per row at 9:16.
     - Download each to `native/tools/out/paintings/<id>-<n>.png` (git-ignored).
     - Never put a face, text, letters, numbers or logos in a prompt.
  3. Pick one candidate per row with the Read tool. It must satisfy all of these; if no candidate does, generate 3 more once and pick from all 6:
     - The subject sits inside the 1000 x 1000 square centred at (720, 970) on the master.
     - Nothing important lies below y = 1540, and the top 220 px are plain.
     - There is no visible text or face.
     - The look matches row 1 (the reference for style).
  4. `painting_grade.py <in.png> <id>` uses Python 3, Pillow and numpy. Steps:
     - Resize to 1440 x 2560 with Lanczos, centre-cropping when the aspect differs.
     - Map the black point to #090807 (`out = 9/255 + v * (1 − 9/255)` per channel, after subtracting the 0.5th percentile).
     - Cap highlights at #FFF1CC per channel.
     - Reduce saturation by 30% for pixels whose hue is outside 30° to 55° or whose saturation is below 0.25 (gold is kept).
     - Blend the rows below y = 1540 toward #090807 with a smoothstep reaching full at y = 1900.
     - Save as JPEG quality 88, subsampling 0, to `native/App/Ledger/Resources/Content/art/moment.<id-suffix>.jpg` (for example `moment.founding.jpg`). JPEG rather than HEIC: no HEIC encoder exists on Linux; see "Needed from DESIGN.md".
  5. Check the band crop. For each file, open the 1440 x 720 crop centred at (720, 970) with the Read tool. The subject must read in it, because cards use it as their picture band.
  6. `paintings.txt`: one line per id with the tool, model, seed or job id, the chosen candidate and the prompt.
  7. Owner approval: on the next TestFlight build, the owner opens the gallery's Paintings page, marks each painting Approved or Redo with a note, and sends the report.
     - For each Redo, generate 3 new candidates with the note added to the subject text, grade the chosen one, and add a line to `paintings.txt`.
     - Repeat until all 30 are Approved.
     - Every new generation round reports its cost first, the same way as step 1.
- Beats: none (the moments that show them are stage 5).
- Reduce Motion: not applicable.
- Do not:
  - Generate anything before the owner's yes.
  - Paint more than the 30 ids.
  - Paint people's faces.
  - Ship a painting with a candidate's watermark.
  - Commit `native/tools/out/`.
  - Store the masters (1440 x 2560 JPEG is the only shipped size).
- Bugs to fix in passing: map item "No event illustrations": the 30 key images exist; stage 5 shows them.
- Proof:
  - Shot `M14-paintings` shows all 30 at the 2-column size with no placeholder.
  - `paintings.txt` lists 30 Approved lines from the owner's report.
  - Total added size is under 15 MB (`du -ch native/App/Ledger/Resources/Content/art/moment.*.jpg`).
- Size: L

---

## Order and parallel work (which packages can run at the same time, which files collide)

| Wave | Packages (in parallel) | Needs merged before | CI after the wave |
|---|---|---|---|
| 1 | 1-A, 1-P | stage 0 | none |
| 2 | 1-B, 1-C, 1-D, 1-F | 1-A | build 1: `which=build` covering waves 1 and 2 |
| 3 | 1-E (needs 1-D), 1-G (needs 1-F), 1-I (needs 1-B, 1-C), 1-L (needs 1-B) | wave 2 | none |
| 4 | 1-H | 1-E, 1-G | build 2: `which=build` covering waves 3 and 4 |
| 5 | 1-J, 1-K, 1-N | 1-H, 1-I | none |
| 6 | 1-M, 1-O | 1-J, 1-K | build 3: `which=build`; then one `which=screens` (sets A to N) and one `which=proof` (films `testF10` to `testF13`) |
| 7 | 1-Q, 1-R | 1-O (approval pages) and 1-G; 1-R also needs the owner's yes on cost | a TestFlight build only when the owner asks; one per approval round |

This keeps the stage inside the stage-0 budget for stages 1 to 9 (3 build, 1 launch, 2 proof, 1 screens). A failed build is fixed and rebuilt with the second proof slot's minutes, never by adding a screens run. Every package runs `native/tools/parse-check.sh` before its local commit, so most errors are caught before a build.

Files that collide, and who owns each:
- `Design/Theme.swift`: 1-A edits lines 99-104 only (it moves `init(hex:)` out); 1-L edits the rest, after 1-A is merged.
- `Design/NewLook.swift`, `Design/Components.swift`, `Design/ButtonSystem.swift`: 1-M only.
- `Design/Haptics.swift`: 1-F only. `Design/SoundCues.swift`: 1-G only (0-D added `preview` before it).
- `Features/Store/StoreLook.swift`, `StoreParts.swift`, `StoreFx.swift`, `LootReveal.swift`, `Design/EmblemView.swift`, `Features/Profile/HomeProfileControls.swift`: 1-N only.
- `Design/ItemArt.swift`, `Design/AnimatedArt.swift`, `Features/Cosmetics/AvatarView.swift`, `Features/Store/CabinetView.swift`: 1-P only. Stage 3 edits the first three later, so 1-P must be merged first.
- `native/App/project.yml`: 1-B only (after 0-A).
- `native/App/LedgerTests/`: 1-B, 1-D, 1-F and 1-G each create their own file; no shared file.
- `native/App/LedgerUITests/ScreenShotsTests.swift`, `FilmTests.swift`, `film-list.txt`, and the gallery files of 0-D: 1-O only.
- `Resources/Content/art/`: 1-P deletes files and 1-R adds `moment.*.jpg`; they touch different names.

## Surface coverage

| surface | file | package id |
|---|---|---|
| Typeface is stock system only | native/App/Ledger/Design/Theme.swift:107-172 | 1-B (font), 1-L (forwarding) |
| Small, flat type scale | native/App/Ledger/Design/Theme.swift:116-156 | 1-B (`MBTextRole` scale), 1-L (TextStep forwards) |
| Depth removed by decree | native/App/Ledger/Design/Theme.swift:261-263; Glass.swift:5-18; Components.swift:19-51 | 1-E (lifts, lit cards), 1-L (glass), 1-M (`Card` to `mbCard`); the four `elevation(.raised)` sites: stages 4, 7, 8 |
| One accent carries every meaning | native/App/Ledger/Design/Theme.swift:15-17; SystemKit.swift:315 | 1-A (meaning colours), 1-L (forwarding); chart series in rebuilt screens: stages 4, 7, 8 |
| Uniform row anatomy everywhere | native/App/Ledger/Design/SystemKit.swift:13-113; OverviewKit.swift:71-122; SettingsTable.swift:41-76 | 1-K (`MBRow`); screens adopt it in stages 4 to 9 |
| Same blurred photo behind every game screen | native/App/Ledger/Design/Components.swift:185-221; Assets.xcassets/HomeBackdrop.imageset | 1-E (`MBGround`), 1-M (forward and delete) |
| Shell ignores the game's art | native/App/Ledger/Resources/Content/art; Features/Companies/CompaniesView.swift:303 | 1-K (`MBPictureBand`, `MBCrestWell`); stage 4 (Home cards), stage 7 (`MBTradeHero`) |
| Thin hand-coded line icons mixed with SF Symbols | native/App/Ledger/Design/NewLook.swift:20-67; PhoneKit.swift:3-28 | 1-D (registry), 1-M (`GlyphView` forwards) |
| 22 palettes, scattered and partly dead | native/App/Ledger/Design/OutsidePalettes.swift:41-136; Features/World/WorldKit.swift:18-58; Features/Inbox/InboxView.swift:10 | 1-A (`MBAccent`), 1-L (`.game`); stage 8 deletes the palettes |
| Cosmetic colour themes have no picker | native/App/Ledger/Features/Home/HomeInsights.swift:10-16; Engine/Sources/Simulation/MonetisationCosmetics.swift:28 | 1-L |
| Light outside apps are recoloured game screens | native/App/Ledger/Features/Phone/OutsideChrome.swift:6-19; NewLook.swift:379-425 | stage 8 |
| Store is a separate visual language | native/App/Ledger/Features/Store/StoreLook.swift:4-23, 204-263 | 1-N (palette, corners, type); stage 9 (9.1 layout and energy) |
| World area runs a private type scale | native/App/Ledger/Features/World/ElectionScreen.swift:52-74, 117-192 | stage 8 (8.5); stage 10 sweep |
| Typography bypasses: 193 direct system fonts | native/App/Ledger/Features (grep .system(size:) | stage 10 (10.3) |
| Colour and radius bypasses | native/App/Ledger/Features/Phone/PhoneApps.swift:127-147; Features/World/WorldKit.swift | stage 10 (10.3); phone tints: stage 8 (`PhoneApp.mbAccent` made in 1-A) |
| Spacing bypasses | native/App/Ledger/Features | stage 10 (10.3) |
| Radius token naming trap | native/App/Ledger/Design/Theme.swift:59-63 | 1-A (`MB.Radius`), 1-L (old names forward) |
| Two token vocabularies in live use | native/App/Ledger/Design/Theme.swift:27-52 | 1-L (all forward to `MB`); stage 10 deletes aliases |
| Theme colours leak onto light palettes | native/App/Ledger/Design/Theme.swift:85-97; StepperPill.swift:11-17; ButtonSystem.swift:56 | 1-M (button flash); the rest: stage 8 (light palettes go) |
| Double backdrop stacking | native/App/Ledger/Features/Inbox/InboxView.swift:124-125; Phone/NewsView.swift:284-285 | 1-M (idempotent `LedgerBackground`) |
| Button system: 3 styles, 11 aliases, 2 shapes | native/App/Ledger/Design/ButtonSystem.swift:27-215; Components.swift:96-107 | 1-H (new styles), 1-M (old styles restyled to capsules); aliases deleted in stage 10 |
| Motion in the foundation is minimal | native/App/Ledger/Design/Motion.swift:44-52; NewLook.swift:709-779 | stage 2 (1-C provides the curves) |
| Every phone app opens with a 0.5s splash | native/App/Ledger/Design/AppLaunchSplash.swift:15-63 | stage 8 (8.1; 2.2 also names it) |
| Phone icons: flat tiles only, art path unreachable | native/App/Ledger/Design/NewLook.swift:265-307 | 1-K (`MBAppIcon`); stage 8 wires it |
| Dead and no-op design code | native/App/Ledger/Design/NewLook.swift:247-263, 503-528; ButtonSystem.swift:24-25; UnlockKit.swift:167-194 | 1-M (empty extension); the rest: stage 10 |
| Islands that already feel like a game | native/App/Ledger/Design/ScreenBackdrop.swift:38-75; Features/Phone/NewsView.swift:42-275 | stages 2 (rolling money), 7 (company backdrops become the trade header), 8 (News, Election), 9 (Store tiles) |
| Six clashing art styles | Resources/Content/art, Resources/art/cells | 1-P (repairs), 1-K (crest well grade and photo-trade crop); no repaint: see Deliberately not done |
| Trade icons mix styles in one list | Resources/Content/art/trade.* | 1-K (`MBCrestWell`, `photoTrades`); stage 7 shows them in crest wells |
| Item cells show burned-in captions | Resources/art/cells/items, Design/ThumbnailView.swift:104 | 1-P |
| No event illustrations | Core/GameStore.swift:477-484, Design/Celebration.swift | 1-R (paintings); stage 5 shows them |
| Audio is 7 iOS system sounds, off by default | Design/SoundCues.swift:7-24 | 1-G (player, default on), 1-Q (files) |
| Big moments are silent | Design/AnimatedArt.swift:99,237 | 1-G, 1-Q (cues); stages 4 to 9 wire them (stage 9: box opening) |
| Avatar paper doll has seams | Features/Cosmetics/AvatarView.swift:61-121 | 1-P |
| Each small avatar composites 6 full layers | Features/Cosmetics/AvatarView.swift:147-160 | stage 3 (3-F) |
| Main-thread decode, caches with no limits | Design/ItemArt.swift:35-54, Design/ArtLibrary.swift:40-49 | stage 3 (3-E1 to 3-E3) |
| FaceSheet keeps whole decoded sheets | Design/FaceSheet.swift:40-60 | stage 3 (3-E1) |
| Baked grey shadows and palette banding | Resources/Content/art/*.png | stage 3 (3-G), after 1-P |
| Two rival logo systems | Resources/art/cells/logos, Design/ThumbnailView.swift:106-108 | 1-P (gold marks), 1-K (shown in `MBCrestWell`) |
| Store has its own palette | Features/Store/StoreLook.swift:5-23 | 1-N |
| Dead art sets | Assets.xcassets/Store, Features/Cosmetics/AvatarCatalog.swift:145-198 | 1-P |
| Legendary loop feature never plays | Design/AnimatedArt.swift:18-22,47-68 | 1-P (removed) |
| Low-res and flawed photos | Assets.xcassets/HomeBackdrop, AppPhotos, Resources/art/cells/cars | 1-M (HomeBackdrop deleted); AppPhotos and car cells: see Deliberately not done |
| Managers sheet has burned-in labels | Resources/art/managers-sheet.jpg, Design/FaceSheet.swift:21-25 | none: the crop bands in `FaceSheet.swift:21-25` already cut around the labels, so none is on screen; stage 3 caches the crops |
| No screen backdrops in most areas | Features/Market, Features/World, Features/Phone/NewsWeather.swift | 1-E (`MBGround` behind every screen, accent glow per app and room) |
| Three icon languages | Design/NewLook.swift:39-67,268-275 | 1-D, 1-M (forwarding), 1-P (unused painted `icon.*` deleted) |
| No bundled typeface | Design (font calls), native/App/project.yml | 1-B |
| Placeholder app icon | Assets.xcassets/AppIcon.appiconset | stage 6 (6.1) |
| About 160 MB of art, all downloaded | native/App/project.yml (type: folder), Resources | stage 3 (3-G); 1-P removes the dead sets |
| Art pipeline deleted | native/tools (git history) | 1-P (`art_repair.py`); stage 3 (3-G `art_pipeline.py`) |
| Asset docs are out of date | MISSING.md:21-72, docs/cosmetics_catalog.md | 1-P (`MISSING.md`); `docs/cosmetics_catalog.md`: see Deliberately not done |

Checked mechanically on 30 Nov 2026: all 26 items of `map/data/design-foundation.json` and all 24 of `map/data/art-audio-assets.json` appear in this table by their exact title.

## Risks and how each is contained

- The shims change sizes under old layouts. For example, `TextStep.display` becomes 46 pt (from 34), `Theme.Radius.card` becomes 26, and `Theme.Space.page` becomes 16, so a hero line may clip or a card may look cramped. Contained: every text keeps `lineLimit`/`minimumScaleFactor` (`mbText` adds 0.7). The wave-6 `which=screens` run covers sets A to L, and every clipped screen is listed by name in `native/design/polish/proof/stage-1/notes.txt` for the stage that rebuilds it. A screen that is unreadable (not merely tight) gets a one-line local fix in this stage, recorded in the same notes.
- Haptics and sounds double up: old call sites play `Haptics.tap()` and also press a restyled button. Contained:
  - Shimmed button styles play nothing.
  - `MBHaptics` keeps one feel per run-loop turn.
  - `MBSound` skips a repeat of the same cue inside 60 ms and plays at most 3 cues.
  - Sound is on by default, but no cue plays until its file exists (1-Q).
- Core Haptics fails on a device (engine stopped by the system, an app in the background). Contained: the reset and stopped handlers drop the engine, so the next `play` rebuilds it, and `supportsHaptics == false` makes every call a no-op.
- `MBArt` decodes on the main thread until stage 3. Contained: it calls exactly the functions screens already call today, so cost is unchanged; stage 3 replaces only its internals behind the same initialiser.
- Art repair damages pictures. Contained:
  - Dry run by default.
  - Contact sheets are reviewed with the Read tool, and the originals stay in git.
  - `--skip` handles any failure.
  - No resize except the uniform 28-row item crop, which was measured on all 140 cells.
- Paintings cost money or drift in style. Contained:
  - Nothing is generated before the owner's yes on tool and total.
  - One fixed `STYLE` prefix, with row 1 as the visual reference.
  - Grading forces the palette.
  - The owner approves each one in the gallery.
- Synthesised sounds may sound cheap. Contained: every cue needs the owner's Approved; Redo notes drive a second pass; a recorded file can replace any cue through `sound_synth.py import`; and an unapproved cue ships silent rather than bad.
- CI minutes overrun the stage budget. Contained: 3 builds, 1 screens run and 1 proof run, as written in "Order and parallel work", and every commit is syntax-checked here first with `parse-check.sh`.

## Deliberately not done

- Repainting the 75 trade icons, the 206 equipment photos, the 141 item cells, the car cells and the AppPhotos into one style. Decision 1.3 chose "Moments only": no new paintings outside the 30. The crest well, warm grade and photo-trade crop (1-K) unify them on screen instead.
- Fixing the AI lettering on `techpro-van.jpg`, the blank sign on `airstay-shop-3.jpg` and the real-brand badges on the item vans. These would need repainting (decision 1.3). Stage 8 decides whether the brand apps still show those photos.
- A single-coin painted sprite (`gold.coin.png`, DESIGN.md 11.4). Decision 1.3 allows no new painting outside the 30, so `MBCoin` (1-H) is drawn in code; see "Needed from DESIGN.md".
- Removing painted floor shadows from coin and reward cut-outs (DESIGN.md 11.4). It is the same operation as the baked-shadow removal that stage 3 (3-G, decision 3.3) runs over the `gold`, `reward`, `goldpack` and `moneypack` prefixes, so it is done there once.
- 8-bit banding and baked grey shadows (PLAN stage 1 fixed work). Decision 3.3 put the re-encode in stage 3 (3-G), which runs on the files 1-P leaves.
- Background loops and music. Decision 1.4 chose option B, a crafted sound set with no ambience and no music.
- Wiring the six cosmetic colour themes. Midnight Brass has one accent (decision 1.1), so the one read is removed (1-L), and the engine JSON stays untouched.
- `docs/cosmetics_catalog.md` "slot" markers. It is a catalogue for planning cosmetics, not shipped art; nothing in this stage changes what it lists.
- Signature moments the map lists for the shell in its own words (coins arcing into the gold chip, the till printing a receipt, a coin flipping out of the ad bubble). Decision 2.4 forbids flying coins, receipts and ink. Gold changes roll in place (stage 2) and purchases end on `MBReceipt` (stage 8).
- Device-tilt sheen or parallax on gold cards. Decision 2.5 rules out tilt effects.
- The new app icon. Decision 6.1 owns it (stage 6).

## Needed from DESIGN.md

1. **Paintings as JPEG.** DESIGN.md 11.1 and 15.1 say `moment.<name>.heic`. No HEIC encoder exists on the Linux build machine (checked: no `pillow_heif`, and ffmpeg has no HEIF muxer), and 3-G also avoids HEIC. Proposal: ship `Resources/Content/art/moment.<name>.jpg`, JPEG quality 88, subsampling 0. `MBArtKey.painting("moment.<name>")` is unchanged, and `ArtLibrary.droppedImage` already finds `.jpg`.
2. **`MBCoin(size:)` instead of `gold.coin.png`.** DESIGN.md 11.4 asks for a single-coin sprite, but decision 1.3 allows no new painting outside the 30. Proposal: add `MBCoin` to 6.4. It is drawn in code: `MB.litBrass` disc, the crest-well rim, an inner `MB.brassLo` ring, and the `.ledgerMark` glyph in `MB.brassInk` @55%. It is the one picture of gold, used by the balance pill, `StoreCoin`, `GoldAmount` and the Home gold chip.
3. **Motion speed.** DESIGN.md 7.1 has `MBMotion.speed` and `-motionSpeed`. Stage 0 already stretches every animation at the root with `TestHooks.shared.slow` (`-ui-slow`, gallery slow control). Proposal: delete `MBMotion.speed` and `-motionSpeed` from 7.1. `MBMotionContext.reduceMotion` is `TestHooks.shared.reduceMotion ?? UIAccessibility.isReduceMotionEnabled`.
4. **The gallery's home.** DESIGN.md 6.14 puts `MBGallery` in `Design/Gallery/MBGallery.swift` as its own screen with nine pages. Stage 0 built `Features/Gallery/GalleryScreen.swift`. Proposal: `GalleryScreen` stays the screen. `Design/Gallery/MBGallery.swift` holds `GalleryPage` and `MBGalleryPage` (colour, type, surfaces, components, haptics, sounds, paintings), and `GallerySection.page` selects one. Also add a tenth page, **Paintings**: three-way approval per painting, stored under `gallery.painting.<id>` and `gallery.paintingNote.<id>`, with "Copy report" (the same process as 9.4).
5. **The art seam file.** DESIGN.md 15.1 puts `MBArtKey` and `MBArt` in `Design/Art/MBArtLoader.swift`. Stage 1 needs `MBArt` before the loader exists. Proposal: `MBArtKey` and `MBArt` live in `Design/Art/MBArt.swift`. 3-E1 adds the loader and changes only `MBArt`'s body.
6. **Player heads in `MBPortrait`.** `MBArtKey.avatarHead(lookHash:)` cannot be drawn until 3-F caches heads. Proposal: add `MBPortrait.init(look: AvatarLook, mood:size:label:)`, which draws `AvatarHead` until 3-F, then switches to `.avatarHead`.
7. **`MBMoneyFormat` additions.**
   - Add `MBMoneyParts.symbolTrails: Bool` for currencies printed after the digits (kr, zł, three-letter symbols).
   - Add the currency word table of 1-B, step 6, for `spoken` ("pounds", "euros", "dollars" and the rest).
   - The suffix keeps the engine's `k`, `M`, `bn` (DESIGN.md 3.4 says "k" or "m").
8. **`MBFont.custom(size:weight:figure:relativeTo:type:)`** and **`MBFont.uiFont(_:_:)`**. The shims need a raw-size font for `Font.hero(_:)`, `Font.figure(_:weight:)` and `TextStep` with a weight override, and the type test needs the `UIFont`. Proposal: add both to 3.3. `custom` clamps the weight to at least 400 below 24 pt.
9. **Haptic and sound calls.** Add to 8 `MBHaptics.startHold(duration:)`, `MBHaptics.stopHold(landed:)` and `MBHaptics.preview(_:)`. Add to 9 `MBSound.stop(_:)`, `MBSound.preview(_:)`, `MBSound.enabled` and `MBSound.volume`. `MBHoldButton` and the gallery need them, and 8.1 already implies them ("stopped when released").
10. **`.emptySearch` glyph.** 6.12 names a magnifier drawing for `.nothingFound`, but 12.3 lists only `.emptyTray` and `.brokenLink`. Proposal: add `.emptySearch` to 12.3 with the path in 1-D.
11. **Photo trade icons are cropped, not keyed.** 11.4 says the square white-background trade photos are "keyed to alpha first". Measured on 30 Nov: no trade icon has a white background. The 19 square ones (listed in 1-K) already have transparent corners and photographic backgrounds (sky, gradients, rooms) that cannot be keyed. Proposal: replace that sentence with `MBCrestWell.photoTrades` drawn `scaledToFill`, clipped to the inner circle at 6% inset.
12. **Item cell crop.** 11.4 says crop 24 px to 400 x 345. Measured: the caption strip starts at row 343, 344 or 347, so 24 px leaves up to 2 dark rows. Proposal: crop 28 px to 400 x 341 for all 140 cells.
13. **Avatar neck mask.** 11.4 says "extend each face's neck mask to row 390". Proposal, written as numbers: `AvatarArt.faceFade = (350/563, 390/563)`. The fade starts where it does today and ends 16 rows lower, which gives a softer, longer melt.
14. **New small types the components need.**
   - `MBTabBar.Item` and `MBIcon.init?(legacyGlyph:)`, so `PillTabBar` can forward.
   - `MBSkeletonKind`, until `MBGridItem.Kind` exists (stage 4).
   - `MBGlassEdge`, `MBButtonSize`, `MBHomeHeaderInfo`, `MBScrolledKey`, `MBRowStack`, `MBLoadingDots`, `\.mbButtonLoading`, `mbBlockedReason(_:)` and `mbCardTint(_:)`.
   - `MBDayPhase.topGlowOpacity` and `MBDayPhase.fade(from:)`.
   - `MBRarity.title`, `MBRarity.edgeWidth`, `MBRarity.glowOpacity` and `MBRarity.glowRadius`.
   - `extension PhoneApp { var mbIcon: MBIcon }` and `extension MBAccent { var glyph: Color }`.
   - Proposal: add each to the section of its component, with the meaning given in this specification.
15. **Sound files count.** PLAN says "about 30" and DESIGN.md 9.1 lists 34 distinct files. This specification produces the 34 of 9.1. Nothing changes, but the heading of 9.1 and 15.1 ("the 34 `.caf` files") should stay the single source.
