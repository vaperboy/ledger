# Stage 6. First impression

## What the player gets (five lines at most)
- A cold start draws the Ledger mark as one gold line on black, and Home assembles card by card out of it; the very first launch lands on a title screen over drifting gold dust instead of a legal form.
- A new career fills a founder card in front of the player (face, name, country, trade) from large picture cards whose costs roll; holding to sign signs and stamps the card.
- Founding any company is one flow that ends in the same moment: the company card is struck, its name sets in gold letter by letter, the cost rolls out of cash, and the card flies into its place on Home (the first company with a painting behind it).
- The tutorial lights the one card to use next and moves the light as the player acts; a first-week card on Home tracks progress, and finishing it is felt and heard.
- Settings, saved careers and the paywall are cards of the game (switches that demonstrate themselves, careers with worth and a small chart, a gold membership card), and nothing ever freezes without the gold line showing.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)
- 6.1 Launch and title screen. Chosen: **The gold line**. Cold start: a single gold line draws the Ledger mark on black, blooms, and the Home grid assembles card by card out of it, about 1.2 s, while content loads. The very first launch adds a title screen (mark, one line, Start) over drifting gold dust. Returning players go straight to their game. Replace the placeholder app icon to match.
- 6.2 Creating your character and choosing a trade. Chosen: **Your founder card is issued**. One founder card sits at the top and fills in as the player chooses (face, name, country, trade); choices are large picture cards below it with costs that roll. At the end the card is signed and stamped and becomes the profile card (`OwnPlayerCard`).
- 6.3 The founding moment. Chosen: **The company card is struck**. Hold to sign; on release the company's card is made on screen: the name sets in gold letter by letter, the crest lands, the start-up cost rolls out of cash, and the card travels into its place in the Home grid. The first company adds one painting behind it. One founding flow replaces the three existing ones.
- 6.4 The tutorial. Chosen: **Light the way**. The screen dims except the one card to use next, which glows gold with a single line of advice; acting moves the light on. No arrows or blocking overlays, skippable, and a first-week goal card on Home tracks progress. Replaces `CoachMarks` and `GuideMarks`.
- 6.5 Menus: settings, saves, paywall. Chosen: **Part of the game**. Settings are cards that demonstrate themselves (Sounds plays one, Haptics fires one); saved careers are cards with net worth, day and a small chart that grow open; the paywall is a gold membership card. No stock iOS rows, toggles, menus or pickers. Settings confirmations use the toast.

Fixed work from PLAN.md carried out here: one founding flow with one commit and a real moment (6-D, 6-F); no main-thread stall without feedback at New game, Continue and career switch (6-A, 6-B); online startup actions play their success cue after the server answers (6-N).

## Depends on, and what depends on it (stage and package ids)

Depends on (all must be merged before any package here starts):
- Stage 0: 0-A (toolchain, `swiftc -parse` via `native/tools/parse-check.sh`), 0-C2 (`TestHooks`, `TestHookRunner`, `-ui-open`, `-ui-event`, `-ui-slow`, `-ui-reduce-motion`), 0-D (`GalleryCatalog`, the five taps on Version in Settings), 0-E (`FilmTests`, `film-list.txt`, `native/tools/filmstrip.sh`), 0-F (`ScreenShotsTests` sets).
- Stage 1: every token, type role, surface and component of `DESIGN.md` sections 2 to 6 and 12 (`MB.*`, `mbText`, `mbCard`, `mbGlassCard`, `mbFeatureCard`, `mbWell`, `MBGround`, `MBGoldDust`, `MBRays`, `mbScreen`, `MBRow`, `MBChip`, `MBStatusPill`, `MBTag`, `MBSeal`, `MBMoney`, `MBHeroFigure`, `MBRingGauge`, `MBSparkline`, `MBCrestWell`, `MBPortrait`, `MBEmptyState`, `MBSkeletonCard`, `MBSwitch`, `MBSlider`, `MBSegmented`, `MBField`, `MBIcon`, `MBIconView`, `MBGlyph`), plus `MBSoundCue`/`MBSound` (decision 1.4).
- Stage 2: `MBMotion`, `MBMotionContext` (`\.mbMotion`), `MBAnimations` (`cardIn`, `cardOut`, `rowStagger`/`mbStagger`, `drawOn`, `sealLand`, `crestPop`, `shake`, `gaugeSettle`), `MBRollingFigure`, `MBDeltaLabel`, `MBFeel`/`MBHaptics`, the three button styles, `MBPressStyle`, `MBHoldButton`, `MBAmbient`, the grow transition and `MBTabHost`.
- Stage 3: 3-A (`GameEngine: Sendable`, cached `loadResources()`, `SaveStore: @unchecked Sendable`), 3-B (`@Observable GameStore`, `ScreenSummary`), 3-E1 (`ArtImage`, `ArtLoaded`, `ArtSource`, `ArtIndex`, `ArtLibrary.premisesSource`), 3-F (`AvatarHead` flattened), 3-J (`LaunchHold`, `SaveWriter.flush() async`, `GameStore.saveForBackground()`), 3-L1 (`Perf`).
- Stage 4: `MBCardGrid` on Home, `HomeSummary` with its `grid: [MBGridItem]`, the Home company card view (DESIGN.md 14.2 names it `CompanyCard`), the Next day bar.
- Stage 5: `MBEventCenter` (`post`, `stage`), `MBToast`/`MBToastHost`, `GameStore.show`/`tell` routed to toasts (no message dropped), `mbSheet`, `MBSheetCenter`, `mbConfirm`, `MBMomentStage` pieces, `MBEvent`.
- Precondition for every package: run `grep -rln "struct MBHoldButton\|struct MBFounderCard\|func mbCard\|struct MBRollingFigure\|final class MBEventCenter\|func mbSheet" native/App/Ledger/Design`. It must list the files of `MBHoldButton`, `mbCard`, `MBRollingFigure`, `MBEventCenter` and `mbSheet` (`MBFounderCard` does not exist yet; 6-E makes it). If one is missing, stop and report which; do not build a local stand-in.

Inside this stage (details in "Order and parallel work"): 6-B needs 6-A; 6-C needs 6-A; 6-D needs 6-B; 6-E needs 6-C and 6-D; 6-F needs 6-D; 6-H needs 6-D; 6-I and 6-K need 6-A; 6-N needs 6-B; 6-O needs every other package.

Depended on by:
- Stage 7: the Startups tab keeps `PendingAction.waitsForAnswer` (6-N); the startup founding and launch moments (7, "the gold card moment for a launch or an exit") reuse `FoundingMoment` pieces and `MBLetterSet` (6-D); `FranchisesView` keeps using `PremisesPicker` (6-D).
- Stage 9: the profile (9.3) shows `MBFounderCard` in stage `.live`, built from `MBFounderCard.Summary.mine(_:store:)` (6-E); the wardrobe keeps the `ownedOnly` parameter of the avatar pickers (6-E).
- Stage 10: the CI guard (10.3) checks the files rebuilt here; the final proof (10.4) replays the films added in 6-O.

## Work packages

Rules for every package:
- Comments say what and why in one or two lines; never name a stage, package, plan, decision or request in code.
- No `Toggle`, `Picker`, `Menu`, `Stepper`, `Slider`, `ProgressView`, `List`, `.sheet`, `confirmationDialog`, `Font.system`, `Color(hex:`, raw corner radius or raw padding number in any file this stage writes (DESIGN.md 1.2 and 15.2).
- Every timed beat uses `MBMotion` curves through `MBMotion.resolved(_:context:)` and `Motion.sleep(_:)` (0-C2) for pauses, so `-ui-slow` stretches it. No `Task.sleep` drives a visible value.
- Views read `@Environment(\.mbMotion)` for Reduce Motion and Low Power; nothing reads `accessibilityReduceMotion` or `isLowPowerModeEnabled`.
- Before every commit: `native/tools/parse-check.sh`. Local commits only on `polish/s6-<id>`; the lead integrates.

---

### 6-A. Async game switches and fuller save summaries
- Goal: Continue, New game, switching or parking a career and restoring a backup never freeze the screen; the gold line covers the wait, and every saved career knows its company, day and recent worth.
- Files:
  - Create: `native/Engine/Tests/LedgerTests/SaveSummaryTests.swift`
  - Change: `native/Engine/Sources/SaveSystem/SaveFormats.swift`, `native/Engine/Sources/SaveSystem/SaveStore.swift`, `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Core/Online/OnlineSession.swift`, `native/App/Ledger/Features/Start/StartView.swift`, `native/App/Ledger/Features/Phone/SaveSlotsView.swift`, `native/App/Ledger/Features/Phone/SettingsView.swift`, `native/App/Ledger/Features/Root/GameOverView.swift`
  - Delete: none
- Build:
  1. `SaveFormats.swift`, `struct SaveSummary` (line 10): add three stored properties after `savedAt`, each with a default so old saves decode and existing initialiser calls compile: `public var companyName: String? = nil`, `public var day: Int? = nil`, `public var trend: [Double]? = nil`. Comment above them: `// Shown on saved-career cards; older saves decode without them.`
  2. `SaveStore.swift`, `summary(of:trades:now:)` (line 23): pass `companyName: state.liveCompanies.first?.name, day: state.day, trend: Array(state.netWorthHistory.suffix(30))`.
  3. `SaveSummaryTests.swift` (`import XCTest`, `@testable import SaveSystem`): `testOldSummaryDecodes`: decode `{"playerName":"A","countryCode":"GB","week":3,"netWorth":1200,"companies":1,"savedAt":0}` with `JSONDecoder()` and assert `companyName`, `day`, `trend` are nil and `week == 3`. `testSummaryRoundTrips`: encode a `SaveSummary` with `companyName: "Hughes Ltd", day: 4, trend: [1, 2, 3]`, decode, assert equal. Run here: `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter SaveSummaryTests`, then `--filter SaveStoreTests` and `--filter SaveRoundTripTests`.
  4. `GameStore.swift`: NEW `private nonisolated static func buildEngine(_ state: GameState) throws -> GameEngine` that does what `start(with:)` (line 347) does before `ProfileStore.adopt` (`loadResources`, `GameEngine(state:data:events:marketing:)`, `recordDay` when `dayHist` is missing). `start(with:)` calls it and then adopts. Comment: `/// Builds an engine from a saved state; safe off the main thread.`
  5. `GameStore.swift`: make these functions `async`, keeping their names and parameters. Each sets `isLoadingSave = true` as its first line (the property is `private(set)` in this file) and `isLoadingSave = false` on every exit path (use `defer { isLoadingSave = false }` placed after the first line), except `newGame`, which never sets it (the founding moment covers it, 6-D):
     - `func loadCurrent() async`: `save()` is not called (no game is loaded); `await writer?.flush()`; then `let r = await Task.detached(priority: .userInitiated) { Result { try GameStore.buildEngine(saves.load()) } }.value`; on success `ProfileStore.adopt(into: &e)` when not showcase, `engine = e; loadProblem = nil; resetNavigation()`; on failure `noteLoadFailure(error, saves: saves)`.
     - `func switchCareer(to slot: String) async`: `save(); await writer?.flush()`; park and unpark run inside the same detached task as the load (`saves.park(as:)`, `saves.unpark(_:)`, `saves.load()`), returning a small `enum SwitchResult { case engine(GameEngine), refused(String) }` (NEW, private to the file) whose `refused` texts are today's `errorText` strings; on `.engine` do what the sync version did after `start(with:)` (`loadProblem = nil; resetNavigation(); save()`); on `.refused` set `errorText`.
     - `@discardableResult func parkForNewCareer() async -> Bool`: `save(); await writer?.flush()`; `park(as:)` in a detached task; on success `resetNavigation(); engine = nil`.
     - `func quitToMenu() async`: `save(); await writer?.flush(); resetNavigation(); engine = nil`.
     - `func restoreBackup(text: String) async -> String?`: the same checks; `importLegacy`, the slot scan and `park` run in one detached task; the engine is built there with `buildEngine`; the main actor applies it.
     - `@discardableResult func newGame(...) async -> Bool` (same parameters): `RememberedDetails.clearAll()`; build `GameEngine.newGame(...)` in `Task.detached(priority: .userInitiated)`; on the main actor `ProfileStore.adopt`, the `SeasonModel.shared.succeed` line, `engine = e; loadProblem = nil; resetNavigation(); save()`; return `true`. On failure set `errorText = "Could not start a game: \(error)"` and return `false`.
     The `careerName` read (`SaveStore.cleanSlotName(...)`) happens on the main actor before the detached task and is passed in as a `String`.
  6. Callers, minimal edits only (later packages rebuild these screens):
     - `StartView.swift:33`: `Task { await store.newGame(...) ; ads.resetForNewSave() }`. `:92` and `:156`: `Task { await store.loadCurrent() }` (keep the `summary = store.currentSaveSummary()` after the await).
     - `SaveSlotsView.swift:103`: `Task { if !(await store.parkForNewCareer()) { store.show(...) } }`. `:109`: `Task { await store.switchCareer(to: r.id); reload() }`. `:152`: `Task { if let problem = await store.restoreBackup(text: text) { ... } else { ... }; reload() }`.
     - `SettingsView.swift:167` and `:174`: `Task { await store.quitToMenu() }` (inside the existing `Task` at 174, `await store.quitToMenu()`).
     - `GameOverView.swift:58`: `Task { await store.quitToMenu() }`.
     - `OnlineSession.swift:262`: `notice = await store.restoreBackup(text: json) ?? ...`.
- Beats: none of its own; the wait is shown by `LaunchLine` (6-B) while `isLoadingSave` is true.
- Reduce Motion: not applicable.
- Do not: call `writer?.flush()` (synchronous) anywhere in these functions; touch `engine` from the detached task; change `loadInitialSave` (3-J owns it, it already runs off main); change any engine rule or the save `version`; add a second loading flag (one `isLoadingSave` covers launch and every switch).
- Bugs to fix in passing:
  - `Core/GameStore.swift:304-309` (`loadCurrent`), `:370-378` (`switchCareer`), `:382-391` (`parkForNewCareer`), `:402-413` (`newGame`), `:416-439` (`restoreBackup`), `:446` (`quitToMenu`): resource decode, engine build and file moves on the main thread with no feedback.
  - `Engine/Sources/SaveSystem/SaveStore.swift:23-26`: the summary carries no company name, day or trend, so a saved career is three numbers (map: StartView save summary).
- Proof: `swift test --filter SaveSummaryTests` passes here (paste the summary line). CI app-build green. Film `testF61_ContinueVeil` (6-O): after tapping Continue no frame between the tap and Home lacks the gold mark.
- Size: M

---

### 6-B. Launch: the gold line and the arrival
- Goal: every cold start draws the Ledger mark in one gold line on black, and the game (Home, or the title screen) assembles out of it; every top-level change cross-fades instead of cutting.
- Files:
  - Create: `native/App/Ledger/Features/Root/LaunchLine.swift`
  - Change: `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/LedgerApp.swift`, `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Design/Components/MBCardGrid.swift`, `native/App/Ledger/Design/Icons/MBGlyph.swift`, `native/App/Ledger/Assets.xcassets/LaunchBackground.colorset/Contents.json`
  - Delete: `native/App/Ledger/Features/Root/LaunchHold.swift` (made by 3-J)
- Build:
  1. `MBGlyph.swift`: if `MBGlyph.ledgerMark` (or `MBIcon.ledgerMark`) already has a path, use it unchanged and skip this step. Otherwise give `.ledgerMark` the 24-unit path `M7 3.5 V17.5 Q7 19.5 9 19.5 H21` (a capital L whose foot runs on as an underline; one continuous stroke, round caps and joins).
  2. `LaunchBackground.colorset/Contents.json`: set the components to `#090807` (`MB.groundDeep`): `"red" : "0.035", "green" : "0.031", "blue" : "0.027"`. The system launch screen then matches the first frame of `LaunchLine`.
  3. `LaunchLine.swift` (NEW): `@MainActor @Observable final class LaunchState` with `static let shared = LaunchState()`, `var phase: Phase = .drawing` (`enum Phase { case drawing, holding, revealing, done }`), `var arrivalPending = true`, `var playedThisProcess = false`. Comment: `/// The launch sequence's state: the gold mark covers loading once per process, then hands over to the screen beneath.`
     `struct LaunchLine: View` (NEW) reads `@Environment(GameStore.self) private var store`, `@Environment(\.mbMotion) private var motion`. Layers, bottom to top: `MB.groundDeep` full screen ignoring safe areas (opacity animated, step 4); the mark: `MBIconView(.ledgerMark, size: 96, color: MB.brassHi)` drawn as a stroked `Path` from the glyph with `trim(from: 0, to: drawn)`, stroke 2 pt, round caps, centred horizontally, its centre at 40% of the screen height (`MarkPosition.centreY = 0.40`, a NEW static used by the title screen too); a bloom: the same path with `.shadow(color: MB.brassHi.opacity(bloom), radius: 20)` where only the opacity of the shadow's layer animates (the shadow is drawn once; `bloom` drives `.opacity` of a pre-blurred copy, per DESIGN 7.10 rule 1).
     Accessibility: `.accessibilityElement()`, label "Loading your game" while `store.isLoadingSave`, otherwise hidden.
  4. Sequence (a `.task` on `LaunchLine`; every pause through `Motion.sleep`):
     - Draw: `withAnimation(MBMotion.resolved(.easeOut(duration: 0.55), context: motion)) { drawn = 1 }` starting at 50 ms.
     - At 600 ms: if `store.isLoadingSave` is still true, `phase = .holding`: the mark's opacity breathes 0.7 to 1.0 on a 1.2 s `easeInOut` repeat (a `phaseAnimator([0.7, 1.0])`, paused when `motion.lowPower`: then it stays at 1.0) until `isLoadingSave` turns false (`.onChange(of: store.isLoadingSave)`), then continue at the 600 ms beat.
     - Bloom: `bloom` 0 to 0.6 over 200 ms `easeOut`, then 0.6 to 0 over 200 ms `easeIn`.
     - Reveal at 700 ms: `phase = .revealing`; the `MB.groundDeep` layer and the mark fade to 0 over 200 ms; the content beneath plays its arrival (step 6).
     - At 1,200 ms: `phase = .done`, `playedThisProcess = true`. At 1,700 ms: `arrivalPending = false`.
  5. `RootView.swift` body becomes, in this order (keep every modifier below the `Group` that stages 1 to 5 left, minus the two lines named in "Do not"):
     ```swift
     ZStack {
         Group {
             if let e = store.engine, !store.isLoadingSave {
                 if e.state.isGameOver || TestHooks.shared.showGameOver { GameOverView(engine: e) } else { GameShell() }
             } else if !store.isLoadingSave {
                 StartView()
             }
         }
         .environment(\.mbArrival, LaunchState.shared.arrivalPending)
         if LaunchState.shared.phase != .done || store.isLoadingSave { LaunchLine().transition(.opacity) }
     }
     .animation(MBMotion.resolved(MBMotion.fade, context: motion), value: store.isLoadingSave)
     ```
     The terms check moves into `StartView` (6-C), so `RootView` no longer reads `termsAccepted`. When `isLoadingSave` turns true again after launch (Continue, career switch, restore), `LaunchState.shared.phase` is set back to `.drawing` and `arrivalPending` to `true` by an `.onChange(of: store.isLoadingSave)` in `RootView` (when the new value is true), so the same sequence plays and the new game arrives the same way.
  6. `MBCardGrid.swift`: NEW environment key `\.mbArrival: Bool` (default false; `private struct MBArrivalKey: EnvironmentKey`), declared in this file with the comment `/// True while the launch line hands over: the grid's cards arrive one after another instead of all at once.` In `MBCardGrid`, add `@Environment(\.mbArrival) private var arriving` and `@State private var arrived = false`. When `arriving` is true on first appearance, each cell `i` (in array order) starts at the `cardIn` start state (opacity 0, offset y 24, scale 0.96) and animates to rest with `MBMotion.enter` delayed `0.06 * min(i, 7)` seconds; then `arrived = true`. When `arriving` is false, cells show at rest. Under Reduce Motion all cells fade in together over 0.15 s.
  7. `GameStore.swift`, `loadInitialSave()` (after 3-J): as its last line call `showReturnRecap()`, so the "since you left" recap is asked for once the save has loaded (today it is asked only on `.active`, before the save exists, and is lost).
  8. `LedgerApp.swift`: delete the `UITabBarAppearance` block (lines 22-31) and the `UITableViewCell.appearance()` line (line 40); keep `UINavigationBarAppearance` only if `grep -rn "navigationTitle" native/App/Ledger` still lists a screen, otherwise delete it too and the `serif` constant. Remove `.tint(Theme.gold)` if stage 1 has not replaced it (use `.tint(MB.brass)`), and `.toggleStyle(LedgerToggleStyle())` if `LedgerToggleStyle` no longer exists.
- Beats (cold launch; times from the first frame):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `MB.groundDeep`, nothing else (matches the system launch colour) | none | none |
  | 50 | Gold line draws the mark, trim 0 to 1 over 550 ms `easeOut` | none | none |
  | 600 | If loading: the mark breathes (1.2 s cycle) until loaded, then continue | none | none |
  | 600 | Bloom rises 200 ms, falls 200 ms | none | none |
  | 700 | Black and mark fade out 200 ms; Home cards arrive `cardIn` 60 ms apart (at most 8 steps), or the title screen's line and Start arrive (6-C) | none | none |
  | 1,200 | Done | none | none |
- Reduce Motion: the mark fades in over 0.15 s (no trim), holds while loading at full opacity, then the black and the mark fade out over 0.15 s while the whole screen beneath fades in over 0.15 s.
- Do not: play a haptic or a sound at launch (DESIGN 8.4 rule 4, no appear cue); keep `ProgressView` anywhere; keep `.transaction { t in if reduceMotion { t.animation = nil } }` (`RootView.swift:106`) or the Low Power `disablesAnimations` line (`:121`) if stage 2 left them; start the arrival while `isLoadingSave` is true; animate the bloom's shadow radius (only opacity).
- Bugs to fix in passing:
  - `Features/Root/RootView.swift:93-99`: hard cuts between terms, loading, start and game.
  - `LedgerApp.swift:22-31`, `:40`: dead `UITabBar` and `UITableViewCell` appearance code.
  - `LedgerApp.swift:70` with `Core/GameStore.swift:181`: the return recap is requested before the save has loaded on a cold start and never again.
  - `Assets.xcassets/LaunchBackground.colorset`: #0F1011 does not match the first frame.
- Proof: film `testF60_LaunchLine` (6-O; launch `-showcase -ui-calm -ui-slow 4`): the frames show black, then the mark drawing left to right, the bloom, then Home's cards appearing one after another top to bottom (at least four distinct frames where a lower card is still missing while an upper one is present). Film `testF64_LaunchReduced` (`-ui-reduce-motion YES`): no partial mark in any frame.
- Size: M

---

### 6-C. Title screen and terms
- Goal: the first thing a new player sees is the mark, one line and Start over drifting gold dust; the legal page follows as a calm card with one button; a returning player who left to the menu sees their career as a card.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Start/StartView.swift` (rewritten whole), `native/App/Ledger/Features/Online/TermsView.swift` (rewritten whole)
  - Delete: `native/App/Ledger/Assets.xcassets/Onboarding` (the folder with `onboarding.1` to `onboarding.4`)
- Build:
  1. `StartView.swift` keeps `struct StartView: View` with no parameters. NEW `private enum Phase { case title, terms, founder }`, `@State private var phase: Phase = .title`. NEW `private static let countryBook: [Country] = (try? CountryBook.bundled().countries) ?? []` (decoded once per process, not per construction). `@State private var summary: SaveSummary?` filled in `.task` with `store.currentSaveSummary()`. Delete `StartPictures`, `promises`, `problemCard`, `saveSummary`, `primaryButtons`.
  2. Phase changes run inside `withAnimation(MBMotion.enter)`; each phase view has `.transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 24)).combined(with: .scale(scale: 0.96)), removal: .opacity))`; under Reduce Motion `.transition(.opacity)` with `MBMotion.fade`.
  3. Title phase layout (`titleBody`), bottom to top:
     - `MB.groundDeep` full screen; `MBGoldDust` far layer; `MBGoldDust` front layer (both decorative, `accessibilityHidden(true)`). They run only while `MBAmbient.isRunning`.
     - The mark: `MBIconView(.ledgerMark, size: 96, color: MB.brassHi)`, centre at `MarkPosition.centreY` (6-B) of the screen height, so it sits exactly where the launch line drew it; under it at `MB.Space.m`: the word "Ledger" in `momentTitle`, `MB.ink`, trait `.isHeader`.
     - One line: "A business tycoon game, played one day at a time." `body`, `MB.inkSoft`, centred, `.padding(.horizontal, MB.Space.xl)`, at `MB.Space.m` under the word.
     - Settings: `MBRoundButton(icon: .settings, label: "Settings")` at the top-right, `MB.Space.page` in, opens `mbSheet(isPresented: $showSettings, title: "Settings", detent: .full) { SettingsView(embedded: true) }`.
     - Bottom (a `Spacer` above it, `.padding(.bottom, MB.Space.xxl)` from the safe area, side padding `MB.Space.page`), one of three bodies:
       - No save (`!store.hasSavedGame`) and no `store.loadProblem`: `Button("Start")` with `MBPrimaryButtonStyle(size: .large)`, identifier `start-new`. It breathes (`breathe`, DESIGN 7.8). Tap: `phase = Terms.accepted ? .founder : .terms`.
       - Save present: a career card (`mbCard`, full width) above the buttons: `name` the player name, `caption` the company name (`summary.companyName`, hidden when nil), a row with `MBMoney(amount: summary.netWorth, currency: <currency of summary.countryCode>, role: .cardFigure, kind: .amount)` at the left and `MBSparkline(points: summary.trend ?? [], tone: <gain when last > first, loss when lower, else nil>)` 64 x 30 at the right (hidden when fewer than 2 points), then `caption` "Week \(week + 1) · Day \((day ?? 0) + 1) · saved \(savedAt relative)". Currency: `Self.countryBook.first { $0.code == summary.countryCode }.map { Currency(country: $0, rates: ExchangeRates()) }`, built once in the `.task`, stored in `@State`. Buttons: `Button("Continue")` `MBPrimaryButtonStyle(size: .large)`, identifier `start-continue`, action: if `!Terms.accepted` then `phase = .terms` (with `continueAfterTerms = true`), else `Task { await store.loadCurrent() }`; under it `Button("New game")` `MBSecondaryButtonStyle(size: .regular)`, identifier `start-new`, which sets `pending = PendingAction(title: "Start a new game?", message: replacedLine + " The copy before it is kept as a backup file, but the game will no longer open it.", button: "Start new game", alwaysAsk: true, run: { phase = Terms.accepted ? .founder : .terms })` shown by `.mbConfirm($pending)`.
       - Load problem: `MBEmptyState(drawing: .error, title: "Your save could not be opened. " + problem, action: ("Try again", { Task { await store.loadCurrent(); summary = store.currentSaveSummary() } }))` (use the initialiser stage 1 built for `MBEmptyState`; the text and action are these), then the `New game` secondary button as above.
     - The title's arrival: when `LaunchState.shared.arrivalPending` is true (cold start), the mark is already drawn by `LaunchLine`; the word, the line, the career card and the buttons arrive with `cardIn`, 60 ms apart, from 700 ms. When the title appears later (quit to menu, park), the mark draws itself (trim 0 to 1, 0.55 s `easeOut`, 2 pt stroke as in 6-B), then the rest arrives the same way 100 ms after the mark completes.
  4. Terms phase: `TermsView(onAccept: { phase = continueAfterTerms ? .title : .founder; if continueAfterTerms { Task { await store.loadCurrent() } } })`.
  5. Founder phase: `NewPlayerSetup(onClose: { phase = .title }, begin: ...)` stays wired as today until 6-E replaces it with `FounderSetupScreen`; keep `begin(...)` calling `store.newGame` (async, 6-A) without the `replacingSave` confirm (the confirm now happens on the New game button, step 3).
  6. `TermsView.swift` rewrite. Keep `enum Terms` unchanged. `struct TermsView: View { var onAccept: () -> Void }` (the `name` state, `nameReady`, `nameProblem` and the `ProfileLocal.shared.setName` call are removed: the founder card asks for the name once, 6-E).
     - `.environment(\.mbAccent, MBAccent.passport)`; ground `MBGround()`.
     - `MBScroll` content: header row: `MBIconView(.ledgerMark, size: 28, color: MB.brass)` inside a 44 pt `mbWell` circle, then "Before you start" in `screenTitle` (trait `.isHeader`); then one `mbCard` holding the five `Terms.sections`: each title `name`, text `body` in `MB.inkSoft`, separated by `MBHairline`; then a row of two links styled `MBQuietButtonStyle`: "Full terms" (`LedgerLinks.terms`) and "Privacy" (`LedgerLinks.privacy`), each a `Link` with that button style.
     - Pinned footer (`safeAreaInset(edge: .bottom)`): `caption` "By continuing you confirm you are 18 or older." centred in `MB.inkSoft`, then `Button("Accept and continue")` `MBPrimaryButtonStyle(size: .large)`, identifier `terms-accept`, action `Terms.accept(); onAccept()`. The button's own release plays `pressMain` and `tapMain`.
     - Arrival: the card and footer arrive with `cardIn` 60 ms apart.
- Beats (first launch, continuing from 6-B):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 700 | "Ledger" rises with `cardIn` under the mark | none | none |
  | 760 | The line arrives with `cardIn` | none | none |
  | 820 | Start arrives with `cardIn`, then breathes (4.2 s cycle) | none | none |
  | 700 onward | Gold dust drifts (far 14 s, front 9 s) | none | none |
  | tap Start | Title leaves (opacity), terms arrive (`MBMotion.enter`) | `pressMain` | `tapMain` |
- Reduce Motion: every arrival is one 0.15 s fade of the whole phase; no dust drift (dust drawn still); Start does not breathe.
- Do not: show any form field on the terms page; bring back `StartPictures` or a carousel; use `Theme.page` bars over the ground; decode `countries.json` in `body` or in a stored property of the view; call `store.loadCurrent()` without `await`; play a sound when the title appears.
- Bugs to fix in passing:
  - `Features/Online/TermsView.swift:24` (passport ground #15121A unlike the game), `:62` (username asked here and again on the avatar step), `:70` ("Usernames are unique" with no server check), `:84` (button opacity jump).
  - `Features/Start/StartView.swift:18` (`CountryBook` decoded on every construction), `:175` (`StartPictures.ready` resolves four images per body pass), `:126-147` (save summary of three numbers), `:107` (opaque bar cuts across the photo).
  - `Features/Start/StartView.swift:167-211`: four 1170 x 1600 JPEGs decoded at full size for a 420 pt view (deleted with the carousel).
- Proof: screenshots `S60-title` (launch `-showcase -ui-first-launch`, 6-O): black ground with dust, the gold mark, "Ledger", the line, one gold Start button, a round settings button, nothing else; `S61-terms` (tap `start-new`): one card of terms, two quiet links, the age line and one button, no text field; `S62-title-saved` (launch `-showcase -ui-open title`): the career card with net worth, sparkline and "Week n · Day d".
- Size: M

---

### 6-D. Founding kit and the founding moment
- Goal: founding a company always ends the same way: hold to sign, the company card is struck (name in gold letter by letter, crest, seal, the cost rolling out of cash) and flies into its place on Home.
- Files:
  - Create: `native/App/Ledger/Features/Founding/CompanyFounding.swift`, `native/App/Ledger/Features/Founding/FoundingCenter.swift`, `native/App/Ledger/Features/Founding/FoundingMoment.swift`, `native/App/Ledger/Features/Founding/SalesChannelPicker.swift`, `native/App/Ledger/Features/Founding/PremisesPicker.swift`, `native/App/Ledger/Design/Motion/MBLetterSet.swift`
  - Change: `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/Features/Phone/StartCompanyView.swift` (remove `SalesChannelWords` and `SalesChannelPicker`, lines 318-346), `native/App/Ledger/Features/Phone/NewCompanyStart.swift` (remove `PremisesPicker`, lines 220-269), the Home company card file from stage 4 (find it with `grep -rln "struct CompanyCard: View" native/App/Ledger/Features/Home`)
  - Delete: none
- Build:
  1. `MBLetterSet.swift` (NEW): `struct MBLetterSet: TextRenderer, Animatable` with `var progress: Double` (0 to 1) and `var animatableData: Double { get { progress } set { progress = newValue } }`. `draw(layout:in:)`: count every `slice` of every `run` of every `line` (`n`); for slice `i`, `let t = min(1, max(0, progress * Double(n) - Double(i)))`; draw it with `ctx.opacity = t` and translated by `y = (1 - t) * 6`. Comment: `/// Sets a line of text letter by letter as progress goes from 0 to 1.` Helper `extension View { func mbLetterSet(_ progress: Double) -> some View { textRenderer(MBLetterSet(progress: progress)) } }`. Timing rule used everywhere: duration = 0.03 s x letter count, at most 0.72 s, linear. Under Reduce Motion callers set `progress = 1` with a 0.15 s fade of the whole text.
  2. `CompanyFounding.swift` (NEW), the one commit for every later company:
     ```swift
     /// What a founding needs to be committed, whatever screen prepared it.
     struct FoundingRequest: Equatable { var tradeID: String; var cityID: String; var size: Double?; var name: String; var pick: NewCompanyPlan.Pick?; var choices: SetupChoices }
     enum FoundingResult { case founded(companyID: Int, note: String?), refused(String) }
     @MainActor enum CompanyFounding { static func commit(_ r: FoundingRequest, store: GameStore) -> FoundingResult }
     ```
     `commit` calls `store.act { $0.startCompanyChoosingPremises(tradeID: r.tradeID, cityID: r.cityID, size: r.size, name: r.name.isEmpty ? nil : r.name, pick: r.pick, choices: r.choices) }` and maps the result with one wording:
     - `.success(out)`: `note` is nil, or for `out.premises == .notEnoughCash`: "Founded, but the company could not pay for the place you picked. Choose premises in AirStay."; for `!out.skipped.isEmpty`: "Founded. Left for you to decide: " + the first three `out.skipped` titles joined by ", " + (" and more." when more than three, else "."); for `!out.setupNotes.isEmpty`: "Founded. Some set-up is left (usually cash): see the checklist in the company." (checked in that order, first match wins).
     - `.failure(.banned(why))`: `refused(why)`; `.notYetAvailable`: "This kind of business is coming in a later update."; `.notEnoughCash`: "Not enough cash for the registration costs."; `.notAllowedHere`: "This company can't be started here."; `nil`: "Nothing happened: the game is not ready. Try again."
     `commit` plays no haptic and no sound (the hold button and the moment do).
  3. `FoundingCenter.swift` (NEW):
     ```swift
     /// The founding moment that is on screen, and where its card should land on Home.
     @MainActor @Observable final class FoundingCenter {
         static let shared = FoundingCenter()
         enum Phase { case idle, playing, ready, travelling }
         private(set) var moment: FoundingMoment.Summary?
         private(set) var phase: Phase = .idle
         var engineReady = true            // false while a new game is still being built
         var targets: [Int: CGRect] = [:]  // global frames of Home company cards, by company id
         private(set) var arriving: Int?   // the company whose Home card is hidden until the travelling card lands
         var isActive: Bool { moment != nil }
         var holdsSetup: Bool { moment?.first == true }  // the new-game screens stay under the stage until it leaves
         func begin(_ m: FoundingMoment.Summary)
         func attach(companyID: Int)       // sets moment?.companyID once the engine has made the company
         func choreographyDone()           // phase = .ready
         func leave(store: GameStore)      // phase = .travelling, arriving = companyID, store.selectTab(.company)
         func landed()                     // moment = nil, phase = .idle, arriving = nil
     }
     ```
     `begin` calls `MBEventCenter.beginTask("founding")` and `landed` calls `MBEventCenter.endTask("founding")` (see "Needed from DESIGN.md": the founding flow holds the event queue, DESIGN 10.2 line 3).
  4. `FoundingMoment.swift` (NEW): `struct FoundingMoment: View` and nested `struct Summary: Equatable` with: `companyName: String`, `tradeID: String`, `tradeName: String`, `cityName: String`, `cost: Double`, `cashBefore: Double`, `cashAfter: Double`, `loan: Double`, `currency: Currency`, `dateText: String`, `first: Bool`, `companyID: Int?`, `opensLine: String` ("Opens today" for the first company, "Opens when set-up is done" for later ones). Painting: `first ? "moment.founding" : nil`, shown only when `ArtIndex.has("moment.founding")`.
     Layout, bottom to top (a 390 x 844 screen; other sizes scale as DESIGN 6.9 says for `MBMomentStage`):
     - `MB.groundDeep`; the painting through `ArtImage(source: ArtIndex.url("moment.founding").map { .file($0) }, size: <screen size>, contentMode: .fill)` at opacity 0.55, top-aligned, masked clear from 55% to 85% of the height; centre bloom (`RadialGradient` `MB.brassHi` @26% to `MB.brass` @7% at 0.55 to clear, 250 x 240, centred on the card); `MBRays` (only when `first`); `MBGoldDust` far.
     - `MBTag(text: "Founded · " + dateText)` at y = 78; title "Company founded" in `momentTitle` at y = 113 (gradient text #FFFDF7 to #EBDCBC as in DESIGN 6.9).
     - The card: `mbGlassCard()`, width screen - 52, height 300, centred between the title and the copy. On it: one `MBCrestWell` 78 centred on the top edge, overlapping it by half, showing `ArtIndex.url("trade.\(tradeID)")`; `MBSeal(text: "Founded")` centred at y = 21 below the crest's bottom edge; the company name in `momentTitle` with gradient text #FFFFFF to #F1E3C3, centred at y = 70, `lineLimit(1)`, `minimumScaleFactor(0.7)`, drawn with `.mbLetterSet(nameProgress)`; `overline` "Start-up cost" in `MB.brass` at y = 120; the cost as `MBRollingFigure(value: costShown, currency: currency, role: .displayFigure, kind: .cost)` (roll from 0, `.easeOut(duration: 0.7)`, DESIGN 7.6 moment rule); the underline (DESIGN 6.9 recipe, 270 wide, glint at its tip); a bottom `mbWell` (58 high) with two sides: left `caption` "Your cash" over `MBRollingFigure(value: cashShown, currency: currency, role: .smallFigure, kind: .amount)` rolling from `cashBefore` to `cashAfter`; right `caption` cityName over `caption` opensLine. When `loan > 0` a `caption` line under the well: "The bank lends " + money(loan) + ".".
     - `MBGoldDust` front; copy in `body` weight 500, `MB.inkSoft`, names and figures in `bodyStrong` `MB.ink`, centred, side margins 30 pt (a named constant `copyInset` in the file, as DESIGN 6.9 measures it): "**{companyName}** opens in **{cityName}**. **{money(cashAfter)}** stays in your account."; Continue: `Button("Continue")` `MBPrimaryButtonStyle(size: .large)` with the trailing arrow circle, identifier `founding-continue`, 50 pt above the bottom. While `FoundingCenter.shared.engineReady` is false the button shows its loading state (three dots) and is disabled.
     - Accessibility: modal (`.isModal`), focus on the title; the card is one element: "Company founded. {companyName}, {tradeName} in {cityName}. Start-up cost {spoken cost}. {spoken cashAfter} stays in your account."; then Continue.
  5. Choreography (`FoundingMoment.task`, starting when the view appears; a tap anywhere before it ends jumps to the last frame with a 0.15 s fade and calls `choreographyDone()`): see Beats. At its end `FoundingCenter.shared.choreographyDone()`.
  6. Leaving and travel (Continue, or a tap anywhere once `phase == .ready` and `engineReady`): `FoundingCenter.shared.leave(store:)`. Tag, title, seal, copy, dust and Continue fade out over 0.2 s. The card waits up to 400 ms for `targets[companyID]` (a frame published by the Home card, step 8). With a frame: the card moves and scales from its own frame to that frame over 0.42 s on `MBMotion.zoom` (`scaleEffect` and `offset` only; its corner radius steps from `MB.Radius.stage` to `MB.Radius.card` by cross-fading two clip shapes); the `MB.groundDeep` stage fades from 1 to 0 over 0.3 s starting at the same time, revealing Home. At the end: the travelling card fades out over 0.15 s while the real Home card (hidden while `arriving == companyID`) fades in; `MBHaptics.play(.close)`; `FoundingCenter.shared.landed()`. Without a frame after 400 ms: the card shrinks to scale 0.2 toward the centre of the Home tab item (the `MBTabBar` item frame, read from the `coachAnchor(.tabItem(AppTab.company.rawValue))` anchor, 6-H keeps it) on `MBMotion.zoom`, opacity to 0 over its last 30%, then `landed()`.
  7. `RootView.swift`: on the outer `ZStack` (6-B), add as its top layer `if FoundingCenter.shared.isActive { FoundingMoment().transition(.identity).zIndex(10) }`, and in the content `Group` change the game condition to `if let e = store.engine, !store.isLoadingSave, !FoundingCenter.shared.holdsSetup || FoundingCenter.shared.phase == .travelling`. This keeps the new-game screens under the stage until Continue, then puts Home under the travelling card.
  8. Home company card (stage 4's `CompanyCard` file): add one modifier on the card's outermost view: `.foundingArrival(companyID: summary.id)`. Define it in `FoundingCenter.swift`: `extension View { func foundingArrival(companyID: Int) -> some View }` that (a) reports the card's global frame with `onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { FoundingCenter.shared.targets[companyID] = $0 }` only while `FoundingCenter.shared.isActive`, and (b) applies `.opacity(FoundingCenter.shared.arriving == companyID ? 0 : 1)`. Comment: `/// Lets a freshly founded company's card land exactly where Home will draw it.`
  9. `SalesChannelPicker.swift` (moved here from `StartCompanyView.swift`, same name and signature `SalesChannelPicker(tradeID: String, channel: Binding<SalesChannel>)`, `SalesChannelWords` moved with it). New look: nothing when `SalesChannel.options(tradeID:)` has one option. Otherwise `cardTitle` "How you sell", `caption` in `MB.caution` "Chosen once: it cannot be changed after the company starts.", then two picture cards side by side (each `.half`, height 156, `mbCard`): a 44 pt `mbWell` circle with `MBIconView(.cart, size: 22, color: MB.brass)` for `.consumers` or `MBIconView(.handshake, size: 22, color: MB.brass)` for `.business`; title `name` (`o.title`); the two pitch lines of `SalesChannelWords.pitch(o)` in `caption`. Selected card: edge `MB.selectedEdge` 1.5 pt with `MB.glowSelected`, the well filled `MB.selectedTop` to `MB.selectedBottom`. Tap: haptic `select`, sound `select`, selection animates with `MBMotion.pill`. Identifiers `sell-channel-<rawValue>` kept. Accessibility: each card a button with `.isSelected` when chosen, label "{title}. {pitch}".
  10. `PremisesPicker.swift` (moved here from `NewCompanyStart.swift`, same name and signature `PremisesPicker(plan: NewCompanyPlan, cur: Currency, rentIndex: Binding<Int?>, buying: Binding<Bool>)`, so `FranchiseBrandsView.swift:398` keeps compiling). New look:
      - `.none`: one `mbCard` with `caption` "This trade needs no fixed premises, so there is no rent to pay."
      - `.home`: one `mbCard` with `name` "Starts at home" and `caption` "No rent, no deposit. From four people morale and quality slip until you move into a workshop or office. You can move later under Operations."
      - `.place`: a horizontal `ScrollView` of premises cards (each 220 x 236, `mbCard`, `MBPictureBand` 84 high with `ArtImage(source: ArtLibrary.premisesSource(ArtLibrary.premisesKey(kind: <the trade's premisesKind>, squareMetres: o.squareMetres, variant: o.index)), size: CGSize(width: 220, height: 84))`, kind line = `o.landlord`); under the band: `name` `o.name`; `caption` "\(Int(o.squareMetres)) m² · \(money(o.monthlyRent)) a month"; `MBMoney(amount: buying && chosen ? o.buyUpfront : o.rentUpfront, currency: cur, role: .rowFigure, kind: .cost)` with `micro` "up front". The chosen card has the selected edge. Under the scroller: `MBSegmented(selection: buyingBinding, items: o.canBuy ? [false, true] : [false], style: .tabs)` titled "Rent" / "Buy" (shown only when the chosen place can be bought), then one `caption` with the mode note (today's `modeNote` text, unchanged), then, when `rentIndex == nil`, `caption` in `MB.inkFaint` "Nothing picked: the standard middle place is rented."
      - The trade's premises kind is read once in `.task(id: plan.tradeID)` from `store.engine?.data.catalog[plan.tradeID]?.premisesKind` into `@State`, never in `body` per card.
- Beats (the founding moment; t = 0 when the hold lands for a later company, or when the founder card has been stamped for the first company, 6-E):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Stage fades in from `MB.groundDeep` over 250 ms; painting to 0.55 over 400 ms (first company only); bloom rises 400 ms; dust starts | (`holdLand` already played by `MBHoldButton`) | (`stamp` already played by `MBHoldButton`) |
  | 150 | Tag drops in (y -10, `MBMotion.enter`); title rises 12 pt and fades in | none | none |
  | 350 | Card: scale 0.94 to 1, y 24 to 0 (`MBMotion.enter`); gold edge draws from the top centre both ways (`trim`, 0.5 s `MBMotion.draw`) | none | none |
  | 600 | `crestPop` for the single crest | none | none |
  | 850 | Name sets letter by letter (`MBLetterSet`, 30 ms a letter, at most 720 ms) | none | `signature` (later companies only; the first company's signature played on the founder card) |
  | 850 + letters | `sealLand` of "Founded" | `sealThud` | `stamp` |
  | +150 | "Start-up cost" fades in; cost rolls 0 to cost and cash rolls cashBefore to cashAfter (700 ms `easeOut`) | none | none |
  | +900 | Underline draws left to right (200 ms), glint rides its tip | none | none |
  | +1,100 | Bottom well contents fade in (150 ms) | none | none |
  | +1,300 | Copy fades in (200 ms); Continue arrives with `cardIn` and breathes | none | none |
  | Continue | Parts fade 200 ms; card travels 420 ms `MBMotion.zoom` to its Home card; stage fades 300 ms | `pressMain` (button) | `tapMain` (button) |
  | +420 | Travelling card hands over to the real Home card (150 ms cross-fade) | `close` | none |
- Reduce Motion: the stage and the final frame of the card fade in together over 0.15 s (name complete, figures at their final values, no dust drift, no rays turning); `sealThud` with `stamp` still play 150 ms after it appears (plus `signature` 150 ms before them for a later company). Continue fades the stage out over 0.15 s with no travel; the Home card appears in place.
- Do not: play `momentRise` (DESIGN 10.4 names `holdLand`, `sealThud` for founding); fly coins or notes; animate the card's frame size or corner radius (scale and offset only, DESIGN 7.10); show the painting when the file is missing or for a later company; let a toast, a moment or an alarm cover the founding (the task holds the queue); call `CompanyFounding.commit` from the moment (the flow commits before the moment starts).
- Bugs to fix in passing:
  - `Features/Phone/NewCompanyOnePage.swift:7-36`, `StartCompanyConfirm.swift:162-179`, `NewCompanyStart.swift:200-215`: three copies of the commit switch with different words ("Registered", "Started") and landings; replaced by `CompanyFounding.commit`.
  - `Core/GameStore.swift:666-673`: the founding success line was dropped; the moment replaces it and warn notes go to a toast (6-F step 9).
  - `Features/Phone/NewCompanyStart.swift:231, 234, 253`: `PremisesPicker` used popup typography (`popupText`) on full screens; `NewCompanySetupView.swift:175-204` near-duplicate `placePicker` (deleted in 6-F).
- Proof: film `testF62_FoundingMoment` (6-O; launch `-showcase -ui-calm -ui-event founding -ui-slow 4`): frames show the stage fading in, the card rising, the crest landing, the company name gaining letters across at least five frames, the Founded seal landing, the cost rolling, then after the scripted Continue tap the card shrinking toward a Home company card; film `testF63_FoundingMomentReduced` (`-ui-reduce-motion YES`): the first frame with the card already shows the full name and final cost. Screenshot `S70-founding-moment` at its rest frame.
- Size: L

---

### 6-E. The founder card and the new career
- Goal: a new career is one card filling in front of the player (face, name, country, trade) from large picture cards whose costs roll, and holding to sign signs and stamps it before the first company is struck.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBFounderCard.swift`, `native/App/Ledger/Features/Start/FounderSetupScreen.swift`
  - Change: `native/App/Ledger/Features/Start/StartView.swift`, `native/App/Ledger/Features/Cosmetics/AvatarPickers.swift`, `native/App/Ledger/Features/Profile/OwnPlayerCard.swift`
  - Delete: `native/App/Ledger/Features/Start/NewPlayerSetup.swift`, `native/App/Ledger/Features/Start/AvatarSetupStep.swift`
- Build:
  1. `MBFounderCard.swift` (NEW), DESIGN 6.11:
     ```swift
     /// The player's founder card: issued during a new career, shown alive on the profile.
     struct MBFounderCard: View {
         struct Summary: Equatable {
             var name: String; var look: AvatarLook?; var flag: String; var country: String
             var tradeLine: String; var founderSince: String
             var netWorth: Double?; var currencyCode: String?; var level: Int?; var trophies: [String]
         }
         enum Stage: Equatable { case blank, filling, signed, stamped, live }
         var summary: Summary
         var stage: Stage
     }
     ```
     Anatomy exactly as DESIGN 6.11: aspect 1.586 : 1, width = container width (callers pass screen - 32), radius `MB.Radius.card`; fill = `mbGlassCard` layers 1, 2 and 5 plus a guilloche (24 concentric `MB.brass` @6% ellipses in one `Canvas`, rasterised once per size); left: `AvatarHead(look:size:)` 96 in a circle with a level ring (`MB.Stroke.rim`, track `MB.brassHi` @16%, fill `MB.brassHi`) only when `level != nil`; right column: name `screenTitle`, "{flag} {country}" `caption`, tradeLine `caption`, "Founder since " + founderSince `micro`; bottom strip (only in `.live`): `MBMoney(netWorth, role: .cardFigure)`, "Level n" `caption` in `MB.brass`, up to 6 trophy thumbnails 28 pt radius `MB.Radius.slot`; bottom-right the `.ledgerMark` at 22 pt in `MB.brass` @40%.
     - Empty fields (`.blank`, and any empty field in `.filling`): a dashed `MB.hair` rounded outline (dash 4 on 4) at the field's size; the portrait outline is a dashed circle.
     - Filling: a field that gains a value sets in with `rowStagger` (opacity 0 to 1, y 8 to 0, `MBMotion.enter`); the name sets with `MBLetterSet` (30 ms a letter); a portrait change cross-fades over 0.15 s.
     - Signed: a signature path draws across the bottom strip from the left (a fixed cubic `Path` in a 220 x 28 box: `M0 20 C 30 2, 50 30, 80 14 S 130 4, 160 18 S 200 26, 220 10`, stroke 1.6 pt `MB.brassHi`, round caps), `trim` 0 to 1 over 0.6 s `MBMotion.draw`; sound `signature` at its start.
     - Stamped: `MBSeal(text: "Founder")` lands at the card's top-right, 14 pt in, with `sealLand` (haptic `sealThud`, sound `stamp`).
     - Live: the `sheen` loop (DESIGN 7.8) on the card.
     - Accessibility: one element, "Founder card. {name}, {country}, {tradeLine}." plus ", level {n}, net worth {spoken}" in `.live`.
  2. `OwnPlayerCard.swift`: NEW `@MainActor static func founderSummary(_ e: GameEngine, store: GameStore) -> MBFounderCard.Summary` in the existing enum next to `mine(...)`: name `ProfileLocal.shared.name`, look `ProfileLocal.shared.avatar`, flag and country from `e.homeCountry`, tradeLine = the first live company's trade name (`e.data.catalog[c.type]?.name`) or "", founderSince `GameCalendar.dateString(week: 0)`, netWorth `e.netWorth.total` (the value the Home hero uses), currencyCode `e.homeCurrency.code`, level the player level the profile shows today, trophies empty. Stage 9 shows it.
  3. `AvatarPickers.swift`: add `var ownedOnly: Bool = false` to `AvatarFacePicker`, `AvatarHairPicker`, `AvatarOutfitPicker`; when true, each picker drops the rows whose `owned` is false (filter the arrays returned by `ownedFirst` and the skin tone rows). Comment: `// A new player picks from what they own; locked looks are for the wardrobe.`
  4. `FounderSetupScreen.swift` (NEW): `struct FounderSetupScreen: View { var onClose: () -> Void }`. Steps: `enum FounderStep: Int, CaseIterable { case face, name, country, trade, company, sign }`. Start step: `.country` when `ProfileLocal.shared.hasAvatar` and `ProfileRules.problem(with: ProfileLocal.shared.name) == nil`, else `.face` (face and name are then shown filled and can be changed with Back).
     Layout: `MBGround()`; header row (not `mbScreen`: this screen is outside the tab shell): `MBRoundButton(icon: .back, label: "Back")` (step back; on `.face`, or on the start step, `onClose()`), title `screenTitle` per step, subtitle `caption` "Step {n} of 6" (always 6, n = rawValue + 1); then `MBFounderCard(summary: card, stage: cardStage)` at width screen - 32, pinned (not scrolling); then the step content in `MBScroll`, which cross-slides 12 pt on `MBMotion.enter` (forward from the trailing edge, back from the leading edge); then a pinned bottom action (`safeAreaInset(edge: .bottom)`).
     Titles: face "Your face", name "Your name", country "Where you live", trade "What you open", company "Your company", sign "Sign your card".
     State is one `@State private var draft = FounderDraft()` (NEW `struct FounderDraft: Equatable` with `look`, `username`, `countryCode`, `tradeID`, `companyName`, `channel`, and the fetched `terms: (cash: Double, loan: Double, cost: Double)?` kept as three optionals `termsCash`, `termsLoan`, `termsCost`). Nothing in `body` calls the engine.
  5. Step `.face`: `MBSegmented(selection: $part, items: [.face, .hair, .outfit], style: .tabs)` (labels Face, Hair, Outfit; identifiers `avatar-part-<raw>`), then `AvatarFacePicker`/`AvatarHairPicker`/`AvatarOutfitPicker` with `ownedOnly: true` and `onPick: { p in p.apply(&draft.look) }`. Action: `Button("Next")` `MBPrimaryButtonStyle(size: .large)`, identifier `avatar-continue`.
  6. Step `.name`: `MBField` for `draft.username` (placeholder "Username", no autocapitalisation, no autocorrection, identifier `avatar-username`), `UsernameStatusLine(checker:)` under it (existing view in `Core/Online/UsernameChecker.swift`), `caption` "At least 3 letters. Other players see it, and no one else can use it." The card's name sets letter by letter as the player types (`MBLetterSet` progress driven per change). Prefill: `ProfileLocal.shared.name`, else `"Trader" + 4 random digits` (today's `suggestedName()` rule, moved here). Next enabled when `checker.canUse || (checker.verdict == .unchanged && ProfileRules.problem(with: draft.username) == nil)`; identifier `founder-next-name`. On Next: `ProfileLocal.shared.setAvatar(draft.look)`; when the cleaned name differs and is valid, `ProfileLocal.shared.setName(ProfileRules.clean(draft.username))`.
  7. Step `.country`: `MBField` search (identifier `country-search`, placeholder "Search countries"), then a `LazyVGrid` of two flexible columns (`MB.Space.gutter`) of country cards (`.half`, height 96, `mbCard`): the flag as `Text(c.flag)` with `.mbText(.momentTitle)` (34 pt), `name` the country name, `caption` "Prices in {c.currencyCode}" or "Your region" for the device region (listed first, as today's `sizeOrder`). Identifier `country-<code>`. Tap: haptic `select`, sound `select`, the card gets the selected edge, the founder card's country line sets in, and the trade list starts pricing (step 8) in a detached task. Empty search: `MBEmptyState(drawing: .nothingFound, title: "No country matches “{query}”.", action: nil)`. Next identifier `founder-next-country`, enabled when a country is chosen. The country list comes from `GameEngine.countriesBySize()` once, in a `static let` (as today).
  8. Step `.trade`: trades from `await Task.detached { GameEngine.startableTrades(countryCode: code) }.value`, cached per country code in `@State private var tradesByCountry: [String: [StarterTrade]]` so going back and forth never recomputes. Loading: six `MBSkeletonCard(kind: .half)` in the grid. Empty result: `MBEmptyState(drawing: .nothingFound, title: "No trade can open in this country yet.", action: ("Choose another country", { step = .country }))`.
     Grid: two columns of trade cards (`.half`, height 204, `mbCard`): `MBCrestWell` 78 centred at the top with `ArtIndex.url("trade.\(t.id)")`; `name` `t.name`; `caption` `t.line.tidyMoney`, 2 lines; the start-up cost as `MBRollingFigure(value: t.startUpCost ?? 0, currency: <the country's Currency>, role: .rowFigure, kind: .cost)`, which rolls from the value it showed before (the previous country's price for the same trade, or 0 the first time); "n/a" `caption` in `MB.inkFaint` when the cost is nil (the card is then disabled with blockedReason "This trade cannot be priced here."). Identifier `trade-<id>`. Tap: `select` feedback, selected edge, the founder card's trade line becomes "{trade name} owner", and `startingTerms` and `suggestedCompanyName` start in one detached task: `GameEngine.startingTerms(countryCode:tradeID:)` and `GameEngine.suggestedCompanyName(countryCode:tradeID:)`. Under the grid, `caption` "Bigger trades open as you level up."
     When a trade is chosen, a summary `mbWell` appears above the action (`cardIn`): rows "Start-up cost" `MBRollingFigure` (cost), "The bank lends" (only when loan > 0), "Left in your account" (cash). While the terms load the rows show `MBSkeletonCard`-style well blocks; when `startingTerms` returns nil: `caption` in `MB.loss` "This trade could not be priced. Try again." and `Button("Try again")` `MBSecondaryButtonStyle(size: .small)` that reruns the task. Next identifier `trade-open`, enabled when terms are present.
  9. Step `.company`: `MBField` for `draft.companyName` (prefilled with the suggestion, identifier `setup-company-name`, `.textInputAutocapitalization(.words)`, focused on appear), `caption` "Leave it as it is, or type your own." (no "Tap the name" line); then `SalesChannelPicker(tradeID: draft.tradeID, channel: $draft.channel)` (6-D) when the trade has two channels. Next identifier `setup-next`; an empty name falls back to the suggestion.
  10. Step `.sign`: the founder card is complete. Content: one `mbCard` "What happens next": `MBRow`s "Your first company" (companyName), "Start-up cost" (`MBMoney` cost), "The bank lends" (when loan > 0), "Left in your account" (`MBMoney` cash), "How you sell" (channel title, only when the trade has two); `caption` "You can change your face and name later in Profile." Action: `MBHoldButton(title: "Hold to sign", doneTitle: "Signed", tone: .gold, duration: 1.1) { sign() }`, identifier `setup-start`.
  11. `sign()`: `cardStage = .signed` (signature draws, sound `signature`); at 0.75 s `cardStage = .stamped` (seal lands, `sealThud`, `stamp`); at the same moment `FoundingCenter.shared.engineReady = false` and `Task { let ok = await store.newGame(name: ProfileLocal.shared.name, countryCode: draft.countryCode, story: .fresh, tradeID: draft.tradeID, companyName: name, channel: channel); if ok, let id = store.engine?.state.companies.first?.id { FoundingCenter.shared.attach(companyID: id) }; FoundingCenter.shared.engineReady = true; ads.resetForNewSave() }`; if `ok` is false the moment is ended at once (`FoundingCenter.shared.landed()`) and the failure shows as the save-error sheet DESIGN 10.4 names ("Not saved" `.fit` `MBSheet` with Try again, here titled "Could not start" and Try again calling `sign()`'s build again). At 1.30 s `FoundingCenter.shared.begin(FoundingMoment.Summary(companyName: name, tradeID: draft.tradeID, tradeName: <trade name>, cityName: <the country's capital city name or "your city">, cost: termsCost, cashBefore: termsCash + termsCost, cashAfter: termsCash, loan: termsLoan, currency: <country Currency>, dateText: GameCalendar.dateString(week: 0), first: true, companyID: nil, opensLine: "Opens today"))`. The city: `Country.cities.first?.name` of the chosen country.
  12. `StartView.swift`: the founder phase shows `FounderSetupScreen(onClose: { phase = .title })` instead of `NewPlayerSetup`; delete `begin(...)` and `replacingSave(...)` from `StartView` (the New game confirm already ran on the title, 6-C).
- Beats (from the hold landing):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Hold lands, label "Signed" | `holdLand` | `stamp` (from `MBHoldButton`) |
  | 100 | Signature draws across the card (600 ms) | none | `signature` |
  | 750 | "Founder" seal lands on the card; new game starts building | `sealThud` | `stamp` |
  | 1,300 | Founder card leaves: scale 1 to 0.96, y 0 to -24, opacity to 0 (`MBMotion.exit`); the founding moment begins (6-D beats, t = 0) | none | none |
  - Each field setting in on the card during the steps: `rowStagger` (opacity and 8 pt rise, 35 ms between parts), no haptic of its own (the tap that caused it played `select`).
- Reduce Motion: step changes cross-fade 0.15 s; fields fade in; the signature appears with a 0.15 s fade; the seal fades in with `sealThud` and `stamp` kept; the card leaves with a 0.15 s fade.
- Do not: ask for the username anywhere else; show locked looks; page lists with Previous/Next; show "Step n of 5" or "of 4"; call `GameEngine.suggestedCompanyName` or `startingTerms` on the main thread; build a `Currency` in `body` (build it once when the country changes, keep it in `@State`); let Back from the second step close the whole setup.
- Bugs to fix in passing:
  - `Features/Start/NewPlayerSetup.swift:71` ("Step n of 5" flips to "of 4"), `:77` ("How you play" vs "How you sell"), `:47` (`Currency` rebuilt on every access), `:245` (`suggestedCompanyName` decodes all game data on the main thread at the tap), `:228` (button disabled forever when terms are nil), `:151-168` (blank step when the trade list is empty), `:93-136` (six rows per page with a pager), `:261` ("Tap the name to change it." while focused).
  - `Features/Start/AvatarSetupStep.swift:34, :87` (locked items shown to a new player), `:51`, `:93` (second username prompt), `:27` (Back closes the whole setup).
- Proof: screenshots (launch `-showcase -ui-first-launch`, walk through `start-new`, `terms-accept`): `S63-founder-face` (blank card with dashed outlines, face picker of owned items only), `S64-founder-country` (card with face and name, two-column country cards), `S65-founder-trade` (crest picture cards with costs), `S66-founder-sign` (complete card, What happens next card, Hold to sign). Film `testF65_FounderSign` (`-ui-slow 4`, press-and-hold `setup-start` 1.3 s): signature drawing over at least four frames, the Founder seal landing, then the founding moment's stage.
- Size: L

---

### 6-F. One founding flow for every later company
- Goal: founding a second or tenth company is one screen in three steps (trade, set-up, sign) with a company card that takes shape at the top, and it ends in the founding moment.
- Files:
  - Create: `native/App/Ledger/Features/Founding/FoundCompanyScreen.swift`, `native/App/Ledger/Features/Founding/FoundCompanySummary.swift`, `native/App/Ledger/Features/Founding/TradeChoiceCard.swift`
  - Change: `native/App/Ledger/Features/Phone/NewCompanyRoute.swift`, `native/App/Ledger/Features/Phone/StartCompanyEstimator.swift`
  - Delete: `native/App/Ledger/Features/Phone/NewCompanyView.swift`, `native/App/Ledger/Features/Phone/NewCompanyOnePage.swift`, `native/App/Ledger/Features/Phone/NewCompanySetupView.swift`, `native/App/Ledger/Features/Phone/NewCompanyStart.swift`, `native/App/Ledger/Features/Phone/StartCompanyConfirm.swift`, `native/App/Ledger/Features/Phone/StartCompanyView.swift`, `native/App/Ledger/Features/Phone/PlanStatement.swift`
- Build:
  1. Before deleting, move the two types other files use: `NewCompanyDraft` (from `NewCompanySetupView.swift:8-31`) into `FoundCompanySummary.swift` unchanged, and `extension NewCompanyPlan { var payToday }` (from `NewCompanyOnePage.swift:139-141`) into the same file. Check with `grep -rn "NewCompanyDraft\|payToday\|TradeDetailView\|GuidedStartView\|NewCompanyView\|StartConfirmView\|PlanStatement\|NewCompanyStepBar\|StartBar\b\|StartChip\|registerNewCompany\|PlayerHistory" native/App/Ledger` after the deletes: only the new files may match.
  2. `NewCompanyRoute.swift`: delete `enum PlayerHistory`; `NewCompanyRoute.body` becomes `FoundCompanyScreen()`. (Both `GroupView.swift:48` and `CompanyRouteDestinations.swift:30` keep calling `NewCompanyRoute()`.)
  3. `StartCompanyEstimator.swift`: `StartEstimator` becomes `@MainActor @Observable final class StartEstimator` (no `@Published`); `done` stays `private(set) var done: [String: StartEstimate]`. In `warm(_:cityID:)` check `Task.isCancelled` before each estimate (already) and add NEW `func cancelWarm() { warmTask?.cancel(); warmTask = nil; warmedKey = "" }`, called from `FoundCompanyScreen.onDisappear`.
  4. `FoundCompanySummary.swift` (NEW): `struct FoundCompanySummary: ScreenSummary` (3-B protocol) with everything the screen draws, built by `static func make(_ e: GameEngine, draft: NewCompanyDraft, estimates: [String: StartEstimate]) -> FoundCompanySummary` outside `body`:
     - `cash: Double` (`Payments.liquid(e.state)`), `currency: Currency` (`e.homeCurrency`), `cities: [(id: String, name: String)]`, `cityName: String`.
     - `trades: [TradeChoice]` (NEW `struct TradeChoice: Equatable, Identifiable`: `id` tradeID, `name`, `sector`, `cost: Double?`, `choosable: Bool` (`blocked == nil && isFunded && startUpCost != nil`), `reason: String?` (today's `NewCompanyView.reason` text), `demand: DemandLevel`, `payback: String?` (`StartText.weeks(low, high)` from the cached estimate), `pill: StartEstimate.Pill?`, `handsOff: Bool`, `needsSkill: Bool`, `premisesKey: String` (`ArtLibrary.premisesKey(kind: trade.premisesKind, squareMetres: trade.premisesM2, variant: 0)`)), from `e.tradePickerRows(cityID:)`.
     - `suggested: [String]`: trade ids of `StartEstimate.ranked(<cached estimates of choosable trades>).prefix(3)`; empty until at least three estimates exist.
     - `sectors: [String]` in order of first appearance.
     - `plan: NewCompanyPlan?` (`draft.plan(e)`), `monthly: MonthlyFixedCostEstimate?` (`draft.monthly(e)`), `costs: StartUpCostBreakdown?` (`draft.costs(e)`), `brands: Int` (`e.franchiseBrands().filter { $0.tradeID == draft.tradeID }.count`), `taxNote: String` (today's `taxNote` text).
     The screen rebuilds it in `.task(id: key)` where `key` = `"\(draft.tradeID)|\(draft.cityID)|\(draft.pick)|\(draft.choices)|\(Int(cash))|\(estimator.done.count / 4)"` (the name is not part of the key, so typing never recomputes the plan; estimates refresh the cards at most once every four results). The build runs in `Task.detached(priority: .userInitiated)` (the engine is `Sendable`) and is assigned only when it differs.
  5. `TradeChoiceCard.swift` (NEW): `struct TradeChoiceCard: View, Equatable { var choice: TradeChoice; var selected: Bool; var currency: Currency; var action: () -> Void }`. `.half` picture card (`mbCard`, height 188): `MBPictureBand` 66 high with `ArtImage(source: ArtLibrary.premisesSource(choice.premisesKey), size: CGSize(width: <column width>, height: 66))`, kind line = sector; `MBCrestWell` 44 with `ArtIndex.url("trade.\(choice.id)")` overlapping the band's bottom-left by half; `name`; cost `MBRollingFigure(value: choice.cost ?? 0, currency: currency, role: .rowFigure, kind: .cost)`; `caption` "Payback {payback}" or, while estimating, "Working out payback" in `MB.inkFaint`; `MBStatusPill` at the band's top-right: `.ok` "Easier start" for `.easier`, `.tight` "Needs care" for `.care`, `.ok` "Low cost" for `.lowCost`, none when nil. Not choosable: opacity 0.4, `caption` = `choice.reason` in `MB.caution`; tap plays `refuse` with sound `refuse` and posts a toast with the reason (`store.tell("", reason, tone: "warn")`). Selected: edge `MB.selectedEdge` 1.5 pt, `MB.glowSelected`. Press `MBPressStyle`. Identifier `trade-<id>`. Accessibility: "{name}, {sector}, start-up cost {spoken}, payback {payback}" + ", not available: {reason}".
  6. `FoundCompanyScreen.swift` (NEW): `mbScreen(title: "Found a company", subtitle: "Step {n} of 3", showsBack: true)`; `@State private var step: Step = .trade` (`enum Step: Int { case trade, setup, sign }`); `@State private var draft: NewCompanyDraft` starting with the player's city and `SetupChoices()`; `@State private var estimator = StartEstimator()`; `@State private var summary: FoundCompanySummary?`.
     Pinned at the top (above the step content, not scrolling): the company card preview (NEW private view `FoundingPreview`): `mbCard`, full width, height 168: `MBPictureBand` 84 with the chosen trade's premises picture (or the `MB.well` placeholder before a trade is chosen), `MBCrestWell` 44, the name line (the typed name, or the trade name, or "Your next company" in `MB.inkFaint`) set with `MBLetterSet` as typed, `caption` "{trade} · {city}", and at the right `MBRollingFigure(value: plan.payToday, role: .cardFigure, kind: .cost)` with `micro` "paid today". It updates in place as choices change (figures roll).
     Step content cross-slides 12 pt on `MBMotion.enter`. Back on step 2 or 3 goes to the previous step (state kept); Back on step 1 pops the route.
  7. Step `.trade`: `MBField` search (placeholder "Search trades", identifier `start-search`); a row of `MBChip`s: "Fits my cash" (only choosable), "Fast payback" (payback high at or under the lower third, today's `fastCut` rule), "Hands-off", "Skill"; `MBChip` "Priced for {city}" that opens `mbSheet(isPresented:title: "City", detent: .fit)` with one `MBRow` per city (tap selects, sheet closes); `MBSegmented(selection: $sector, items: ["All"] + sectors, style: .tabs)`. Then, when `suggested` is not empty and no filter or search is set: `cardTitle` "Suggested for your cash" and the three `TradeChoiceCard`s, then `cardTitle` "Every trade"; then a `LazyVGrid` of two columns of `TradeChoiceCard`s. Loading (summary nil): six `MBSkeletonCard(kind: .half)`. Empty after filters: `MBEmptyState(drawing: .nothingFound, title: "No trade matches.", action: ("Clear filters", { clearFilters() }))`. Footer `caption` in `MB.inkFaint`: "Nothing is guaranteed: a new business can lose money at first." Bottom action: `Button(selected ? "Continue · {name}" : "Choose a trade")` `MBPrimaryButtonStyle(size: .large)`, disabled until a choosable trade is selected, identifier `new-company-start`. Estimates warm in `.task(id: draft.cityID)` with `estimator.warm(e, cityID:)`; results enter cards with no animation of layout (only the payback text cross-fades 0.15 s).
  8. Step `.setup` (all in `MBScroll`, each block one card):
     - Name: `MBField` (placeholder = trade name, identifier `new-company-name`, message "Leave it empty and one is chosen for you.").
     - City: `MBChip` "City: {name}" opening the same city sheet; changing city resets `pick` to nil (today's rule).
     - `SalesChannelPicker(tradeID:channel:)` (6-D), bound to `draft.choices.channel`.
     - `PremisesPicker(plan:cur:rentIndex:buying:)` (6-D), bound through two bindings that write `draft.pick` with today's `currentPick` rule (`NewCompanySetupView.swift:101-106`).
     - Money card (replaces `PlanStatement`): `mbCard` titled "What it costs": `MBRow`s grouped as today (Must be paid, Deposits, Fees, Optional, Working capital), each group's total as `MBMoney(.rowFigure, .cost)` with its lines under it in `caption`; then "Needed now" in `bigFigure`; share capital row when > 0; the tax note `caption`. Then a second card "Your money": rows You have, Registration fees and share capital, Set aside for the start, Left in your account (`MB.gain` when it keeps the reserve, `MB.caution` when not), Set-up budget left. When `shortfall > 0`: `caption` in `MB.caution` with today's shortfall sentence and the two `MBQuietButtonStyle` actions of `PlanStatement.remainingCash` (unchanged logic). Opening stock: `MBSegmented(style: .tabs)` over Full stock / Half / None with today's caption. Cheaper ways to start: one `MBRow` per `plan.alternatives` with an `MBChip("Use this")` (today's `apply` rule).
     - Monthly estimate: `mbCard` "After opening, each month": one `MBRow` per `monthly.lines` (wages label rule kept), total "About" in `rowFigure`.
     - When `brands > 0`: `MBRow` "Under a franchise brand instead" with "{n} brands look for operators in this trade" and a chevron, pushing `FranchisesView()` with `NavigationLink`.
     - Bottom action: `Button("Review · {payToday}")` `MBPrimaryButtonStyle(size: .large)`, identifier `new-company-review`; disabled with blockedReason "Needs {shortfall} more cash." when `plan.registrationShortfall > 0`, or "This company can no longer be priced." when `plan` is nil.
  9. Step `.sign`: `MBHeroFigure(label: "Paid today from your cash", amount: plan.payToday, ...)`; one card of `MBRow`s: Left after (`plan.accountsAfter`), Your reserve (`plan.personalReserve`), Monthly ("about {monthly.total}"), Premises (today's `premisesText`), How you sell; a "Risks" card with each `plan.risks` line in `caption` and, when `shortfall > 0`, the "Short by" line in `MB.caution`. Refusal from a failed commit: a `caption` in `MB.loss` directly above the hold button (identifier `register-refusal`), so it is never below the fold. Bottom action: `MBHoldButton(title: "Hold to found", doneTitle: "Founded", tone: .gold, duration: 1.1) { found() }`, identifier `new-company-pay`, disabled with the same blockedReason as step 2.
     `found()`: `let cashBefore = summary.cash`; `switch CompanyFounding.commit(FoundingRequest(tradeID: draft.tradeID, cityID: draft.cityID, size: draft.size(e), name: draft.name, pick: draft.pick, choices: draft.choices), store: store)`:
     - `.founded(id, note)`: `FoundingCenter.shared.begin(FoundingMoment.Summary(companyName: <the company's name from store.engine?.state.company(id)>, tradeID:, tradeName:, cityName:, cost: plan.payToday, cashBefore: cashBefore, cashAfter: Payments.liquid(store.engine!.state), loan: 0, currency: e.homeCurrency, dateText: GameCalendar.dateString(week: state.week, dayOffset: state.day), first: false, companyID: id, opensLine: "Opens when set-up is done"))`, then `store.popToRoot(store.tab)` after `Motion.sleep(0.25)` (under the stage); when `note` is non-nil, `store.tell("", note, tone: "warn")` (it waits in the queue until the founding task ends).
     - `.refused(why)`: `refusal = why`; `MBHaptics.play(.refuse)`; `MBSound.play(.refuse)`.
- Beats: the founding moment (6-D). Inside the flow:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | tap a trade | Card gets the selected edge; preview card's picture cross-fades (0.15 s), name and cost roll | `select` | `select` |
  | step change | Content cross-slides 12 pt (`MBMotion.enter`) | `pressMain` (button) | `tapMain` (button) |
  | hold | Ring fills over 1.1 s | `holdClimb` | `holdRise` |
  | land | Moment begins (6-D) | `holdLand` | `stamp` |
- Reduce Motion: step changes and card selection cross-fade 0.15 s; figures show new values with a 0.15 s cross-fade.
- Do not: keep a guided first-company path or a device-wide first-company flag; recompute the plan in `body` or per keystroke; render the trade list in a non-lazy stack; use `Menu`, `Picker`, `Stepper` or `SharpTable`; show a 90-word confirm paragraph; open a confirm popup on top of the hold; push the company's setup screen after founding (the card lands on Home; the player opens it from there).
- Bugs to fix in passing:
  - `Features/Phone/NewCompanyRoute.swift:14` (`UserDefaults` write inside `body`, device-global first-company flag).
  - `Features/Phone/StartCompanyView.swift:184-187` (matches ignore cancellation and rerun on return), `:29` and `:174` (empty subtitles), `:240-244`, `:291`, `:297` (estimator read per row in `body`), `:262` (non-lazy list).
  - `Features/Phone/StartCompanyConfirm.swift:34`, `:161` (`premisesPlan` per render), `:37` (refusal below the fold), `:192` ("Open the company" only registers it).
  - `Features/Phone/NewCompanyView.swift:79` with `:44` (wrong empty state flashes before rows load), `:84` (non-lazy table), `:91-92` (catalog reads per row in `body`).
  - `Features/Phone/NewCompanyOnePage.swift:35` (`fund` unused), `:55-56` (draft and plan per keystroke).
  - `Features/Phone/NewCompanySetupView.swift:38, :43` (name and channel lost on Customise), `:42` vs `NewCompanyOnePage.swift:73` (quick and customise priced differently), `:53-59` (four engine computations per render), `:166` (`.constant` segmented pill), `:206-231` (dead `costCard`), `:251-253` (`Font.system(size: 13.5)`, `Theme.ivory`), `:360-362` ("Registering…" never renders), `:320` (refusal below the fold).
  - `Features/Phone/NewCompanyStart.swift:120-144` (dead `costLines`), `:69` (one-line `onAppear`), `:103` (`Picker(.menu)`), `:109` (`Stepper`), `:190` (90-word confirm), independent branch duplicating the flow a third time.
- Proof: screenshots (launch `-showcase -ui-calm -ui-open newCompany`): `S67-found-trade` (preview card on top, chips, sector strip, picture cards with crests and paybacks), `S68-found-setup` (name, channel cards, premises picture cards, cost cards), `S69-found-sign` (hero figure, rows, Hold to found). Feature tour `testT04_NewCompany` (6-O) passes on CI. Film `testF66_FoundLater` (hold `new-company-pay` 1.3 s): the moment plays without a painting and the card lands on a Home company card.
- Size: L

---

### 6-G. Company set-up after founding, and the first product
- Goal: a new company's set-up reads as a gauge filling toward opening, every item done is felt, and "Ready" lands as a seal; the first product is chosen from cards and goes on sale with a stamp.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanySetupScreen.swift` (rewritten whole), `native/App/Ledger/Features/Companies/FirstItemPicker.swift` (rewritten whole)
  - Delete: none
- Build:
  1. `CompanySetupScreen` keeps `init(engine: GameEngine, company: Company)` (called by `CompanyDetailView`). NEW `struct SetupChecklistSummary: ScreenSummary` with `items: [Item]` (`id`, `title`, `detail`, `isDone`, `cost`, `action: ActionKind` where NEW `enum ActionKind: Equatable { case sign(docID: String), review, rent, buy(equipmentID: String), loan(amount: Double), none }`), `done: Int`, `total: Int`, `toSpend: Double`, `isChain: Bool`, `hasManager: Bool`. Built by `static func make(_ e: GameEngine, companyID: Int)` from `e.openingChecklist(companyID:)` and the document status (today's `row(_:)` rules at lines 74-93, including the `docs` status lookup), in `.task(id: store.revision)` (3-B), never in `body`.
  2. Layout (inside the company page, below stage 7's hero): a status card (`mbCard`, full width): `MBRingGauge(value: Double(done) / Double(total), label: "Set-up", tone: done == total ? .gain : nil, size: 64, style: .segments(total))` at the left; at the right `cardTitle` "Before opening" (or "Ready to open"), `caption` "{done} of {total} done", and when `toSpend > 0.5` `MBMoney(toSpend, role: .smallFigure, kind: .cost)` with `caption` "still to spend"; when ready, `caption` "It opens once the paperwork is approved." First time (the company was founded in the last 7 game days and nothing is done yet): a `caption` line above in `MB.brass`: "{company} is founded. These come before opening."
  3. Missing items: one `mbCard(lift: .flat)` per item, `MBRow` with leading `MBIconView` in a 36 pt well (`.document` for `sign` and `review`, `.bed` for `rent`, `.laptop` for `buy`, `.bank` for `loan`, `.coin` for `none`), title, detail `caption`, trailing `MBChip` with the action word ("Fill in", "Apply again" when refused, "Rent in AirStay", "Buy in TechPro", "Get a loan"; "Under review" as `MBStatusPill(.live)` for `review`). Actions call today's functions: `signing = docID` (sheet `DocumentSignSheet` through `mbSheet`), `store.openAirStay(companyID:)`, `store.openTechPro(companyID:equipmentID:)`, `store.openBank(.personal, tab: .loans, applyLoan:)`.
  4. Done items: one strip card "Done ({n})" (`.strip`, chevron) that expands in place (height on `MBMotion.enter`, rows with `rowStagger`) to `MBRow`s with an `MBIconView(.check)` in `MB.gain`.
  5. Manager card for chains (today's `managerCard`): `mbCard` with `MBPortrait(.s)` placeholder, "Appoint a manager", the existing subtitle, `MBChip` "Choose" or "Open orders"; opens `ManagerSheet` through `mbSheet`.
  6. When an item turns done while the screen is on (compare the previous summary's done ids): its card folds out (`fold`, DESIGN 7.2) and its gauge segment fills (`gaugeSettle`); haptic `stamp`, sound `stamp`. When `done` reaches `total`: after the segment, `MBSeal(text: "Ready")` lands on the status card's top-right with `sealLand` (haptic `sealThud`, sound `stamp`; the item's own `stamp` is then skipped).
  7. `FirstItemPicker` keeps its initialiser (`engine:company:noun:onAddOwn:onChosen:`). Choices from `engine.firstItemChoices(companyID:)` are read once into `@State` in `.task(id: company.id)`. Layout: `caption` "Pick the {noun} you start with. You can add more later."; a `LazyVGrid` of two columns of choice cards (`.half`, height 112, `mbCard`): `name`, `caption` "Product"/"Service", `MBMoney(marketPrice, role: .rowFigure, kind: .amount)` with `micro` "market price"; selected edge recipe; identifier `first-item-<id>`; tap `select`/`select`. Keep `.coachAnchor(.firstPick)` on the grid. Action: `Button("Start with this {noun}")` `MBPrimaryButtonStyle(size: .regular)`, identifier `first-item-confirm`; `Button("Or add your own {noun}")` `MBQuietButtonStyle`, identifier `sales-add-item`.
  8. Confirm: `store.act { $0.chooseFirstItem(companyID:itemID:) }`; refused: haptic `refuse`, sound `refuse`, `store.tell("", why, tone: "warn")`; success: haptic `stamp`, sound `stamp`, `store.tell("", "{name} is on sale.", tone: "good")`, then the picker leaves with `cardOut` before `onChosen(itemID)` swaps in the item list (the caller's list arrives with `cardIn`).
  9. Empty choices: `MBEmptyState(drawing: .nothingYet, title: "There is nothing ready to sell yet. Add your own {noun}.", action: ("Add your own", onAddOwn))`.
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | An item turns done: its card folds (height to 0 on `MBMotion.enter`, content fades 0.15 s) | `stamp` | `stamp` |
  | 0 | Its gauge segment fills (`MBMotion.gauge`, about 0.6 s) | none | none |
  | 600 | Last item only: "Ready" seal lands (`sealLand`) | `sealThud` | `stamp` |
  | first product | Picker leaves (`cardOut`), item list arrives (`cardIn`) | `stamp` | `stamp` |
- Reduce Motion: folds and fills cross-fade 0.15 s; the seal fades in; haptics and sounds kept.
- Do not: compute the checklist or the document status in `body`; use `ProgressLine`, `PageGroup`, `LedgerRow`, `AcctPrimaryButton` or SF Symbol radio circles; open a sheet from a sheet.
- Bugs to fix in passing: `Features/Companies/CompanySetupScreen.swift:17` (checklist in `body`), `:76` (JSON lookup per row), `:23` (no first-time framing), no celebration at N of N; `Features/Companies/FirstItemPicker.swift:118` (choices in `body`), `:133` (disabled button with no reason when empty), instant radio swap, no transition to the item list.
- Proof: screenshot `S71-company-setup` (launch `-showcase -ui-calm -ui-open company:cafe:setup` after founding in a showcase run, or the `S69` flow continued: open the new company): gauge with segments, missing item cards with chips, a Done strip. Screenshot `S72-first-item` (`-showcase-trades bakery -ui-open company:bakery:salesMarket` when the bakery has no item): two-column choice cards.
- Size: M

---

### 6-H. The tutorial: light the way, and the first-week card
- Goal: the screen dims except the one card to use next, which glows gold with one line of advice; acting moves the light on, nothing is blocked, and a first-week card on Home tracks progress and stamps when done.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBSpotlight.swift`, `native/App/Ledger/Features/Home/TutorialTours.swift`, `native/App/Ledger/Features/Home/FirstWeekGoalCard.swift`
  - Change: `native/App/Ledger/Features/Home/CoachTourHost.swift` (rewritten whole), `native/App/Ledger/Core/FirstRunTutorial.swift`, `native/App/Ledger/Features/Companies/ItemPriceSheet.swift` (line 302 only), `native/App/Ledger/Features/Phone/PhoneAppHelp.swift` (imports only if needed), the stage-4 file that defines `HomeSummary.make` (find with `grep -rln "struct HomeSummary" native/App/Ledger`) and the stage-4 view that maps an `MBGridItem` to its card (find with `grep -rln "MBGridItem" native/App/Ledger/Features/Home`)
  - Delete: `native/App/Ledger/Design/CoachMarks.swift`, `native/App/Ledger/Design/GuideMarks.swift`
- Build:
  1. `TutorialTours.swift` (NEW): move from `CoachMarks.swift`, unchanged in API: `FirstRunFlags` (delete `tour` and `customTabTip`), `CoachStop` (delete `.happened`), `CoachAnchorKey`, `extension View { coachAnchor(_:enabled:), coachTopStrip(_:height:) }`, `CoachTrigger`, `CoachRoute`, `CoachTour`, `extension GameStore { showsApp(_:) }`. `CoachMark` becomes `struct CoachMark: Equatable { var stop: CoachStop; var text: String; var button: String = ""; var fallback: CoachStop? = nil; func anchor(in:) }` (delete `passThrough`, `skippable`, `blocking`). Delete every `.coachAnchor(.happened)` left in the code (`grep -rn "coachAnchor(.happened)" native/App/Ledger`).
  2. `CoachTours.tutorial(_:)` copy (one line each, most exact first):
     - `.openCompany`: `.homeCompany` "Open your company."; `.groupCard` "Open your company."; `.tabItem(company)` "Go Home to find your company."
     - `.setPrice`: `.itemPrice` "Set your price, then save."; `.firstPick` "Pick what you sell first."; `.firstItemRow` "Tap your product to price it."; `.companyTabs` "Tap Sales to find your product."; `.homeCompany` "Open your company to set a price."; `.tabItem(company)` "Go Home, then open your company."
     - `.nextDay`: `.nextDay` "Play the day: tap Next day."; `.tabItem(company)` "Go Home to play the day."
     - `.openInbox`: `.phoneInbox` "Open the Inbox."; `.tabItem(phone)` "Your Inbox is on the Phone."
     - `.readInbox`: `.inboxGuided` "Read a message."; `.phoneInbox` "Open the Inbox to read it."; `.tabItem(phone)` "Your Inbox is on the Phone."
     - `.claimGoal`: `.goalCard` "Claim your reward."; `.tabItem(company)` "Go Home: a reward is ready."
     `CoachTours.all` copy (button "Next", the last mark of each tour "Done"): group: `.groupAdd` "Add a company or franchise here."; `.groupPeople` "Everyone who works for you."; `.groupCard` "Open a card to manage it." Ventures: `.venturesHeader` "What your startups are worth."; `.venturesFound` "Open a startup here."; `.venturesBacking` "Back other players' startups." Phone: `.phoneGrid` "Every app lives here."; `.phoneInbox` "Questions waiting for you."; `.phoneBank` "Your money, bills and loans." Custom: `.customTab` "Pass, plans, gold and boxes." (fallback `.tabBar`). Company: `.companyTabs` "Overview, Team, Manage, Sales, Stats."; `.companyPage` "Start on Overview." App tours: text `GameEngine.firstSentence(app.helpText ?? "")`, button "Got it".
  3. `ItemPriceSheet.swift:302`: replace `.guideHint(owner && store.tutorialStep == .setPrice, key: "price.\(itemID)")` with `.coachAnchor(.itemPrice, enabled: owner && store.tutorialStep == .setPrice)`.
  4. `MBSpotlight.swift` (NEW), DESIGN 6.13 with the tutorial's non-blocking rule:
     ```swift
     /// Dims the screen except one card, lights that card's edge and shows one line of advice; it never takes a touch except on its own capsule.
     struct MBSpotlight: View {
         var hole: CGRect?          // in the overlay's coordinates; nil hides the light
         var advice: String
         var actionTitle: String?   // "Next", "Done", "Got it"; nil for tutorial steps
         var idle: Bool             // the player has waited 5 s
         var onAction: () -> Void = {}
         var onSkip: () -> Void
     }
     ```
     Layers: `MB.scrim` @70% (`Color` from the token at 0.7 opacity) as one full-screen `Path` with the hole (the hole rect grown 6 pt, radius `MB.Radius.card`) cut out with even-odd fill, `.allowsHitTesting(false)`; the lit edge: `RoundedRectangle(cornerRadius: MB.Radius.card).strokeBorder(MB.brassHi, lineWidth: 1.5)` at the hole with `MB.glowAction` drawn once (opacity animation only), `.allowsHitTesting(false)`; when `idle`, the edge's brightness breathes 1.0 to 1.15 on a 1.6 s cycle (stops under Reduce Motion and Low Power); the capsule: shaped like `MBToast` (fill `MB.chromeTop` to `MB.chromeBottom`, edge `MB.brassEdge`, lift `.chrome`, min height 44, side margin 16), placed 12 pt below the hole when the hole's centre is in the upper half of the screen, else 12 pt above it, holding the advice in `bodyStrong` `MB.ink` (one line, `minimumScaleFactor(0.7)`), then `actionTitle` as `MBQuietButtonStyle` (identifier `coach-next`) when set, then "Skip" `MBQuietButtonStyle(role: .cancel)` (identifier `coach-skip`). Only the capsule takes touches. The hole moves to a new rect with `MBMotion.enter` (position and size of the path and the edge; the path is redrawn per frame of this move only).
     Accessibility: the capsule is a modal-free region: label = advice; the action and Skip are buttons; posts `AccessibilityNotification.Announcement(advice)` each time the advice changes.
  5. `CoachTourHost.swift` rewrite: `struct CoachTourHost: ViewModifier` keeps its name (GameShell uses it). Body: `content.overlayPreferenceValue(CoachAnchorKey.self) { anchors in if needed { CoachTourLayer(anchors: anchors) } }` where `needed` = `store.tutorialStep != nil || TutorialTours.anyUnseen` (NEW `static var anyUnseen: Bool` in `TutorialTours.swift`, true while any tour flag is unset, cached after the first all-seen read). So the full-screen layer is not mounted once every tour is seen.
     `CoachTourLayer` keeps today's selection logic (`triggerHolds`, `onScreen`, `nextIndex`, `eligible`, `pick`, `remaining`, `guideMark`, `advance`, `finish`, the supplier-page rule) and draws one `MBSpotlight` instead of `GuideMarkView`/`CoachMarks`: for a tutorial step `MBSpotlight(hole: g.hole, advice: g.mark.text, actionTitle: nil, idle: idleKey == key, onSkip: skipTutorial)`; for a tour `MBSpotlight(hole: <hole>, advice: mark.text, actionTitle: shownMark.button, idle: false, onAction: { advance(...) }, onSkip: { finish(t) })`. `blocked` becomes: `MBSheetCenter` shows a sheet, `MBEventCenter.stage != nil`, `store.isAdvancing`, `FoundingCenter.shared.isActive`, `!store.unlockQueue.isEmpty` (if that queue still exists after stage 5), `store.workerPopup != nil`. Settle timing: 0.3 s for a tutorial mark, the tour's `delay` for a tour; idle after 5 s (`Motion.sleep`).
     The spotlight appears with: scrim opacity 0 to 1 over 0.2 s, the hole scaling from 1.3 to 1 on `MBMotion.enter`, the capsule with `toastIn`. It leaves with a 0.2 s fade (`toastOut` for the capsule).
  6. `skipTutorial()`: `store.tutorialFinish()`, then `store.tell("", "Tutorial skipped. Replay it in Settings.", tone: "n")`.
  7. `FirstRunTutorial.swift`: `noteTutorialDone()` becomes: `guard tutorialStep == nil, let e = engine else { return }; let key = "firstRun.tutorialDone." + GameStore.saveID(e.state); guard !UserDefaults.standard.bool(forKey: key) else { return }; UserDefaults.standard.set(true, forKey: key); MBHaptics.play(.outcomeGood); MBSound.play(.outcomeGood); tell("", "Tutorial done. Play out your first week.", tone: "good")`. `tutorialFinish()` marks the same key before calling it when the finish came from Skip (so Skip posts only the skip toast).
  8. `FirstWeekGoalCard.swift` (NEW): `struct FirstWeekGoal: ScreenSummary { var done: Int; var line: String; var finished: Bool; static func make(_ e: GameEngine) -> FirstWeekGoal? }`. `make` returns nil when `UserDefaults` key `"firstWeek.stamped." + GameStore.saveID(e.state)` is set, or when `e.state.week >= 1 && e.tutorialStep == nil` and the key was set; otherwise: `steps` = `Tutorial.position(e.state).map { $0 - 1 } ?? 6`; `done = steps + (e.state.week >= 1 ? 1 : 0)` (0 to 7); `line` = the first mark text of `CoachTours.tutorial(step)` while a step is active, else "Play to Sunday: day \(e.state.day + 1) of 7"; `finished = done == 7`.
     `struct FirstWeekGoalCard: View, Equatable { var goal: FirstWeekGoal }`: `mbCard`, `.full` `.strip` (64 high): `MBRingGauge(value: Double(goal.done) / 7, label: "First week", size: 44, style: .segments(7))` at the left; `name` "Your first week"; `caption` `goal.line` (1 line); trailing `micro` "\(goal.done) of 7". When `finished` first shows: the last segment fills (`gaugeSettle`), then at 0.6 s an `MBIconView(.check, size: 16, color: MB.gain)` scales 1.3 to 1 on `MBMotion.reward` in the ring's centre, haptic `stamp`, sound `outcomeGood`; then the key is set, and the card leaves at the next grid update with `cardOut`. Accessibility: "Your first week, {done} of 7 done. {line}."
  9. Home (stage 4 files): in `HomeSummary.make`, when `FirstWeekGoal.make(engine)` is non-nil, append `MBGridItem(id: "firstWeek", span: .full, kind: .strip, priority: 0)` as grid item 7 (DESIGN 6.6, "the first-week goal card or the current goal card") in place of the current goal card, and store the value in a NEW `var firstWeek: FirstWeekGoal?` on `HomeSummary`; in the item-to-card view add `case "firstWeek": if let g = summary.firstWeek { FirstWeekGoalCard(goal: g).equatable() }`. Check that `.coachAnchor(.homeCompany)` is on the first company card, `.coachAnchor(.nextDay)` on the Next day bar and `.coachAnchor(.goalCard)` on the rewards claim control; add any that stage 4 left out, on exactly those views.
  10. Delete `CoachMarks.swift` and `GuideMarks.swift`. `grep -rn "GuideMarkView\|GuidePointer\|GuideHint\|guideHint\|GuideTiming\|CoachMarks(" native/App/Ledger` must print nothing.
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | The screen settles after a change | none | none |
  | 300 | Scrim fades in 200 ms; hole scales 1.3 to 1 (`MBMotion.enter`); edge lights; capsule `toastIn` | none | none |
  | on the player's action | Hole travels to the next card (`MBMotion.enter`); advice cross-fades 150 ms | none (the action played its own) | none |
  | 5,300 idle | The lit edge breathes (1.6 s cycle) | none | none |
  | tutorial done | Spotlight fades 200 ms; first-week card's sixth segment fills; toast | `outcomeGood` | `outcomeGood` |
  | first week done | Seventh segment fills (0.6 s), check pops at 600 ms | `stamp` | `outcomeGood` |
- Reduce Motion: the spotlight fades in and out over 0.15 s; the hole jumps to the next card with a 0.15 s cross-fade; no breathing; the check fades in.
- Do not: draw arrows, hands or pulsing rectangles; make the scrim take touches; show "n of 6" on the spotlight (the first-week card counts); keep the layer mounted after every tour is seen and the tutorial is done; show the spotlight over a sheet, a moment, an alarm, the morning card or the founding moment.
- Bugs to fix in passing:
  - `Design/GuideMarks.swift:29-51` (note with no entrance or exit), `:55-84` (SF Symbol hand, pulsing rectangle, five seconds with nothing marked).
  - `Design/CoachMarks.swift:85` (`.animation(value: step)` never fires: the hole jumps), `:5-6` (`customTabTip` unused), `:230-234` (app tours are paragraphs).
  - `Features/Home/CoachTourHost.swift:16-28` (full-screen layer observing everything for the whole session).
  - `Core/FirstRunTutorial.swift:31-43` (tutorial ends in silence; `firstRun.tour` written and never read).
  - `Features/Home/HomeView.swift:172` (`coachAnchor(.happened)` with no mark), wherever stage 4 left it.
- Proof: screenshot `S73-spotlight` (launch `-showcase -ui-calm -ui-open tutorial`, 6-O): Home dimmed except the first company card, a gold edge on it, one capsule "Open your company." with Skip, the first-week card at "0 of 7". Film `testF67_Spotlight` (same launch, `-ui-slow 2`, script taps the lit company card): the hole travels to the next target on the company page. Film `testF68_SpotlightReduced` (`-ui-reduce-motion YES`).
- Size: L

---

### 6-I. Settings as cards that demonstrate themselves
- Goal: Settings is a column of game cards; turning Sounds on plays one, turning Haptics on fires one, every change is confirmed by a toast, and no stock row, toggle, menu or picker shows through.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/SettingsView.swift` (rewritten whole), `native/App/Ledger/Design/Navigation/NavigationRoutes.swift` (or `native/App/Ledger/Design/NavigationRoutes.swift` if stage 1 did not move it), `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`
  - Delete: none
- Build:
  1. `NavigationRoutes.swift`: add `case saves` to `NavRoute` (comment `/// The saved careers screen.`) and `case .saves: return "saves"` to `key`. `CompanyRouteDestinations.swift`: `case .saves: SaveSlotsView().mbScreen(title: "Saved careers", subtitle: "Each one is its own career", showsBack: true)`.
  2. `SettingsView` keeps `init(embedded: Bool = false)`. Not embedded: `.mbScreen(title: "Settings", accent: PhoneApp.settings.mbAccent, showsBack: true)`. Embedded (in the title screen's sheet): the same cards in an `MBScroll` with no header. Delete `SettingsBackdrop`, `group`, `toggleRow`, `plainRow`, `titleBlock`, `rule`.
  3. Card recipe for every settings card: `mbCard(lift: .flat)`, padding `MB.Space.l`; a 36 pt `mbWell` circle with an `MBIconView` (size 18, `mbAccent.color`) at the left of the title row; title `cardTitle`; one `caption` in `MB.inkSoft`; the control at the right of the title row or under the caption. Cards stack with `MB.Space.gutter`; cards arrive with `rowStagger` on first appearance.
  4. Cards, in order:
     1. Account: `AccountSettingsGroup()` (6-J).
     2. Profile (only when `store.engine != nil`): `AvatarHead(look: ProfileLocal.shared.avatar, size: 44)`, title the player name, `caption` "Your look, name, friend code and who can see you", chevron; tap `store.openProfile()`; identifier `settings-profile`.
     3. Sounds (icon `.sound`): `caption` "Silent when the ringer is off."; `MBSwitch(isOn: $sounds)` (identifier `settings-sounds`); when on, under the caption: `micro` "Volume" and `MBSlider(value: $volume, range: 0...1, step: 0.1, marks: [])` with the percentage as `smallFigure` at the right. Turning on: set `soundsEnabled` first, then `MBSound.play(.reward)`. Each slider step: write `soundVolume`, then `MBSound.play(.coinIn(.m))`. Toast on switch change: `store.saved("sounds " + (v ? "on" : "off"))`. No toast on volume steps.
     4. Haptics (icon `.haptic`): `caption` "Feel taps, money and events."; `MBSwitch(isOn: $haptics)` (identifier `settings-haptics`). Turning on: set `hapticsEnabled` first, then `MBHaptics.play(.pressMain)`. Toast `store.saved("haptic feedback " + (v ? "on" : "off"))`.
     5. Ask before spending (icon `.coin`, only when `store.engine != nil`): `caption` "Spends under this amount go through without asking."; `MBSegmented(selection: $askStep, items: Array(ConfirmThreshold.sizes.indices), style: .tabs)` with labels `askLabel(step)` ("Always ask" for 0, else the scaled limit, e.g. "£2k"), which scrolls because there are six; on change `ConfirmThreshold.step = v` and `store.saved("asking before spending: " + askLabel(v).lowercased())`.
     6. Reminders and alerts (icon `.bell`): Reminders row with `MBSwitch` (turning on plays `MBSound.play(.toast)`), then one `MBRow` per `PushCategory` with its `title`, `detail` and an `MBSwitch` trailing (today's `pushBinding` logic unchanged), `caption` footer "Alerts need notifications allowed for Ledger in iOS Settings."
     7. Tutorial (icon `.info`, only with a game): `caption` "\(Tutorial.stepCount) short steps on your own company."; `Button("Replay the tutorial")` `MBSecondaryButtonStyle(size: .small)` (identifier `settings-replay-tutorial`) opening `mbConfirm` with today's `askReplay` text; on confirm `store.tutorialReplay()` and `store.show("The tutorial starts again.", tone: "good")`.
     8. Saved careers (icon `.document`, only with a game and not embedded): the current career line (player name, "Week n + 1"), chevron; tap `store.push(.saves)`; identifier `settings-saves`.
     9. Ledger Pro: a small gold card (`mbFeatureCard`, height 96): `overline` "Ledger Pro" in `MB.brassInk`, the plan name (`planName`, today's rules) in `cardTitle`, "Renews {date}" `caption` when `ent.plusRenews` is set; at the right `MBSecondaryButtonStyle(size: .small, onGold: true)` "Manage" (when `ent.isPlus`, calls `ent.manageSubscription()`) or "See plans" (otherwise, sets `ent.paywall = PaywallRequest(title: "Ledger Pro", feature: nil)`). `#if DEBUG`: a `MBQuietButtonStyle` "Debug plan: {mode}" under it calling `cycleDebugPlan()`.
     10. Acknowledgements (icon `.document`): `caption` "Plus Jakarta Sans, SIL Open Font License 1.1."; tap opens `mbSheet(isPresented:title: "Acknowledgements", detent: .full)` showing the text of `Bundle.main.url(forResource: "OFL-PlusJakartaSans", withExtension: "txt")` in `body` (read once in `.task`).
     11. Game: the leave action as `MBSecondaryButtonStyle(size: .regular)` with `leaveTitle` (today's rules) and "Saved first" `caption` when in game, identifier `settings-sign-out`; then the version line in `micro` `MB.inkFaint` centred. Keep the five taps on the version (0-D) and the `#if DEBUG` 1.5 s long press to the admin screen.
     12. Delete account: `DeleteAccountGroup()` (6-J).
  5. The settings values are read once in `@State` initial values from `UserDefaults` (keys `soundsEnabled`, `soundVolume`, `hapticsEnabled`, `remindersEnabled`, `askBelowStep`) through the types stage 1 and 2 built (`MBSound`, `MBHaptics`) and `Reminders.enabled`, `ConfirmThreshold.step`.
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Sounds switch on: knob slides (`MBMotion.pill`) | `select` (switch) | none |
  | 0 + same turn | The demonstration | none | `reward` |
  | 0 | Haptics switch on: knob slides | `pressMain` (the demonstration replaces the switch's `select`, one haptic per frame) | none |
  | per slider step | Volume moves 10% | `step` | `coinIn(.m)` at the new volume |
  | 0 | Any setting changed | none | toast `toast` (from the toast) |
- Reduce Motion: switches and cards cross-fade; feedback kept.
- Do not: show a card with no content (the Profile card is absent without a game); use `Toggle`, `Menu`, `NavigationLink` push for saves, or `Theme` tokens; play the haptic demonstration before `hapticsEnabled` is true; drop the gallery entry.
- Bugs to fix in passing:
  - `Features/Phone/SettingsView.swift:44-52` (empty Profile card on the start screen), `:14`, `:36`, `:179-182` (`askStep` has no control), `:36-39`, `:76` (confirmations never shown: they now reach the toast), `:63` (developer wording), `:56`, `:58` (both Feel rows use the phone glyph), `:100-104` (system `NavigationLink` push).
  - `Design/LedgerSlider.swift:157-170`: the haptic fires before the setting turns on, so turning haptics on gives no thump (the new switch plays after the write).
- Proof: screenshot `S74-settings` (launch `-showcase -ui-calm -ui-open app:settings`): cards with wells and switches, the Ask before spending strip, the gold Pro card, no rows with chevrons on hairlines. Owner checklist on TestFlight: Sounds on plays the reward chime; each volume step plays a coin at that volume; Haptics on thumps; each change shows a toast.
- Size: L

---

### 6-J. Account cards
- Goal: the account part of Settings looks and answers like the game: progress shows while signing in, exporting or checking a deletion, and the choice between two careers is shown as two career cards.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Online/AccountSettingsGroup.swift`, `native/App/Ledger/Features/Online/SignInButtons.swift`
  - Delete: none
- Build:
  1. `AccountSettingsGroup`: one `mbCard(lift: .flat)` with icon `.person` and title "Account". Unlinked: the status line (today's three cases) as `caption` with an `MBStatusPill` (`.closed` "Offline", `.live` "Connecting", `.closed` "Paused"); "Go online" `MBSecondaryButtonStyle(size: .small)` (identifier `settings-go-online`) when paused; `SignInButtons()`; notice `caption` `MB.inkSoft`; problem `caption` `MB.loss`; footer `caption` (today's text). Linked: `MBStatusPill(.ok, "Signed in with {provider}")`, display name `name`, the footer text; Export: `MBSecondaryButtonStyle(size: .small)` "Export my data" (identifier `settings-export-data`) showing its loading state while `working`; when the file is ready a `ShareLink` styled `MBSecondaryButtonStyle(size: .small)` "Share my data file".
  2. `DeleteAccountGroup`: an `mbCard(lift: .flat)` with icon `.warning` in `MB.loss`, title "Delete account", the footer `caption`, and `MBSecondaryButtonStyle(size: .small)` "Delete account" in loading state while `checking` (identifier `settings-delete-account`). When `deletionPreview()` returns nil: `MBHaptics.play(.refuse)`, `MBSound.play(.refuse)`, `store.tell("", "Could not reach the server. Try again.", tone: "bad")`. The confirm stays `mbConfirm` with `destructive: true` (so it is a hold, `tone: .danger`, "Hold to delete").
  3. `SignInButtons`: while `checked` is false, two placeholder capsules (height 48, radius 24, `MB.well` with `MB.hairFaint` edge, opacity pulse 0.6 to 1.0 over 1.4 s; still under Reduce Motion and Low Power). The Apple button keeps `SignInWithAppleButton(.continue)` with `.signInWithAppleButtonStyle(.white)`, height 48, clipped to `Capsule()`. Google: `MBSecondaryButtonStyle(size: .regular)` "Continue with Google", showing its loading state while `online.isLinking`. Buttons appear with `cardIn` when `checked` turns true. Unavailable: `caption` as today.
  4. `AccountChoiceHost`: replace `confirmationDialog` with `mbSheet(item: <online.accountChoice binding>, title: <title>, detent: .fit)`. Content: `.confirmSignIn`: the message `body` and `MBPrimaryButtonStyle(.regular)` "Sign in to that account", `MBQuietButtonStyle(role: .cancel)` "Cancel" (calls `online.cancelAccountChoice()`). `.chooseGame(offer)`: two career cards side by side (`.half`, `mbCard`): "This phone" (from `store.engine` or `store.currentSaveSummary()`: player name, week + 1, net worth `MBMoney`) and "The account" (`offer.savedGame`: title, week, saved date); each card has its button under it: "Keep this phone's game" (`MBSecondaryButtonStyle`) and "Load the account's game" (`MBPrimaryButtonStyle`); when the account has no game, one card and "Switch to this account"; then the `caption` "The online profile made on this phone is left behind." and Cancel. Same `online` calls as today.
- Beats: none timed beyond the components' own (`cardIn` for the sign-in buttons, button loading dots).
- Reduce Motion: placeholders do not pulse; buttons fade in.
- Do not: restyle the Apple button's logo or colours (Apple's rules); use `confirmationDialog`; promise gold in a way that shows a figure before it is paid.
- Bugs to fix in passing: `Features/Online/AccountSettingsGroup.swift:96`, `:113` (working states only disable rows), `:129` (failed deletion preview shows nothing); `Features/Online/SignInButtons.swift:42-45` (nothing drawn while options load, then pop-in), `:163-165` (no indicator while linking), `:79` (system action sheet for the highest-stakes save choice).
- Proof: screenshot `S75-account` (launch `-showcase -ui-calm -ui-open app:settings`, scrolled to the top): account card with status pill and sign-in buttons. Screenshot `S76-account-choice` (launch `-showcase -ui-signed-in -ui-open accountChoice`, 6-O): two career cards side by side.
- Size: M

---

### 6-K. Saved careers
- Goal: each career is a card with its company, net worth, day and a small chart; tapping one grows it open to play, rename or delete it, and switching shows the gold line instead of freezing.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/SaveSlotsView.swift` (rewritten whole)
  - Delete: none
- Build:
  1. `SaveSlotsView` keeps `init()`. Rows load once in `.task` and after each action into `@State rows` (today's `reload()` sort: current first, then by slot id). Currency per row: built once in `reload()` from `SaveSummary.countryCode` through the country book (one `static let` list, as in 6-C) into the row struct.
  2. Header line: `caption` "{rows.count} of {limit} careers" with `ProMark(feature: .saveSlots)` (6-L) at the right.
  3. Career card (`mbCard`, full width, closed height 112, namespace `@Namespace private var ns`, `matchedGeometryEffect(id: row.id, in: ns)`): `name` the company name (`summary.companyName`, else the player name); `caption` "{player} · Week {week + 1} · Day {day + 1}"; at the right `MBMoney(amount: summary.netWorth, currency:, role: .cardFigure, kind: .amount)` and under it `MBSparkline(points: summary.trend ?? [], tone:)` 64 x 30 (hidden under 2 points). The current career shows `MBStatusPill(.live, "Playing")` at the top-right. Unreadable: `MBStatusPill(.bad, "Unreadable")`, no figure.
  4. Tap a card (not the current one): `open = row.id` inside `withAnimation(MBMotion.enter)`; the card grows in place to its open height (`.fit`): a larger `MBSparkline` (full width, height 60), `caption` "Saved {date, time}", then the actions: `Button("Play this career")` `MBPrimaryButtonStyle(size: .regular)` (disabled when unreadable) which opens `mbConfirm` with today's `askSwitch` texts and on confirm runs `Task { await store.switchCareer(to: r.id); reload() }` (the gold line covers it, 6-A and 6-B); `Button("Rename")` `MBSecondaryButtonStyle(size: .small)` which swaps the name line for an `MBField` (focused) with "Save" and "Cancel" `MBQuietButtonStyle` (invalid: the field's invalid state and message "That name is empty or already used."); `MBHoldButton(title: "Hold to delete", doneTitle: "Deleted", tone: .danger, duration: 1.1) { store.deleteSlot(r.id); reload() }` (the card leaves with `cardOut`). Tap the open card's top area or another card: it closes on `MBMotion.exit`.
  5. New career card: `cardTitle` "New career", `caption` "This career is kept in its own slot and goes on from where you leave it.", `MBSecondaryButtonStyle(size: .regular)` "Start a new career" through `ent.run(.saveSlots, "More save slots")`, then today's `askNewCareer` confirm and `Task { if !(await store.parkForNewCareer()) { store.show("This career could not be put aside.", tone: "warn") } }`; when full, `store.tell("", "All {limit} slots are used. Delete one first.", tone: "warn")`. An `MBRoundButton(icon: .info, label: "About careers")` opens a `.fit` `mbSheet` with today's `InfoSheetButton` text.
  6. Cloud backup card (shown only when `CloudConfig.iCloudReady`, as today): `cardTitle` "Cloud backup" with `ProMark(feature: .cloudBackup)`, `caption` "Last backup {date}" or "No backup yet" (delete the unreachable "Needs iCloud set-up" branch), "Back up now" and "Restore" `MBSecondaryButtonStyle(size: .small)` (same `ent.run` gates); backing up shows the button's loading state; success `store.show("Backed up.", tone: "good")` (now a toast); restore runs `Task { await store.restoreBackup(text:) }` with today's confirm.
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Card grows open (`MBMotion.enter`, about 0.4 s); actions arrive with `rowStagger` | `tick` (press) | none |
  | 0 | Card closes (`MBMotion.exit`) | `tick` | none |
  | hold | Delete ring fills 1.1 s | `holdClimb` | `holdRise` |
  | land | Card leaves (`cardOut`) | `holdLand` | `stamp` |
  | Play this career | Gold line covers the switch (6-B) | `pressMain` | `tapMain` |
- Reduce Motion: open and close cross-fade 0.15 s with the height jumping; the deleted card fades.
- Do not: show "week {week}" anywhere (always week + 1); use `TinyButtonStyle`, `Card`, `InfoSheetButton` or `TextField` directly; delete without a hold.
- Bugs to fix in passing: `Features/Phone/SaveSlotsView.swift:48` (week shown one lower than on the start screen), `:120` (unreachable branch), `:146` ("Backed up." never shown), no haptic or animation anywhere in the file, `:109` (career switch on the main thread with no feedback, fixed with 6-A).
- Proof: screenshots `S77-saves` and `S78-saves-open` (launch `-showcase -ui-calm -ui-open saves`, then tap the first parked career; the showcase run parks one career first in the test, 6-O): cards with figures and sparklines; one card grown open with Play, Rename and Hold to delete.
- Size: M

---

### 6-L. The paywall as a gold membership card
- Goal: a locked extra opens a gold membership card with the player's name on it, the price and what Pro gives, instead of a paragraph that sends the player away.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Paywall/PaywallView.swift` (rewritten whole), `native/App/Ledger/Features/Paywall/ProMark.swift`, `native/App/Ledger/Features/Paywall/AdOffers.swift`
  - Delete: none
- Build:
  1. `PaywallHost`: `mbSheet(item: <ent.paywall binding>, title: "Ledger Pro", detent: .fit) { PaywallView(request: $0) }`.
  2. `PaywallView` content, top to bottom:
     - When `request.lead` is not empty: `body` `MB.inkSoft` centred.
     - The membership card (`mbFeatureCard`, width = sheet width - 32, aspect 1.586 : 1, radius `MB.Radius.card`): top-left `overline` "Ledger Pro" (allowed: label on a gold card is `MB.brassInk`, DESIGN 5.5 labels 12/800 #2A1E0B); the player's name `ProfileLocal.shared.name` in `screenTitle` `MB.brassInk` at the vertical centre-left ("engraved": a 1 pt #FFF6DE @55% copy offset y +1 under it); bottom-left `caption` "Member card" in `MB.brassInkSoft`; bottom-right the `.ledgerMark` 28 pt in `MB.brassInk` @60%; top-right the price: `purchases.price(.plan(.pro))` in `bigFigure` `MB.brassInk` (hidden when nil, with `caption` "Price in the Store").
     - `request.title` in `cardTitle` (what was locked, for example "More save slots").
     - Perks, one `MBRow` each with `MBIconView(.check, size: 16, color: MB.gain)`: "3 career slots instead of 1", "Cloud backup of your careers", "No adverts", "+\(GoldPrices.proBundleGold.formatted()) gold, once". Then `caption` `MB.inkSoft`: "Comfort and looks, never game progress."
     - `Button("Open the Store")` `MBPrimaryButtonStyle(size: .large)`, identifier `paywall-store`, action as today (`ent.paywall = nil; StorePurchase.afterPopup { store.openApp(.store) }`).
     - When `ads.canOfferPass`: `Button("Try Pro for a day: watch an ad")` `MBQuietButtonStyle`, identifier `paywall-pass`, disabled while an ad shows or a purchase is busy; it plays `tick`/`tap` from the style.
     - `Button("Restore purchases")` `MBQuietButtonStyle(role: .cancel)` calling `Task { await purchases.restore() }`.
  3. Entrance: the card rises with `cardIn`; when it settles, one `sheen` crossing (1.2 s), then no more (it is not on a live loop). No overshoot.
  4. `PostM7Paywall`: add `@State private var armedAt: Int?`; when M7 turns done set `armedAt = week * 7 + day`; `ready` additionally requires `store.engine.map { $0.state.week * 7 + $0.state.day } ?? 0 > armedAt ?? Int.max` (at least one day after the first profitable month, not on top of it) and `MBEventCenter.stage == nil`.
  5. `ProMark.swift`: delete the empty `extension View {}` (lines 25-26). The mark becomes a small pill (height 22, radius 11, fill `MB.brassWash`, edge `MB.brassWashEdge`): `MBIconView(.lock, size: 11, color: MB.brass)` and "Pro" in `pill` `MB.brass`. The first time a `ProMark` appears in a session (a static `Bool`), one sheen band crosses it (0.6 s `easeInOut`); none under Reduce Motion or Low Power. Accessibility "Needs Ledger Pro".
  6. `AdOffers.swift`, `DoubleGrantLink`: the link becomes `MBQuietButtonStyle` "Watch an ad: double this week's grant" with the amount as `MBMoney(extra, role: .smallFigure, kind: .change)` after it; after a paid ad: the line becomes `MBMoney(paid, role: .rowFigure, kind: .change)` + `caption` "paid into your account" (the cash figure on screen rolls by itself, DESIGN 7.6); when `watchForDouble` returns 0: `store.tell("", "The ad did not finish. Nothing was paid.", tone: "n")`.
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Sheet rises (`sheetIn`) | `open` (sheet) | none |
  | 150 | Card rises (`cardIn`) | none | none |
  | 550 | One sheen crosses the card (1.2 s) | none | none |
- Reduce Motion: card fades in; no sheen.
- Do not: tilt the card with the device or flip it in 3D; loop the sheen; show prices that the store has not returned; open the paywall over a moment or the morning card.
- Bugs to fix in passing: `Features/Paywall/PaywallView.swift:173` (no price, plan or perk list), `:189-194` (ad link without haptic), `:60-87` (automatic paywall on top of the first profitable month); `Features/Paywall/ProMark.swift:25-26` (empty extension); `Features/Paywall/AdOffers.swift:13-15` (no feedback when the ad pays nothing).
- Proof: screenshot `S79-paywall` (launch `-showcase -ui-calm -ui-open paywall`): the gold card with the showcase player's name and price, four perks, Open the Store.
- Size: M

---

### 6-M. The game's icon
- Goal: the home-screen icon is the same gold line mark the game opens with.
- Files:
  - Create: `native/tools/make_app_icon.py`
  - Change: `native/App/Ledger/Assets.xcassets/AppIcon.appiconset/Contents.json` and every PNG in that folder
  - Delete: the nine `icon-ipad-*.png` files in `native/App/Ledger/Assets.xcassets/AppIcon.appiconset/` and their entries in `Contents.json` (`TARGETED_DEVICE_FAMILY` is 1)
- Build:
  1. `make_app_icon.py` (Python 3, Pillow only; first comment line `# Renders the app icon: the gold Ledger mark on the stage ground, at every size iPhone needs.`). Run as `python3 -I native/tools/make_app_icon.py native/App/Ledger/Assets.xcassets/AppIcon.appiconset`.
  2. Master 1024 x 1024, rendered at 4096 and downsampled with `LANCZOS`: background #090807; the top ground glow (an ellipse 0.77 x 0.49 of the width, centred at x = 0.5, y = -0.03, radial gradient #F2C9A0 at 18% opacity to clear at 70% of the radius; DESIGN 5.1 morning top glow); the mark: the `.ledgerMark` path of 6-B (`M7 3.5 V17.5 Q7 19.5 9 19.5 H21` in 24 units) scaled so the 24-unit box is 0.62 of the icon width and centred, stroke width 6% of the icon width, round caps and joins, filled with a vertical gradient #FBEBC2, #E6C993 at 0.34, #D0AC74 at 0.68, #B8935C (`MB.litBrass`); a bloom: the same stroke in #F0D49A, Gaussian blur 3% of the width, at 45% opacity, under the mark. No text, no border, no transparency (fully opaque RGB).
  3. Write `AppIcon.png` (1024) and the iPhone files the folder already lists: 40, 60, 58, 87, 80, 120, 120, 180 px (`icon-iphone-20@2x` 40, `20@3x` 60, `29@2x` 58, `29@3x` 87, `40@2x` 80, `40@3x` 120, `60@2x` 120, `60@3x` 180), and `icon-marketing-1024.png` (1024).
  4. `Contents.json`: keep the universal 1024 entry and the iPhone entries; remove every `"idiom": "ipad"` entry.
- Beats: none. Reduce Motion: not applicable.
- Do not: add text or a frame; leave transparency in any PNG (App Store rejects it); edit `project.yml`.
- Bugs to fix in passing: the placeholder icon (`Assets.xcassets/AppIcon.appiconset`) and its unused iPad sizes.
- Proof: open `native/App/Ledger/Assets.xcassets/AppIcon.appiconset/AppIcon.png` with the Read tool here and check: black-brown ground, one gold L with an underline foot, soft glow, nothing else. CI app-build green (asset catalogue compiles).
- Size: S

---

### 6-N. Online startup actions: the success cue after the server answers
- Goal: opening, investing, buying or selling in the Startups tab gives its success sound and haptic only when the server says yes; a refusal never follows a success cue.
- Files:
  - Create: none
  - Change: the file that declares `struct PendingAction` (`grep -rln "struct PendingAction" native/App/Ledger`; `Design/Components/MBConfirm.swift` per DESIGN.md 6.10, `Design/Components.swift:533` before), `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Features/Phone/StartupFlows.swift`, `native/App/Ledger/Features/Phone/StartupsYours.swift`
  - Delete: none
- Build:
  1. `PendingAction`: add `var waitsForAnswer = false` directly before `var run: () -> Void`, with the comment `/// The action asks a server; its success cue plays when the answer arrives, not on confirm.`
  2. The confirmed-action runner: in `GameStore.runConfirmed(_:)` (`Core/GameStore.swift:731-740` today) change `guard !c.refused, !c.told else { return }` to `guard !c.refused, !c.told, !action.waitsForAnswer else { return }`. If stage 5 moved the success sound and haptic of a confirmed action into `mbConfirm`, apply the same guard there (search for the line that plays the confirm's success sound and haptic).
  3. `StartupFlows.swift:10-13` (`StartupPopup.ask`): pass `waitsForAnswer: true`. `StartupsYours.swift:317` (found) and `:382` (open to investors): pass `waitsForAnswer: true`.
  4. In each `.done` branch (`StartupFlows.swift:82`, `:143`, `:218`; `StartupsYours.swift:325`, `:387`): replace `Haptics.success()` with `MBHaptics.play(.sealThud); MBSound.play(.stamp)` (DESIGN 10.4: a deal filled is `sealThud`/`stamp`). In each `.refused` branch (`:83`, `:144`, `:219`, `:326`, `:388`): replace `Haptics.warning()` with `MBHaptics.play(.refuse); MBSound.play(.refuse)`. The `store.tell` lines stay (they are toasts).
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | confirm | Sheet leaves; nothing else | none | none |
  | server yes | Toast with the result | `sealThud` | `stamp` |
  | server no | Toast with the reason | `refuse` | `refuse` |
- Reduce Motion: unchanged (feedback only).
- Do not: restyle these sheets (stage 7 rebuilds the Startups tab); change `StartupMarketStore` calls; mark a local, synchronous action `waitsForAnswer`.
- Bugs to fix in passing: `Core/GameStore.swift:738` with `:727` (`paymentOut` and `Haptics.success()` before the async call resolves), `StartupFlows.swift:82` (double success haptic on the good path).
- Proof: unit test `StartupCueTests` (NEW in `native/App/LedgerTests/StartupCueTests.swift`): a `PendingAction` with `waitsForAnswer: true` run through `GameStore.runConfirmed` adds no outcome (`store.outcomes.isEmpty`) and a normal one adds one; runs in the `which=proof` CI job.
- Size: S

---

### 6-O. Gallery entries, test hooks, films and tests
- Goal: every first-impression moment can be played from the gallery and filmed on CI, and the UI tests walk the new screens.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Core/TestHooks.swift`, `native/App/Ledger/Core/TestHookRunner.swift`, `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`, `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/Features/Start/StartView.swift`, `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`, `native/App/LedgerUITests/ScreenShotsTests.swift`, `native/App/LedgerUITests/FeatureToursFlows.swift`
  - Delete: none
- Build:
  1. `TestHooks.swift`: NEW `let firstLaunch: Bool` (`-ui-first-launch` present) and `var forceTitle: Bool` (set by the `title` route). Like every hook they act only with `-showcase`.
  2. `RootView.swift`: when `TestHooks.shared.urlsAllowed && (TestHooks.shared.firstLaunch || TestHooks.shared.forceTitle)`, show `StartView()` in place of the game. `StartView.swift`: when `TestHooks.shared.firstLaunch`, treat `Terms.accepted` and `store.hasSavedGame` as false for this process (title first launch, then terms, then the founder flow; the new game replaces the showcase engine, which never saves).
  3. `TestHookRunner.open` routes (NEW): `title` (`TestHooks.shared.forceTitle = true`), `tutorial` (`store.tutorialReplay(); store.selectTab(.company)`), `saves` (`store.selectTab(.phone); store.push(.saves)`), `accountChoice` (sets `online.accountChoice` to a `.chooseGame` sample offer from the mock service; returns false when not signed in). `newCompany`, `paywall`, `app:settings` exist.
  4. `TestHookRunner.TestEvent` (NEW cases): `founding = "founding"` (calls `FoundingCenter.shared.begin` with a sample `FoundingMoment.Summary` built from the showcase's first company: its name, trade, city, cost 48,000 in the home currency, cashBefore = cash + 48,000, cashAfter = cash, `first: false`, `companyID` its id; changes no game state), `foundingFirst = "founding.first"` (same with `first: true`), `launchLine = "launch"` (`LaunchState.shared.phase = .drawing; LaunchState.shared.arrivalPending = true`), `tutorialDone = "tutorial.done"` (`store.tutorialFinish()` on a replayed tutorial, then `store.noteTutorialDone()`). `changesGame` false for the first three, true for `tutorialDone`.
  5. `GalleryCatalog.swift`: NEW section `first` "First impression" with entries: `gallery-first-launch` "Launch line" (event `launch`), `gallery-first-founding` "Founding moment", `gallery-first-founding-first` "First founding with painting", `gallery-first-title` "Title screen" (route `title`), `gallery-first-spotlight` "Tutorial light" (route `tutorial`), `gallery-first-paywall` "Membership card" (route `paywall`), `gallery-first-founder` "Founder card stages" (a NEW gallery page that shows `MBFounderCard` with sample data and an `MBSegmented` over its five stages, playing each stage's animation on change).
  6. `FilmTests.swift` and `film-list.txt`: NEW methods, each launching with `-showcase -ui-calm` plus the listed arguments, recording 4 s unless noted:
     - `testF60_LaunchLine` (`-ui-slow 4`; cold launch, 6 s)
     - `testF61_ContinueVeil` (`-ui-open title`, tap `start-continue`, 6 s)
     - `testF62_FoundingMoment` (`-ui-event founding -ui-event-delay 1 -ui-slow 4`, tap `founding-continue` after 12 s; record 16 s)
     - `testF63_FoundingMomentReduced` (`-ui-event founding -ui-reduce-motion YES`)
     - `testF64_LaunchReduced` (`-ui-reduce-motion YES`)
     - `testF65_FounderSign` (`-ui-first-launch -ui-slow 4`; walk `start-new`, `terms-accept`, `avatar-continue`, `founder-next-name`, `country-GB`, `founder-next-country`, `trade-cafe`, `trade-open`, `setup-next`, then `press(forDuration: 1.3)` on `setup-start`; record from the press, 12 s)
     - `testF66_FoundLater` (`-ui-open newCompany`; pick the first enabled `trade-` card, `new-company-start`, `new-company-review`, press `new-company-pay` 1.3 s; record from the press, 8 s)
     - `testF67_Spotlight` (`-ui-open tutorial -ui-slow 2`; tap the first `company-card-` element after 2 s)
     - `testF68_SpotlightReduced` (`-ui-open tutorial -ui-reduce-motion YES`)
  7. `ScreenShotsTests.swift`: NEW set M "First impression" with `S60` to `S79` as named in the packages above, each with its launch arguments. Replace the old new-game walk (lines 388-462) with the founder walk of `testF65` (ids above) and the first-product step on `first-item-<id>`/`first-item-confirm` (kept). Replace `coachIDs` (`coach-skip`, `coach-next`) handling: the spotlight never blocks, so the screenshot walk taps `coach-skip` once if present and goes on.
  8. `FeatureToursFlows.swift` (the new-company tour around lines 250-330): use `trade-<id>`, `new-company-start`, `new-company-review` (replaces `new-company-start` on step 2), `new-company-pay` (pressed 1.3 s), then expect `founding-continue` within 8 s and tap it; expect a `company-card-` element on Home within 3 s. Rename the tour method to `testT04_NewCompany` if it has another name, so the proof lines above can name it.
- Beats: none of its own.
- Reduce Motion: the films ending in `Reduced` cover it.
- Do not: let any new hook work without `-showcase`; let `founding` change the game; film more than eight clips in one `which=proof` run (stage 0 budget: split into two runs, F60 to F64 and F65 to F68).
- Bugs to fix in passing: none beyond the identifiers the rebuilt screens changed.
- Proof: the two `which=proof` runs and one `which=screens` run of this stage, with the filmstrips and screenshots named above saved under `native/design/polish/proof/stage-6/` (frame strips by `native/tools/filmstrip.sh`) and listed in `native/design/polish/proof/stage-6/runs.txt` with run ids.
- Size: M

## Order and parallel work (which packages can run at the same time, which files collide)

1. Wave 1, in parallel: 6-A (GameStore, engine save summary, the minimal caller edits), 6-G (CompanySetupScreen, FirstItemPicker), 6-J (AccountSettingsGroup, SignInButtons), 6-L (Paywall folder), 6-M (icon tool and asset). No shared files.
2. Wave 2, after 6-A, in parallel: 6-B (LaunchLine, RootView, LedgerApp, GameStore line in `loadInitialSave`, MBCardGrid, MBGlyph, colorset), 6-C (StartView, TermsView, Onboarding assets), 6-I (SettingsView, NavigationRoutes, CompanyRouteDestinations), 6-K (SaveSlotsView). 6-C and 6-K both read the country book: each keeps its own `static let`, no shared file.
3. Wave 3, after 6-B, in parallel: 6-D (Founding folder, MBLetterSet, RootView overlay, StartCompanyView and NewCompanyStart trims, the stage-4 company card modifier) and 6-N (PendingAction file, GameStore `runConfirmed`, Startup files). Both touch nothing of the other.
4. Wave 4, after 6-C and 6-D, in parallel: 6-E (MBFounderCard, FounderSetupScreen, StartView, AvatarPickers, OwnPlayerCard), 6-F (Founding screen files, NewCompanyRoute, StartCompanyEstimator, the Phone deletes), 6-H (MBSpotlight, TutorialTours, FirstWeekGoalCard, CoachTourHost, FirstRunTutorial, ItemPriceSheet line, stage-4 Home summary and item-to-card files).
5. Wave 5: 6-O (hooks, gallery, RootView and StartView hook lines, UI tests).

Collisions to watch:
- `Core/GameStore.swift`: 6-A, then 6-B (one line), then 6-N (one guard). Never two at once.
- `Features/Root/RootView.swift`: 6-B, then 6-D, then 6-O.
- `Features/Start/StartView.swift`: 6-A (two calls), then 6-C (rewrite), then 6-E (founder phase), then 6-O (hook).
- `Features/Phone/StartCompanyView.swift` and `NewCompanyStart.swift`: 6-D removes the pickers, 6-F deletes the files.
- Stage-4 Home files: 6-D adds `.foundingArrival` to the company card; 6-H adds the first-week item and card case. If stage 4 put the company card and the grid mapping in one file, run 6-H after 6-D on that file.
- One CI app-build per merged package; one `which=screens` and two `which=proof` runs for the whole stage (stage 0 budget: 150 wall minutes).

## Surface coverage

| surface | file | package id |
|---|---|---|
| LedgerApp | LedgerApp.swift:5 | 6-B |
| AppLaunchSplash | Design/AppLaunchSplash.swift:3 | stage 8 (8.1 removes it; the grow transition of stage 2 replaces it) |
| TermsView | Features/Online/TermsView.swift:20 | 6-C |
| StartView | Features/Start/StartView.swift:10 | 6-C (6-E wires the founder phase) |
| StartPictures | Features/Start/StartView.swift:167 | 6-C (deleted) |
| NewPlayerSetup | Features/Start/NewPlayerSetup.swift:8 | 6-E (replaced by FounderSetupScreen) |
| AvatarSetupStep | Features/Start/AvatarSetupStep.swift:4 | 6-E (face and name steps) |
| NewPlayerSetup.countryStep | Features/Start/NewPlayerSetup.swift:93 | 6-E |
| NewPlayerSetup.tradeStep | Features/Start/NewPlayerSetup.swift:146 | 6-E |
| NewPlayerSetup.detailStep | Features/Start/NewPlayerSetup.swift:212 | 6-E (terms summary on the trade step) |
| NewPlayerSetup.nameStep | Features/Start/NewPlayerSetup.swift:251 | 6-E (company step) |
| NewPlayerSetup.optionsStep | Features/Start/NewPlayerSetup.swift:269 | 6-E (channel on the company step) |
| HomeSummary | Features/Home/HomeView.swift:7 | stage 4 (6-H adds the first-week card item) |
| HomeTopLine | Features/Home/HomeView.swift:69 | stage 4 |
| NetWorthCard | Features/Home/HomeView.swift:96 | stage 4 |
| HomePassCard | Features/Home/HomePassCard.swift:5 | stage 4 |
| HomeWorldStrip | Features/Home/HomeWorldStrip.swift:7 | stage 4 |
| NextDayDock | Features/Home/NextDayDock.swift:4 | stage 4 |
| HomeDecisionPopup | Features/Home/HomeDecisionButtons.swift:8 | stage 4 |
| InsightsView | Features/Home/HomeInsights.swift:5 | stage 4 |
| LevelLadderView | Features/Home/LevelLadder.swift:6 | stage 9 (reached from Goals and Profile, 9.4) |
| LevelLockCard / LevelLockScreen / LevelGuard | Features/Home/LevelLock.swift:10 | stage 10 (10.1, `MBLockedCard`) |
| CoachTourHost | Features/Home/CoachTourHost.swift:6 | 6-H |
| GuideMarkView | Design/GuideMarks.swift:5 | 6-H (deleted) |
| CoachMarks | Design/CoachMarks.swift:60 | 6-H (deleted; data moved to TutorialTours) |
| InboxView | Features/Inbox/InboxView.swift:9 | stage 4 |
| InboxMailRow | Features/Inbox/InboxMailRow.swift:42 | stage 4 |
| MessageCard | Features/Inbox/InboxView.swift:317 | stage 4 |
| PaywallView | Features/Paywall/PaywallView.swift:4 | 6-L |
| ProMark | Features/Paywall/ProMark.swift:4 | 6-L |
| DoubleGrantLink | Features/Paywall/AdOffers.swift:4 | 6-L (the week recap that hosts it is stage 4) |
| SettingsView | Features/Phone/SettingsView.swift:5 | 6-I |
| AccountSettingsGroup / DeleteAccountGroup | Features/Online/AccountSettingsGroup.swift:4 | 6-J |
| SignInButtons | Features/Online/SignInButtons.swift:5 | 6-J |
| AccountChoiceHost | Features/Online/SignInButtons.swift:68 | 6-J |
| SaveSlotsView | Features/Phone/SaveSlotsView.swift:5 | 6-K |
| RatingRequest | Core/RatingRequest.swift:5 | stage 5 (the moments that replace the dismiss paths calling `requestRatingIfDue`) |
| FirstRunTutorial (no surface) | Core/FirstRunTutorial.swift:4 | 6-H |
| GuidedStartView | Features/Phone/StartCompanyView.swift:8 | 6-F (deleted) |
| StartChooseView | Features/Phone/StartCompanyView.swift:85 | 6-F (deleted; suggestions section) |
| StartMatchesView | Features/Phone/StartCompanyView.swift:145 | 6-F (deleted; suggestions section) |
| StartBrowseView | Features/Phone/StartCompanyView.swift:226 | 6-F (deleted; trade step) |
| StartConfirmView | Features/Phone/StartCompanyConfirm.swift:8 | 6-F (deleted; sign step) |
| NewCompanyView | Features/Phone/NewCompanyView.swift:8 | 6-F (deleted; trade step) |
| NewCompanySetupView | Features/Phone/NewCompanyOnePage.swift:38 | 6-F (deleted; set-up step) |
| NewCompanyDetailedSetupView | Features/Phone/NewCompanySetupView.swift:33 | 6-F (deleted; set-up step) |
| NewCompanyReviewView | Features/Phone/NewCompanySetupView.swift:264 | 6-F (deleted; sign step) |
| TradeDetailView | Features/Phone/NewCompanyStart.swift:8 | 6-F (deleted; franchise link goes to FranchisesView) |
| PremisesPicker | Features/Phone/NewCompanyStart.swift:220 | 6-D (moved and rebuilt) |
| SalesChannelPicker | Features/Phone/StartCompanyView.swift:329 | 6-D (moved and rebuilt) |
| registerNewCompany (logic) | Features/Phone/NewCompanyOnePage.swift:7 | 6-D (`CompanyFounding.commit`) |
| NewCompanyRoute + PlayerHistory | Features/Phone/NewCompanyRoute.swift:5 | 6-F |
| NewCompanyStepBar / StartBar | Features/Phone/NewCompanyOnePage.swift:123; StartCompanyView.swift:50 | 6-F (deleted) |
| StartEstimator / StartText | Features/Phone/StartCompanyEstimator.swift:6 | 6-F |
| PlanStatement | Features/Phone/PlanStatement.swift:8 | 6-F (deleted; money cards) |
| CompanySetupScreen | Features/Companies/CompanySetupScreen.swift:7 | 6-G |
| FirstItemPicker | Features/Companies/FirstItemPicker.swift:7 | 6-G |
| StartupsView | Features/Phone/StartupsView.swift:102 | stage 7 |
| StartupsHeader | Features/Phone/StartupsView.swift:158 | stage 7 |
| StartupsLockCard | Features/Phone/StartupsView.swift:191 | stage 7 |
| YourStartupsSection | Features/Phone/StartupsYours.swift:10 | stage 7 |
| FoundStartupSheet | Features/Phone/StartupsYours.swift:218 | stage 7 (6-N moves its success cue after the server answer) |
| OpenToInvestorsSheet | Features/Phone/StartupsYours.swift:334 | stage 7 (6-N moves its success cue after the server answer) |
| StartupLaunchSheet | Features/Phone/StartupsYours.swift:395 | stage 7 |
| StartupBrowseSection | Features/Phone/StartupMarketView.swift:64 | stage 7 |
| StartupPageView | Features/Phone/StartupMarketView.swift:149 | stage 7 |
| InvestStartupSheet | Features/Phone/StartupFlows.swift:16 | stage 7 (6-N moves its success cue after the server answer) |
| BuySharesSheet | Features/Phone/StartupFlows.swift:90 | stage 7 (6-N moves its success cue after the server answer) |
| SellSharesSheet | Features/Phone/StartupFlows.swift:151 | stage 7 (6-N moves its success cue after the server answer) |
| StartupSharesSection | Features/Phone/StartupsShares.swift:10 | stage 7 |
| SellStakeSheet | Features/Phone/StartupsShares.swift:91 | stage 7 |
| PlanRows | Features/Phone/StartupMarketView.swift:300 | stage 7 |

Check: the 37 surfaces of `map/data/shell-start-home.json` and the 28 of `map/data/new-company-startups.json` all appear above (checked with a script over both files); 36 are carried out here, 29 belong to stages 4, 5, 7, 8, 9 and 10.

## Risks and how each is contained

- A component from stages 1 to 5 is missing or named differently from DESIGN.md (most likely: `MBChip`'s action, `MBField`'s placeholder, `MBRow`'s initialiser, `MBEventCenter.beginTask`). Contained: every package starts with the precondition grep; a missing type stops the package and is reported; differences in an initialiser's labels follow the code that exists, never a new local copy. "Needed from DESIGN.md" lists each gap with a proposal.
- The new game is not built when the player taps Continue on the founding moment, or the build fails. Contained: Continue shows its loading state until `engineReady`; a failed build ends the moment at once and opens the "Could not start" sheet with Try again; the founder flow's draft is kept, so nothing is chosen twice.
- The founding card has nowhere to land (more than 8 companies, the grid in one column at large text, stage 4 not reporting frames). Contained: a 400 ms wait for the frame, then the shrink toward the Home tab icon; the Home card is shown again in every case by `landed()`.
- UI tests and tours break on renamed identifiers. Contained: identifiers are kept where the action is the same (`start-new`, `start-continue`, `terms-accept`, `avatar-continue`, `country-<code>`, `trade-<id>`, `trade-open`, `setup-next`, `setup-start`, `new-company-start`, `new-company-pay`, `first-item-confirm`, `coach-skip`, `coach-next`); 6-O updates the walks for the rest and both proof runs must pass.
- Old saves fail to decode after the summary change. Contained: the three new summary fields are optional with defaults, `SaveSummaryTests.testOldSummaryDecodes` decodes an old summary, and `SaveStoreTests` and `SaveRoundTripTests` run before the merge.
- A non-blocking spotlight lets the player wander and the light points at something gone. Contained: the existing most-exact-first fallback marks re-target the light to the tab that leads back; Skip is always on the capsule; the first-week card still counts.
- The founding painting or a sound file does not exist yet. Contained: the painting is drawn only when `ArtIndex.has("moment.founding")`; `MBSound` plays nothing for a cue without a file (DESIGN 9.4), so every beat still works silently.

## Needed from DESIGN.md

1. `MBFounderCard` (6.11): name the summary and stage types `MBFounderCard.Summary` (fields as in 6-E step 1) and `MBFounderCard.Stage` (`.blank, .filling, .signed, .stamped, .live`), and state its signature path (6-E step 1).
2. `MBSpotlight` (6.13) says "Touches pass through the hole only", which is a blocking overlay; decision 6.4 says "No arrows or blocking overlays". Proposal: change the row to "The scrim never takes a touch; only the advice capsule does" and give the component the signature of 6-H step 4.
3. 15.3 deletes `CoachAnchorKey` with `CoachMarks.swift`; the spotlight needs the anchors. Proposal: keep `CoachAnchorKey`, `coachAnchor(_:enabled:)` and `coachTopStrip(_:height:)`, moved to `Features/Home/TutorialTours.swift`.
4. 10.2 line 3 makes "a founding flow" hold the queue but `MBEventCenter` (10.1) has no call for it. Proposal: `func beginTask(_ id: String)` and `func endTask(_ id: String)` on `MBEventCenter`, a set of open task ids; lines 4 to 7 wait while it is not empty.
5. `MBSheetCenter` (6.10) has no public "a sheet is showing" property. Proposal: `var isPresenting: Bool`.
6. `MBCardGrid` (6.6) needs the launch arrival of decision 6.1. Proposal: environment value `\.mbArrival: Bool` with the behaviour of 6-B step 6.
7. A letter-by-letter text renderer is named only as "a `TextRenderer`" (6.11). Proposal: `MBLetterSet` in `Design/Motion/MBLetterSet.swift` with `mbLetterSet(_:)`, 30 ms a letter, at most 0.72 s (6-D step 1).
8. 6.9 says a founding reuses `MBMomentCard(.contract)` with one crest. The decision needs the name to set letter by letter and the card to travel into the Home grid, which `MBMomentCard` does not do. Proposal: list `FoundingMoment` (`Features/Founding/FoundingMoment.swift`) as the founding layout, built from the same stage parts.
9. 14.3 names the image view `MBArt`/`MBArtKey`; stage 3 (3-E1) builds `ArtImage`/`ArtLoaded`/`ArtSource`. This stage uses the stage 3 names. Proposal: rename in DESIGN.md to the built names (or alias `MBArt` to `ArtImage`). The same applies to `MBCrestWell(art:)`: its `art` parameter should be `ArtSource?`.
10. 6.14 reaches the gallery with a 2 s long press on the Settings version line; stage 0 built five taps, and a DEBUG 1.5 s long press on the same line opens the admin screen. Proposal: change 6.14 to "five taps on the version line".
11. Initialisers that DESIGN.md does not spell out and this stage calls: `MBChip(title:icon:isSelected:action:)`, `MBField(text:placeholder:prefix:suffix:message:)`, `MBRow(title:subtitle:leading:trailing:action:)`, `MBEmptyState(drawing:title:action:)` with `action: (String, () -> Void)?`, `MBGoldDust(layer:)` with `enum Layer { case far, front }`, `MBPictureBand(source:height:kindLine:status:)`. Proposal: add these signatures to section 6.
12. `MBSound` and `MBHaptics` (8, 9.3) name the `UserDefaults` keys but not the Swift API. Proposal: `static var isEnabled: Bool` on both and `static var volume: Double` on `MBSound`.
13. `MBIcon` cases used here that 12.2 lists without the drawn glyph: `.ledgerMark` path (6-B step 1: `M7 3.5 V17.5 Q7 19.5 9 19.5 H21`) and `.handshake` (DESIGN 12.3 "new"); `.bed` and `.laptop` are named only in 12.4's app list. Proposal: add `.bed` `bed.double` and `.laptop` `laptopcomputer` to the case list of 12.2.

## Deliberately not done

- LedgerApp signature moment (leather ledger, gold seal pressed, cover lifting): decision 6.1 chose the gold line; no paper, leather or wax.
- AppLaunchSplash (icon unfolding into each app with a per-app flourish): stage 8 (8.1) and the grow transition of stage 2.
- TermsView signature moment (founding contract on paper, name inked as typed, gold seal pressed): no paper or ink (decision 2.4) and the name moved to the founder card (6.2); the terms are a calm card.
- StartView signature moment (the player's shopfront at night, "To let" board, camera pushing through the door): decision 6.1 chose the mark over gold dust; no new painting outside the 30 (decision 1.3).
- StartPictures signature moment (slow push-in scenes with ledger-entry captions): the carousel is removed; the title screen replaces it.
- NewPlayerSetup signature moment (an empty shop unit that fills in, door sign flipped to Open): decision 6.2 chose the founder card.
- AvatarSetupStep "Available" stamp landing on the card: the stamp is kept for signing; the username status line says when a name is free.
- Country step globe turning and pin dropping: no globe or world map (decision 8.5 "No world map"); prices rolling into the new currency is done (6-E).
- Trade step street of shopfronts and swinging price tags; the brand-new trade art set: picture cards with the existing trade art (decision 6.2, no new paintings, decision 1.3).
- Detail step cashier's count with notes and a loan slip sliding in: no flying money or paper (decision 2.4); the figures roll.
- Name step signwriter painting letters on a shop sign: the name sets letter by letter on the founder card and the struck company card instead (6-D, 6-E).
- Sales channel two doors opening (shop counter and loading bay): two picture cards with icons; no new art, no door animation.
- GuidedStartView stack of notes and an advisor's notebook; StartChooseView tokens dropping onto a plan; StartMatchesView storefronts flickering through weeks and a dealt deck: the guided path is removed by decision 6.3 (one flow); its matches survive as the "Suggested for your cash" cards.
- StartBrowseView high street with lit windows; NewCompanyView walking footfall figures and plan folder: one grid of picture cards with payback and status pills; no figures or folder art.
- NewCompanyDetailedSetupView floor plan with a "TO LET" board flipping to "SOLD": premises are picture cards with Rent and Buy; no floor plan.
- NewCompanyReviewView registration certificate folding into the company's card: the company card itself is struck (decision 6.3); no certificate.
- CompanySetupScreen premises furnishing itself and a shutter rolling up with a flickering OPEN sign: a gauge with one segment per item and a Ready seal; no room drawing (no new art).
- FirstItemPicker product placed on an empty shelf with a price tag: choice cards and a stamp; no shelf art.
- CoachTourHost mentor (the accountant's face, speech bubble, pen stroke, handshake, first reward): decision 6.4 chose the light; no mentor, no reward for finishing.
- GuideMarks pen stroke circling the control: no strokes or arrows (decision 6.4).
- CoachMarks desk lamp swinging between controls: carried out as the spotlight hole travelling on `MBMotion.enter`; no lamp drawing.
- Settings demonstrations as the map named them (the day-close cue for sounds, a desk bell for reminders): Sounds plays `reward` (DESIGN 9.3) and Reminders plays `toast`; there is no bell cue in DESIGN 9.1.
- Account link payout with gold pouring into the counter: no flying coins (decision 2.4); the balance rolls when the gold arrives.
- AccountChoiceHost two ledgers on a shelf: two career cards in a sheet.
- SaveSlotsView shelf of books pulled off and opened into Home: cards that grow open (decision 6.5).
- PaywallView membership card that tilts with the phone and turns over: no tilt (decision 2.5) and no 3D flip (DESIGN 7.10 animates transforms in 2D only); the perks sit under the card.
- DoubleGrantLink second cheque sliding out: no paper (decision 2.4); the paid amount rolls.
- RatingRequest timing after a felt win: stage 5, which owns the moments it should follow.
- Startups tab signature moments (cap table ring, workbench, pitch deck, launch countdown, heat shimmer, escrow vaults, coin jar): stage 7.
- Home and Inbox signature moments: stage 4.
