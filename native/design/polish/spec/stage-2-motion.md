# Stage 2. Motion and feel

## What the player gets (five lines at most)

- Every control answers the finger in one of three tiers (sink and tick, lit gold and firm tap, hold with a climbing ring), with about 12 distinct Core Haptics feels and never two in one frame.
- Tabs keep their place and cross-zoom while the gold pill glides; a company card or app icon grows into its screen and Back shrinks it home; the 0.5 s app splash is gone.
- Money figures roll to their new value with a gain or loss flash and a small rising delta label, also on first appearance; the flying money chip is gone.
- Sheets rise from the bottom and confirms are one short sheet with hold-to-confirm for irreversible acts; popups leave the way they came, only real rewards bounce, and nothing plays while it waits hidden in the queue.
- Reduce Motion turns movement into short cross-fades instead of hard cuts; Low Power Mode drops only decoration; the main action breathes and gold surfaces carry a slow sheen.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 2.1 Motion character. Chosen: **Weighted** (`board/motion-character.html`, option A). Recipe: spring 0.40 / 0.94 in, 0.32 / 1.0 out; popups rise 24 pt and scale from 0.96; press sinks to 0.97 over 90 ms ease-out and releases on spring 0.30 / 1.0; row contents stagger 35 ms; no overshoot anywhere except real rewards. Transform and opacity only.
- 2.2 Moving between screens. Chosen: **Grow from what you touched** (`board/motion-transitions.html`, option B). The tapped card or icon becomes the screen: `.matchedTransitionSource` plus `.navigationTransition(.zoom(sourceID:in:))` (iOS 18), with the name and figure travelling into the title and hero via matched geometry; an app icon floods its colour into the app header; Back shrinks home. Zoom spring 0.42 / 0.86, corner 14 to 0 pt, source colour holds to 40% then fades by 85%, page under scales 1.04 and dims 0.3. Tabs: pill glides on spring 0.38 / 0.92 and content cross-zooms 0.96 / 1.04 on spring 0.40 / 0.90. Remove the dead `ledger.zoomOn` flag and the 0.5 s app splash.
- 2.3 Touch: how controls answer a finger. Chosen: **Tiered by importance**. Small controls sink slightly and settle with a light tick. Main actions light up gold under the finger and release with a sheen and a firmer tap. Irreversible actions are held: a ring fills while the haptic climbs, then lands. About 12 distinct feels, one per kind of control, defined once in the haptic kit.
- 2.4 Money in motion. Chosen: **Rolling digits only** (`board/motion-money.html`, option A). Every money figure rolls to its new value: `.contentTransition(.numericText(value:))` inside `withAnimation(.spring(response: 0.5, dampingFraction: 0.82))`, changed digits staggered 30 ms from the right, a gain or loss colour flash (120 ms in, 480 ms out), and a small signed delta label that rises 12 pt and fades over 900 ms. No flying coins, receipts or ink anywhere in the game. Remove the existing money chip (`MotionFinance` money travel) or restyle it as the delta label.
- 2.5 Ambient life: what moves when nothing is happening. Chosen: **A living dashboard**. Soft breathing glow on the main action, pulsing chart end-dots, a slow sheen across gold cards, sparklines that draw on, company cards showing small signs of activity (customers served, open or closed), and a tint that follows the game's time of day. Everything pauses in Low Power Mode, with Reduce Motion on, and off screen; no tilt effects.

## Depends on, and what depends on it (stage and package ids)

Depends on (stop and report if any named item is missing when a package starts; do not create it here):
- Stage 0: 0-A (`deploymentTarget.iOS: "18.0"`, `CADisableMinimumFrameDurationOnPhone`), 0-C2 (`Core/TestHooks.swift` with `TestHooks.shared.slow` and `.reduceMotion`, `Design/ReduceMotionSource.swift` with `\.ledgerReduceMotion`, `Motion.sleep(_:)`, `Motion.elapsed(_:since:)`, the `ledger://test/...` URLs and `-ui-open`, `-ui-event`, `-ui-slow`, `-ui-reduce-motion`, `-ui-calm` launch arguments), 0-D (`Features/Gallery/GalleryScreen.swift`, `GalleryCatalog.swift`, `GalleryPopups.swift`, `NavRoute.gallery`), 0-E (`native/App/LedgerUITests/FilmTests.swift` with `launch(_:)`, `url(_:)`, `hold(_:)`, `film-list.txt`, `native/tools/filmstrip.sh`), 0-B (`which=build`, `which=proof` jobs).
- Stage 1 (look and sound): the tokens in `Design/Tokens/` (`MB.*` colours including `MB.scrim`, `MB.chromeTop`, `MB.chromeBottom`, `MB.selectedTop`, `MB.selectedBottom`, `MB.selectedEdge`, `MB.glowSelected`, `MB.litBrass`, `MB.brassHi`, `MB.brassInk`, `MB.brassEdge`, `MB.pillTop`, `MB.pillBottom`, `MB.well`, `MB.hair`, `MB.hairStrong`, `MB.cardTop`, `MB.cardBottom`, `MB.cardEdge`, `MB.cardTopLight`, `MB.ink`, `MB.inkSoft`, `MB.inkFaint`, `MB.inkBright`, `MB.gain`, `MB.loss`, `MB.lossInk`, `MB.thumb`, `MB.Space.*`, `MB.Radius.*`, `MB.Stroke.*`), `MBRarity` (with its initialiser from `BoxRarity`), `MBDayPhase`, `MBTextRole` with `mbText(_:)`, `MBMoneyFormat`, `MBMoney` in `Design/Components/MBMoney.swift`, `MBIcon` with `MBIconView`, `mbCard`, `mbGlassCard`, `MBHairline`, `MBSoundCue` and `MBSound.play(_:)` in `Design/Sound/`, and `MBMoneySize` (stage 1 needs it for `MBSoundCue.coinIn`). If `MBMoneySize` does not exist when 2-B starts, 2-B creates it in `Design/Feel/MBFeel.swift` exactly as written in 2-B step 2.
- No engine change. Engine tests are not run by this stage.

Depended on by:
- Stage 3: 3-K starts from the `PopupHost.swift` that 2-F leaves (its `PopupDraw.signature` switch must also cover the NEW case `.sheet(title:detent:bleed:)`); 3-H starts from the `SegmentPager.swift` that 2-I leaves; 3-L1 moves the `TabSwitchTimer.end` call that 2-I puts in `MBTabHost` (there is no `TabPager.swift:21` after 2-I); 3-B migrates the `@EnvironmentObject` reads in the files this stage creates exactly like every other file.
- Stage 4: `MBMotion`, `mbStagger`, `AnyTransition.mbCard`, `MBRollingFigure` (`start: .zero`, `feedback: false` during the day turn), `MBAmbient` (`isRunning`, `phase`, the `dayTurning` rule), `MBHaptics.play(.dayTurn)`, `MBGrow` sources on Home cards, `MBHoldButton`.
- Stage 5: `MBHaptics` event feels, `MBMotion.reward`, `sealLand`, `crestPop`, `edgeFlash`, `shake`, the popup host rules of 2-F (stage 5 replaces `PopupHost` with `MBEventCenter` and must keep "only the visible container is in the tree"), and deletes the `MBHaptics.play(.refuse)` calls that 2-C leaves directly before `show(..., tone: "warn" | "bad")` and `tell(..., tone: "warn" | "bad")` once `MBToast` plays `refuse` itself (grep: `MBHaptics.play(.refuse)` followed on the same or next line by `show(` or `tell(`).
- Stages 6 to 9: `mbSheet`, `mbConfirm`, `MBHoldButton`, the three press styles, `mbGrowSource` on saved-career cards (6), object cards (7), World tiles and Store offers (8, 9), the header colour flood settling into `MBHeader` (8).
- Stage 10: deletes the legacy `Motion` enum and the remaining `PressableStyle`, `CenterSheetFrame`, `GamePopup` when their last call site is gone; the CI guard forbids `UIImpactFeedbackGenerator`, `UINotificationFeedbackGenerator`, `UISelectionFeedbackGenerator`, `withAnimation(.` with a literal curve, and `accessibilityReduceMotion` outside `Design/`.

Note on ownership: decision 2.2 removes `AppLaunchSplash` in this stage (package 2-J), although the stage 3 coverage table names stage 8 for it.

## Work packages

Rules for every package:
- All paths below start at `native/App/Ledger/` unless they start with `native/`.
- Comments in code say what and why in one or two lines and never name a stage, a package, a plan or a decision.
- Before every push run `swiftc -parse` on each changed app file. The app compiles only on macOS CI: one `which=build` run per merged package, one `which=proof` run at the end of the stage with every film clip of this stage.
- Local commits only; the lead integrates and pushes to the polish branch.
- "Visible" means: the container is the one drawn on screen. A queued popup is not visible and is not in the view tree.
- Durations in the beat tables are at `-ui-slow 1`. Film clips use `-ui-slow 4`, so every beat lands at four times its listed time.

---

### 2-A. The motion kit: named curves, one Reduce Motion and Low Power source

- Goal: every animation in the game draws from one set of weighted springs, Reduce Motion becomes a short cross-fade everywhere instead of a hard cut, and Low Power Mode keeps feedback motion.
- Files:
  - Create: `native/App/Ledger/Design/Motion/MBMotion.swift`, `native/App/Ledger/Design/Motion/MBAnimations.swift`, `native/App/LedgerTests/MBMotionTests.swift`
  - Change: `native/App/Ledger/Design/Motion.swift`, `native/App/Ledger/Design/ReduceMotionSource.swift` (created by 0-C2), `native/App/Ledger/Features/Root/RootView.swift`
  - Delete: none
- Build:
  1. `MBMotion.swift` (NEW). `enum MBMotion` with a nested `enum Curve: CaseIterable { case enter, exit, pressDown, release, zoom, pill, tabContent, roll, gauge, reward, flashIn, flashOut, delta, draw, fade }`. `static func base(_ c: Curve) -> Animation` returns exactly: enter `.spring(response: 0.40, dampingFraction: 0.94)`; exit `.spring(response: 0.32, dampingFraction: 1.0)`; pressDown `.easeOut(duration: 0.09)`; release `.spring(response: 0.30, dampingFraction: 1.0)`; zoom `.spring(response: 0.42, dampingFraction: 0.86)`; pill `.spring(response: 0.38, dampingFraction: 0.92)`; tabContent `.spring(response: 0.40, dampingFraction: 0.90)`; roll `.spring(response: 0.50, dampingFraction: 0.82)`; gauge `.spring(response: 0.60, dampingFraction: 0.90)`; reward `.spring(response: 0.45, dampingFraction: 0.65)`; flashIn `.easeOut(duration: 0.12)`; flashOut `.easeInOut(duration: 0.48)`; delta `.easeOut(duration: 0.90)`; draw `.easeOut(duration: 0.60)`; fade `.easeInOut(duration: 0.15)`. `static let stagger: Double = 0.035`. `static var speed: Double { 1 / TestHooks.shared.slow }`.
  2. `static func resolved(_ c: Curve, _ ctx: MBMotionContext = .shared) -> Animation`: when `ctx.reduceMotion` is true and `c` is not `.flashIn`, `.flashOut`, `.pressDown` or `.release`, use `base(.fade)`; otherwise `base(c)`; then `.speed(speed)`. Convenience properties, one per curve, each `static var enter: Animation { resolved(.enter) }` and so on for all fifteen names. Every new animation in the game is written `withAnimation(MBMotion.enter) { ... }` or `.animation(MBMotion.enter, value: x)`.
  3. In the same file: `@MainActor @Observable final class MBMotionContext` with `static let shared = MBMotionContext()`, `var reduceMotion: Bool = false`, `var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled`, and an `init` that subscribes to `NSNotification.Name.NSProcessInfoPowerStateDidChange` on `NotificationCenter.default` (queue `.main`) and sets `lowPower` from `ProcessInfo.processInfo.isLowPowerModeEnabled`. `var decorates: Bool { !reduceMotion && !lowPower }`. Environment key `\.mbMotion` (default `MBMotionContext.shared`). This replaces `PowerMode` and `Motion.still(_:)`.
  4. `ReduceMotionSource.swift`: inside `ReduceMotionSource.body`, after setting `\.ledgerReduceMotion`, add `.environment(\.mbMotion, MBMotionContext.shared)` and `.onChange(of: TestHooks.shared.reduceMotion ?? system, initial: true) { _, v in MBMotionContext.shared.reduceMotion = v }`. This stays the only file that reads `\.accessibilityReduceMotion`.
  5. `MBAnimations.swift` (NEW), all built on `MBMotion` and all reading `@Environment(\.mbMotion)`:
     - `struct MBPressEffect: ViewModifier { var pressed: Bool }`: `scaleEffect(pressed ? 0.97 : 1)` with `.animation(pressed ? MBMotion.pressDown : MBMotion.release, value: pressed)` (the named animation `press`).
     - `func mbStagger(_ index: Int) -> some View` (the named animation `rowStagger`): `@State shown = false`; opacity 0 to 1 and offset y 8 to 0; `onAppear` runs `withAnimation(MBMotion.enter.delay(Double(min(index, 12)) * MBMotion.stagger)) { shown = true }`; under Reduce Motion the delay is 0 and the offset is 0 (fade only, 0.15 s).
     - Transitions as `extension AnyTransition`: `static var mbCard` (named `cardIn` / `cardOut`): `.asymmetric(insertion: .modifier(active: MBCardShift(p: 0), identity: MBCardShift(p: 1)).animation(MBMotion.enter), removal: .modifier(active: MBCardShift(p: 0), identity: MBCardShift(p: 1)).animation(MBMotion.exit))` where `MBCardShift` applies `opacity(p)`, `offset(y: 24 * (1 - p))`, `scaleEffect(0.96 + 0.04 * p)`; `static var mbReward`: the same shift with scale from 0.92, inserted on `MBMotion.reward`, removed like `mbCard`; `static var mbSheet` (named `sheetIn` / `sheetOut`): `.move(edge: .bottom)` inserted on `MBMotion.enter`, removed on `MBMotion.exit`; `static var mbToast` (named `toastIn` / `toastOut`): insertion offset y -24 to 0, scale 0.96 to 1, opacity, on `enter`; removal offset y 0 to -16 and opacity to 0 on `exit`. Under Reduce Motion each of these four is `.opacity.animation(MBMotion.fade)` (the transitions read `MBMotionContext.shared.reduceMotion` when built).
     - `func mbGaugeSettle<V: VectorArithmetic>(_ value: V) -> some View` (named `gaugeSettle`): `.animation(MBMotion.gauge, value: value)`.
     - `struct MBDrawOn: ViewModifier` (named `drawOn`): for a `Shape`, `trim(from: 0, to: p)` with p 0 to 1 on `MBMotion.draw` on appear; Reduce Motion: p = 1 and opacity 0 to 1 on `fade`. Exposed as `func mbDrawOn() -> some View` on `Shape`.
     - `func mbSealLand(_ trigger: Bool) -> some View` (named `sealLand`): scale 1.3 to 1.0 and opacity 0 to 1 on `MBMotion.reward`; at the landing frame (0.30 s after the trigger) 8 dust specks (3 pt circles of `MB.brassHi`) move 24 pt outward along 45-degree spokes and fade in 0.4 s `easeOut`; plays `MBHaptics.play(.sealThud)` and `MBSound.play(.stamp)` at the trigger. Reduce Motion: fade in 0.15 s, haptic and sound kept, no specks.
     - `func mbCrestPop(fromLeading: Bool, trigger: Bool) -> some View` (named `crestPop`): offset x ±40 to 0 and scale 0.8 to 1 on `reward`, then one ring (radius 39 to 60, opacity 0.5 to 0, 0.5 s `easeOut`). Reduce Motion: fade in.
     - `func mbEdgeFlash(_ color: Color?, radius: CGFloat) -> some View` (named `edgeFlash`): a `RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(color, lineWidth: 1.5)` overlay; opacity 0 to 1 on `flashIn`, hold 0.2 s, to 0 on `flashOut`, triggered whenever `color` becomes non-nil. Same under Reduce Motion.
     - `func mbShake(_ trigger: Int) -> some View` (named `shake`): `keyframeAnimator(initialValue: 0.0, trigger: trigger)` with `LinearKeyframe` x values 6, -6, 4, 0 at 0.075 s each, applied as `offset(x:)`. Reduce Motion: opacity keyframes 0.5, 1 over 0.3 s instead.
     - `func mbFold(_ folded: Bool) -> some View` (named `fold`): height animates on `MBMotion.enter`; the caller supplies both contents; the outgoing fades in 0.15 s and the incoming fades in 0.15 s delayed 0.12 s. Reduce Motion: cross-fade only.
     - The moment and alarm choreographies (`momentRise`, `alarmStrike`, `powerDown`, `launchLine`) are not built here (stages 5 and 6 build them on these parts).
  6. `Motion.swift` (legacy helpers keep their names so their 84 `Motion.animate` and other call sites compile and behave by the new rules):
     - `tapAnimation`, `quickAnimation`, `moveAnimation`, `revealAnimation`, `sizeAnimation` become computed `static var` returning the same curves `.speed(MBMotion.speed)`.
     - `static func still(_ rm: Bool) -> Bool { rm || MBMotionContext.shared.lowPower }` stays for decoration only.
     - `standard`, `arrive`, `tap`, `quick`, `move`, `size`, `reveal` return `MBMotion.resolved(.fade)` when `rm` is true (not `nil`), and their curve otherwise. Low Power no longer turns them off.
     - `run(_:_:)`: when `rm` is true, `withAnimation(MBMotion.resolved(.fade), body)`.
     - Delete: `pulseAnimation`, `settleSeconds`, `PulseOnce`, `pulseOnce(when:)`, and `enum PowerMode` (replace its three readers: `Motion.still` above; `grep -rn "PowerMode.isLow"` and change each remaining reader to `MBMotionContext.shared.lowPower`).
  7. `RootView.swift`: delete line 31 `.transaction { t in if reduceMotion { t.animation = nil } }` and line 46 `.transaction { t in if PowerMode.isLow { t.animation = nil; t.disablesAnimations = true } }`; delete the stage 0 slow-motion transaction line added by 0-C2 step 8 (`.transaction { t in if slow > 1, let a = t.animation { ... } }`) and its `let slow` line, because `MBMotion.resolved` and the legacy helpers now apply the slow factor once. Keep `TestHooks.shared.applyWindowSpeed()` (it slows UIKit pushes).
  8. `MBMotionTests.swift`: `resolved(.enter)` with `reduceMotion = true` equals `base(.fade).speed(1)` (compare `String(describing:)`); `resolved(.pressDown)` with `reduceMotion = true` is not the fade; every `Curve.allCases` value resolves without crashing; `stagger == 0.035`.
- Beats: none of its own (the curves are the beats of every other package).
- Reduce Motion: every `MBMotion.<curve>` except `flashIn`, `flashOut`, `pressDown`, `release` becomes the 0.15 s `fade`; the legacy `Motion.*(rm)` helpers return the fade instead of `nil`.
- Do not: read `accessibilityReduceMotion` or `isLowPowerModeEnabled` anywhere except `ReduceMotionSource.swift` and `MBMotionContext`; apply the slow factor twice (only `resolved` and the legacy helpers apply it); add overshoot to any curve other than `reward`; animate a shadow radius, blur or gradient stop in any modifier here (7.10).
- Bugs to fix in passing: `Features/Root/RootView.swift:31` (Reduce Motion removes every fade, so popups and coach marks snap and the `RollingMoney` flash never shows); `Features/Root/RootView.swift:46` (Low Power Mode removes all game feedback motion); `Design/Motion.swift:184-212` `PulseOnce` unused; `Design/Motion.swift:12` `settleSeconds` unused.
- Proof: `MBMotionTests` pass in the CI unit-test job; film clip `testF20_ReduceMotionFade` (see 2-L) shows a popup arriving over 3 to 5 frames of cross-fade at `-ui-slow 4 -ui-reduce-motion YES` instead of a one-frame cut.
- Size: M

---

### 2-B. The haptic engine

- Goal: one Core Haptics engine plays a named feel for every kind of control and event, never more than one per frame, and the long patterns are not trampled.
- Files:
  - Create: `native/App/Ledger/Design/Feel/MBFeel.swift`, `native/App/Ledger/Design/Feel/MBHaptics.swift`, `native/App/LedgerTests/MBHapticsTests.swift`
  - Change: none
  - Delete: none (`Design/Haptics.swift` is deleted by 2-C)
- Build:
  1. `MBFeel.swift`: `enum MBFeel: Hashable` with exactly these cases (DESIGN 8.1 and 8.2): control feels `tick, select, press, pressMain, holdClimb, holdLand, holdCancel, detent, step, open, close, refuse`; event patterns `dayTurn, moneyIn(MBMoneySize), moneyOut(MBMoneySize), bigPayment, cashLow, cardLand, outcomeGood, outcomeBad, personJoin, personLeave, sealThud, dealLost, momentRise, figureLand, alarm, powerDown, rewardRise, stamp, crack, gavel, rumble, bell, boxBurst(MBRarity)`. `static var allCases: [MBFeel]` lists every case once, with `moneyIn` and `moneyOut` for each of the four sizes and `boxBurst` for each of the four rarities (43 entries). `var name: String` ("tick", "moneyIn.m", "boxBurst.epic"). `var priority: Int` from the order in DESIGN 8.4 rule 2, exactly: alarm 34, powerDown 33, dayTurn 32, sealThud 31, holdLand 30, momentRise 29, bigPayment 28, boxBurst 27, rewardRise 26, stamp 25, crack 24, gavel 23, bell 22, rumble 21, outcomeBad 20, outcomeGood 19, personJoin 18, personLeave 17, dealLost 16, cashLow 15, moneyOut 14, moneyIn 13, figureLand 12, cardLand 11, refuse 10, pressMain 9, press 8, holdClimb 8, detent 7, select 6, open 5, close 4, tick 3, step 2, holdCancel 1). `var isLong: Bool` true for `dayTurn, holdClimb, momentRise, alarm, powerDown`.
  2. If stage 1 has not created it: `enum MBMoneySize: CaseIterable { case s, m, l, xl; static func of(change: Double, netWorthBefore: Double) -> MBMoneySize? }` returning nil under 0.01% of `abs(netWorthBefore)`, `s` under 0.1%, `m` under 1%, `l` under 5%, else `xl` (net worth at or below zero counts as 1,000 of the home currency).
  3. In `MBFeel.swift`: `enum MBHapticEvent: Equatable { case transient(t: Double, i: Float, s: Float); case continuous(t: Double, d: Double, i: Float, s: Float, ramp: [(t: Double, v: Float)]?, sharpRamp: [(t: Double, v: Float)]?) }` (write `Equatable` by hand for the tuple arrays) and `var events: [MBHapticEvent]` on `MBFeel`, transcribing every recipe of DESIGN 8.1 and 8.2 exactly (notation `T @t i s` is `.transient(t:i:s:)`; `C @t d i s` is `.continuous`; "ramp a to b" is an intensity curve with points (t, a) and (t + d, b)). `holdClimb` is the 1.10 s recipe; `func events(scaledTo duration: Double) -> [MBHapticEvent]` multiplies every time and duration by `duration / 1.10`.
  4. `MBHaptics.swift`: `@MainActor enum MBHaptics` with:
     - `static var enabled: Bool` on `UserDefaults` key `hapticsEnabled`, default `true` (the same key `Haptics.enabled` used, so the Settings choice carries over).
     - `static func play(_ feel: MBFeel)`, `static func play(_ feel: MBFeel, duration: Double)` (only `holdClimb` uses the duration), `static func stop(_ feel: MBFeel)` (stops a running `holdClimb` player with `stop(atTime: CHHapticTimeImmediate)`).
     - `static func money(_ change: Double, netWorthBefore: Double, duringDayTurn: Bool)`: plays nothing during the day turn or when `MBMoneySize.of` is nil; else `.moneyIn(size)` for a gain, `.moneyOut(size)` for a loss.
     - One `CHHapticEngine`, created on first `play`, `playsHapticsOnly = true`, `isAutoShutdownEnabled = true`, restarted in `resetHandler` (rebuild the cached players) and `stoppedHandler`. Nothing plays when `CHHapticEngine.capabilitiesForHardware().supportsHaptics` is false or `enabled` is false. Each feel's `CHHapticPattern` is built from `events` once and its `CHHapticPatternPlayer` is cached by `name`; `holdClimb` with a duration other than 1.10 s uses an uncached `CHHapticAdvancedPatternPlayer`.
     - One request per frame: `play` does not play at once. It hands the request to `MBHapticGate` (below) and, on the first request of a run-loop turn, schedules one flush with a `CFRunLoopObserver` created once by `CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, Int.max - 1, ...)` added to `CFRunLoopGetMain()` in `.commonModes`. The flush runs after SwiftUI's own update of that turn, so a button style's release feel and the action's feel requested in the same touch-up land in one flush.
  5. `struct MBHapticGate` (same file, pure value type, no CoreHaptics, so it is unit-tested): `mutating func request(_ f: MBFeel)`, `mutating func flush(now: TimeInterval) -> MBFeel?`. Rules: of the requests since the last flush only the one with the highest `priority` is returned (ties: the first requested); while a long feel is playing (`busyUntil > now`, `busyUntil = now + length of the long feel`), any request with lower priority than the playing one is dropped, not queued; `holdLand` and `holdCancel` end a playing `holdClimb` (they set `busyUntil = now` before comparing).
  6. `MBHapticsTests.swift`: same-turn `tick` + `select` + `pressMain` flushes `pressMain`; during a `dayTurn` (now 0, flush at 0.5 s) a `tick` returns nil and an `alarm` returns `alarm`; `holdLand` during `holdClimb` returns `holdLand`; every `MBFeel.allCases` entry has a non-empty `events` list, times ascending, intensity and sharpness in 0...1; `allCases.count == 43`; `MBMoneySize.of(change: 50, netWorthBefore: 100_000)` is `.s` and `of(change: 5, netWorthBefore: 100_000)` is nil.
- Beats: each feel's events are its beats (DESIGN 8.1, 8.2); nothing else.
- Reduce Motion: haptics are kept unchanged.
- Do not: create a second engine or any `UIFeedbackGenerator`; play a haptic from a view's `body`; queue dropped requests for later; scale any recipe except `holdClimb`.
- Bugs to fix in passing: `Design/Haptics.swift:17-21, 23-30` legacy functions never call `prepare()` and `medium` is never prepared (replaced by the engine; `Haptics.swift` itself goes in 2-C).
- Proof: `MBHapticsTests` pass in CI; the gallery Haptics section (2-C) plays every feel on the owner's phone (TestFlight checklist line: "Gallery, Haptics: each of the 43 rows is felt and no two feel the same, except moneyIn sizes rising").
- Size: M

---

### 2-C. Haptic call sites: 925 calls mapped onto the feels

- Goal: each tap, result and event in the game buzzes with its own weight, the wrong weights are gone, and the old five-feel API no longer exists.
- Files:
  - Change: every file that calls `Haptics.` or `LootHaptics` (221 files; list them with `grep -rl "Haptics\." native/App/Ledger`), plus `native/App/Ledger/Design/PopupSizing.swift`, `native/App/Ledger/Design/CenterSheet.swift`, `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`, `native/App/Ledger/Features/Phone/SettingsView.swift`, `native/App/LedgerTests/PopupSizingTests.swift`
  - Delete: `native/App/Ledger/Design/Haptics.swift` (`Haptics`, `PopupCue`)
- Build:
  1. Work on one commit, with no other package open on any of these files. Apply the table below top to bottom. "Next statement" is the first statement after the call on the same line (after `;`) or the next line. Line numbers are those of commit `48f18856`; locate each exception by the quoted context if a line moved.
  2. Category table (every call that exists today; counts from a context scan of all 433 files):

| # | Old call (count) | Context | New call |
|---|---|---|---|
| H1 | `Haptics.tap()` (339): button action first statement 193, other 59, before an assignment 45, before `return` 14, before `act`/`runConfirmed` 6, before `show(... tone: "n")` 6, before a push or `openCompany` 5, before `dismiss()` 4, before `withAnimation` 4, before `show(...)` without tone 3 | all, except the exceptions below | `MBHaptics.play(.tick)` |
| H2 | `Haptics.choose()` (97): button action 46, before `return` 22, other 15, before an assignment 13, before `act` 1 | in `Design/StepperPill.swift`, `Design/ShopControls.swift`, `Design/BudgetControls.swift`, `Design/LedgerSlider.swift`, `Features/Companies/PromiseMaker.swift` (13 calls in these files) | `MBHaptics.play(.step)` |
| H3 | `Haptics.choose()` | every other file (84 calls) | `MBHaptics.play(.select)` |
| H4 | `Haptics.option()` (3) | `Features/Companies/HireOnePage.swift:585` (hire done) | `MBHaptics.play(.personJoin)` |
| | | `Features/Phone/BankLoanApply.swift:124` (loan approved) | `MBHaptics.play(.sealThud)` |
| | | `Features/Inbox/InboxView.swift:86` (tax bill paid) | `MBHaptics.play(.moneyOut(.m))` |
| H5 | `Haptics.warning()` (261): before `show(... tone: "warn")` 166, before an assignment 31, before `tell(... tone: "warn")` 22, before `tellLocked`/`tellTabLocked` 4, before `return` 13, other 9, before `show(... tone: "n")` 8, before `show(...)` without tone 5, before `show(... tone: "bad")` 2, before `act` 1 | all, except the exceptions below | `MBHaptics.play(.refuse)` |
| H6 | `Haptics.success()` (200) | next statement is `show(`, `store.show(`, `tell(`, `store.tell(`, `store.saved(`, `saved(`, `outcome(`, `store.outcome(` (show good 86, show n 6, show without tone 6, show warn 3, tell good 12 less the exceptions, outcome 13, saved 6) | delete the call: the outcome popup (2-F) or, from stage 5, the toast carries the result; the control already played its tier feel |
| H7 | `Haptics.success()` | every other context (other 40, before `return` 17, before an assignment 16, before `dismiss()` 11, button action 2, before a push 1), except the exceptions below | `MBHaptics.play(.outcomeGood)` |
| H8 | `Haptics.failure()` (6) | `Core/GameStore.swift:487` (game over) | `MBHaptics.play(.alarm)` (stage 5 changes it to `powerDown` with the game-over transition) |
| | | `Core/GameStore.swift:597` (red alert queued) | delete: the popup host plays `alarm` when the alert becomes visible (2-F) |
| | | `Features/Phone/NewCompanyOnePage.swift:26`, `Features/Phone/StartCompanyConfirm.swift:174`, `Features/Phone/NewCompanyStart.swift:211`, `Features/Companies/FranchiseBrandsView.swift:445` | `MBHaptics.play(.refuse)` |
| H9 | `Haptics.goalDone()` (3) | `Core/GameStore.swift:477` (celebration earned in the day) | delete: the host plays `rewardRise` when the celebration becomes visible |
| | | `Features/Reports/WeekReportShell.swift:320`, `:338` (week record) | `MBHaptics.play(.rewardRise)` |
| H10 | `Haptics.countDone()` (4) | `Features/Reports/WeekReportShell.swift:319`, `:328` | `MBHaptics.play(.figureLand)` |
| | | `Features/Store/LootReveal.swift:61`, `:78` | rewritten with `LootHaptics` (H15) |
| H11 | `Haptics.nextDay()` (1) | `Core/GameStore.swift:483` | `MBHaptics.play(.dayTurn)` |
| H12 | `Haptics.cashWarning()` (1) | `Core/GameStore.swift:478` | `MBHaptics.play(.cashLow)` |
| H13 | `Haptics.play(.tap)` (6) | `Design/ButtonSystem.swift:208`, `:211` (`PopupFooter` confirm) | `MBHaptics.play(.pressMain)` |
| | | `Design/PopupKit.swift:38` (`PopupOptionButton`) | `MBHaptics.play(.press)` |
| | | `Design/Components.swift:344`, `Design/PopupKit.swift:87` | `MBHaptics.play(.tick)` |
| | | `Design/PopupSystem.swift:241` (hold starts) | delete (2-D gives the hold `holdClimb`) |
| H14 | `Haptics.play(.success)` (2), `Haptics.play(.warning)` (1), `Haptics.play(variant.appearCue)` (1) | `Design/Celebration.swift:122` (`ClaimButton`) | `MBHaptics.play(.pressMain)` |
| | | `Design/Celebration.swift:171` (full-screen celebration appears) | delete: the host plays `rewardRise` when it becomes visible |
| | | `Design/PopupSystem.swift:254` (hold completes) | `MBHaptics.play(.holdLand)` (2-D replaces the whole button) |
| | | `Design/CenterSheet.swift:118` (appear cue on every popup) | delete: the host plays one feel per visible entry (2-F); this removes the doubled cue on every refusal and success |
| H15 | `LootHaptics.flip` (4 call sites), `LootHaptics.buildUp` (2 call sites), `Features/Store/LootReveal.swift` | the call sites stay | inside `LootHaptics.flip(_ r: BoxRarity)` replace the whole `switch` with `MBHaptics.play(.boxBurst(MBRarity(r)))` (use the stage 1 initialiser from `BoxRarity`); inside `buildUp` replace `if at >= lead * 0.6 { Haptics.countDone() } else { Haptics.tap() }` with `MBHaptics.play(at >= lead * 0.6 ? .press : .step)`. Stage 9 replaces the build-up with `holdClimb` scaled to the hold |

  3. Exceptions to H1, H5 and H7 (each gets the call written here, not the default):
     - `Core/GameStore.swift:595` `Haptics.warning()` on owner mail after a day: delete (the day turn plays one feel; stage 4 posts the mail as a card).
     - `Core/GameStore.swift:627` (`claimGoal`): `.rewardRise`. `:644` (`answer`): `.outcomeGood`. `:719` (`announceAnswer`): delete (the outcome popup plays `outcomeGood`). `:718` stays H5. `:727` (`outcome` with no result text, so no popup): `.outcomeGood`.
     - `Core/GameStore.swift:806` (`replaceTop`, company switch): `.select`.
     - `Core/GameStore+Missions.swift:45`, `:59` (mission done): `.rewardRise` (not deleted by H6).
     - `Features/Online/FriendPlayViews.swift:82`, `:90` (race reward, shared goal): `.rewardRise` (not deleted by H6).
     - `Features/Phone/LuxuryItemSheet.swift:111` (luxury bought): `.sealThud` (not deleted by H6).
     - `Features/Phone/DeskApp.swift:89` (desk question answered): `.outcomeGood` (not deleted by H6).
     - `Features/Root/DecisionAnswerKit.swift:82`: delete (the outcome popup plays `outcomeGood`).
     - `Features/Store/AdGoldBubble.swift:104`, `Features/Store/StoreRedeem.swift:96`, `:100`, `Features/Store/StoreFeatured.swift:398`, `Features/Store/StorePurchase.swift:71`, `Features/Store/CollectionCards.swift:54`, `Features/Season/SeasonView.swift:204`, `Features/Store/BoxView.swift:498`: `.rewardRise`.
     - `Features/Store/AuctionsApp.swift:549` (auction won): `.sealThud`.
     - `Features/Store/CabinetView.swift:139` (fires before the equip is attempted): delete.
     - `Features/Store/BoxView.swift:741` (`Haptics.success()` else `Haptics.tap()` in the ten-box reveal): `.rewardRise` else `.tick`.
     - `Features/Phone/NewCompanyOnePage.swift:15`, `Features/Phone/NewCompanyStart.swift:203`, `Features/Phone/StartCompanyConfirm.swift:165` (company founded): `.sealThud`.
     - `Features/Phone/StartCompanyConfirm.swift:175`, `:176` `Haptics.warning()`: H5 (`.refuse`).
     - `Features/Companies/CompanyClub.swift:409`, `:444` (club bought, then the company opens): `.sealThud`.
     - `Features/Companies/CompanySettings.swift:133` (`Haptics.warning()` also on a successful close or sale): `MBHaptics.play(ok ? .sealThud : .refuse)`.
     - `Features/Companies/CompanyCloseButton.swift` (`HoldButton.begin` `Haptics.tap()`, completion `Haptics.warning()`, lines 43 and 50 of the file): delete both; 2-D replaces `HoldButton` with `MBHoldButton`, which plays `holdClimb`, `holdLand`, `holdCancel`. The three `Haptics.warning()` inside `CompanyCloseButton.ask()` (refusals) are H5.
     - `Features/World/CivicHoldButton.swift:39` `Haptics.tap()` and `:50` `Haptics.warning()`: delete both (2-D wraps `MBHoldButton`).
     - `Features/Companies/HireOnePage.swift:55` (hold start): delete (2-D).
     - `Features/Companies/GroupBoardroom.swift:224` and `:358` (vote result): `Haptics.success()` becomes `.outcomeGood`, `Haptics.warning()` becomes `.outcomeBad`.
     - `Features/Root/RootView.swift:89` (tab reselect) and `:94` (`onChange(of: store.tab)`): delete both (2-I plays `select` on the tap and `tick` on reselect); `:103` (`SidebarShell`): `.select`.
     - `Design/NewLook.swift:743` (`PillTabBar` long press, never enabled): delete.
     - `Features/Home/NextDayDock.swift:30`, `:52` (Next day bar): `.pressMain`.
     - `Core/GameStore.swift:838`, `:865` (`Haptics.warning()` before `tellTabLocked`) and `Features/Phone/PhoneHome.swift:33` (before `tellLocked`): H5 (`.refuse`).
  4. `GameStore.swift`: nothing else changes here (the refusal feel stays at each call site until stage 5's toast plays it).
  5. `PopupSizing.swift`: delete `extension PopupVariant { var appearCue: PopupCue }` (lines 18-26). `PopupSizingTests.swift`: delete `testVariantCues` (lines 63-68).
  6. `SettingsView.swift:10` and `:37`: `Haptics.enabled` becomes `MBHaptics.enabled`; when the switch turns on, call `MBHaptics.play(.pressMain)` after setting it.
  7. `GalleryCatalog.swift`, section `haptics`: replace the ten old entries with one entry per `MBFeel.allCases`, id `gallery-haptic-<feel.name>` (dots become dashes), title the name, note the "Fires when" text of DESIGN 8.1 or 8.2 for that case, `run: { _, _ in MBHaptics.play(feel) }` (`holdClimb` uses `MBHaptics.play(.holdClimb, duration: 1.1)`).
  8. Delete `Design/Haptics.swift`. Then `grep -rn "Haptics\.\(tap\|choose\|success\|warning\|failure\|option\|goalDone\|countDone\|nextDay\|cashWarning\|play\)" native/App/Ledger | grep -v MBHaptics` must print nothing, and `grep -rn "UIImpactFeedbackGenerator\|UINotificationFeedbackGenerator\|UISelectionFeedbackGenerator" native/App/Ledger` must print nothing.
- Beats: none (each feel is defined in 2-B).
- Reduce Motion: unchanged (haptics kept).
- Do not: change any logic around a call (only the call itself); add a new haptic where none existed except the ones named in 2-D, 2-F, 2-I, 2-J; leave a haptic directly before opening a popup whose visible entry plays its own (rule 8.4.5: H6, H8 `:597`, H9 `:477`, H14 `:171` exist for this); map anything to `success`-like feels by guess: a call not covered by the table or the exceptions is H1, H3, H5 or H7 by its old function name.
- Bugs to fix in passing: `Core/GameStore.swift:477-487, 595-597` up to six cues in one frame at day close (now one per frame by the gate, `dayTurn` wins); `Features/Companies/CompanySettings.swift:133` warning on success; `Features/Companies/CompanyCloseButton.swift:50` warning on a completed close; `Features/Phone/BankLoanApply.swift:124`, `Features/Companies/HireOnePage.swift:585`, `Features/Inbox/InboxView.swift:86` selection tick for big outcomes; `Features/Store/CabinetView.swift:139` success before the equip is tried; `Design/CenterSheet.swift:118` doubled appear cue; `Features/Root/RootView.swift:89, 94` two cues on tab reselect and a cue on programmatic tab changes.
- Proof: CI `which=build` green; the two greps of step 8 print nothing; owner TestFlight checklist: "hire someone (personJoin), approve a loan (sealThud), pay a bill from the Inbox (moneyOut), sell a company (holdLand then sealThud), tap Buy with too little cash (refuse): each feels different".
- Size: L

---

### 2-D. Press tiers and hold to confirm

- Goal: small controls sink and tick, main actions light gold under the finger and release with a sheen and a firmer tap, and irreversible acts are held while a ring fills and the haptic climbs.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBButtons.swift`, `native/App/Ledger/Design/Components/MBHoldButton.swift`
  - Change: `native/App/Ledger/Design/Motion.swift` (`PressableStyle` only), `native/App/Ledger/Design/ButtonSystem.swift`, `native/App/Ledger/Design/PopupSystem.swift`, `native/App/Ledger/Design/Components.swift` (`GoldButtonStyle`, `QuietButtonStyle`, `SmallOutlineButtonStyle` only), `native/App/Ledger/Design/FinanceKit.swift` (`AcctPressStyle` only), `native/App/Ledger/Design/PhoneKit.swift` (`GreyOutlineButtonStyle` only), `native/App/Ledger/Design/MoreKit.swift` (`TinyButtonStyle` only), `native/App/Ledger/Features/Companies/CompanyCloseButton.swift` (`HoldButton` only), `native/App/Ledger/Features/World/CivicHoldButton.swift`, `native/App/Ledger/Features/Companies/HireOnePage.swift` (the hold at line 55 only)
  - Delete: none
- Build:
  1. `MBButtons.swift` (NEW), built exactly to DESIGN 6.3 anatomy with stage 1 tokens; each style reads `configuration.isPressed`, `@Environment(\.isEnabled)` and `@Environment(\.mbMotion)`:
     - `struct MBPressStyle: ButtonStyle`: label with `modifier(MBPressEffect(pressed: configuration.isPressed))`; on release (`onChange(of: configuration.isPressed)` from true to false while enabled) `MBHaptics.play(.tick)`. No sound.
     - `struct MBQuietButtonStyle: ButtonStyle` (`role: ButtonRole? = nil`): label `mbText(.button)` in `MB.brass` (`MB.inkSoft` for `.cancel`), min height 44, side padding 12; pressed opacity 0.6 on `MBMotion.pressDown`, back on `MBMotion.release`, no scale; release `MBHaptics.play(.tick)` and `MBSound.play(.tap)`.
     - `struct MBSecondaryButtonStyle: ButtonStyle` (`size: MBButtonSize = .regular`, `onGold: Bool = false`): DESIGN 6.3 fill and edge; pressed scale 0.97 via `MBPressEffect` and overlay `Color.white.opacity(0.06)`; release `MBHaptics.play(.press)`, `MBSound.play(.tap)`.
     - `struct MBPrimaryButtonStyle: ButtonStyle` (`size: MBButtonSize = .large`, `trailingArrow: Bool = false`): DESIGN 6.3 anatomy; pressed: `MBPressEffect` plus a light under the finger: a `RadialGradient(colors: [Color.white.opacity(0.28), .clear], center: touch, startRadius: 0, endRadius: 80)` overlay whose centre comes from a `simultaneousGesture(DragGesture(minimumDistance: 0))` location (default `.center`), opacity 0 to 1 over 90 ms `easeOut`; release: the sheen band (`LinearGradient` at 105 degrees: clear, white @30%, clear; band 14% of the width, blend `.plusLighter`) moves from 25% of the width at rest to 125% in 0.45 s `easeOut`, then jumps back to 25% with no animation; `MBHaptics.play(.pressMain)`, `MBSound.play(.tapMain)`. Loading: label replaced by three 6 pt `MB.brassInk` dots, opacity 0.3 to 1.0 over 0.9 s, 150 ms apart (`phaseAnimator`); loading is read from the existing environment value `\.ledgerButtonLoading` (`ButtonSystem.swift:14`).
     - `enum MBButtonSize { case large, regular, small }` heights 60, 48, 36, radii 30, 24, 18; min hit area 44.
     - `struct MBRoundButton: View` (`init(icon: MBIcon, label: String, size: CGFloat = 30, lit: Bool = false, action: @escaping () -> Void)`): DESIGN 6.3 anatomy inside a 44 pt hit area; pressed scale 0.94 (`pressDown` / `release`); release `MBHaptics.play(.tick)`, `MBSound.play(.tap)`; `.accessibilityLabel(label)`.
     - Disabled for all: opacity 0.4, no press effect; a tap on a disabled control with a `blockedReason` is the caller's job (stage 5 toast).
  2. `MBHoldButton.swift` (NEW): `struct MBHoldButton: View` with `init(title: String, doneTitle: String, tone: Tone = .gold, duration: Double = 1.1, identifier: String = "confirm-go", action: @escaping () -> Void)`, `enum Tone { case gold, danger }`. DESIGN 6.3 anatomy (`.large` capsule; growing fill `MB.litBrass` or `MB.loss`; 44 pt ring at the trailing end, track `MB.hair`, fill `MB.brassHi` or `MB.loss`, line width `MB.Stroke.gauge`; two labels, the top one masked by the fill). Input: `onLongPressGesture(minimumDuration: duration, maximumDistance: 40, perform: land, onPressingChanged: pressing)`.
     - `pressing(true)`: scale to 0.98 on `pressDown`; `withAnimation(.linear(duration: duration * TestHooks.shared.slow)) { progress = 1 }`; `MBHaptics.play(.holdClimb, duration: duration)`; `MBSound.play(.holdRise)`.
     - `pressing(false)` before landing: `withAnimation(.easeOut(duration: 0.2)) { progress = 0 }`; scale back on `release`; `MBHaptics.stop(.holdClimb)`; `MBHaptics.play(.holdCancel)`; stop `holdRise` (stage 1's `MBSound.stop(.holdRise)`).
     - `land()`: `progress = 1`; scale 0.96 then 1.0 on `MBMotion.reward`; label shows `doneTitle`; `MBHaptics.play(.holdLand)` (ends `holdClimb` by the gate rule), `MBSound.play(.stamp)`; then `action()` on the next main-queue turn.
     - Accessibility: `.accessibilityElement(children: .ignore)`, label `title`, hint "Double tap to confirm", trait `.isButton`, `.accessibilityAction { land() }` (the confirm sheet already asked; DESIGN's "opens mbConfirm" applies to holds outside a confirm sheet, which do not exist after this package: every hold in the game is inside a confirm, a sheet or a moment). Identifier `identifier`.
     - No `.shadow` animates while holding (the old button animated its shadow radius 10 to 18).
  3. Re-point the legacy styles so every existing button gets a tier without touching its call site:
     - `Motion.swift` `PressableStyle.makeBody` returns `MBPressStyle().makeBody(configuration: configuration)` (266 uses become scale-and-tick instead of opacity 0.6).
     - `ButtonSystem.swift` `LedgerButtonBody`: replace the press scale animation (`:94-95`) with `MBPressEffect(pressed: pressed)`; delete the spring 0.28 / 0.6; play on release: tier `.primary` `MBHaptics.play(.pressMain)` + `MBSound.play(.tapMain)`, `.secondary` `.press` + `.tap`, `.tertiary` `.tick` + `.tap`. `PlainTextButtonStyle` and `ImportantButtonStyle` follow the tier they forward to. `PopupFooter`: replace `HoldToConfirmButton(title: action, identifier: actionID, action: onAction)` with `MBHoldButton(title: "Hold to " + action.lowercased(), doneTitle: "Done", tone: .danger, identifier: actionID, action: onAction)`; the two `Haptics.play(.tap)` were mapped in 2-C to `pressMain`; delete them here because the button style now plays `pressMain`.
     - `PopupSystem.swift`: `PopupPrimaryCapsuleStyle` and `PopupTextActionStyle` press through `MBPressEffect` (delete their spring 0.28 / 0.6 lines); release feels `.pressMain` and `.tick`. `HoldToConfirmButton` keeps its name and parameters and its body becomes `MBHoldButton(title: "Hold to \(title)", doneTitle: "Done", tone: .danger, duration: duration, identifier: identifier, action: action)`.
     - `Components.swift` `GoldButtonStyle` (`.pressMain`), `QuietButtonStyle` (`.tick`), `SmallOutlineButtonStyle` (already forwards to `SecondaryButtonStyle`): press through `MBPressEffect`. `FinanceKit.swift` `AcctPressStyle`, `MoreKit.swift` `TinyButtonStyle`: `MBPressStyle` behaviour (tick). `PhoneKit.swift` `GreyOutlineButtonStyle`: secondary tier (`.press`).
     - `CompanyCloseButton.swift` `HoldButton` and `CivicHoldButton.swift` `CivicHoldButton`: keep the type names and initialisers; bodies become `MBHoldButton(title:, doneTitle: "Done", tone: .danger, duration:, identifier:, action:)` with the title text each passes today. `HireOnePage.swift:55` (the sign hold): same, `tone: .gold`, `doneTitle: "Signed"`.
  4. After this package, a button action that still calls `MBHaptics.play(.tick)` as its first statement (from 2-C H1) and uses one of these styles requests two ticks in the same touch-up; the gate plays one. Leave those calls; stage 10's sweep removes them with the old styles.
- Beats:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 (touch down, any tier) | scale 1 to 0.97 over 90 ms `easeOut` (quiet: opacity to 0.6); primary: light under the finger fades in over 90 ms | none | none |
| release | scale back to 1 on spring 0.30 / 1.0 (settles in about 300 ms) | quiet and small `tick`; secondary `press`; primary `pressMain` | `tap`; `tap`; `tapMain` |
| release + 0 to 450 (primary) | sheen band crosses the full width | none | none |
| hold 0 | scale 0.98; fill and ring start, linear | `holdClimb` starts (ticks at 300, 520, 700, 840, 950, 1030 ms) | `holdRise` starts |
| hold 1100 | fill complete; scale 0.96 to 1.0 on the reward spring; label becomes the done title; action runs on the next turn | `holdLand` | `stamp` |
| early release | fill drains in 200 ms `easeOut` | `holdCancel` | `holdRise` stops with a 40 ms fade |

- Reduce Motion: press scale kept (it is feedback); no sheen sweep, no light under the finger; the hold fill still advances (it shows progress), the landing scale is skipped.
- Do not: put any haptic on touch-down; animate `.shadow` radius or colour on press or hold; give a quiet button a scale; use `MBMotion.reward` for anything but the hold landing; change button labels, sizes or colours of the legacy styles (stage 1 and the screen stages restyle them).
- Bugs to fix in passing: `Design/Motion.swift:44-52` `PressableStyle` opacity-only press with no feel; `Design/PopupSystem.swift:224` animated shadow while holding; `Design/PopupSystem.swift:237-256` tap at press and warning at completion with nothing between.
- Proof: gallery section `controls` (2-L) shows one quiet, one secondary, one primary and one hold button; film clip `testF21_PressTiers` shows the primary button at 0.97 scale with the light at the touch point and, after release, the sheen band at about 50% of the width at frame +225 ms (x4 slow: +900 ms); `testF22_HoldToConfirm` shows the ring at about 50% at +550 ms (x4: 2.2 s) and the done label after landing.
- Size: M

---

### 2-E. Rolling figures, the delta label, and no more money chip

- Goal: every figure that changes rolls its digits with a gain or loss flash and a small rising delta label, figures new on screen roll from their start value, and the flying chip is gone.
- Files:
  - Create: `native/App/Ledger/Design/Motion/MBRollingFigure.swift`, `native/App/LedgerTests/MBRollingFigureTests.swift`
  - Change: `native/App/Ledger/Design/Components/MBMoney.swift` (created by stage 1; add `MBDeltaLabel`; if the file does not exist, create it holding only `MBDeltaLabel`), `native/App/Ledger/Design/Motion.swift` (`MoneyFlash`, `LiveFigure`, `moneyFlash` only), `native/App/Ledger/Design/HeldValue.swift`, `native/App/Ledger/Design/MotionFinance.swift`, `native/App/Ledger/Design/ArrowAmount.swift`, `native/App/Ledger/Design/OverviewKit.swift`, `native/App/Ledger/Design/SystemKit.swift`, `native/App/Ledger/Design/Celebration.swift` (line 182 only), `native/App/Ledger/Core/GameStore.swift` (lines 211-215 only), `native/App/Ledger/Features/Root/RootView.swift` (line 29 only), `native/App/Ledger/Features/Root/GameOverView.swift`, `native/App/Ledger/Features/Home/HomeView.swift`, `native/App/Ledger/Features/Phone/MarketplaceListing.swift`, `native/App/Ledger/Features/Phone/BankView.swift`, `native/App/Ledger/Features/Phone/BankLoanDetail.swift`, `native/App/Ledger/Features/Phone/BankLoanApply.swift`, `native/App/Ledger/Features/Companies/GroupHome.swift`, `native/App/Ledger/Features/Companies/CompanyOverview.swift`, `native/App/Ledger/Features/Companies/GroupEntityPage.swift`, `native/App/Ledger/Features/Companies/CompanyProperties.swift`, `native/App/Ledger/Features/Reports/WeekReportShell.swift`, `native/App/Ledger/Features/Reports/ReportParts.swift`, `native/App/Ledger/Features/Reports/ReportPrompt.swift`, `native/App/Ledger/Features/Reports/ReportOverview.swift`
  - Delete: `native/App/Ledger/Design/CountedFigure.swift` (`CountingText`, `CountKey`, `CountedFigure`)
- Build:
  1. `MBRollingFigure.swift` (NEW): `struct MBRollingFigure: View` with two initialisers:
     - DESIGN form: `init(value: Double, currency: Currency, role: MBTextRole, kind: MBMoney.Kind = .amount, start: Start = .previous, feedback: Bool = false, netWorthBefore: Double? = nil)` drawing the digits run through `MBMoneyFormat` laid out as `MBMoney` does (sign run separate; only the digits run carries the content transition).
     - Bridge form (NEW, for the legacy call sites until their screens are rebuilt): `init(value: Double, format: @escaping (Double) -> String, tint: Color? = nil, delta: Bool = false, start: Start = .previous, duration: Double? = nil, feedback: Bool = false, netWorthBefore: Double? = nil)`.
     - `enum Start { case previous, zero, value(Double) }`.
     - State: `@State private var shown: Double`, `@State private var flash: Color? = nil`, `@State private var deltas: [Delta]` (`struct Delta: Identifiable { let id = UUID(); var amount: Double; var born: Date }`).
     - Body: `Text(format(shown))` (or the `MBMoneyFormat` digits) with `.monospacedDigit()`, `.contentTransition(.numericText(value: shown))`, `.foregroundStyle(flash ?? tint ?? rest)`; overlay at `.topTrailing` of the `MBDeltaLabel`s when `delta` is true (offset y -2 above the top edge).
     - First appearance (`onAppear`): for `.previous` set `shown = value` with no animation; for `.zero` and `.value(v)` set `shown = 0` or `v` first, then on the next main-queue turn `withAnimation(duration.map { .easeOut(duration: $0).speed(MBMotion.speed) } ?? MBMotion.roll) { shown = value }`. Moments, recaps and game over pass `start: .zero` with `duration: 0.7` (game over 1.4).
     - Change (`onChange(of: value)`): `let change = new - old`; ignore when `abs(change) < 0.0001`; `withAnimation(MBMotion.roll) { shown = new }`; `withAnimation(MBMotion.flashIn) { flash = change > 0 ? MB.gain : MB.loss }` (when `tint` is already `MB.gain` or `MB.loss`, flash `MB.inkBright` instead); after 120 ms `withAnimation(MBMotion.flashOut) { flash = nil }`; when `delta` is true append a `Delta`, merging into the last one if it was born less than 300 ms ago, and remove each delta 900 ms after it was born; when `feedback` is true and `netWorthBefore` is non-nil call `MBHaptics.money(change, netWorthBefore:, duringDayTurn: store.isAdvancing)` and the matching `MBSound.play(.coinIn(size))` or `.coinOut(size)` with the same size (no sound when the size is nil).
     - Accessibility: the figure is one element with the formatted value; when `feedback` is true post `AccessibilityNotification.Announcement("\(change > 0 ? "Up" : "Down") \(format(abs(change))), now \(format(new))")`.
     - The 30 ms right-to-left stagger is what `numericText` produces under the roll spring; do not code it.
  2. `MBDeltaLabel` in `MBMoney.swift`: `struct MBDeltaLabel: View { var amount: Double; var text: String }` (text already signed by the caller with U+2212 for minus); `mbText(.smallFigure)` in `MB.gain` or `MB.loss`; `@State p = 0`; offset y `-12 * p`, opacity `1 - p`; `onAppear { withAnimation(MBMotion.delta) { p = 1 } }`; `.accessibilityHidden(true)`. Under Reduce Motion: no offset, opacity 0 to 1 on `fade`, holds 0.6 s, back to 0 on `fade`.
  3. Replace every legacy counting or rolling view (39 sites today):
     - `CountedFigure(value: v, format: f, tint: t, duration: d, ...)` becomes `MBRollingFigure(value: v, format: f, tint: t)`; drop `duration`, `delay` and `instant` except: `Design/Celebration.swift:182` gets `start: .zero, duration: 0.7`; `Features/Root/GameOverView.swift:29` gets `start: .zero, duration: 1.4, delta: false`; `Features/Reports/WeekReportShell.swift:173`, `:229`, `Features/Reports/ReportPrompt.swift:68`, `:78`, `Features/Reports/ReportParts.swift:39`, `:99` get `start: .zero, duration: 0.7` (they are report figures new on screen); `Design/OverviewKit.swift:39`, `:88`, `Design/ArrowAmount.swift:71`, `:76`, `Features/Phone/MarketplaceListing.swift:172` keep `start: .previous`; `instant: true` becomes `start: .previous` with no animation on change (pass `duration: 0`).
     - `RollingMoney(value: v, betterWhenHigher: b, format: f)` becomes `MBRollingFigure(value: v, format: f, delta: true)` at `Features/Home/HomeView.swift:148` (net worth; also `feedback: true, netWorthBefore:` the previous net worth held in the existing `HeldValue` closure value) and `:205`, `Features/Companies/CompanyOverview.swift:51`, `Design/ArrowAmount.swift:67`. `betterWhenHigher: false` sites flash inverted: pass `tint: nil` and let the sign decide (a cost going up is a loss figure in the caller's text).
     - `LiveFigure(value: v, text: t)` (`Features/Companies/GroupHome.swift:86`, `Features/Companies/GroupEntityPage.swift:70`; both build `t` with `store.short`) becomes `MBRollingFigure(value: v, format: { store.short($0) }, delta: true)`.
     - `.moneyFlash(v)` on a `Text` (`Design/OverviewKit.swift:41`, `Design/SystemKit.swift:144`, `Features/Phone/BankView.swift:111`, `Features/Phone/BankLoanDetail.swift:222`, `Features/Companies/CompanyOverview.swift:65`) becomes the `MBRollingFigure` bridge with the same formatter that built the text (`cur.tidyShort`, `cur.tidyDisplay`, `store.short`), keeping the text style modifiers after it.
     - `Features/Reports/ReportOverview.swift:132` `.revealOnChange(of: metric)`: delete the modifier (its figure rolls now; the mask wipe was a moving mask, forbidden by DESIGN 7.10).
  4. Delete `MoneyFlash`, `LiveFigure` and `moneyFlash(_:)` from `Design/Motion.swift`; delete `RollingMoney`, `RevealOnChange` and `revealOnChange(of:)` from `Design/HeldValue.swift` (keep `HeldValue` and `holdsHomeFigures`: stage 4 replaces them with the day turn).
  5. Money chip removal: delete `ChipFlight`, `MotionOverlay`, `TransferChipView`, `MoneyBurst`, `MoneyTravel`, `moneyTravel(_:source:)` from `Design/MotionFinance.swift`; delete `RootView.swift:29` `.overlay { MotionOverlay() }`; delete `transferChip`, the chip setter and `clearChip()` from `GameStore.swift:211-215` (and `struct TransferChip` wherever it is declared; `grep -rn "TransferChip" native/App/Ledger` must print nothing afterwards); delete `.moneyTravel($burst)` and the `@State burst` and every assignment to it in `Features/Phone/BankLoanApply.swift` (lines 51, 128) and `Features/Companies/CompanyProperties.swift` (lines 25, 212). The loan amount and the sale price now show as the rolling cash figure on the next screen.
  6. `MBRollingFigureTests.swift` (logic only, no rendering): the delta merge rule (two changes 200 ms apart give one delta of their sum; 400 ms apart give two); `MBMoneySize` mapping used by `feedback`.
- Beats:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | value changes; changed digits start rolling (spring 0.50 / 0.82, settles in about 600 ms); digits turn gain or loss colour over 120 ms; delta label appears 2 pt above the top-right | `moneyIn(size)` or `moneyOut(size)` when `feedback` | `coinIn(size)` or `coinOut(size)` when `feedback` |
| 120 to 600 | colour returns to rest over 480 ms | none | none |
| 0 to 900 | delta label rises 12 pt and fades out | none | none |
| first appearance in a report, moment or game over | digits roll from 0 to the value over 700 ms (1400 ms at game over), ease-out | none | none |

- Reduce Motion: no roll (digits cross-fade 0.15 s); the colour flash stays; the delta label fades in and out in place; first appearance shows the final value.
- Low Power: unchanged (feedback).
- Do not: drive a figure with a `Task.sleep` loop or a timer (DESIGN 7.10 rule 7); animate the font size; pass `feedback: true` from list rows or during the day turn; keep any flying chip, coin or receipt (decision 2.4).
- Bugs to fix in passing: `Design/CountedFigure.swift:62` first value never counts; `:65` every duration clamped to 0.35 s; `:27` `delay` never read; `:66-72` 30 fps sleep loop; `Features/Root/GameOverView.swift:29` final worth does not roll; `Design/Celebration.swift:182` reward figure does not roll; `Design/MotionFinance.swift:133` money chip with only two sources.
- Proof: `MBRollingFigureTests` pass; film clip `testF23_RollingFigure` (`-ui-open home`, then `url("event?name=day")`): the net worth figure shows mixed digits mid-roll in at least 3 consecutive frames at x4 and a green or red flash, and a delta label above it that has risen and faded by +3.6 s (x4); clip `testF24_GameOverCount` (`-ui-open gameOver`): the final worth reads 0 or a partial number in the first frames and the final value by +5.6 s (x4).
- Size: L

---

### 2-F. The popup host, the new sheet and the new confirm

- Goal: popups and sheets arrive and leave the same way, only real rewards bounce, one steady dim covers a chain of popups, and nothing waiting in the queue plays its entrance, haptic or confetti before it is seen.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBSheet.swift`, `native/App/Ledger/Design/Components/MBConfirm.swift`, `native/App/LedgerTests/PopupVisibleTests.swift`
  - Change: `native/App/Ledger/Design/PopupHost.swift`, `native/App/Ledger/Design/CenterSheet.swift`, `native/App/Ledger/Design/PopupEntrance.swift`
  - Delete: none (the old modifiers go in 2-H after the call sites move)
- Build:
  1. `PopupHost.swift`, `PopupDraw`: add `case sheet(title: String, detent: MBSheetDetent, bleed: Bool)`. Keep `upsert`, `remove`, `entries`, `seq`, `PopupQueue` and `PopupPriority` unchanged (`PopupHostTests` and `PopupQueueTests` must pass unchanged).
  2. `PopupHostLayer.body` rewritten:
     - Compute `top` exactly as today. Draw only the entry whose key is `top`: `ZStack { if top != nil { MB.scrim.ignoresSafeArea().allowsHitTesting(false).transition(.opacity.animation(.easeOut(duration: 0.2))) }; if let e = topEntry { entryView(e).id(e.key).transition(transition(for: e)).zIndex(1) } }`. The scrim takes no touches: `CenterSheetFrame` and `MBSheet` each keep a full-screen clear tap layer behind their card that knows the lock state. Hidden entries are not in the tree at all, so their `onAppear`, `.task`, confetti and timers start only when they become visible. The scrim is one view for the whole chain: it does not fade between two entries.
     - `transition(for:)`: `.sheet` draws use `AnyTransition.mbSheet`; priority `.celebration` uses `.mbReward`; everything else `.mbCard`.
     - Animate on `.animation(nil, value: top)` (the transitions carry their own curves from 2-A).
     - Feel when an entry becomes visible (`onChange(of: top)` with the new key; the key after the `|` is the registration key): `error` `MBHaptics.play(.refuse)`; prefix `alert-` `.alarm`; prefix `home-alert-` `.alarm` when the message tone is "bad", else `.cardLand` (read it as today's `HomeAlertPopup` does); prefixes `decision-`, `home-decision-`, `review-` `.cardLand`; prefix `outcome-` `.outcomeGood`; prefixes `celebration-`, `unlock-` `.rewardRise`; prefixes `notice-`, `report-`, `daily` no feel (the action or the day turn already played one); `.sheet` draws and the `confirm-` prefix: `.open` 0.38 s after visible. When the visible sheet leaves by a scrim tap or a drag: `.close`.
  3. `PopupEntrance.swift`: replace the six entrances with what the host now does: delete `enum PopupEntrance` and `PopupEntrance.of(...)`; keep the `popupPriority` environment key (lines 52-58).
  4. `CenterSheet.swift`, `CenterSheetFrame` (still used by `GamePopup` and the store-driven popups until stages 4 and 5): delete `@State shown` and the entrance code (`:117-120`, `:131-133`); the card is always at its rest position (the host transition moves it); delete the backdrop fill (`:141`) and keep only a clear tappable layer for backdrop taps (the host draws the one scrim); `celebration` overlay stays and runs only on the `.reward` variant (it now starts when visible); the drag dismiss keeps `PopupSizing` and on dismiss plays nothing (the host plays `.close`); replace `DispatchQueue.main.asyncAfter(deadline: .now() + delay)` at `:278` with an immediate `withAnimation(MBMotion.release) { drag = 0 }` when not dismissed (a dismissed card leaves with the host transition from its dragged position).
  5. `MBSheet.swift` (NEW):
     - `enum MBSheetDetent { case fit, half, full }` (`.fit` content height up to 92% of the screen, `.half` 55%, `.full` 92%).
     - `struct MBSheet<Content: View>: View` (`title`, `detent`, `bleed`, `onClose`, `content`): DESIGN 6.10 anatomy (top corners `MB.Radius.stage`, fill `MB.cardTop` to `MB.cardBottom`, edge `MB.cardEdge`, grabber 36 x 5 `MB.hairStrong` 8 pt from the top, title `mbText(.cardTitle)` centred, `MBRoundButton(icon: .close, label: "Close")` at the right calling `onClose`, content in a `ScrollView` with side padding `MB.Space.page` unless `bleed`, pinned footer above the safe area separated by `MBHairline`). No scrim of its own (the host draws it). Height measured once with `onGeometryChange` on the content (no hidden second copy).
     - Content environment, so every existing sheet body works unchanged: `\.popupClose` = `onClose`, `\.insidePopup` = true, `\.popupBodyRoom` = the measured room, `\.popupTone` = `.neutral`, `\.popupCategory` = `.detail` for `.full`, `.medium` otherwise.
     - Title, footer and lock come from the same preference keys `CenterSheetFrame` reads (`CenterSheetTitleKey`, `CenterSheetFooterKey`, `CenterSheetLockKey`; make the three keys `internal` instead of `private` in `CenterSheet.swift`). NEW modifiers writing those keys: `mbSheetTitle(_ title: String)`, `mbSheetFooter<F: View>(@ViewBuilder _ f: () -> F)` (wraps `f()` in the `MBSheet` footer bar: `VStack(spacing: MB.Space.s)` padded `MB.Space.page`), `mbSheetLocked(_ locked: Bool = true)`.
     - Drag to dismiss: on the header, or on content scrolled to its top; follows the finger 1:1; lets go past 110 pt or a predicted end past 260 pt (reuse `PopupSizing.shouldDismiss`); crossing 110 pt during the drag plays `MBHaptics.play(.detent)` once; below the threshold it springs back on `MBMotion.release`. A full-screen `Color.clear.contentShape(Rectangle())` behind the card takes the scrim taps: it closes the sheet unless locked; with the keyboard up the first tap only hides the keyboard.
     - Multi-step content: when a sheet's content changes step (the caller wraps steps in `.id(step)` and `.transition(.push(from: .trailing))`), the move is 12 pt on `MBMotion.enter`; callers adopt this when their screens are rebuilt.
     - Dynamic Type `.accessibility1` and larger: every sheet uses `.full`.
     - Accessibility: `.accessibilityAddTraits(.isModal)`, focus on the title on appear (`AccessibilityFocusState`), `.accessibilityAction(.escape) { onClose() }` unless locked.
     - Modifiers: `func mbSheet<C: View>(isPresented: Binding<Bool>, title: String = "", detent: MBSheetDetent = .fit, bleed: Bool = false, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View` and `func mbSheet<Item: Identifiable, C: View>(item: Binding<Item?>, title: String = "", detent: MBSheetDetent = .fit, bleed: Bool = false, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> C) -> some View`, both registering through `HostedPopupModifier` exactly as `CenterSheetBool` and `CenterSheetItem` do today (keys "sheet" and "item-<id>", priority `.panel`) but with `draw: .sheet(title: title, detent: detent, bleed: bleed)`.
     - `PopupHostLayer.entryBody` gets the `.sheet` case: `MBSheet(title:detent:bleed:onClose: e.onClose) { e.content() }` with the palette environment as the `.card` case does.
  6. `MBConfirm.swift` (NEW): `func mbConfirm(_ pending: Binding<PendingAction?>) -> some View` with the exact behaviour of `ConfirmActionModifier` (`Design/Components.swift:577-614`: `ConfirmThreshold.skips` runs at once, `outcomeStore?.runConfirmed`, key "confirm-<uuid>", priority `.confirm`), drawing `MBConfirmCard(action:onConfirm:onCancel:)` as a `.sheet(title: "", detent: .fit, bleed: false)` draw. `struct MBConfirmCard: View`, DESIGN 6.10 anatomy:
     - Top: when `action.icon` starts with `art:`, `MBArt(.file(String(icon.dropFirst(4))))` 64 pt clipped to `MB.Radius.slot`; otherwise an `MBIconView` 28 pt in a 64 pt `mbWell` circle, icon by tone: `.danger` `.warning`, `.warning` `.warning`, `.investment` `.chartUp`, `.success` `.check`, `.prestige` `.crown`, `.info` and `.neutral` `.question`; destructive with no tone `.warning`.
     - Title `mbText(.cardTitle)` = `action.title`; amount as `MBMoney(amount:currency:role: .bigFigure, kind: .cost)` when `amount` and `currency` are set; effect line `mbText(.caption)` in `MB.inkSoft` (`action.message.tidyMoney`); risk line in `MB.caution` (or `MB.loss` when destructive) with the same default text as today ("This cannot be undone." when destructive and no risk given).
     - Footer: destructive: `MBHoldButton(title: "Hold to " + action.button.lowercased(), doneTitle: "Done", tone: .danger, identifier: "confirm-go", action: onConfirm)`; a spend with `amount` over 10 times `ConfirmThreshold.limit(step: ConfirmThreshold.step, currency:)`: `MBHoldButton(title: "Hold to pay", doneTitle: "Paid", tone: .gold, duration: 1.1, identifier: "confirm-go", action: onConfirm)`; a spend under the "ask below" limit that is asked anyway (`alwaysAsk`): hold duration 0.8; everything else `Button(actionLabel) { onConfirm() }.buttonStyle(MBPrimaryButtonStyle(size: .regular)).accessibilityIdentifier("confirm-go")` with `actionLabel` built exactly as `ConfirmPopup.actionLabel` today; under it `Button("Cancel", role: .cancel) { onCancel() }.buttonStyle(MBQuietButtonStyle(role: .cancel)).accessibilityIdentifier("confirm-cancel")`.
     - On confirm the sheet leaves on `mbSheet` exit; the result is today's path (`runConfirmed`, then `OutcomePopup` or a notice) until stage 5's toast.
  7. `PopupVisibleTests.swift`: build a `PopupHost`, upsert a report entry and a celebration entry, assert `PopupQueue.visible` is the report key; then a helper `PopupHostLayer.drawnKeys(host)` (NEW static func returning the keys the layer puts in the tree) returns only that key.
- Beats:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 (an entry becomes visible, none was) | scrim 0 to 60% over 200 ms; card rises from y +24, scale 0.96 to 1, opacity 0 to 1 on spring 0.40 / 0.94 (settles in about 400 ms); a sheet slides up from its own height on the same spring | the entry's feel from step 2 (sheets and confirms: `open` at 380 ms) | none |
| 0 (celebration or unlock) | card rises from y +24, scale 0.92 to 1 on spring 0.45 / 0.65 (small overshoot); confetti from 0 on the reward variant | `rewardRise` | none |
| dismiss | card falls 24 pt, scale to 0.96, opacity to 0 on spring 0.32 / 1.0; a sheet slides down its height on the same spring; if another entry follows, it enters at the same time and the scrim stays at 60%; if none, the scrim fades to 0 over 200 ms | `close` on a scrim tap or drag dismiss | none |
| drag past 110 pt | sheet follows the finger | `detent` once | none |

- Reduce Motion: every entrance and exit is a 0.15 s cross-fade (the transitions of 2-A); the scrim fade stays; no confetti; haptics kept.
- Do not: keep hidden entries mounted at opacity 0 (the cause of the bug); give a sheet its own scrim; use `MBMotion.reward` for anything but celebration and unlock entries; draw a sheet's content twice to measure it; change `PopupQueue` ordering or `PopupPriority` values (stage 5 replaces the queue).
- Bugs to fix in passing: `Design/PopupHost.swift:108-117` queued popups mounted hidden (entrance, appear haptic, confetti and timers spent unseen; `Design/Celebration.swift:168-175` trophy sequence finished before it is seen; `Features/Reports/ReportPrompt.swift:131-143` goal popup dismissing itself unseen behind a report); `Design/PopupHost.swift:116-119` every exit a 0.2 s fade; `Design/PopupEntrance.swift:42` bounciest spring on every "Done" outcome; `Design/CenterSheet.swift:141` each card owns its dim, so a handoff cross-fades two dims; `Design/CenterSheet.swift:241-254` fit content built twice (for `MBSheet`; `CenterSheetFrame` keeps its measuring until stages 4 and 5 remove it).
- Proof: `PopupVisibleTests`, `PopupHostTests`, `PopupQueueTests`, `PopupSizingTests` pass; film clip `testF25_QueueHidden` (`-showcase -ui-calm`, `url("event?name=week")` then, 1 s later, `url("event?name=celebration.trophy")`): while the week report is on screen no confetti is drawn in any frame; after the report is dismissed (the test taps its Continue) the trophy's ring and confetti start from their first frame; clip `testF26_SheetInOut` (gallery `gallery-sheet-fit`): the sheet's top edge is below the screen in the first frame, at rest by +1.6 s (x4), and slides back down on Close.
- Size: L

---

### 2-G. Moving the ~200 sheet and confirm call sites (four packages)

One recipe, four disjoint file sets that run in parallel: 2-G1, 2-G2, 2-G3, 2-G4.

- Goal: every feature sheet and every confirmation in the game uses the new bottom sheet and the new confirm.
- Files:
  - 2-G1 Change: `native/App/Ledger/Design/InfoSheetButton.swift`, `native/App/Ledger/Design/RewardThumb.swift`, `native/App/Ledger/Features/Gallery/GalleryPopups.swift`, `native/App/Ledger/Features/Home/HomeDecisionButtons.swift`, `native/App/Ledger/Features/Home/HomeView.swift`, `native/App/Ledger/Features/Inbox/InboxView.swift`, `native/App/Ledger/Features/Market/DataAnalystCard.swift`, `native/App/Ledger/Features/Market/InvestFundSheets.swift`, `native/App/Ledger/Features/Market/InvestFunds.swift`, `native/App/Ledger/Features/Market/InvestGroupStakes.swift`, `native/App/Ledger/Features/Market/MarketInvest.swift`, `native/App/Ledger/Features/Online/AccountSettingsGroup.swift`, `native/App/Ledger/Features/Online/AdminApp.swift`, `native/App/Ledger/Features/Online/AdminScreen.swift`, `native/App/Ledger/Features/Online/FriendsScreen.swift`, `native/App/Ledger/Features/Online/PlayerProfileView.swift`, `native/App/Ledger/Features/Paywall/PaywallView.swift`, `native/App/Ledger/Features/Profile/CustomiseView.swift`, `native/App/Ledger/Features/Profile/ProfileView.swift`, `native/App/Ledger/Features/Profile/UsernameChange.swift`, `native/App/Ledger/Features/Reports/TaxViews.swift`, `native/App/Ledger/Features/Root/GamePopups.swift`, `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/Features/Season/SeasonView.swift`, `native/App/Ledger/Features/Start/StartView.swift`, `native/App/Ledger/Features/Store/AuctionsApp.swift`, `native/App/Ledger/Features/Store/BoxView.swift`, `native/App/Ledger/Features/Store/CabinetView.swift`, `native/App/Ledger/Features/Store/ProPlans.swift`, `native/App/Ledger/Features/Store/PurchaseUI.swift`, `native/App/Ledger/Features/Store/StoreApp.swift`, `native/App/Ledger/Features/Store/StoreEvents.swift`, `native/App/Ledger/Features/Store/StoreFeatured.swift`, `native/App/Ledger/Features/Store/StoreShelfView.swift`
  - 2-G2 Change: every file in `native/App/Ledger/Features/Phone/` that contains `.centerSheet(` or `.confirmAction(`: `AirStayApp.swift`, `AtlasApp.swift`, `BankLoanApply.swift`, `BankLoanDetail.swift`, `BankView.swift`, `ExpandAbroadView.swift`, `LuxuryVault.swift`, `LuxuryView.swift`, `MarketplaceApp.swift`, `MarketplaceListing.swift`, `MarketplacePlayers.swift`, `MoneyPeopleActions.swift`, `NewCompanyStart.swift`, `PhoneAppHelp.swift`, `SaveSlotsView.swift`, `SettingsView.swift`, `StartupFlows.swift`, `StartupMarketView.swift`, `StartupsShares.swift`, `StartupsView.swift`, `StartupsYours.swift`, `TechProApp.swift`, `TechProProduct.swift`
  - 2-G3 Change: in `native/App/Ledger/Features/Companies/`: `CarDealerBrand.swift`, `CarDealerSection.swift`, `ChainLocationViews.swift`, `ChainSuppliers.swift`, `ChainView.swift`, `CompaniesView.swift`, `CompanyCloseButton.swift`, `CompanyClub.swift`, `CompanyContracts.swift`, `CompanyCoverage.swift`, `CompanyCustomers.swift`, `CompanyCustomise.swift`, `CompanyEnergy.swift`, `CompanyFinanceBook.swift`, `CompanyFranchise.swift`, `CompanyInventorySection.swift`, `CompanyManagement.swift`, `CompanyOperations.swift`, `CompanyOwnership.swift`, `CompanyPeopleActions.swift`, `CompanyProjects.swift`, `CompanyProperties.swift`, `CompanyPublic.swift`, `CompanyRename.swift`, `CompanySaleSection.swift`, `CompanySales.swift`, `CompanySellSheet.swift`, `CompanySettings.swift`, `CompanySetupScreen.swift`, `CompanySoftware.swift`, `CompanyStaffRoster.swift`, `CompanyTeam.swift`, `CompanyTeamRoster.swift`
  - 2-G4 Change: in `native/App/Ledger/Features/Companies/`: `ContractDiscussionView.swift`, `DealerAddonsView.swift`, `DocumentSignSheet.swift`, `EquipmentDetailScreen.swift`, `ExecutivePosts.swift`, `FranchiseBrandsView.swift`, `GivingView.swift`, `GroupBoardroom.swift`, `GroupBoards.swift`, `GroupEntityDeals.swift`, `GroupEntityMoney.swift`, `GroupHome.swift`, `GroupRewardMenu.swift`, `GroupSupplierDirectory.swift`, `GroupView.swift`, `GrowthBrandResearch.swift`, `HireFlowKit.swift`, `HireOnePage.swift`, `HireWorkersView.swift`, `ItemPriceSheet.swift`, `JointVentureMeetings.swift`, `JointVenturePartnerShares.swift`, `JointVenturePartners.swift`, `ManagerSheet.swift`, `MarketingSheet.swift`, `NewItemSheet.swift`, `OpenPostRow.swift`, `PlayerDealsViews.swift`, `PlayerGroupPage.swift`, `ProjectsTabs.swift`, `StaffingPlanView.swift`, `SupplierProfileScreen.swift`, `UsedCarPageView.swift`, `WorkerProfileSheet.swift`
  - Create, Delete: none
- Build (the same recipe in each package, applied to each file of its set):
  1. `.confirmAction(X)` becomes `.mbConfirm(X)`. Nothing else at that site changes (`PendingAction` is unchanged).
  2. `.centerSheet(isPresented: B, title: T, size: S, category: C, tone: N, onDismiss: D) { ... }` and `.centerSheet(item: B, ...) { (x) in ... }` become `.mbSheet(isPresented: B, title: T, detent: DT, bleed: BL, onDismiss: D) { ... }` and `.mbSheet(item: B, ...)`, where: `DT` is `.full` when `S` is `.tall` or `.tallBleed`, otherwise `.fit` (no `S` given means `.fit`); `BL` is `true` when `S` is `.fitBleed` or `.tallBleed`, otherwise the argument is omitted; `category:` and `tone:` are dropped; `title:` and `onDismiss:` are kept only when given. Today's counts: 87 sites; sizes `.fit` 2, `.fitBleed` 2, `.fitFixed` 1, `.tall` 6, `.tallBleed` 7, none 69.
  3. In the same file only, and only inside content that is shown by an `mbSheet` (not by `GamePopup`): `.centerSheetTitle(` becomes `.mbSheetTitle(`, `.popupFooter {` becomes `.mbSheetFooter {`, `.centerSheetLocked(` becomes `.mbSheetLocked(`. In `Features/Root/GamePopups.swift`, `Features/Home/HomeDecisionButtons.swift`, `Features/Reports/*`, `Features/Stats/GroupReviewPopup.swift` and `Features/Phone/DeskApp.swift` leave these three calls as they are (their content is drawn by `CenterSheetFrame`). Both spellings write the same keys, so a missed rename still works.
  4. Leave every `.environmentObject(store)` inside sheet content as it is (stage 3 3-B maps them to `.environment(store)`).
  5. `RootView.swift:32` (worker profile): `.centerSheet(item: $store.workerPopup, category: .detail, tone: .info)` becomes `.mbSheet(item: $store.workerPopup, detent: .full)`.
  6. `InfoSheetButton.swift`: its `.centerSheet` becomes `.mbSheet(isPresented:, title:, detent: .fit)` by the recipe; the trigger view stays as it is (its look belongs to stage 1).
  7. `Features/Companies/CarDealerBrand.swift` keeps its `PopupStack` inside the new sheet (stage 7 rebuilds the dealer and removes `PopupStack`).
  8. After each package: `grep -n "\.centerSheet(\|\.confirmAction(" <its files>` prints nothing.
- Beats: those of 2-F (each sheet and confirm now enters and leaves on the weighted springs).
- Reduce Motion: as 2-F.
- Do not: change sheet content layout, copy or logic; turn a notice, outcome, report or celebration into an `mbSheet` (a sheet is only for a task the player chose to start; those stay on `GamePopup` until stages 4 and 5); open a second sheet from inside a sheet where the code did not do so before.
- Bugs to fix in passing: none beyond the container change (the content-built-twice and hidden-mount bugs are fixed by 2-F for every migrated site).
- Proof: each package: `which=build` green and the grep of step 8 empty; one `which=screens` run after all four (stage 0 0-F) shows the Bank loan sheet, the company rename sheet, the Store odds sheet and a purchase confirm as bottom sheets with the grabber and the close button; film clip `testF27_ConfirmSpend` (company page, buy equipment above the limit): the confirm rises, the hold ring fills, the sheet leaves.
- Size: L each (2-G3 and 2-G4), M (2-G1, 2-G2)

---

### 2-H. Remove the old sheet and confirm API

- Goal: no screen can open the old centred card for a task any more.
- Files:
  - Change: `native/App/Ledger/Design/CenterSheet.swift`, `native/App/Ledger/Design/Components.swift`, `native/App/Ledger/Design/PopupKit.swift`, `native/App/Ledger/Design/Components/MBConfirm.swift`
  - Delete: `native/App/Ledger/Design/ConfirmPopup.swift`
- Build:
  1. Precondition: `grep -rn "\.centerSheet(\|\.confirmAction(\|ConfirmPopup(" native/App/Ledger` prints only the definitions in the files of this package.
  2. `CenterSheet.swift`: delete `CenterSheetBool`, `CenterSheetItem`, both `centerSheet(...)` functions. Keep `CenterSheetFrame`, `CenterSheetSize`, `PopupHeaderRow`, `PopupCloseButton`, the preference keys, `centerSheetTitle`, `popupFooter`, `centerSheetLocked` (still used by `GamePopup` content until stages 4 and 5).
  3. `Components.swift`: delete `ConfirmActionModifier` and `confirmAction(_:)`; move `PendingAction` and `ConfirmThreshold` unchanged into `Design/Components/MBConfirm.swift`.
  4. Delete `ConfirmPopup.swift`.
  5. `PopupKit.swift`: delete `InfoPopoverButton` (two users: replace each with `InfoSheetButton` with the same arguments).
- Beats: none. Reduce Motion: not applicable.
- Do not: delete `CenterSheetFrame`, `GamePopup`, `PopupHost` or `PopupQueue` (the store-driven popups still use them).
- Bugs to fix in passing: `Design/PopupKit.swift:4` `InfoPopoverButton` one-line alias.
- Proof: `which=build` green; the precondition grep afterwards prints nothing at all.
- Size: S

---

### 2-I. Tabs that stay alive, a gliding pill and a cross-zoom

- Goal: switching tabs keeps each tab where the player left it, the gold pill glides to the new tab and the content cross-zooms, with one select feel on the tap.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBTabBar.swift`, `native/App/Ledger/Design/Components/MBTabHost.swift`, `native/App/Ledger/Design/Components/MBSegmented.swift`
  - Change: `native/App/Ledger/Features/Root/RootView.swift` (`PhoneShell`), `native/App/Ledger/Core/GameStore.swift` (`AppTab`, `selectTab`), `native/App/Ledger/Design/LedgerSlider.swift` (lines 127, 133), `native/App/Ledger/Design/SegmentPager.swift`, `native/App/Ledger/Design/NewLook.swift` (delete `PillTabBar`, `PillTabItem`)
  - Delete: `native/App/Ledger/Design/TabPager.swift` (`TabPager`, `PageSwipeGate`), `native/App/Ledger/Core/CustomTab.swift`
- Build:
  1. `GameStore.swift`, `AppTab`: add `var mbIcon: MBIcon` (`.custom` `.store`, `.group` `.group`, `.company` `.home`, `.projects` `.rocket`, `.phone` `.phone`). Replace the callers of `CustomTab.swift`'s `title(for:)` and `glyph(for:)` (`RootView.swift:71` goes with `PhoneShell.items` in step 5; `RootView.swift:117` becomes `tab.title`), then delete `Core/CustomTab.swift`. Leave `AppTab.accent`, `.glyph`, `.symbol` for `SidebarShell` (stage 10 deletes them).
  2. `selectTab(_ t:, resetRoot: Bool = false)`: change the default to `false`, so a plain switch keeps the target tab's stack; the branch `if t == tab { popToRoot(t) }` stays (reselect pops to root). Callers passing `resetRoot:` explicitly keep their value.
  3. `MBTabBar.swift` (NEW): `struct MBTabBar: View` with `init(selection: AppTab, badges: [AppTab: Int], locked: Set<AppTab>, onSelect: @escaping (AppTab) -> Void, onReselect: @escaping (AppTab) -> Void)`. DESIGN 6.1 anatomy (capsule 62 high, side margin 16, 8 pt above the bottom safe area, padding 5, `MB.chromeTop` to `MB.chromeBottom`, edge gradient, five equal items in `AppTab.allCases` order: `MBIconView(tab.mbIcon, size: 22, color: MB.ink.opacity(0.66))` over `mbText(.micro)` label, gap 3). One selected capsule (radius 26, `MB.selectedTop` to `MB.selectedBottom`, edge `MB.selectedEdge`, shadow `MB.glowSelected`) behind the selected item with `matchedGeometryEffect(id: "tabPill", in: ns)`; selection changes are applied in `withAnimation(MBMotion.pill)` so the pill glides. Selected icon and label `MB.brassHi`, label weight 700. Each item is a `Button` with `MBPressStyle`-like scale 0.97 but no feel of its own (the bar plays it): a tap on another tab calls `MBHaptics.play(.select)`, `MBSound.play(.select)`, then `onSelect`; a tap on the selected tab calls `MBHaptics.play(.tick)` and `onReselect`; a tap on a locked tab calls `onSelect` (the store refuses and plays `refuse`, from 2-C). Badge: `MBBadge(count:)` when stage 1 has it, else the existing `RedBubble(count:size: .small)`; when the count rises the badge scales 1.0 to 1.18 to 1.0 on `MBMotion.reward` and the icon gets `.symbolEffect(.bounce, value: count)` (not under Reduce Motion). Accessibility: each item trait `.isButton` plus `.isSelected` when selected, label = title, value "N new", hint "Locked. " + reason when locked; container `.accessibilityAddTraits(.isTabBar)`; identifiers `tab-<title>` (unchanged, tests use them). `static let height: CGFloat = 62 + 8`.
  4. `MBTabHost.swift` (NEW): `struct MBTabHost<Content: View>: View` with `@EnvironmentObject var store: GameStore`, `@State private var visited: Set<AppTab>`, `init(@ViewBuilder content: @escaping (AppTab) -> Content)`. Body: a `ZStack` with one layer per tab in `visited` (insert `store.tab` on appear and on change). Each layer: `content(tab).frame(maxWidth: .infinity, maxHeight: .infinity)`, `.environment(\.markerPageActive, tab == store.tab)`, `.opacity(tab == store.tab ? 1 : 0)`, `.scaleEffect(scale(tab))`, `.allowsHitTesting(tab == store.tab)`, `.accessibilityHidden(tab != store.tab)`, `.transformPreference(CoachAnchorKey.self) { if tab != store.tab { $0 = [:] } }`, `.zIndex(tab == store.tab ? 1 : 0)`. Scale: the outgoing tab goes 1 to 0.96 and the incoming comes from 1.04 to 1: keep `@State private var outgoing: AppTab?`; on `onChange(of: store.tab) { old, new in outgoing = old; incomingFrom = 1.04; withAnimation(MBMotion.tabContent) { incomingFrom = 1; outgoingTo = 0.96 } completion: { outgoing = nil; outgoingTo = 1 } }`; opacity changes ride the same `withAnimation`. After the change call `TabSwitchTimer.end(new)` on the next main-queue turn. Background `Theme.page.ignoresSafeArea()` (stage 1 replaces with `MBGround`).
  5. `RootView.swift` `PhoneShell`: `TabPager { tab in TabContent(tab: tab) }` becomes `MBTabHost { tab in TabContent(tab: tab) }`; the overlay becomes `MBTabBar(selection: store.tab, badges: [.phone: store.waitingCount], locked: Set(AppTab.allCases.filter { store.tabLockReason($0) != nil }), onSelect: { store.selectTab($0) }, onReselect: { store.selectTab($0) }).coachAnchor(.tabBar)`; `.environment(\.tabBarClearance, MBTabBar.height + 16)`; delete the `items` and `selection` computed properties and the `onChange(of: store.tab)` line (2-C already removed its haptic).
  6. `NewLook.swift`: delete `PillTabItem` and `PillTabBar` (`:699-800`), including the never-enabled long press "Change destination". Delete `TabPager.swift`. `LedgerSlider.swift`: delete `PageSwipeGate.shared.touching = true` (`:127`) and `= false` (`:133`).
  7. `MBSegmented.swift` (NEW): `struct MBSegmented<T: Hashable>: View` with `init(selection: Binding<T>, items: [T], title: @escaping (T) -> String, style: Style = .tabs, label: String)`, `enum Style { case range, tabs }`, DESIGN 6.1 anatomy; the thumb carries `matchedGeometryEffect(id: "thumb", in: ns)`; selection set in `withAnimation(MBMotion.pill)`; a tap plays `MBHaptics.play(.select)` and `MBSound.play(.select)`; more than 5 items scroll horizontally with the selection scrolled to centre (`ScrollViewReader`, `MBMotion.enter`). No call site moves to it in this stage (screens adopt it when rebuilt); it appears in the gallery (2-L).
  8. `SegmentPager.swift` `paged`: add `.onChange(of: selection) { _, _ in MBHaptics.play(.select) }` (a swipe that settles on a new page plays the select feel; a strip tap plays it too and the gate merges the two); the existing `Motion.quick(reduceMotion)` now fades under Reduce Motion through 2-A. Do not touch `tapOnly` (stage 3 3-H edits it).
- Beats:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 (tap another tab) | pill starts gliding on spring 0.38 / 0.92 (settles in about 380 ms); outgoing tab fades and scales to 0.96, incoming fades in from scale 1.04 on spring 0.40 / 0.90 (about 400 ms) | `select` | `select` |
| 0 (tap the selected tab) | the tab pops to its root (the stack's own pop) | `tick` | none |
| 0 (tap a locked tab) | nothing moves | `refuse` (from the store) | none |

- Reduce Motion: content cross-fades in 0.15 s with no scale; the pill moves with the 0.15 s fade curve (it does not glide on a spring).
- Do not: rebuild a tab on a switch (no `.id(tab)` on the host); pop a tab to its root on a plain switch; play the feel on programmatic `selectTab` calls (only the bar plays it); keep `SidebarShell` working through `MBTabBar` (iPad is not a shipped target; `SidebarShell` is left as it is).
- Bugs to fix in passing: `Design/TabPager.swift:21` `.id(tab)` rebuilds the tab and replays every `onAppear` animation (sparkline wipe, Insights draw-in, Store rise-in) on each return; `Design/NewLook.swift:764-770` selected pill jumps; `Design/NewLook.swift:741-752` dead long press; `Design/TabPager.swift:3-6` `PageSwipeGate` written and never read; `Core/GameStore.swift:837-848` every switch lands on the tab's first screen; `Core/CustomTab.swift` two one-line forwarders; `Design/SegmentPager.swift` no feel when a swipe settles.
- Proof: film clip `testF04_TabSwitch` (stage 0, re-run): Group to Home shows the pill between two items in at least 2 frames at x4 and both tabs visible at partial opacity in the same frames; clip `testF28_TabKeepsPlace` (open a company from Home, switch to Phone, switch back): the company page is still on screen, not Home's root; UI test `TabKeepsPlaceTests` (NEW in `native/App/LedgerUITests/`) asserts the same with element identifiers.
- Size: M

---

### 2-J. Grow from what you touched

- Goal: a company card grows into its company and an app icon grows into its app with its colour flooding the header, the name travels into the title, the page under recedes, and Back shrinks it home.
- Files:
  - Create: `native/App/Ledger/Design/Motion/MBGrow.swift`
  - Change: `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`, `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/Features/Companies/CompaniesView.swift`, `native/App/Ledger/Features/Companies/GroupView.swift`, `native/App/Ledger/Features/Phone/StartupsView.swift`, `native/App/Ledger/Features/Phone/PhoneHome.swift`, `native/App/Ledger/Features/Root/CustomTabView.swift`, `native/App/Ledger/Features/Phone/PhoneAppScreen.swift`, `native/App/Ledger/Design/NewLook.swift` (`AppHeader` title only), `native/App/Ledger/Features/Companies/CompanyOverview.swift` (hero figure only)
  - Delete: `native/App/Ledger/Design/AppLaunchSplash.swift`
- Build:
  1. `MBGrow.swift` (NEW):
     - Environment keys `\.mbZoomNamespace: Namespace.ID?` and `\.mbTravelKey: String?`.
     - `@MainActor @Observable final class MBGrowRegistry { static let shared; private(set) var sources: Set<String> }` with `add(_:)` and `remove(_:)`.
     - `func mbGrowSource(_ route: NavRoute) -> some View`: when `\.mbZoomNamespace` is set and Reduce Motion is off: `.matchedTransitionSource(id: route.key, in: ns) { $0.clipShape(.rect(cornerRadius: 14)).background(MB.cardBottom) }` (14 is `MB.Radius.control`), plus `onAppear { MBGrowRegistry.shared.add(route.key) }` and `onDisappear { remove }`.
     - `func mbGrowDestination(_ route: NavRoute) -> some View`: holds `@State private var grows: Bool` set once on first build to `MBGrowRegistry.shared.sources.contains(route.key) && !reduceMotion`; when true `.navigationTransition(.zoom(sourceID: route.key, in: ns))`; when false and Reduce Motion is on, `.transition(.opacity)` with the stack's push animation disabled (`.transaction { $0.disablesAnimations = true }` on the destination root) so the push reads as a 0.15 s fade; otherwise nothing (system slide). On appear: after 0.38 s `MBHaptics.play(.open)` when `grows`. On disappear (the pop landed): `MBHaptics.play(.close)` when `grows`.
     - Colour flood (destination overlay, only when `grows`): `Rectangle().fill(color).ignoresSafeArea().allowsHitTesting(false)` with `keyframeAnimator(initialValue: 1.0, trigger: appeared)`: `LinearKeyframe(1.0, duration: 0.168)`, `LinearKeyframe(0.0, duration: 0.189)` applied to opacity (holds to 40% of 0.42 s, gone by 85%). `color`: `.app(let a)` uses `a.tint` (stage 8 changes it to the app's `MBAccent` and lets it settle into the header); company routes use `MB.cardBottom`; any other route draws no flood.
     - Page under: `func mbPageUnder(_ tab: AppTab) -> some View`: `.scaleEffect(store.depth(tab) > 0 ? 1.04 : 1)` and an overlay `Color.black.opacity(store.depth(tab) > 0 ? 0.3 : 0).allowsHitTesting(false)`, both animated with `.animation(MBMotion.zoom, value: store.depth(tab) > 0)`; nothing under Reduce Motion.
     - Travelling name and figure: `struct MBTravelLayer: View` (root overlay, `allowsHitTesting(false)`), backed by `@MainActor @Observable final class MBTravel { static let shared; var sources: [String: (frame: CGRect, text: String)]; var targets: [String: CGRect]; var flight: Flight? }`. `func mbTravelSource(id: String, text: String) -> some View` records the view's global frame with `onGeometryChange(for: CGRect.self) { $0.frame(in: .global) }`; `func mbTravelTarget(id: String) -> some View` records the target frame and sets `.opacity(MBTravel.shared.flight?.id == id ? 0 : 1)`. When a destination with `grows` appears, `mbGrowDestination` starts a flight for `"name-" + route.key` and `"figure-" + route.key` when both the source and target frames are known: the layer draws one `Text(text)` copy at the source frame and animates `position` and `scaleEffect(targetHeight / sourceHeight)` to the target on `MBMotion.zoom` (0.42 s), then clears `flight`. On pop it runs the other way when the source frame is still known. The copy uses the target's font (the caller passes it through `mbTravelTarget(id:font:)`); scaling is `scaleEffect` on the text, never a font-size animation.
  2. `CompanyRouteDestinations.swift`: delete `ZoomNamespaceKey`, `zoomNamespace`, `ZoomSwitch`, `ZoomSource`, `ZoomDestination`, `zoomSource(_:)`, `zoomDestination(_:)` (`:52-118`, the `ledger.zoomOn` flag goes with them). `RouteDestinations` keeps its `@Namespace` and sets `.environment(\.mbZoomNamespace, zoomNS)` on the content and the destination. `CompanyRouteDestination.body`: `.zoomDestination(route)` becomes `.mbGrowDestination(route)`, and add `.environment(\.mbTravelKey, route.key)`.
  3. Sources: `CompaniesView.swift:327` `.zoomSource(.company(co.id))` becomes `.mbGrowSource(.company(co.id))`; on that row add `.mbTravelSource(id: "name-" + NavRoute.company(co.id).key, text: <the row's company name string>)` on the name `Text` and `.mbTravelSource(id: "figure-" + NavRoute.company(co.id).key, text: <the row's figure string>)` on its figure `Text`. `PhoneAppScreen.swift:25` `AppIcon` `.zoomSource(.app(app))` becomes `.mbGrowSource(.app(app))`, and the icon's title `Text` gets `.mbTravelSource(id: "name-app.\(app.rawValue)", text: app.title)`.
  4. Targets: `NewLook.swift` `AppHeader` title `Text`: `.mbTravelTarget(id: "name-" + key)` when `@Environment(\.mbTravelKey) key` is non-nil. `CompanyOverview.swift:51` hero figure: `.mbTravelTarget(id: "figure-company.\(companyID)")`.
  5. Page under at the five tab roots (each on the root content inside its `NavigationStack`, not on the stack): `CompaniesView` `.mbPageUnder(.company)`, `GroupView` `.mbPageUnder(.group)`, `StartupsView` `.mbPageUnder(.projects)`, `PhoneHome` `home` `.mbPageUnder(.phone)`, `CustomTabView` `.mbPageUnder(.custom)`.
  6. `RootView.swift`: add `.overlay { MBTravelLayer() }` directly under the `PopupLayer` overlay.
  7. `PhoneAppScreen.swift`: replace `AppLaunchSplash(glyph:title:tint:palette:picture:) { PhoneAppContent(app: app) }` with `PhoneAppContent(app: app)` keeping every modifier that follows it today (`.markerBudget()`, `.appFirstOpenHelp(app)`, the coach overlay, `onAppear`, `onChange`). Delete `Design/AppLaunchSplash.swift`.
  8. The destination root of every grown route must be opaque with no shadow on its outermost view and no `drawingGroup` (DESIGN 7.4 cost rules): `CompanyDetailView` and `PhoneAppContent` already draw their backdrop; if either draws `Color.clear` at its root, add `.background(Theme.page.ignoresSafeArea())`.
- Beats:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 (tap a company card or app icon) | card presses (tick on release); push starts; the system zoom grows the source (corner 14 pt to 0) | `tick` (press) | none |
| 0 to 420 | name and figure copies travel from the card to the title and hero on spring 0.42 / 0.86; the page under scales to 1.04 and dims to 0.3 | none | none |
| 0 to 168 | flood colour fully covers the growing screen | none | none |
| 168 to 357 | flood fades to clear | none | none |
| 380 | destination settled | `open` | none |
| back (button or swipe) | system shrinks the screen into the card; copies travel back; the page under returns to scale 1 and no dim | `close` when the pop lands | none |

- Reduce Motion: no zoom, no flood, no travelling copies, no page-under scale; the push and pop are a 0.15 s cross-fade.
- Do not: set the zoom curve (the system drives it); use `matchedGeometryEffect` across the push; apply `mbPageUnder` to the `NavigationStack` itself (it would scale the pushed screen); zoom a route whose source is not on screen (the registry check exists for this; it falls back to the system slide); animate a font size.
- Bugs to fix in passing: `Features/Root/CompanyRouteDestinations.swift:75-77` zoom gated on an unset `ledger.zoomOn`; `Features/Phone/PhoneAppScreen.swift:51` app opened as a push under a 0.5 s splash with an unrelated icon (`Design/AppLaunchSplash.swift:34-38`).
- Proof: film clip `testF29_GrowCompany` (`-ui-open home`, tap the first company card): at x4 the frames between +200 ms and +1.6 s show the screen growing from the card's rectangle, the company name in transit between the card and the header, and Home behind it scaled up and dimmed; `testF30_GrowApp` (`-ui-open phone`, tap Bank): the Bank screen grows from the icon under the green flood, no splash frame; `testF31_GrowReduced` (same with `-ui-reduce-motion YES`): a cross-fade, no growth.
- Size: L

---

### 2-K. Ambient life

- Goal: when nothing is happening the main action breathes, gold surfaces carry a slow sheen and the ground follows the game's time of day, and all of it stops in Low Power Mode, with Reduce Motion, off screen, while scrolling and while something covers the screen.
- Files:
  - Create: `native/App/Ledger/Design/Motion/MBAmbient.swift`
  - Change: `native/App/Ledger/Design/Components/MBButtons.swift` (primary breathe), `native/App/Ledger/Features/Root/RootView.swift` (two `onChange` lines), `native/App/Ledger/Design/ReduceMotionSource.swift` (inject `\.mbAmbient`)
  - Delete: none
- Build:
  1. `MBAmbient.swift`: `@MainActor @Observable final class MBAmbient` with `static let shared`, stored `var covered: Bool = false`, `var dayTurning: Bool = false`, `var scrolling: Bool = false`, `var sceneActive: Bool = true`, `var phase: MBDayPhase = .day`; computed `var isRunning: Bool { MBMotionContext.shared.decorates && sceneActive && !covered && !dayTurning && !scrolling }`. Environment key `\.mbAmbient`, injected in `ReduceMotionSource.body` next to `\.mbMotion`.
  2. Day phase clock (DESIGN 2.9): `func dayTurned()` sets `phase = .morning`, then after 45 s of foreground time `.day`, after 180 s `.evening`; `func dayTurnBegan()` sets `.night`; `func dawn()` sets `.dawn`. Foreground time counts only while `sceneActive`. Stage 4 calls these three from the day turn; until then nothing calls them and the phase stays `.day`.
  3. Scroll pause: `func mbScrollPausesAmbient() -> some View` = `.onScrollPhaseChange { _, new in if new == .idle { after 0.4 s set scrolling = false } else { scrolling = true } }` (stage 1's `MBScroll` and the stage 4 Home grid apply it).
  4. Loops as modifiers, each running only while `isRunning` and while the view itself is on screen (`onScrollVisibilityChange(threshold: 0.2)`, plus `onAppear` / `onDisappear`), and each returning to its rest value when stopped:
     - `mbBreathe()`: `phaseAnimator([1.0, 1.07], trigger: running)` on `brightness(value - 1)` with `.easeInOut(duration: 2.1)` per phase (4.2 s cycle).
     - `mbAmbientPulse(scale: 1.35, opacity: 0.5, period: 2.8)` (end dot) and `mbLiveDot()` (opacity 1 to 0.4, 1.6 s).
     - `mbSheen(cornerRadius: CGFloat)`: a `LinearGradient` band (105 degrees, clear, white @18%, clear; width 40% of the card) moving x from -40% to 140% in 1.2 s `easeInOut`, once every `period` seconds (parameter `period: Double = 6`; Store views pass 3); at most one sheen per screen runs at a time: `MBSheenTurns` (`@Observable`, a queue of view ids in reading order) grants the turn.
     - `mbTwinkle()`: opacity 1.0 to 0.6 and back over 6 s.
     - `mbSealShimmer()`: brightness 1.0 to 1.12 over 3.6 s.
     - `sparkDraw`, `activity`, `dust`, `rays` and `dayTint` are applied by the components that own them (stages 1 and 4) through `isRunning` and `phase`; nothing else is built here for them.
  5. `MBPrimaryButtonStyle` with `size: .large`: add `.mbBreathe()` to the lit fill layer at rest (not while pressed).
  6. `RootView.swift`: `.onChange(of: popups.hasVisible, initial: true) { _, v in MBAmbient.shared.covered = v }` and `.onChange(of: store.isAdvancing, initial: true) { _, v in MBAmbient.shared.dayTurning = v }`; `@Environment(\.scenePhase)` change sets `sceneActive = (phase == .active)`.
- Beats: see the cadences in step 4 (loops have no start beat; they begin within one frame of `isRunning` becoming true).
- Reduce Motion: every loop is off and at its rest value; the day phase changes with a 0.15 s cross-fade.
- Low Power: every loop is off (decoration); everything else in this stage keeps running.
- Do not: animate a shadow, blur or gradient stop in a loop (only `brightness`, `opacity`, `scaleEffect`, `offset`); use `TimelineView(.animation)` without a `minimumInterval`; run a loop inside a list row; read device motion or tilt.
- Bugs to fix in passing: `Design/Motion.swift` `PowerMode` read per call instead of on change (replaced by `MBMotionContext` in 2-A; this package is its first ambient user).
- Proof: film clip `testF32_Breathe` (gallery `controls` page, 10 s with no touch at `-ui-slow 1`): the large primary button's brightness differs between frames 2 s apart; the same clip with `-ui-reduce-motion YES` shows identical frames; owner checklist: "turn on Low Power Mode: the Continue button stops breathing; turn it off: it breathes again within a second".
- Size: M

---

### 2-L. Dead helpers out, gallery entries and film clips in

- Goal: nothing in the motion code is a no-op or unused, and every animation, feel and control of this stage can be played and filmed on demand.
- Files:
  - Change: `native/App/Ledger/Design/MotionFinance.swift`, `native/App/Ledger/Design/OrgMotion.swift`, `native/App/Ledger/Features/Store/StoreFx.swift`, `native/App/Ledger/Features/Store/BoxView.swift` (lines 55, 959 only), `native/App/Ledger/Features/Goals/HomeGoalStrip.swift` (line 64), `native/App/Ledger/Features/Goals/GoalsFeed.swift` (line 126), `native/App/Ledger/Features/Reports/ReportPrompt.swift` (lines 17-21), `native/App/Ledger/Features/Reports/ReportsView.swift` (lines 94-98), `native/App/Ledger/Features/Reports/ReportOverview.swift` (line 222), `native/App/Ledger/Features/Home/HomeView.swift` (line 159), `native/App/Ledger/Design/NavigationRoutes.swift`, `native/App/Ledger/Design/NewLook.swift` (`ReturnLine`), `native/App/Ledger/Features/Companies/CompaniesView.swift` (line 56), `native/App/Ledger/Features/Phone/StartupsView.swift` (line 129), `native/App/Ledger/Features/Phone/BankApp.swift` (line 48), `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`, `native/App/Ledger/Features/Gallery/GalleryScreen.swift`, `native/App/Ledger/Features/Gallery/GalleryPopups.swift`, `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`
  - Create: `native/App/Ledger/Features/Gallery/GalleryControls.swift`, `native/App/LedgerUITests/TabKeepsPlaceTests.swift`, `native/design/polish/proof/stage-2/checklist.md`
  - Delete: none (whole files go in stage 10 once their remaining types have no users)
- Build:
  1. Dead and no-op helpers: delete `GoldPulse` and `goldPulse(_:)` (`MotionFinance.swift:27-30, 51`) and their two calls (`HomeGoalStrip.swift:64`, `GoalsFeed.swift:126`); delete `Motion.count` (`MotionFinance.swift:24`); delete `DrawInOnce` and `drawsItself(duration:)` and their three calls (`HomeView.swift:159`, `ReportOverview.swift:222`, `ReportsView.swift:95`) (charts draw themselves on in stage 4; the tab rebuild that replayed the wipe is gone with 2-I); replace `StaggerReveal` and `staggerReveal(_:)` with `mbStagger(_:)` at its ten calls (`ReportPrompt.swift:17-21`, `ReportsView.swift:94-98`) and delete them; delete `StoreFloat`, `StoreSheen`, `storeFloat(...)`, `storeSheen(...)` and `CountingNumber` from `StoreFx.swift` and the calls at `BoxView.swift:55`, `:959` and `StoreFx.swift:84`, `:173`; delete `OrgMotion.fill`, `OrgMotion.chart`, `AnyTransition.orgNode` (`OrgMotion.swift:6-7, 15-17`). Keep `OrgMotion.row`, `.hierarchy`, `orgArrivals`, `orgEdge`, `orgConnector`, `orgPin` (used by `ChainView`; stage 7 replaces them with `MBNetworkMap`). Keep `GoldReveal`, `GoldRingMark` (stages 5 and 9 replace their screens).
  2. `ReturnBar` and `ReturnLine`: delete `ReturnBar`, `returnBar(for:)` (`NavigationRoutes.swift:67-78`) and `ReturnLine` (`NewLook.swift:427-450`), and the three attach sites (`CompaniesView.swift:56`, `StartupsView.swift:129`, `BankApp.swift:48`). Leave `GameStore.returnInfo`, `returnTab`, `returnToOrigin` (stage 10).
  3. Gallery (stage 0's `GalleryCatalog`): section `motion`: replace the five old entries and the `CountedFigure` entry with one entry per named animation: `gallery-motion-press`, `-pressLit`, `-rowStagger` (eight rows staggering in), `-cardIn` (a card inserted and removed), `-sheetIn` (opens `gallery-sheet-fit`), `-fold`, `-gaugeSettle`, `-drawOn`, `-sealLand`, `-crestPop`, `-edgeFlash` (gain then loss), `-shake`, `-rollingFigure` (a figure from 12,300 to 48,000 and back, with delta label and `feedback: true`), `-tabPill` (an `MBSegmented` switching every 1.5 s), each rendering its sample inline above the button. Section `popups` (`GalleryPopups.swift`): replace the four old entries with `gallery-sheet-fit`, `gallery-sheet-full`, `gallery-confirm-spend` (an `mbConfirm` with an amount), `gallery-confirm-hold` (destructive), `gallery-queue` (posts a report and a celebration together through the gallery's own `PopupHost` registrations to show the hidden-queue rule). NEW section `controls` rendered by `GalleryControls` (`GalleryScreen` shows it when the section id is `controls`): one button of each tier (`MBQuietButtonStyle`, `MBSecondaryButtonStyle(.regular)`, `MBPrimaryButtonStyle(.large)` with a trailing arrow, `MBRoundButton`, `MBHoldButton(.gold)`, `MBHoldButton(.danger)`), an `MBSegmented(.range)` and an `MBSegmented(.tabs)`, identifiers `gallery-control-<name>`.
  4. `FilmTests.swift` and `film-list.txt`: add the clips named in this stage's proofs, each with its window in seconds: `testF20_ReduceMotionFade` [6], `testF21_PressTiers` [6], `testF22_HoldToConfirm` [8], `testF23_RollingFigure` [10], `testF24_GameOverCount` [10], `testF25_QueueHidden` [14], `testF26_SheetInOut` [8], `testF27_ConfirmSpend` [10], `testF28_TabKeepsPlace` [10], `testF29_GrowCompany` [8], `testF30_GrowApp` [8], `testF31_GrowReduced` [6], `testF32_Breathe` [12]. All use `-ui-slow 4` except `testF32_Breathe` (`-ui-slow 1`). Triggers are taps on the identifiers given in each proof, or `url(...)` as written there.
  5. `TabKeepsPlaceTests.swift`: launch the showcase, tap `home-companies-box`'s first button, assert the company page header exists, tap `tab-Phone`, tap `tab-Home`, assert the company page header still exists and `next-day` does not.
  6. `checklist.md` for the owner's TestFlight build: the lines quoted in the proofs of 2-B, 2-C, 2-D, 2-K, plus "open a company from Home and swipe back: it shrinks into its card", "switch tabs: the gold pill slides, nothing jumps to the top", "turn on Reduce Motion in iOS Settings: sheets and screens cross-fade, nothing snaps".
- Beats: none new.
- Reduce Motion: the gallery's Reduce Motion control (stage 0) forces the reduced version of every entry above.
- Do not: delete a type that still has a call site (grep first); add visual styling to the gallery beyond the components it demonstrates.
- Bugs to fix in passing: `Design/MotionFinance.swift:27-30` `GoldPulse` no-op still called twice; `Features/Store/StoreFx.swift:22-38` `StoreFloat`, `StoreSheen` no-ops still called; `Features/Store/StoreFx.swift:114` `CountingNumber` unused; `Design/MotionFinance.swift:17` `drawsItself` ignores its duration; `Design/OrgMotion.swift:6-7, 15` unused pieces; `Design/NavigationRoutes.swift:67` `ReturnBar` never renders (`store.returnInfo` is nil).
- Proof: one `which=proof` run with every clip of 4 cut by `native/tools/filmstrip.sh` into `native/design/polish/proof/stage-2/`; each strip shows what its package's Proof line says; `grep -rn "goldPulse\|storeFloat\|storeSheen\|CountingNumber\|drawsItself\|staggerReveal\|returnBar\|ReturnLine" native/App/Ledger` prints nothing.
- Size: M

## Order and parallel work (which packages can run at the same time, which files collide)

1. Wave 1, in parallel: 2-A (`Motion.swift`, `ReduceMotionSource.swift`, `RootView.swift`, new `Design/Motion/` files) and 2-B (new `Design/Feel/` files only).
2. Wave 2, alone: 2-C. It edits 221 files, among them nearly every file of every later package; nothing else is open while it runs. One commit.
3. Wave 3: 2-D alone (`Motion.swift` `PressableStyle`, `ButtonSystem.swift`, `PopupSystem.swift`, `Components.swift`, `FinanceKit.swift`, `PhoneKit.swift`, `MoreKit.swift`, `CompanyCloseButton.swift`, `CivicHoldButton.swift`, `HireOnePage.swift`; 2-F and 2-K need `MBButtons` and `MBHoldButton`).
4. Wave 4, in parallel: 2-E and 2-F. No shared file: 2-E owns `Motion.swift` (money parts), `HeldValue.swift`, `MotionFinance.swift`, `GameStore.swift` (chip lines), `RootView.swift` (line 29) and the figure call-site files; 2-F owns `PopupHost.swift`, `CenterSheet.swift`, `PopupEntrance.swift` and the new sheet and confirm files.
5. Wave 5, in parallel: 2-G1, 2-G2, 2-G3, 2-G4 (disjoint file lists). They start after 2-E because `HomeView.swift`, `BankView.swift`, `BankLoanDetail.swift`, `BankLoanApply.swift`, `MarketplaceListing.swift`, `CompanyProperties.swift`, `GroupHome.swift` are in both.
6. Wave 6: 2-H (after all four G packages).
7. Wave 7: 2-I (`RootView.swift` `PhoneShell`, `GameStore.swift`, `NewLook.swift` tab bar, `SegmentPager.swift`, `LedgerSlider.swift`, new files).
8. Wave 8: 2-J (after 2-I: `RootView.swift`, `CompaniesView.swift`, `GroupView.swift`, `StartupsView.swift`, `PhoneHome.swift`, `CustomTabView.swift`, `NewLook.swift` header).
9. Wave 9: 2-K (`RootView.swift` again, `MBButtons.swift`, `ReduceMotionSource.swift`).
10. Wave 10: 2-L (`CompaniesView.swift`, `StartupsView.swift`, `NewLook.swift`, `HomeView.swift` again, the gallery and the film tests), then the single `which=proof` run.

Files touched by more than one package, in order: `RootView.swift` (2-A, 2-C, 2-E, 2-G1, 2-I, 2-J, 2-K); `Motion.swift` (2-A, 2-C, 2-D, 2-E); `GameStore.swift` (2-C, 2-E, 2-I); `NewLook.swift` (2-C, 2-I, 2-J, 2-L); `CompaniesView.swift` (2-C, 2-G3, 2-J, 2-L); `HomeView.swift` (2-C, 2-E, 2-G1, 2-L); `CenterSheet.swift` (2-C, 2-F, 2-H); `Components.swift` (2-C, 2-D, 2-H); `GalleryCatalog.swift` (2-C, 2-L); `MBButtons.swift` (2-D, 2-K). Never two of these at once. One `which=build` per merged package (13 runs), one `which=proof` run at the end, one `which=screens` run after wave 5.

## Surface coverage

| surface | file | package id |
|---|---|---|
| RootView | Features/Root/RootView.swift:6 | 2-A (Reduce Motion and Low Power kills removed), 2-E (money chip overlay removed), 2-J (travel layer), 2-K (ambient cover); launch spinner and hard cuts: stage 3 (3-J) and stage 6 (6.1) |
| PhoneShell + PillTabBar | Features/Root/RootView.swift:64 | 2-I |
| TabPager | Design/TabPager.swift:10 | 2-I (deleted) |
| SidebarShell | Features/Root/RootView.swift:98 | none: the app is built for iPhone only (`TARGETED_DEVICE_FAMILY: "1"`); its haptic is mapped in 2-C; stage 10 deletes it |
| TabContent (locked tab) | Features/Root/RootView.swift:132 | stage 10 (`MBLockedCard`, decision 10.1); the locked tap refuses with `refuse` (2-C) |
| CustomTabView | Features/Root/CustomTabView.swift:15 | 2-J (page under); `Core/CustomTab.swift` deleted in 2-I |
| CompanyRouteDestination | Features/Root/CompanyRouteDestinations.swift:5 | 2-J |
| CompanySwitcherBar | Features/Root/CompanyRouteDestinations.swift:180 | stage 7 (company pages and their switcher; the stock `Menu` goes with the screen rebuild) |
| SegmentPager | Design/SegmentPager.swift:5 | 2-I (select feel on settle; Reduce Motion fade through 2-A); lazy pages stage 3 (3-H) |
| ReturnBar / ReturnLine | Design/NavigationRoutes.swift:67 | 2-L (deleted) |
| CenterSheetFrame | Design/CenterSheet.swift:79 | 2-F (motion, one dim); replaced for tasks by `MBSheet` in 2-F and 2-G; the frame itself goes in stage 5 |
| PopupHeaderRow / PopupCloseButton | Design/CenterSheet.swift:41 | 2-F (close feel from the host; press tier via `PressableStyle` in 2-D) |
| PopupHostLayer / PopupLayer | Design/PopupHost.swift:98 | 2-F (only the visible entry in the tree, mirrored exits, one feel per entry); registration stage 3 (3-K); replaced by `MBEventCenter` in stage 5 |
| GamePopup | Design/GamePopup.swift:4 | 2-F (motion through the host); stages 4 and 5 replace its users |
| ConfirmPopup | Design/ConfirmPopup.swift:4 | 2-F (`MBConfirm`), 2-G (call sites), 2-H (deleted) |
| PopupFooter / HoldToConfirmButton | Design/PopupSystem.swift:198 | 2-D (`MBHoldButton`) |
| ErrorPopup | Features/Root/GamePopups.swift:55 | 2-F (`refuse` when visible, weighted entrance); look and Retry: stage 5 |
| NoticePopup | Features/Root/GamePopups.swift:69 | 2-F (motion); becomes `MBToast` in stage 5 |
| OutcomePopup | Features/Root/GamePopups.swift:153 | 2-F (`outcomeGood` when visible, no bounce); removed by the toast in stage 5 |
| DecisionPopup | Features/Root/GamePopups.swift:179 | 2-F (`cardLand` when visible); stage 4 (decision cards, 4.5) |
| HomeDecisionPopup (hosted) | Core/GameStore+Popups.swift:52 | 2-F; stage 4 (4.5) |
| HomeAlertPopup | Core/GameStore+Popups.swift:65 | 2-F (`alarm` or `cardLand` by tone); stage 5 |
| RedAlertPopup | Features/Root/GamePopups.swift:252 | 2-F (`alarm` when visible instead of `failure` when queued); own title and alarm look: stage 5 (5.5) |
| DecisionChoices / DecisionAnswerButton | Features/Root/DecisionAnswerKit.swift:27 | stage 4 (`MBDecisionCard` chips, 4.5); press tier via 2-D, haptics via 2-C |
| PopupStack | Design/PopupStack.swift:10 | none: it stays inside the car dealer's `mbSheet` (2-G3) until stage 7 rebuilds the dealer |
| PopupOptionButton / LedgerField | Design/PopupKit.swift:23 | 2-D (press tier of `PopupOptionButton`); `LedgerField` becomes `MBField` in stage 10 |
| PopupRow / PopupSection / popupText | Design/PopupStyle.swift:130 | stage 1 (`MBRow` look); each sheet's content moves with its screen's stage |
| PopupIconRing / PopupGlass | Design/PopupSystem.swift:122 | 2-F (`MBConfirmCard` shows the object or an `MBIcon` well instead); the ring goes with `CenterSheetFrame` in stage 5 |
| DocumentView | Design/DocumentViewer.swift:5 | 2-G1 (its container, the Inbox sheet); the view itself: stage 4 (Inbox history) |
| PopupGallery | Design/PopupGallery.swift:3 | stage 0 (moved to `GalleryPopups.swift`); 2-L (new popup and control entries) |
| FaceSheet | Design/FaceSheet.swift:6 | stage 3 (3-E1) |
| GameOverView | Features/Root/GameOverView.swift:7 | 2-E (final worth rolls from 0 over 1.4 s); the power-down moment: stage 5 (5.5) |
| CountedFigure never counts and is clamped | Design/CountedFigure.swift:62 | 2-E |
| No 120 Hz opt-in | native/App/project.yml:48 | stage 0 (0-A) |
| Zoom navigation coded but off | Features/Root/CompanyRouteDestinations.swift:75 | 2-J |
| Tab switches are hard cuts | Design/TabPager.swift:21 | 2-I |
| Next day has almost no motion | Features/Home/NextDayDock.swift:24 | stage 4 (4.1); its two taps get `pressMain` in 2-C |
| Next day fires up to six haptics in one frame | Core/GameStore.swift:477 | 2-B (one per frame), 2-C (`dayTurn`, the rest removed or deferred to visibility) |
| Every popup adds its own haptic on top | Design/CenterSheet.swift:118 | 2-C (removed), 2-F (one feel per visible entry) |
| Haptic vocabulary is five feels under two APIs | Design/Haptics.swift:17 | 2-B, 2-C |
| Wrong haptic weights | Features/Companies/CompanySettings.swift:133 | 2-C |
| Sound is off by default and uses system UI IDs | Design/SoundCues.swift:9 | stage 1 (1.4) |
| Reduce Motion removes every fade, not just movement | Features/Root/RootView.swift:31 | 2-A |
| Low Power Mode removes all game feedback motion | Features/Root/RootView.swift:46 | 2-A |
| Popup exit is always a 0.2 s fade | Design/PopupHost.swift:116 | 2-F |
| Bounciest spring goes to every 'Done' popup | Design/PopupEntrance.swift:42 | 2-F |
| Money chip has only two sources | Design/MotionFinance.swift:133 | 2-E (removed; rolling figure and delta label) |
| Dead or no-op motion helpers | Design/MotionFinance.swift:27 | 2-L (and 2-A for `PulseOnce`, `settleSeconds`) |
| AnimatedClip has no clips | Design/AnimatedArt.swift:47 | stage 9 (9.2 and the legendary loops) |
| Week record confetti is 12 dots | Features/Reports/WeekReportShell.swift:287 | stage 4 (4.3 recap with records in gold); its haptic is `rewardRise` from 2-C |
| No iOS 17/18 motion APIs used | native/App/Ledger | 2-A (`keyframeAnimator`, `phaseAnimator` in `MBAnimations`), 2-E (`numericText`), 2-I (`matchedGeometryEffect`, `symbolEffect`), 2-J (`matchedTransitionSource`, `navigationTransition`), 2-K (`phaseAnimator`, `onScrollVisibilityChange`) |
| Loot opening is the benchmark | Features/Store/LootReveal.swift:133 | stage 9 (9.2); its haptics move onto `MBHaptics` in 2-C (H15) |
| Founding a company has no ceremony | Features/Phone/StartCompanyConfirm.swift:165 | stage 6 (6.3); `sealThud` in 2-C |
| Hiring has no motion | Features/Companies/HireOnePage.swift:585 | stage 7 (7.2) and stage 5 (5.3); `personJoin` in 2-C, hold to sign in 2-D |
| Decision answered has no resolution motion | Core/GameStore.swift:718 | stage 4 (4.5) |
| Cash-tight warning is invisible | Core/GameStore.swift:478 | stage 5 (5.2); `cashLow` in 2-C |
| No level-up moment found | Core/Online/StoreSession.swift:625 | stage 5 (5.4, `.rank` layout) |
| Gold and season claims never fly | Features/Season/SeasonView.swift:204 | stage 9 (9.4); `rewardRise` in 2-C; the gold figure rolls once stage 9 uses `MBRollingFigure` |
| Phone app open is a push plus a splash | Features/Phone/PhoneAppScreen.swift:51 | 2-J |
| Game over does not count the final worth | Features/Root/GameOverView.swift:29 | 2-E |
| Goal card flies off to nowhere | Features/Reports/ReportPrompt.swift:139 | stage 9 (9.4 goals fold into a tally); it is now seen before it leaves (2-F) |

## Risks and how each is contained

- Five live tabs redraw on every store publish until stage 3 moves `GameStore` to per-field observation (decision 3.1). Contained: hidden tabs are opacity 0 with no hit testing, so they cost body evaluation, not rendering; this stage ships to nobody (decision 0.2); the stage proof films the tab switch at x4 and the owner checklist covers scrolling Home; stage 3 3-B lands next.
- The haptic sweep (2-C) is a 221-file commit and can break the build in many places at once. Contained: it changes only the call expression; it runs alone; `swiftc -parse` on every changed file before the push; the two greps of 2-C step 8 prove nothing old is left.
- `numericText` rolls only inside an animation transaction; a figure updated outside one snaps. Contained: `MBRollingFigure` sets `shown` itself inside `withAnimation(MBMotion.roll)` on change, so callers cannot forget; `testF23_RollingFigure` checks mid-roll frames.
- The zoom transition needs its source on screen; a push from a source that scrolled away or a deep link would zoom from nothing. Contained: `MBGrowRegistry` decides once per destination and falls back to the system slide; `testF31_GrowReduced` and a deep-link push in the checklist cover the fallback.
- Coach marks could point at a view in a hidden tab. Contained: `MBTabHost` clears `CoachAnchorKey` for hidden tabs.
- Popups that relied on being mounted early (the goal popup that dismisses itself after 1.85 s, the report's "Goals reached" block that reads the celebration queue) now start later. Contained: their timers now start when they are seen, which is the intended behaviour; `testF25_QueueHidden` films the hand-off.
- Stage 3 3-K's `PopupDraw.signature` switch will not compile against the NEW `.sheet` case. Contained: named in "Depends on" above and in "Needed from DESIGN.md"; 3-K adds `case .sheet(let t, let d, let b): return "sheet|\(t)|\(d)|\(b)"`.
- Sound cues that do not exist yet play nothing. Contained: DESIGN 9.4 makes that the rule; haptics carry the feedback alone until the owner approves each cue.

## Deliberately not done

- RootView "the ledger book opens onto Home; game over closes it": decision 1.1 chose Midnight Brass and 6.1 chose the gold line for launch; 5.5 chose the power-down for game over. No book, no paper.
- PillTabBar "glyph inks itself in": no ink anywhere (decision 2.4); the glide (2-I) and the badge bump with `symbolEffect` are built.
- TabPager "each tab arrives its own way (handset, shop shutter, org lines, desk)": decision 2.2 chose one cross-zoom for every tab.
- SidebarShell "desk blotter": iPhone only.
- TabContent "shuttered shopfront with a hanging sign": decision 10.1 chose frosted locked cards (`MBLockedCard`, stage 10); no new paintings outside the 30 (decision 1.3).
- CompanySwitcherBar "strip of shop signs": stage 7 owns company pages.
- SegmentPager "underline rides the swipe 1:1 and pages turn like ledger leaves": DESIGN 6.1 chose a thumb that glides on settle; no page turns (decision 2.2 option D not chosen).
- CenterSheetFrame "paper dealt with a rotation, wax seal in the top edge": decision 2.1 Weighted (transform and opacity, no rotation), decision 1.1 (no paper or wax).
- PopupHostLayer "stack of paper edges behind the front card": no paper; the one steady dim is built (2-F).
- ConfirmPopup "rubber stamp on the card, amount flies as a coin chip to the cash figure": no flying coins (decision 2.4); the hold lands with `holdLand` and `stamp`, and the amount rolls out of the cash figure where it is shown.
- HoldToConfirmButton "short shake of the card on completion": shake is kept for refusals and invalid input (DESIGN 7.2); completion uses the reward scale and `holdLand`.
- ErrorPopup "returned slip stamped NOT SAVED with Retry": no paper; error look and Retry belong to stage 5 and stage 10.
- NoticePopup "receipt prints down and tears off"; luxury "cloth pulled away": no receipts or paper (decision 2.4); the toast is stage 5; luxury purchase is stage 8.
- OutcomePopup "lines inked into the ledger with a double underline": no ink (decision 2.4); the toast replaces it in stage 5.
- DecisionPopup "portrait leans in, answer signed with a pen stroke": faces on decision cards are stage 4 (4.5); no pen.
- HomeDecisionPopup "Later files the card into the Phone tab": stage 4 (decision cards on Home, 4.5).
- HomeAlertPopup "phone notification banner": stage 5 (toast and card levels, 5.1).
- RedAlertPopup "NOTICE OF SALE bill pasted at an angle": decision 5.5 chose the red and gold alarm; no paper.
- DecisionChoices "picked answer fills with ink and holds 150 ms": stage 4 builds this as the pressed chip of `MBDecisionCard` (fill, no ink).
- LedgerField "ledger numerals, red strike-through on an invalid amount": no ink; `MBField` shakes and turns its edge `MB.loss` (stage 10).
- PopupIconRing "seal pressed into the top edge with an ink spread": no ink; seals belong to moments (`sealLand`, stage 5).
- DocumentView "letter from an envelope, cream paper, signature": no paper (decision 1.1).
- FaceSheet "ID badge and a looks-up micro-move": portraits are `MBPortrait` (stages 5 and 7); no new micro-move is drawn.
- GameOverView "CLOSED stamp and the ledger cover shuts": decision 5.5 power-down.
- Money chip as a restyled delta label: decision 2.4 allowed either; the chip is removed and `MBDeltaLabel` rises from the figure itself.
- Momentary choreographies `momentRise`, `alarmStrike`, `powerDown`, `launchLine` and `MBDayTurn`: built by stages 5, 6 and 4 on this kit.
- The 3 system `.sheet`s (`Features/Stats/AnnualReportView.swift:193`, `Features/Market/MarketExchangeLive.swift:87, 90`), the `confirmationDialog` (`Features/Online/SignInButtons.swift:79`) and the 42 `Menu`s: replaced with `mbSheet` when their screens are rebuilt (stages 4, 8, 6 and 7); this stage moves the ~200 `centerSheet` and `confirmAction` sites only.
- `SegmentPager.tapOnly` removal: stage 3 (3-H) still edits it; stage 10 deletes it.
- Popup queue order (a routine decision outranks a red alert): stage 5 replaces `PopupQueue` with `MBEventCenter` and its queue rules (DESIGN 10.2); changing `PopupPriority` here would break `PopupQueueTests`, which stage 3 3-K requires unchanged.

## Needed from DESIGN.md

1. 6.10 `mbSheet` implementation. DESIGN says a root `MBSheetHost` owned by `MBSheetCenter`, registered through a `PreferenceKey`. Proposal: until stage 5, `mbSheet` registers through the existing `HostedPopupModifier` into `PopupHost` with the NEW `PopupDraw.sheet(title:detent:bleed:)`, and `PopupHostLayer` draws `MBSheet`; in stage 5 `PopupHostLayer` becomes `MBSheetHost` and `PopupHost` becomes `MBSheetCenter`. Reason: a `PreferenceKey` value carrying view content is not `Equatable`, so every update would re-run the root; the existing host already carries the environment, and stage 3 (3-K) fixes its registration once for both.
2. 6.10 additions: parameter `bleed: Bool = false` on both `mbSheet` forms (content that sets its own side margins); modifier `mbSheetTitle(_:)` (a title set from inside the content); the scrim is drawn once by the host for every popup and sheet, not by `MBSheet` (the "one steady dim" across a chain).
3. 7.1 test switches: DESIGN names `-motionSpeed <factor>` and `-reduceMotion 1`. Stage 0 built `-ui-slow <1...20>` and `-ui-reduce-motion YES|NO` with `TestHooks.shared.slow` and `\.ledgerReduceMotion`. Proposal: DESIGN uses the stage 0 names; `MBMotion.speed` is `1 / TestHooks.shared.slow`; `MBMotionContext.reduceMotion` follows `\.ledgerReduceMotion`.
4. 6.4 `MBRollingFigure`: add the bridge initialiser `init(value:format:tint:delta:start:duration:feedback:netWorthBefore:)`, the `enum Start { case previous, zero, value(Double) }`, and the `netWorthBefore` parameter that `feedback` needs to size the money haptic (8.3).
5. 8 `MBHaptics`: add `play(_:duration:)` (only `holdClimb` scales), `stop(_:)`, `money(_:netWorthBefore:duringDayTurn:)`, `MBFeel.name`, `MBFeel.priority` numbers (2-B step 1), and the flush point (a run-loop observer at `beforeWaiting` after SwiftUI's update) that makes "one per run-loop turn" true for a style's release feel and the action's feel together. `boxBurst` takes `MBRarity`.
6. 7.2 transitions: name them `AnyTransition.mbCard`, `.mbReward`, `.mbSheet`, `.mbToast` (the `cardIn`/`cardOut`, reward entrance, `sheetIn`/`sheetOut`, `toastIn`/`toastOut` pairs) and the press as `MBPressEffect`.
7. 7.4 names for the grow pieces: `mbGrowSource(_ route:)`, `mbGrowDestination(_ route:)`, `mbPageUnder(_ tab:)`, `MBGrowRegistry`, `mbTravelSource(id:text:)`, `mbTravelTarget(id:font:)`, environment `\.mbTravelKey`; and the rule that a destination zooms only when its source registered (otherwise the system slide).
8. 7.4 flood colour for apps until stage 8: `PhoneApp.tint`, replaced by the app's `MBAccent` colour in stage 8.
9. 7.8 ambient helpers: `mbBreathe()`, `mbAmbientPulse(scale:opacity:period:)`, `mbLiveDot()`, `mbSheen(cornerRadius:period:)`, `mbTwinkle()`, `mbSealShimmer()`, `mbScrollPausesAmbient()`, `MBSheenTurns`, and `MBAmbient.covered`, `.dayTurning`, `.scrolling`, `.sceneActive`, `dayTurnBegan()`, `dawn()`, `dayTurned()`.
10. 6.1 `MBTabBar` initialiser `init(selection:badges:locked:onSelect:onReselect:)` and `AppTab.mbIcon` cases (`.custom` `.store`, `.group` `.group`, `.company` `.home`, `.projects` `.rocket`, `.phone` `.phone`); `MBTabHost` clears `CoachAnchorKey` for hidden tabs.
11. 6.3 `MBHoldButton` initialiser adds `identifier:` (UI tests use `confirm-go` today), and its accessibility activation confirms directly when it already sits inside a confirm sheet.
12. 15.3: `AppLaunchSplash` is removed in stage 2 (decision 2.2), not with `NavigationRoutes`'s move; `ConfirmPopup.swift` is deleted in stage 2 while `PopupHost.swift`, `PopupQueue.swift`, `CenterSheet.swift` (`CenterSheetFrame`), `GamePopup.swift` stay until stage 5.
