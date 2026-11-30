# Stage 3. Fluidity

## What the player gets (five lines at most)

- Nothing on screen freezes when the day turns: the day is computed in the background while the screen keeps moving.
- A toast, a tab change or a "new" marker no longer redraws every screen; scrolling and pushes stop stuttering on Home, company pages and rosters.
- Pictures and faces arrive without a hitch: each is decoded off the main thread at the size it is drawn, with a brass placeholder that fades into the picture.
- Headers stop blurring live, light apps stop flipping the whole window's colours mid-push, popups appear on the frame they are asked for.
- The game launches without a bare spinner, saves on leaving without stalling, and every one of these is measured in code, on CI and on the owner's phone.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 3.1 How deep to rebuild the way screens observe the game. Chosen: **Per-field watching**. Move `GameStore` from `ObservableObject` with 28 `@Published` to the Observation framework (`@Observable`, read with `@Environment(GameStore.self)`, `@Bindable` where bound) so a view redraws only for values it reads. Do it once, before screens are restyled (about 375 sites). Each screen rebuilt in stages 4 to 9 gets a precomputed, `Equatable` summary struct so `body` never calls the engine. Keep one store; do not split it.
- 3.2 How the day is computed. Chosen: **In the background while the night plays**. `nextDay` runs detached on a copy of the engine (a value type) and the result is swapped in on the main actor; `act()` is blocked while `isAdvancing` so no write is lost; remove the fake 350 ms sleep. Requires a `Sendable` audit (`NeedsMemo` and friends) and the engine tests green on Linux before and after. No change inside the engine's rules.
- 3.3 How art reaches the screen. Chosen: **Right-size while running, and shrink the files**. One image loader: ImageIO thumbnail at the exact pixel size shown, decoded off the main thread, `NSCache` with a cost limit, a brass placeholder while loading; avatar heads flattened once and cached per look. Re-encode the shipped art: remove banding (533 palette PNGs) and baked grey shadows, opaque premises as JPEG or HEIC, target about half of today's 160 MB. Rewrite the deleted art scripts under `native/tools/` first.
- 3.4 How fluidity is measured. Chosen: **Timers in code, CI checks and a live overlay**. `OSSignposter` intervals on day advance, screen open, popup show, image decode and launch (Release builds too); `XCTOSSignpostMetric` and hitch metrics in one CI test to compare run to run; a frame-time and dropped-frame meter in the hidden gallery for the owner's phone.

## Depends on, and what depends on it (stage and package ids)

Depends on:
- Stage 0: `deploymentTarget.iOS: "18.0"` (0.1), `CADisableMinimumFrameDurationOnPhone: YES` in `native/App/project.yml`, a working Swift toolchain on Linux, the 15 `LedgerTests` running in CI, the filmstrip harness (`simctl io recordVideo` cut with ffmpeg, 0.3 a) and the hidden in-game gallery (0.3 c). If `which swift` prints nothing on the Linux machine, stop: package 3-A cannot be proven.
- Stage 1: the art repairs that need an eye (captions burned into the 141 item cells, avatar layer seams, rival logos on cream squares, the trade icon set) are done before 3-G re-encodes the files, so 3-G encodes the repaired pictures.
- Stage 2: `TabPager` keeps tabs alive and animates the switch, `CountedFigure` counts at display rate, the zoom transitions replace `ledger.zoomOn`, and `PopupHostLayer` gets the weighted entrance and exit. 3-K starts from stage 2's version of `native/App/Ledger/Design/PopupHost.swift` and changes only registration, not the layer's motion.

Depended on by:
- Stage 4 (4.1 to 4.5): uses `GameStore.applyDay(_:)`, `DayResult`, `isAdvancing` and the DayCompute timing (3-D); builds every rebuilt Home piece on `ScreenSummary` (3-B); keeps the "night" on screen while `isAdvancing` is true.
- Stage 5: toasts and moments register through the fixed popup registration (3-K).
- Stage 6 (6.1, 6.3, 6.5): replaces `LaunchHold` (3-J) with the gold line; makes career switch, continue and restore async on the cached resources (3-A) and `SaveWriter.flush() async` (3-J).
- Stages 7, 8, 9: every rebuilt screen uses `ScreenSummary` (3-B), `ArtLoaded`/`ArtImage` (3-E1) and the lazy `SegmentPager` (3-H); stage 8 removes the light palettes after 3-I removed the window flip; stage 9's wardrobe uses `AvatarFlat` (3-F).
- Stage 10: the CI consistency guard (10.3) also forbids the patterns this stage removed (listed in 3-E3 and 3-I); the final proof (10.4) runs `PerfMetricsTests` against the baseline from 3-L2.

## Work packages

Rules for every package:
- Code comments say what and why in one or two lines. Never name a stage, a package, a plan, a request or a decision in code or in a commit message body inside code.
- Before every push run `swiftc -parse` on each changed app file (toolchain from stage 0). App builds only on macOS CI: batch pushes, one CI run per package.
- Local commits only; the lead integrates and pushes to the polish branch.
- "Theme" names below (`Theme.page`, `Theme.gold`, `Theme.borderStrong`, `Theme.inkFaint`) exist today in `native/App/Ledger/Design/Theme.swift`. If stage 1 has renamed them, use the stage 1 name that replaced each one (the stage 1 spec lists the mapping).

---

### 3-A. Engine: safe to run a day off the main thread, content parsed once

- Goal: the day can be computed in the background without any chance of corrupting the books, and starting or loading a game stops re-reading 450 KB of content each time.
- Files:
  - Change: `native/Engine/Sources/Simulation/GameEngine.swift`, `native/Engine/Sources/Finance/AccountingLedger.swift`, `native/Engine/Sources/SaveSystem/SaveStore.swift`
  - Create: `native/Engine/Tests/LedgerTests/BackgroundDayTests.swift`
  - Delete: none
- Build:
  1. Baseline first, before any edit: `cd native/Engine && swift test -c release -Xswiftc -enable-testing --skip BalanceProbe 2>&1 | tee /tmp/ledger-engine-before.log` (run in the background, about 30 minutes). Save the list of failing tests: `grep -E "error: -\[" /tmp/ledger-engine-before.log | sort -u > /tmp/ledger-engine-before-failures.txt`. Commit nothing from this step.
  2. Sendable audit. Apply exactly these results (each was checked in the code):
     | Type or global | Where | Result |
     |---|---|---|
     | `GameEngine` | `Simulation/GameEngine.swift:10` | Change `public struct GameEngine {` to `public struct GameEngine: Sendable {`. Every stored property is already `Sendable`: `state: GameState`, `stateStamp: UInt64`, `readMemo: ReadMemo`, `data: GameData`, `context: FinanceContext`, `events: EventLibrary`, `marketing: MarketingTables`, `needsMemo: NeedsMemo`. Use the checked conformance, not `@unchecked`. |
     | `GameEngine.DayOutcome` | `GameEngine.swift:181` | Change to `public struct DayOutcome: Sendable {` (holds `[Message]` and two `Bool`; `Message` is `JSONRecord`, which is `Sendable`). |
     | `NeedsMemo`, `ReadMemo` | `Simulation/NeedsMemo.swift:4,19` | Already `@unchecked Sendable` and every access is under `NSLock`. No change. They are shared by every copy of an engine, so a background day and main-thread reads share them; that is safe (keys include the state stamp) and only costs cache hits. |
     | `AccountingLedger.pending` | `Finance/AccountingLedger.swift:14` | Data race: a preview mutation on a main-thread copy and the background day both write it. Make it per thread (step 3). |
     | `Ledger.observer`, `Ledger.cause` | `Finance/Ledger.swift:19-20` | Set only in `BalanceTraceTests`. The app never sets them. No change; add the one-line comment `// Test hook only: set from one thread while nothing else runs a day.` above line 19. |
     | `StaffRoutine.probe` | `Businesses/StaffRoutine.swift:23` | Test-only (`SimulationSmokeTests.swift:261`). No change. |
     | `PlayerDemand.provider` | `Businesses/PlayerDemand.swift:22` | Set only in `LogisticsTests`. No change. |
     | `TrustedClock.anchor`, `TrustedClock.floor` | `Simulation/TrustedClock.swift:9-10` | Already under `lock`. No change. |
     | `ReadMemo.last` | `NeedsMemo.swift:25` | Under `counter` lock. No change. |
     | `GameEngine.debugToolsEnabled` | `Simulation/Demo.swift:8` | Written only by its initialiser. No change. |
     | `TradeCatalog` | `Businesses/TradeCatalog.swift:4` | Immutable `let`s, `@unchecked Sendable`. No change. |
     | `EquipmentUnits.ForeignItems`, `ServerPriceBook` | `Businesses/EquipmentUnits.swift:14`, `Simulation/GoldPrices.swift:6` | Locked. No change. |
     | `Ambitions.Facts` | `Businesses/Ambitions.swift:45` | Class created and used inside one call. No change. |
     | `SaveStore` | `SaveSystem/SaveStore.swift:5` | Change `public final class SaveStore {` to `public final class SaveStore: @unchecked Sendable {` with the comment `// Immutable after init; FileManager.default is thread-safe for these calls.` (the app already reads it from `Task.detached`). |
     There are no other mutable statics in `native/Engine/Sources` (checked: `grep -rn "static var" | grep "="` lists only the `nonisolated(unsafe)` ones above).
  3. In `AccountingLedger.swift` replace line 14 (`nonisolated(unsafe) static var pending: Annotation?`) with:
     ```swift
     // One pending annotation per thread, so a day computed in the background never meets a preview on the main thread.
     private final class PendingBox { var value: Annotation? }
     private static let pendingKey = "ledger.accounting.pending"
     static var pending: Annotation? {
         get { (Thread.current.threadDictionary[pendingKey] as? PendingBox)?.value }
         set {
             let dict = Thread.current.threadDictionary
             if let box = dict[pendingKey] as? PendingBox { box.value = newValue } else { let box = PendingBox(); box.value = newValue; dict[pendingKey] = box }
         }
     }
     ```
     `note(...)`, `record(...)` and `Ledger.moveRaw` (`Ledger.swift:25`, `AccountingLedger.pending = nil`) keep their code unchanged; they now read and write the calling thread's box. A day runs synchronously inside one detached task, so it stays on one thread from start to end.
  4. In `GameEngine.swift:35-37` cache the parsed content for the whole process:
     ```swift
     // Content is parsed once per process; every game shares the same immutable tables.
     private static let bundledResources: Result<(GameData, EventLibrary, MarketingTables), Error> = Result {
         (try GameData.bundled(), try EventLibrary.bundled(), try MarketingTables.bundled())
     }
     public static func loadResources() throws -> (GameData, EventLibrary, MarketingTables) { try bundledResources.get() }
     ```
     `newGame` (line 42) already calls `loadResources()`, so New game, career switch and restore all use the cache.
  5. Create `BackgroundDayTests.swift` (`final class BackgroundDayTests: XCTestCase`, imports as in `DeterminismSavesDatesTests.swift`, `@testable import Simulation`):
     - `testADayInATaskMatchesADayInPlace()`: build `var a = try GameEngine.newGame(countryCode: "UK", playerName: "Test", seed: 4242)`, fund it with `DeterminismSavesDatesTests.fund(&a)`, start a cafe with `DeterminismSavesDatesTests.start(&a, "cafe")`, set `var b = a`. Run `a.nextDay()` 14 times in place. Run b in `let out = await Task.detached { var c = b; for _ in 0..<14 { _ = c.nextDay() }; return c }.value`. Assert equal: `a.state.companies`, `a.state.cash`, `a.state.week`, `a.state.day`, `a.state.inbox.map(\.id)`, `a.state.loans`. (Top-level `rest` keys can hold wall-clock days, so they are not compared.)
     - `testPreviewsOnAnotherThreadDoNotTouchTheDay()`: same start; copy to `var day = e` and `let preview = e`. Start `Task.detached { var c = day; for _ in 0..<14 { _ = c.nextDay() }; return c }`. While it runs, on the test thread loop 2,000 times: `var p = preview; p.update { s, _, _ in AccountingLedger.note(category: "test", label: "preview"); Ledger.move(&s, .company(firstCompanyID), 1, why: "preview") }`. Then run the same 14 days in place on a third copy and assert the detached result equals it (same fields as above). This fails today (shared `pending`) and passes after step 3.
  6. Run the full suite again: `swift test -c release -Xswiftc -enable-testing --skip BalanceProbe 2>&1 | tee /tmp/ledger-engine-after.log`; failures file as in step 1. The after set must equal the before set, plus nothing; `BackgroundDayTests` must pass. For quick checks while working: `--filter BackgroundDayTests`, `--filter DaySlicesTests`, `--filter DeterminismSavesDatesTests`, `--filter BalanceTraceTests`, `--filter SaveStoreTests`, `--filter SaveRoundTripTests`, `--filter AccountingReadsTests`, `--filter DailyDigestTests`.
- Beats: none (no timed UI).
- Reduce Motion: not applicable.
- Do not: change any rule, number or order of calls inside `nextDay()` or the subsystems; mark `GameEngine` `@unchecked Sendable` (the checked conformance proves the audit); add locks around `pending` instead of making it per thread (a lock does not stop two threads interleaving `note` and `record`); cache anything that tests mutate (the cached tuple is immutable).
- Bugs to fix in passing: `Finance/AccountingLedger.swift:14` shared mutable `pending` (data race once a day runs off main); `GameEngine.swift:35-37` content parsed again on every `newGame`, `switchCareer` and `restoreBackup` (map: `GameStore.swift:312-353`).
- Proof: the two log files and the two failure lists, identical; `BackgroundDayTests` passed lines in `/tmp/ledger-engine-after.log`. Paste only the summary lines and the diff of the failure lists (empty) into the package report. No screenshot.
- Size: M

---

### 3-B. Observation: one store, watched per field

- Goal: a toast, a tab change or a marker no longer redraws every live screen; only views that read the changed value redraw.
- Files:
  - Change: `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Core/GameStore+Admin.swift`, `native/App/Ledger/LedgerApp.swift`, `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/Features/Root/GamePopups.swift`, `native/App/Ledger/Features/Phone/PhoneHome.swift`, and every file that today contains `@EnvironmentObject var store: GameStore`, `@EnvironmentObject private var store: GameStore` or `.environmentObject(store)` (221 files, 375 property sites, 51 `.environmentObject(store)` sites; the list is the output of the grep in step 1).
  - Create: `native/App/Ledger/Core/ScreenSummary.swift`, `native/App/LedgerTests/ObservationTrackingTests.swift`
  - Delete: none
- Build:
  1. This package is one commit. The app does not compile halfway through, so do every step, then parse, then push once. List the files: `cd native/App && grep -rlE "@EnvironmentObject (private )?var store: GameStore|\.environmentObject\((store|s)\)" Ledger > /tmp/obs-files.txt` (expect 221 or 222 lines).
  2. Store, `GameStore.swift`. Before (lines 102-104, 113, 128):
     ```swift
     @MainActor
     final class GameStore: ObservableObject {
         @Published private(set) var engine: GameEngine? {
             didSet { ... }
         }
         private var memoBox: [String: Any] = [:]
         ...
         @Published private(set) var notices: [Toast] = []
     ```
     After:
     ```swift
     import Observation

     @MainActor
     @Observable
     final class GameStore {
         private(set) var engine: GameEngine? {
             didSet { ... }   // body unchanged
         }
         @ObservationIgnored private var memoBox: [String: Any] = [:]
         ...
         private(set) var notices: [Toast] = []
     ```
     - Delete the word `@Published ` on all 28 lines: 104 (`engine`), 128 (`notices`), 129 (`redAlerts`), 135 (`outcomes`), 137 (`decisionPopup`), 138 (`errorText`), 140 (`isAdvancing`), 141 (`reportSheet`), 142 (`celebrationQueue`), 143 (`homeCliffhanger`), 191 (`unlockQueue`), 192 (`dayChip`), 193 (`lastDayChanges`), 194 (`paymentNotice`), 195 (`seenMarks`), 199 (`visitFresh`), 200 (`workerPopup`), 202 (`rewardReveal`), 205 (`homeEvents`), 216 (`dailySheet`), 218 (`tab`), 219 (`previousTab`), 226 (`stacks`), 227 (`rootTokens`), 228 (`appRequest`), 229 (`loadProblem`), 231 (`isLoadingSave`), 879 (`pendingLoanApply`). Keep every `private(set)` and every `didSet`.
     - Add `@ObservationIgnored` in front of these bookkeeping `var`s, which views never read: `memoBox` (113), `outcomeCapture` (136), `pendingSeen` (196), `seenFlushScheduled` (197), `visitBaselines` (198), `rewardQueue` (204), `lastPush` (225), `profitMark` (463), `ratingWaiting` (562), `notificationsWaiting` (568). Leave `let` properties (`writer`, `saves`, `isShowcase`) as they are.
     - Add one tracked property after line 231: `/// Mirrors AdminAccess.isAdmin so the phone grid redraws when the Admin app appears or hides.` then `private(set) var adminShown: Bool = false`. Add `func noteAdmin(_ on: Bool) { if adminShown != on { adminShown = on } }`.
  3. `GameStore+Admin.swift:16-19`: replace `objectWillChange.send()` with `noteAdmin(admin)` (keep `AdminAccess.isAdmin = admin` on the next line). In `PhoneHome.swift`, first line of `private var home: some View` (line 22): add `let _ = store.adminShown` (the grid reads `AdminAccess.isAdmin` through `PhoneApp.gateState`, which Observation cannot see).
  4. Views, mechanical, run from `native/App`:
     ```sh
     xargs sed -i -E 's/@EnvironmentObject var store: GameStore/@Environment(GameStore.self) var store/; s/@EnvironmentObject private var store: GameStore/@Environment(GameStore.self) private var store/; s/\.environmentObject\(store\)/.environment(store)/g' < /tmp/obs-files.txt
     sed -i 's/UnlockPopup(prompt: p).environmentObject(s)/UnlockPopup(prompt: p).environment(s)/' Ledger/Features/Root/GamePopups.swift
     ```
     Before: `@EnvironmentObject var store: GameStore` / `.environmentObject(store)`. After: `@Environment(GameStore.self) var store` / `.environment(store)`. Leave `.environmentObject(estimator)` (`StartCompanyView.swift:30`) and `@EnvironmentObject var estimator` untouched: `StartEstimator` stays an `ObservableObject`.
  5. App root, `LedgerApp.swift`: line 7 `@StateObject private var store = GameStore()` becomes `@State private var store = GameStore()`; line 49 `.environmentObject(store)` became `.environment(store)` in step 4.
  6. The one binding, `RootView.swift:32` `.centerSheet(item: $store.workerPopup, ...)`. Before:
     ```swift
     var body: some View {
         Group {
     ```
     After:
     ```swift
     var body: some View {
         @Bindable var store = store
         Group {
     ```
     Nothing else in the app binds with `$store.` (checked: one hit). Bindings written as `Binding(get: { store.x }, set: { store.x = $0 })` keep working unchanged.
  7. Previews (none exist today; this is the pattern for any added later):
     ```swift
     #Preview { NextDayDock(engine: try! GameEngine.newGame(countryCode: "UK", playerName: "Preview")).environment(GameStore()) }
     ```
     Never `.environmentObject(GameStore())` again.
  8. Tests: `GameStore()` is still built the same way (`NavigationStackTests`, `AccountSwitchTests` need no change). Create `ObservationTrackingTests.swift`:
     ```swift
     import XCTest
     import Observation
     @testable import Ledger

     @MainActor
     final class ObservationTrackingTests: XCTestCase {
         func testAToastDoesNotRedrawATabReader() {
             let store = GameStore()
             var fired = false
             withObservationTracking({ _ = store.tab }, onChange: { fired = true })
             store.tell("Saved", "Your settings are saved.")
             XCTAssertFalse(fired)
         }
         func testATabChangeDoesNotRedrawANoticeReader() {
             let store = GameStore()
             var fired = false
             withObservationTracking({ _ = store.notices }, onChange: { fired = true })
             store.selectTab(.phone)
             XCTAssertFalse(fired)
             store.tell("Saved", "Your settings are saved.")
             XCTAssertTrue(fired)
         }
     }
     ```
  9. Summary pattern for rebuilt screens. Create `Core/ScreenSummary.swift`:
     ```swift
     import Simulation

     /// A screen's values computed once per engine change; children take it instead of the engine, so an unchanged summary skips their body.
     protocol ScreenSummary: Equatable, Sendable {}

     extension GameStore {
         /// The summary under `key`, built from the current engine once per engine value.
         func summary<S: ScreenSummary>(_ key: String, _ build: (GameEngine) -> S) -> S? { memo("summary." + key, build) }
     }
     ```
     How stages 4 to 9 use it (example, not built here):
     ```swift
     struct NetWorthSummary: ScreenSummary { var total: Double; var change: Double; var series: [Double] }
     struct NetWorthCard: View, Equatable { var summary: NetWorthSummary; var body: some View { ... } }   // no engine, no store
     // parent:
     if let s = store.summary("networth", { e in NetWorthSummary(total: e.netWorth.total, change: ..., series: e.netWorthSeries(days: 30)) }) {
         NetWorthCard(summary: s).equatable()
     }
     ```
     Rules: the struct holds only values (numbers, strings, ids, small arrays), never `GameEngine`, `GameState` or `Company`; the child conforms to `Equatable` and is wrapped in `.equatable()`; the child does not read `@Environment(GameStore.self)`; `body` of the child never calls an engine function.
  10. Check before pushing: `grep -rn "EnvironmentObject.*GameStore\|environmentObject(store)\|objectWillChange" Ledger` prints only `PopupHost.swift:37` (its own `ObservableObject`). `swiftc -parse` on every file in `/tmp/obs-files.txt`. Push; read only whether app-build failed, then its `error:` lines.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: leave `memoBox` tracked (memo writes during `body` would invalidate every reader and loop); split the store into several objects (3.1 keeps one store); add `@Published` or `ObservableObject` back to `GameStore`; use `@Bindable` anywhere except where a `$store.` binding is needed; read store values in a view's `init` (Observation tracks only reads inside `body`); assign a tracked property to the value it already has on a hot path (Observation fires on every set, even an equal one; 3-C guards the known ones).
- Bugs to fix in passing: `GameStore+Admin.swift:17` hand-sent `objectWillChange` for a static flag (replaced by `adminShown`).
- Proof: CI app-build green on the push; `ObservationTrackingTests` both pass in the `LedgerTests` CI job; `which=screens` run with `-showcase` shows Home, a company page, Phone, Store and Group identical in layout to the previous `screens` artifact (side by side).
- Size: L

---

### 3-C. Quiet store: write only when something changed

- Goal: tab switches, returns to Home and opening an app no longer wipe every memo, save the game or animate the whole app for nothing.
- Files:
  - Change: `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Core/GameStore+Missions.swift`, `native/App/Ledger/Core/ItemMarks.swift`, `native/App/Ledger/Design/NewMarker.swift`, `native/App/Ledger/Features/Companies/CompaniesView.swift`, `native/App/Ledger/Features/Goals/HomeGoalStrip.swift`, `native/App/Ledger/Features/Home/HomeView.swift`, `native/App/Ledger/Features/Phone/PhoneAppScreen.swift`, `native/App/Ledger/LedgerApp.swift`
  - Create: `native/App/LedgerTests/QuietStoreTests.swift`
  - Delete: none
- Build:
  1. `GameStore.swift`, add NEW `func commit(_ next: GameEngine)` directly above `act` and make `act` use it:
     ```swift
     /// Takes a changed engine: publishes, saves and queues what it unlocked. An engine whose state did not change is ignored.
     func commit(_ next: GameEngine) {
         guard let old = engine, next.state != old.state else { return }
         var e = next
         let taken: [Celebration] = e.takeCelebrations()
         engine = e
         save()
         SeasonModel.shared.observe(e.state)
         StoreSession.shared.receiveLevel(e.playerLevel.level)
         if !taken.isEmpty { celebrationQueue.append(contentsOf: taken) }
         queueNotices()
         queueUnlocks()
     }

     @discardableResult
     func act<T>(_ body: (inout GameEngine) -> T) -> T? {
         guard var e = engine else { return nil }
         let r = body(&e)
         commit(e)
         return r
     }
     ```
     `GameState` is `Equatable`; arrays and dictionaries compare their storage identity first, so an untouched state compares in microseconds and a changed one walks only the changed branches.
  2. `GameStore+Missions.swift:9-16` (`syncMissions`): keep the probe, then replace `_ = act { (x: inout GameEngine) -> Bool in x.syncMissions(); return true }` with `commit(probe)`. The missions now run once, not twice.
  3. Guard repeated equal writes on the tab path in `GameStore.swift`: line 847 and line 854 `appRequest = nil` become `if appRequest != nil { appRequest = nil }`; line 853 stays as is (it already writes only when deep or another tab).
  4. `openApp` (`GameStore.swift:857-862`): push first, record the visit after the push has landed:
     ```swift
     func openApp(_ app: PhoneApp, request: AppRequest? = nil) {
         appRequest = request
         if app == .store { selectTab(.custom); noteVisit(app.rawValue); return }
         push(.app(app))
         // Recorded after the push animation so the engine write does not land in its frames.
         Task { @MainActor [weak self] in try? await Task.sleep(for: .milliseconds(450)); self?.noteVisit(app.rawValue) }
     }
     ```
  5. Delete the unused deprecated `open(_:on:)` (`GameStore.swift:827-828`, 0 callers) and the stray attribute line 833 (`@available(*, deprecated, message: "Links never change tab: use openApp(_:) or push(_:)")`), which today sits on `clearStack`.
  6. `ItemMarks.swift:105`: `Motion.animate(Motion.quickAnimation) { seenMarks = s }` becomes `seenMarks = s`.
  7. `NewMarker.swift`, both `NewMarker.body` (lines 89-101) and `NewGroupMarker.body` (lines 115-130): add `@State private var fading = false`; apply `.opacity(fading ? 0 : 1)` to `NewMarkerShape(...)`; in the `.task`, after the 1.2 s sleep and the cancellation check: `withAnimation(Motion.quickAnimation) { fading = true }`, then `try? await Task.sleep(for: .milliseconds(220))`, then call `store.markItemSeen(app, id)` (group: the loop over `live`) without any animation wrapper, then `budget?.release(key)`. The fade is local to the marker; the store write is plain.
  8. `CompaniesView.swift:51`: replace `.onAppear { store.refreshPending(); store.endVisits(); store.syncAdminLevels() }` with `.onAppear { store.endVisits() }` (`endVisits` writes only when it has something to clear). `refreshPending` is no longer needed on appearance because `commit` (step 1) and the day result take celebrations and queue notices and unlocks; `syncAdminLevels` already runs through `StoreSession.adminHandler` on every server answer.
  9. `GameStore.swift`, `loadInitialSave` (after `syncPlayerCompanies()` on line 325): add `refreshPending(); syncAdminLevels(); syncMissions()`. In `newGame` after `save()` (line 411) and in `switchCareer` after `save()` (line 376) and `restoreBackup` after `save()` (line 436): add `refreshPending()`.
  10. `CompaniesView.swift:21-24`: memoize the sorted rows per sort so `body` stops re-sorting: replace the `healths` memo and `let rows = healths.sorted(by: order)` with
      `let rows: [(co: Company, h: CompanyHealth)] = store.memo("homeRows." + sort.rawValue) { (g: GameEngine) in g.state.companies.filter { $0.status.isLive }.map { (co: $0, h: g.companyHealth($0)) }.sorted(by: order) } ?? []`
      (`order` reads only `sort`, captured at call time).
  11. `HomeGoalStrip.swift:21-22`: delete `.onAppear { store.syncMissions() }` and `.onChange(of: tick) { _, _ in store.syncMissions() }` and the now unused `let tick` (line 12). The day itself runs `syncMissions()` inside `GameEngine.nextDay()`; calendar rollovers are covered by step 12.
  12. `LedgerApp.swift:70`, in the `phase == .active` branch, add `store.syncMissions()` after `store.syncPlayerCompanies()`.
  13. `HomeView.swift:45-48`: the streak check runs once per calendar day, not on every rebuild:
      `.task { guard !streak.openedToday else { return }; let reward: LoginReward? = await streak.openToday(); if let reward { store.tell("Daily streak", reward.text, tone: "good") } }`
  14. `PhoneAppScreen.swift:58`: `.onAppear { store.markSeen(app) }` becomes `.task { try? await Task.sleep(for: .milliseconds(450)); store.markSeen(app) }` (the visit baseline and markers are taken after the push lands). Keep line 59.
  15. Create `QuietStoreTests.swift` (`@MainActor final class QuietStoreTests: XCTestCase`): `store.newGame(name: "Quiet", countryCode: "UK")`; `withObservationTracking({ _ = store.engine }, onChange: { fired = true })`; `store.act { _ in }`; assert `fired == false`; `store.act { $0.markSeen() }`; assert `fired == true`. Second test: call `store.syncPlayerCompanies()` twice with an empty directory cache and assert the engine reader did not fire.
- Beats (new-marker fade):
  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | marker visible on an active page | none | none |
  | 1200 | marker opacity 1 to 0 over 220 ms (`Motion.quickAnimation`) | none | none |
  | 1420 | `markItemSeen`; the marker leaves without animation (already transparent) | none | none |
- Reduce Motion: the 220 ms opacity fade stays (it is not movement); `Motion.quickAnimation` is used as is.
- Do not: compare engines with anything but `state` (`stateStamp` changes on every write, even an empty one); keep any `Motion.animate` around a store write; move `endVisits` into `onDisappear` of apps (it clears every app's visit); call `refreshPending` from any `onAppear`.
- Bugs to fix in passing: `GameStore.swift:601-610` act always publishes and saves; `Core/Online/OnlineWiring.swift:35-39` `syncPlayerCompanies` publishes and saves on every launch and foreground (fixed by step 1, file unchanged here); `ItemMarks.swift:105` and `NewMarker.swift:96,124` animated global publish; `GameStore+Missions.swift:9-16` mission sync run twice; `CompaniesView.swift:24` re-sort every body; `CompaniesView.swift:51`, `HomeGoalStrip.swift:21`, `HomeView.swift:45-48` writes on every Home rebuild; `GameStore.swift:858` engine write just before the push; `PhoneAppScreen.swift:58` publish in `onAppear` during the push; `GameStore.swift:827-835` dead deprecated method and stray attribute.
- Proof: `QuietStoreTests` pass in CI; a filmstrip (0.3 a harness, `-showcase -showcase-rich`) of tapping the Phone tab then the Bank icon shows the push sliding in on every frame with no repeated frame longer than 2 frames at 60 fps; `PerfMetricsTests.testOpenApp` (3-L2) ScreenOpen for Bank ≤ 150 ms.
- Size: M

---

### 3-D. The day in the background

- Goal: after Next day the screen never freezes; the ring and everything else keep moving while the day is computed.
- Files:
  - Change: `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Core/MarketPayments.swift`, `native/App/Ledger/Core/Online/OnlineWiring.swift`
  - Create: `native/App/Ledger/Core/DayCompute.swift`
  - Delete: none
- Build:
  1. Requires 3-A (engine `Sendable`, per-thread `pending`) and 3-C (`commit`) and 3-L1 (`Perf`).
  2. `MarketPayments.swift:12`: `func bigPayment(_ e: GameEngine) -> ...` becomes `nonisolated static func bigPayment(_ e: GameEngine) -> (amount: Double, from: String, company: Company)?` (the body uses no store state).
  3. Create `DayCompute.swift`:
     ```swift
     import Foundation
     import GameCore
     import Simulation

     /// The day's profit mark kept between days, so the daily profit compares like with like.
     struct DayProfitMark: Sendable, Equatable { var week: Int; var day: Int; var value: Double }
     struct DayPayment: Sendable, Equatable { var amount: Double; var from: String }

     /// Everything one day produces, computed off the main thread from a copy of the engine.
     struct DayResult: Sendable {
         var engine: GameEngine
         var outcome: GameEngine.DayOutcome
         var celebrations: [Celebration]
         var digest: ReportDigest?
         var daily: DailyDigest
         var turnedTight: Bool
         var nwBefore: Double?
         var cashBefore: Double?
         var debtBefore: Double
         var debtAfter: Double
         var payment: DayPayment?
         var mark: DayProfitMark
     }

     enum DayCompute {
         /// Runs one day on `start` and gathers what the screen shows afterwards. Pure: reads no app state.
         static func run(_ start: GameEngine, today: Int, mark: DayProfitMark?) -> DayResult {
             let span = Perf.begin(.dayCompute)
             defer { Perf.end(.dayCompute, span) }
             var e = start
             let nwBefore: Double? = e.dayHistory.netWorth.last
             let cashBefore: Double? = e.dayHistory.cash.last
             let debtBefore: Double = e.state.loans.reduce(0) { $0 + $1.balance }
             let profitBefore: Double = { if let m = mark, m.week == e.state.week, m.day == e.state.day { return m.value }; return e.groupBooksProfit }()
             let tightBefore: Bool = e.cashIsTight
             let out = e.nextDay()
             e.update { s, _, _ in PlayStreak.record(&s, today: today) }
             let celebrations: [Celebration] = e.takeCelebrations()
             let digest: ReportDigest? = e.pendingReportDigest()
             var daily: DailyDigest = e.dailyDigest(fresh: out.newMessages)
             daily.profit = e.groupBooksProfit - profitBefore
             if let nwBefore, let nwAfter = e.dayHistory.netWorth.last, let cashBefore, let cashAfter = e.dayHistory.cash.last {
                 daily.netWorthChange = nwAfter - nwBefore
                 daily.cashChange = cashAfter - cashBefore
             }
             let payment: DayPayment? = out.gameOver ? nil : GameStore.bigPayment(e).map { DayPayment(amount: $0.amount, from: $0.from) }
             return DayResult(engine: e, outcome: out, celebrations: celebrations, digest: digest, daily: daily,
                              turnedTight: !tightBefore && e.cashIsTight, nwBefore: nwBefore, cashBefore: cashBefore,
                              debtBefore: debtBefore, debtAfter: e.state.loans.reduce(0) { $0 + $1.balance }, payment: payment,
                              mark: DayProfitMark(week: e.state.week, day: e.state.day, value: e.groupBooksProfit))
         }
     }
     ```
     `profitMark` in `GameStore` (line 463) changes type to `DayProfitMark?` (still `@ObservationIgnored`).
  4. `GameStore.swift`, replace `nextDay()` (448-456) and `advanceOneDay()` (465-529) with:
     ```swift
     @ObservationIgnored private var idleWork: [() -> Void] = []
     @ObservationIgnored private var dayTask: UIBackgroundTaskIdentifier = .invalid

     /// Runs `work` now, or right after the day being computed has been applied, so no write lands on an engine about to be replaced.
     func whenIdle(_ work: @escaping () -> Void) {
         if isAdvancing { idleWork.append(work) } else { work() }
     }

     func nextDay() {
         guard !isAdvancing, blockingMessageID == nil, reportSheet == nil, celebrationQueue.isEmpty, unlockQueue.isEmpty, let start = engine else { return }
         isAdvancing = true
         seedUpdateMarks()
         let span = Perf.begin(.dayAdvance)
         let today: Int = GameStore.calendarDay()
         let mark: DayProfitMark? = profitMark
         dayTask = UIApplication.shared.beginBackgroundTask(withName: "ledger.day") { [weak self] in self?.endDayTask() }
         Task { @MainActor [weak self] in
             let result: DayResult = await Task.detached(priority: .userInitiated) { DayCompute.run(start, today: today, mark: mark) }.value
             guard let self else { return }
             self.applyDay(result)
             DispatchQueue.main.async { Perf.end(.dayAdvance, span) }
             self.endDayTask()
         }
     }

     private func endDayTask() {
         guard dayTask != .invalid else { return }
         UIApplication.shared.endBackgroundTask(dayTask)
         dayTask = .invalid
     }
     ```
     Add `import UIKit` at the top of the file.
  5. New `func applyDay(_ r: DayResult)` (internal, so stage 4 can schedule it), in this order, all on the main actor:
     1. `let span = Perf.begin(.dayApply)`; `defer { Perf.end(.dayApply, span) }`.
     2. `if !r.celebrations.isEmpty { Haptics.goalDone(); SoundCues.play(.goal) }`
     3. `if r.turnedTight && !r.outcome.gameOver { Haptics.cashWarning(); SoundCues.play(.warning) }`
     4. `engine = r.engine`; `SeasonModel.shared.observe(r.engine.state)`; `StoreSession.shared.receiveLevel(r.engine.playerLevel.level)`
     5. `Haptics.nextDay()`; `SoundCues.play(r.outcome.completedWeek ? .weekReport : .dayClose)`; `report(r.outcome.newMessages)`
     6. Save: `if UIApplication.shared.applicationState == .background { saveForBackground() } else if r.outcome.completedWeek { save(backup: r.engine.state.week % 4 == 0) } else { save() }` (`saveForBackground` comes from 3-J; until 3-J lands, use `saveNow()` in the background branch).
     7. `if r.outcome.gameOver { Haptics.failure() }`; `celebrationQueue.append(contentsOf: r.celebrations)`; `queueNotices()`; `if r.outcome.completedWeek { queueUnlocks() }`; `reportSheet = r.digest`
     8. The existing online `Task` (lines 493-500) unchanged, with `weekClosed = r.outcome.completedWeek`.
     9. `profitMark = r.mark`; `lastDayChanges = DayChanges(netWorth: r.daily.netWorthChange ?? 0, cash: r.daily.cashChange ?? 0, revenue: r.daily.revenue, debt: r.debtAfter - r.debtBefore)`
     10. Payment notice and home events exactly as lines 510-521, reading `r.payment` and `r.daily.dateLabel`.
     11. `dailySheet = (r.digest == nil && !r.outcome.gameOver) ? r.daily : nil`; `dayChip` exactly as lines 523-528 with `r.nwBefore`, `r.cashBefore`, `r.engine`.
     12. `isAdvancing = false`, then drain: `let work = idleWork; idleWork = []; for w in work { w() }`.
  6. `act` while a day is computing (`GameStore.swift`, the `act` from 3-C): first line becomes
     ```swift
     guard !isAdvancing else { Perf.event(.actRefused); return nil }
     ```
     The closure is not run and nothing is written; the button that called it gets `nil` back, which every caller already treats as "nothing happened". `commit` gets the same guard (`guard !isAdvancing, ...`). Player taps during the day are the only callers expected here; stage 4 dims Home and owns what the player sees during the night.
  7. Writes that must never be dropped go through `whenIdle`:
     - `GameStore.init` (lines 262-272): `moneyPrizeHandler` body becomes `self?.whenIdle { self?.claimBoxMoney(amount, claimID: id) }`; same wrapping for `cashHandler` (`settleAuctionCash`), `holdHandler` (`holdAuctionBids`) and `adminHandler` (`applyAdminLevels`). `moneyPackHandler` (returns `Double?`, a nil makes the Store refund the gold) becomes:
       ```swift
       StoreSession.shared.moneyPackHandler = { [weak self] (pack: String, id: String) -> Double? in
           guard let self else { return nil }
           // During a day the pack is paid when the day lands; the claim id makes the payment happen once.
           if self.isAdvancing { self.whenIdle { _ = self.claimMoneyPack(pack, claimID: id) }; return 0 }
           return self.claimMoneyPack(pack, claimID: id)
       }
       ```
     - `OnlineWiring.swift:35-39` `syncPlayerCompanies`: wrap the body in `whenIdle { [weak self] in ... }` (use `self` for `act`).
     - `noteLeaving` (171-176), `showReturnRecap` (177-190), `markRead` (647-652), `noteVisit` (871-873): wrap each body in `whenIdle { [weak self] in ... }`.
     - `dailyGoal()` (612-621): keep the read; change the write condition to `if e.state.rest["dy59"] != before && !isAdvancing`.
     - `refreshPending()` already returns while `isAdvancing`.
  8. Delete the 350 ms sleep (it was line 452); `NextDayDock`'s 0.35 s ring (`NextDayDock.swift:21-25`) stays until stage 4 replaces it.
- Beats (what this package changes; stage 4 adds the choreography):
  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | tap Next day: `isAdvancing = true`, DayAdvance and DayCompute begin, ring starts (0.35 s linear) | `Haptics.tap()` (existing, `NextDayDock.swift:52`) | none |
  | 0 to compute end | main thread free; ring, scrolling and every animation run at display rate | none | none |
  | compute end (target ≤ 150 ms weekday, ≤ 600 ms week close) | `applyDay`: engine swapped, figures update, popups queue, `isAdvancing = false` | `Haptics.nextDay()` | `SoundCues.dayClose` or `.weekReport` |
- Reduce Motion: unchanged (the ring already jumps to full when Reduce Motion is on, `NextDayDock.swift:24`).
- Do not: touch the engine copy from the main thread while the task runs (the main thread keeps reading the old `engine`, which is a separate value); mutate `GameStore` from inside `DayCompute.run`; capture `self` in the detached closure; call `act` from `applyDay` (it would be refused while `isAdvancing` is still true; set state directly as listed); queue user taps for later (3.2 blocks them); keep `Task.sleep` anywhere in `nextDay`.
- Bugs to fix in passing: `GameStore.swift:448-456` fake 350 ms sleep; `GameStore.swift:465-529` whole day on the main actor; `GameStore.swift:483` new-day haptic lands hundreds of ms after the tap on slow days (now lands when the compute ends, which is earlier).
- Proof: filmstrip (0.3 a harness) recorded at 60 fps of `-showcase -showcase-rich`, tap `next-day`, 2 s: every frame between the tap and the result shows the ring further along than the frame before (no repeated frame in the ring region); `PerfMetricsTests.testDayAdvance` (3-L2) reports DayCompute and DayApply; DayApply ≤ 16 ms on the CI simulator. Engine tests from 3-A still green.
- Size: L

---

### 3-E1. The image loader

- Goal: every picture is decoded off the main thread at the pixel size it is drawn, cached within a memory budget, and fades in over a brass placeholder.
- Files:
  - Create: `native/App/Ledger/Design/ArtLoader.swift`, `native/App/LedgerTests/ArtLoaderTests.swift`
  - Change: `native/App/Ledger/Design/ArtLibrary.swift`, `native/App/Ledger/Design/ItemArt.swift`, `native/App/Ledger/Design/ThumbnailView.swift`, `native/App/Ledger/Design/FaceSheet.swift`, `native/App/Ledger/Design/AnimatedArt.swift`, `native/App/Ledger/Features/Inbox/InboxMailRow.swift`
  - Delete: none (old functions are deleted in 3-E3)
- Build:
  1. `ArtLoader.swift` holds these NEW types:
     ```swift
     /// Where a picture is read from. Whether it exists is known without decoding it.
     enum ArtSource: Hashable, Sendable {
         case file(URL)            // a file in the app bundle (Content/art or art/cells)
         case catalogue(String)    // an image in Assets.xcassets
         case face(FaceKey)        // one face from a face sheet
     }

     /// File names in the bundled art folder, listed once, so a lookup never touches the disk.
     enum ArtIndex {
         static func url(_ stem: String) -> URL?      // stem = file name without its last extension, e.g. "avatar.face.f1"
         static func has(_ stem: String) -> Bool
         static func clip(_ fileName: String) -> URL?  // full name, e.g. "box.cabinet.open.mp4"
     }
     ```
     `ArtIndex` lists `Bundle.main.resourcePath + "/Content/art"` once with `FileManager.default.contentsOfDirectory(atPath:)` inside a `static let` (thread-safe lazy init). Image extensions in preference order: `webp`, `png`, `jpg`, `jpeg`. Other names go to the clip set.
     ```swift
     /// Remembers which asset catalogue names exist, so existence checks do not repeat UIImage(named:).
     enum ArtCatalogue { static func has(_ name: String) -> Bool }   // NSLock + [String: Bool]

     enum ArtPhase { case loading, image(Image), missing
         var image: Image? { if case .image(let i) = self { return i }; return nil } }

     /// Decodes pictures off the main thread at the size they are shown and keeps them within a memory budget.
     final class ArtLoader: @unchecked Sendable {
         static let shared = ArtLoader()
         static let fade: Animation = .easeOut(duration: 0.18)
         func cached(_ source: ArtSource, pixels: Int) -> UIImage?
         func image(_ source: ArtSource, pixels: Int, scale: CGFloat) async -> UIImage?
         static func bucket(points: CGSize, scale: CGFloat) -> Int   // max(w,h) * scale, rounded up to a multiple of 32, at least 32
         static func decode(_ url: URL, maxPixel: Int) -> CGImage?
     }
     ```
     - Cache: `NSCache<NSString, UIImage>` with `totalCostLimit = 64 * 1024 * 1024`, `countLimit = 800`; cost = `width * height * 4` of the decoded `CGImage`; key = `"\(source)|\(pixels)"`.
     - Decode (`decode(_:maxPixel:)`, static, no state): `CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)`, then `CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel] as CFDictionary)`. ImageIO never upscales here, so a request larger than the file returns the file's size.
     - Catalogue: `UIImage(named: name)?.preparingThumbnail(of: CGSize(width: pixels, height: pixels))` (aspect kept by computing the fitted size from the image's `size` first).
     - Face: `FaceSheet.crop(key, maxPixel:)` (step 5).
     - Work runs on a private `OperationQueue` with `maxConcurrentOperationCount = 4` and `qualityOfService = .userInitiated`, bridged with `withCheckedContinuation`. Identical requests in flight share one `Task` (dictionary under an `NSLock`, removed on completion). Each decode is wrapped in `Perf.begin(.imageDecode)` / `Perf.end`.
     - On `UIApplication.didReceiveMemoryWarningNotification`: `cache.removeAllObjects()` and `FaceSheet.releaseSheets()`.
     ```swift
     /// Shows a picture from `source` at `size` points: the picture if cached, a placeholder while it decodes, `.missing` when there is none.
     struct ArtLoaded<Content: View>: View {
         var source: ArtSource?
         var size: CGSize
         @ViewBuilder var content: (ArtPhase) -> Content
         @Environment(\.displayScale) private var scale
         @State private var loaded: UIImage?
         @State private var failed = false
         var body: some View   // phase: source == nil || failed -> .missing; loaded ?? ArtLoader.shared.cached(...) -> .image; else .loading.
                               // .task(id: "\(String(describing: source))|\(pixels)") { load; withAnimation(ArtLoader.fade) { loaded = img; failed = img == nil } }
     }

     /// The common case: a picture that fills a frame, a brass placeholder while loading, and a fallback when there is none.
     struct ArtImage<Fallback: View>: View {
         var source: ArtSource?
         var size: CGSize
         var contentMode: ContentMode = .fill
         var shape: ArtPlaceholder.Shape = .rounded(0.22)
         @ViewBuilder var fallback: () -> Fallback
     }

     /// A soft brass fill with a hairline edge, shown while a picture decodes.
     struct ArtPlaceholder: View {
         enum Shape: Equatable { case round; case rounded(CGFloat) }   // rounded: corner = factor * height
         var shape: Shape = .rounded(0.22)
         // fill: LinearGradient(colors: [Theme.gold.opacity(0.14), Theme.gold.opacity(0.05)], startPoint: .top, endPoint: .bottom)
         // edge: strokeBorder(Theme.gold.opacity(0.22), lineWidth: 1)
     }
     ```
     The cache check inside `body` is one `NSCache` lookup, so a cached picture shows on the first frame with no placeholder and no fade.
  2. `ArtLibrary.swift`: add NEW source resolvers next to each image function, using `ArtIndex`, `ArtCatalogue` and the manifests (no decoding):
     - `static func cellSource(_ sheet: Sheet, _ cell: String) -> ArtSource?`: `ArtIndex.url(sheet.rawValue + "." + cell)` first, else the manifest `file` under `cellsRoot` as `.file(URL(fileURLWithPath:))`.
     - `static func premisesSource(_ key: String) -> ArtSource?`: same pool rule as `premisesImage` (base from `cellSource(.premises, base)`, extras `premises.<base>.<v>` while `ArtIndex.has`), pick `n % pool.count`.
     - `static func luxurySource(itemID: String) -> ArtSource?`, `static func logoSource(_ key: String) -> ArtSource?` (own `logo.<key>` first, then `logoKey(for:)` cell), `static func trophySource(_ key: String) -> ArtSource?`.
     - Mark `image(_:_:)`, `premisesImage(_:)`, `luxuryImage(itemID:)` with `@available(*, deprecated, message: "Decodes on the main thread: use the source and ArtLoaded")`.
  3. `ItemArt.swift`:
     - NEW `static func catalogueSource(_ category: ArtCategory, _ id: String) -> ArtSource?` in the `ArtLibrary` extension: `ArtCatalogue.has(catalogueName(category, id))` gives `.catalogue(name)`, else `ArtIndex.url(category.rawValue + "." + id)`, else for `.gold` the `rewardTierStem(id)` file.
     - NEW `ArtAsset.source(_ name: String) -> ArtSource?`: catalogue first, then `ArtIndex.url(name)` (same order as `uiImage`). `ArtAsset.exists(_:)` becomes `source(name) != nil`.
     - Deprecate `catalogueImage`, `droppedImage`, `ArtAsset.uiImage` (same message).
     - `ItemArt`: `hasArt` uses `suppliedSource != nil` (NEW `private var suppliedSource: ArtSource? { ArtLibrary.catalogueSource(category, id) }`); `resolved` uses `suppliedSource != nil` instead of `supplied != nil`. `body`: `ArtLoaded(source: suppliedSource, size: CGSize(width: emblemWidth, height: size)) { phase in ... }` where `emblemWidth = wide ? (size * 1.6).rounded() : size` (matches `EmblemView.width`). `.image(let img)` and `.missing` draw `EmblemView(spec:frame:size:wide:picture: phase.image)`; `.loading` draws `ArtPlaceholder(shape: spec.shape == .round ? .round : .rounded(0.22)).frame(width: emblemWidth, height: size)`. Keep the `AnimatedClip` overlay.
     - `SlotImage`: `ArtImage(source: ArtAsset.source(asset), size: CGSize(width: size, height: size), shape: .rounded(0.22)) { existing fallback ZStack }`.
  4. `ThumbnailView.swift`: replace `facePicture` and `picture` (lines 73-113) with `private var source: ArtSource?` (`.person`: `FaceKey(face).map { .face($0) }`; `.luxury`: `ArtLibrary.luxurySource(itemID: key)`; `.premisesPhoto`: `key.hasPrefix("items:") ? ArtLibrary.cellSource(.items, String(key.dropFirst(6))) : ArtLibrary.premisesSource(key)`; `.logo`: `ArtLibrary.logoSource(key)`; `.trophy`: `ArtLibrary.trophySource(key)`; others nil). `slot` becomes `ArtLoaded(source: source, size: CGSize(width: slotWidth, height: size)) { phase in switch phase { case .image(let img): pictureView(img); case .loading: ArtPlaceholder(shape: shape == .round || kind == .person ? .round : .rounded(0.22)).frame(width: slotWidth, height: size); case .missing: placeholder } }`. `pictureView` takes `Image` (a face is round, everything else follows `shape`, as today).
  5. `FaceSheet.swift`:
     - NEW `static func has(_ key: FaceKey?) -> Bool`: key non-nil, `0 <= cell < sheet.cellCount`, and the sheet file exists (`Bundle.main.url(forResource:withExtension:)` result cached per sheet).
     - NEW `static func crop(_ key: FaceKey, maxPixel: Int) -> CGImage?` (called off main only): load the sheet with `kCGImageSourceShouldCacheImmediately: true` (decoded once, fully), crop with `cropRect`, then draw the crop into a new `CGContext` of side `min(maxPixel, crop.width)` (8-bit premultiplied RGBA, `interpolationQuality = .high`) and return `makeImage()`, which owns its own small bitmap. Decoded sheets live in `sheets` for 5 s after the last crop request: each request cancels and reschedules a `DispatchWorkItem` that empties `sheets` after 5 s. NEW `static func releaseSheets()` empties `sheets` now. Delete the unbounded `images` dictionary.
     - Deprecate `image(_:)` (both overloads).
  6. `InboxMailRow.swift:134`: `if FaceSheet.image(face) != nil {` becomes `if FaceSheet.has(FaceKey(face)) {`.
  7. `AnimatedArt.swift:18-22` `animationURL`: return `ArtIndex.clip(artStem(category, id) + ".anim.mp4")` (no `fileExists` per body). `openingClip` (lines 25-40): replace each `FileManager.default.fileExists(atPath: path)` with `ArtIndex.clip("box." + name + ".open.mp4")` and build the `URL` from it.
  8. `ArtLoaderTests.swift`: (a) `ArtIndex.url` finds a known stem (`"trade.cafe"` or the first stem listed) and returns nil for `"no.such.picture"`; (b) `ArtLoader.decode(url, maxPixel: 96)` returns an image whose larger side is ≤ 96; (c) `ArtLoader.bucket(points: CGSize(width: 44, height: 44), scale: 3) == 160`; (d) after loading the same source twice, the second `cached(...)` is non-nil.
- Beats (one picture):
  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | view appears, not cached: `ArtPlaceholder` | none | none |
  | decode end (target ≤ 4 ms for a 44 pt thumbnail) | picture inserted, opacity 0 to 1 over 180 ms (`ArtLoader.fade`) | none | none |
  | cached | picture on the first frame, no placeholder, no fade | none | none |
- Reduce Motion: the 180 ms opacity fade stays (a cross-fade is the Reduce Motion language).
- Do not: decode in `body` or in `init`; call `UIImage(contentsOfFile:)`, `UIImage(named:)` for display, or `preparingForDisplay()` in any new code; use the raw `CGImage` from a cropped sheet (it keeps the 15 MB parent alive); key the cache by points (two sizes share one bitmap only through the 32 px bucket); show the fallback glyph while loading (fallback is for `.missing` only); start more than 4 decodes at once.
- Bugs to fix in passing: `ArtLibrary.swift:40-49` full-size decode on main with an unbounded `NSCache`; `ItemArt.swift:40-54` two stats per miss and full-size decode; `ItemArt.swift:145-148` `UIImage(named:)` on every call; `FaceSheet.swift:40-60` lazy whole-sheet decode on main and unbounded crop dictionary; `AnimatedArt.swift:18-22` `fileExists` on every body of a large `ItemArt`.
- Proof: `ArtLoaderTests` pass; filmstrip (0.3 a) with `-showcase -showcase-rich` scrolling a company's Team tab: frames show brass placeholders turning into faces with no blank frames and no repeated frames; `PerfMetricsTests.testRosterScroll` (3-L2) ImageDecode average ≤ 4 ms.
- Size: L

---

### 3-E2. Every other picture through the loader

- Goal: Store, phone apps, luxury, used cars, badges and backdrops stop decoding on the main thread too.
- Files:
  - Change: `native/App/Ledger/Design/ScreenBackdrop.swift`, `native/App/Ledger/Design/ProfileBadges.swift`, `native/App/Ledger/Design/RewardThumb.swift`, `native/App/Ledger/Design/PopupSystem.swift`, `native/App/Ledger/Features/Store/CabinetView.swift`, `native/App/Ledger/Features/Store/StoreFeatured.swift`, `native/App/Ledger/Features/Store/StoreFx.swift`, `native/App/Ledger/Features/Store/ProPlans.swift`, `native/App/Ledger/Features/Store/StoreShowcase.swift`, `native/App/Ledger/Features/Store/StoreLook.swift`, `native/App/Ledger/Features/Phone/AtlasApp.swift`, `native/App/Ledger/Features/Phone/ShopKit.swift`, `native/App/Ledger/Features/Phone/LuxuryView.swift`, `native/App/Ledger/Features/Companies/UsedCarYardView.swift`, `native/App/Ledger/Features/Start/StartView.swift`
  - Create: none
  - Delete: none
- Build:
  1. Requires 3-E1. The rule for every site: `if let ui = SYNC(x) { PICTURE(Image(uiImage: ui)) } else { FALLBACK }` becomes `ArtLoaded(source: SOURCE(x), size: S) { phase in switch phase { case .image(let img): PICTURE(img); case .loading: ArtPlaceholder(shape: P).frame(width: S.width, height: S.height); case .missing: FALLBACK } }`. S is the size in the site's `.frame(width:height:)` on the picture; where the picture has no fixed frame (it fills a container), S = `CGSize(width: 430, height: 430)`. P is `.round` where the picture is clipped to a `Circle`, otherwise `.rounded(0.22)`. An existence check `SYNC(x) != nil` becomes `SOURCE(x) != nil`.
  2. Helpers that return `Image?` get a source twin and lose the decode:
     - `StoreArt` (`StoreFeatured.swift:62-69`): replace `static func image(_ name: String) -> Image?` with `static func source(_ name: String) -> ArtSource? { ArtAsset.source(name) }`.
     - `RewardPicture` (`RewardThumb.swift:252-263`): replace `catalogue(_:_:)` with `catalogueSource(_ c: ArtCategory, _ id: String) -> ArtSource? { ArtLibrary.catalogueSource(c, id) }` and `file(_:)` with `fileSource(_ name: String) -> ArtSource? { ArtAsset.source(name) }`.
  3. Sites (file:line today, S, P):
     | Site | Source | S | P |
     |---|---|---|---|
     | `ScreenBackdrop.swift:68` | `ArtLibrary.catalogueSource(.backdrop, reward.id)` | `CGSize(width: w, height: h)` (the function's arguments) | `.rounded(0)`; `.loading` and `.missing` draw `Color.clear` |
     | `ProfileBadges.swift:43` | `ArtIndex.url(badge.rawValue).map { .file($0) }` | `CGSize(width: size, height: size)` | `.rounded(0.22)`; missing draws `symbol` |
     | `RewardThumb.swift:204` | `RewardPicture.catalogueSource(ItemArt.category(of: r), r.id)` | size × size | `.rounded(0.22)` |
     | `RewardThumb.swift:222, 224, 226, 228` | `RewardPicture.fileSource(...)` same names; line 226 keeps its `??` order as `fileSource("reward.xp...") ?? fileSource("icon.xpstar")` | size × size | `.rounded(0.22)` |
     | `RewardThumb.swift:233` | `RewardPicture.catalogueSource(.artifact, def.id)` | size × size | `.rounded(0.22)` |
     | `PopupSystem.swift:131` | `StoreArt.source(String(systemName.dropFirst(4)))` | the icon slot size of that view | `.rounded(0.22)` |
     | `CabinetView.swift:253, 278` | `ArtLibrary.catalogueSource(.backdrop, reward.id)` | 430 × 430 | `.rounded(0)` |
     | `StoreFx.swift:95` | `pack.flatMap { StoreArt.source($0.art) }` | 44 × 44 | `.rounded(0.22)` |
     | `StoreFx.swift:130` | `StoreArt.source(BoxPicture.name(kind))` | `size * 1.1` square | `.rounded(0.22)` |
     | `ProPlans.swift:109, 135` | `StoreArt.source(art(p))`; the `picture: Image?` passed into `StoreTile` becomes `pictureSource: ArtSource?` and `StoreTile` (same file or `StoreLook.swift`) draws it with `ArtLoaded` at the tile's height | tile width × height | `.rounded(0.22)` |
     | `StoreShowcase.swift:105` | `StoreArt.source(pack.art)` | `wide ? 150 : 96` square | `.rounded(0.22)` |
     | `StoreLook.swift:285-286` | `let source: ArtSource? = StoreArt.source(art) ?? StoreArt.source(item)`, keep which one was found in a `let isPiece = StoreArt.source(art) == nil` for the existing layout switch | 430 × 430 | `.rounded(0.22)` |
     | `StoreLook.swift:349` | `StoreArt.source(name)` | size × size | `.rounded(0.22)` |
     | `StoreLook.swift:384` | `StoreArt.source(name)` | 430 × 215 (aspect 2) | `.rounded(0.22)` |
     | `StoreFeatured.swift:240` | `StoreArt.source(b.offerArt)`; the `scene: Image?` passed down becomes a source the same way as `ProPlans` | 430 × 430 | `.rounded(0.22)` |
     | `AtlasApp.swift:158` | `ArtLibrary.cellSource(.items, key)` | size × size | `.rounded(0.22)` |
     | `ShopKit.swift:261-264` | `ArtLibrary.cellSource(.items, item) ?? ArtAsset.source(name)` | 430 × 430 | `.rounded(0.22)` |
     | `LuxuryView.swift:116` | `ArtLibrary.luxurySource(itemID: itemID)` | 430 × 430 | `.rounded(0.22)` |
     | `UsedCarYardView.swift:33-38` | `ArtAsset.source(name)` | size × size | `square ? .rounded(0.22) : .round` |
     | `StartView.swift:175` | `pages.allSatisfy { ArtAsset.exists($0.art) }` (already index-based after 3-E1, no edit beyond confirming) | — | — |
     | `StartView.swift:206` | `ArtAsset.source(name)` | 430 × 430 | `.rounded(0)` |
  4. After the edits: `grep -rn "ArtLibrary.image(\|droppedImage(\|catalogueImage(\|luxuryImage(\|premisesImage(\|ArtAsset.uiImage(\|StoreArt.image(\|RewardPicture.catalogue(\|RewardPicture.file(" native/App/Ledger` lists only `AvatarView.swift` (3-F), `NewLook.swift:294` (3-I) and the deprecated definitions.
- Beats: as 3-E1 (placeholder, then 180 ms fade).
- Reduce Motion: as 3-E1.
- Do not: change any layout, size, corner or colour while migrating (stages 8 and 9 restyle these screens); drop a fallback branch; pass `Image?` values down a view tree again (pass `ArtSource?`).
- Bugs to fix in passing: none beyond the decode itself (each site above decoded full-size art on the main thread).
- Proof: `which=screens` with `-showcase -showcase-rich -showcase-gold`: Store, Luxury, Atlas, TechPro, used car yard and Customise shots match the previous artifact picture for picture; filmstrip of opening the Store tab shows placeholders for at most 3 frames before pictures.
- Size: M

---

### 3-E3. Remove the main-thread decoders

- Goal: nobody can bring back a main-thread decode by calling an old helper.
- Files:
  - Change: `native/App/Ledger/Design/ArtLibrary.swift`, `native/App/Ledger/Design/ItemArt.swift`, `native/App/Ledger/Design/FaceSheet.swift`
  - Create: none; Delete: none (functions inside the files)
- Build:
  1. Requires 3-E2, 3-F and 3-I merged.
  2. Delete `ArtLibrary.image(_:_:)`, `premisesImage(_:)`, `luxuryImage(itemID:)`, the `Store.cache` `NSCache`, `ArtLibrary.catalogueImage`, `droppedImage`, the `catalogue`, `dropped` and `missing` caches, `ArtAsset.uiImage`, `FaceSheet.image(_:)` (both overloads).
  3. `grep -rn "UIImage(contentsOfFile:\|preparingForDisplay()\|UIImage(named:" native/App/Ledger` must print only `ArtLoader.swift` (catalogue decode) and `Design/Components.swift:206` is `Image("HomeBackdrop")` (SwiftUI asset image, stage 1 replaces it).
  4. Hand to stage 10's CI guard (10.3) this forbidden list: `UIImage(contentsOfFile:`, `preparingForDisplay()`, `.ultraThinMaterial`, `.regularMaterial`, `.thinMaterial`, `@EnvironmentObject var store`, `.environmentObject(store)`, `Motion.animate(` around a store write.
- Beats: none. Reduce Motion: not applicable.
- Do not: keep deprecated shims "for later".
- Bugs to fix in passing: none.
- Proof: CI app-build green; the grep in step 3.
- Size: S

---

### 3-F. Flattened avatars

- Goal: avatar heads in rosters, pickers and inbox rows draw as one cached picture per look, so a staff list scrolls smoothly.
- Files:
  - Create: `native/App/Ledger/Design/AvatarComposer.swift`
  - Change: `native/App/Ledger/Features/Cosmetics/AvatarView.swift`
  - Delete: none
- Build:
  1. Requires 3-E1. Call sites (`RewardThumb.swift:239, 241, 382`, `PlayerCard.swift:142`, `AvatarSetupStep.swift:69`, `AvatarCatalog.swift:191, 196`, `AvatarPickers.swift:94, 144, 188`) keep their code: `HalfBodyAvatar(look:width:)`, `AvatarHead(look:size:backdrop:)` and `AvatarPortrait` keep their signatures.
  2. `AvatarComposer.swift`:
     ```swift
     /// What a look draws, decided on the main thread from names alone; nil when a part has no art and must be drawn as shapes.
     struct AvatarPlan: Hashable, Sendable {
         var outfitBack: URL?        // avatar.body.<outfit>.back, only when the outfit is fitted
         var hairBack: URL?          // avatar.hair.<hair>.back
         var base: URL?              // avatar.base.<tone>.<f|m>, only when fitted and a face picture exists
         var face: URL               // avatar.face.<id>
         var faceFades: Bool         // true when base != nil: the face melts out between rows 350/563 and 374/563
         var body: URL               // avatar.body.<outfit>
         var hairFront: URL          // avatar.hair.<hair>
         var tint: Color.Resolved    // AvatarParts.hairColour(look.hairColour), resolved in the view's environment
         static func make(_ look: AvatarLook, in env: EnvironmentValues) -> AvatarPlan?
     }

     /// Draws a plan into one bitmap off the main thread and caches it per plan and pixel size.
     enum AvatarComposer {
         static func body(_ plan: AvatarPlan, pixelWidth: Int) -> CGImage?
         static func head(_ plan: AvatarPlan, pointSize: CGFloat, scale: CGFloat, backdrop: Color.Resolved) -> CGImage?
     }
     ```
     - `AvatarPlan.make` mirrors `HalfBodyAvatar.body` (`AvatarView.swift:66-108`) with `ArtIndex.url` (avatar layers live in `Content/art`; if `ArtCatalogue.has(name)` is true for a layer, return nil so the layered view keeps handling catalogue layers). Return nil (cannot flatten) when the face picture, the outfit body picture or the front hair file is missing; those looks keep the drawn shapes.
     - `body`: canvas `W = pixelWidth`, `H = Int((CGFloat(W) * AvatarArt.aspect).rounded())`, 8-bit premultiplied RGBA. Layers decode with `ArtLoader.decode(url, maxPixel: H)`, drawn in order into `CGRect(0, 0, W, H)`: outfit back; hair back if inked (tinted); base; face (when `faceFades`, clipped with `ctx.clip(to:mask:)` by a 1 × H grey mask: white from the top to row `H * 350/563`, linear to black at row `H * 374/563`, black below; save and restore the state around it); body; hair front if inked (tinted). Inked = the existing 2% test (`AvatarArt.hasInk`, moved here, run on the decoded layer, cached in an `NSCache` by URL).
     - Tint (same result as SwiftUI `colorMultiply`): draw the layer into its own W × H context, set `.multiply` blend, fill the whole rect with the tint, set `.destinationIn`, draw the layer again (restores its alpha), then draw that bitmap into the canvas with normal blending.
     - `head`: `s = pointSize * scale`; body at `pixelWidth = Int((1.6 * s).rounded())`; output `P = Int(s.rounded())` square: fill a circle with `backdrop`, clip to the circle, draw the body so the window `(x: 0.3 s, y: 0.22 s, width: s, height: s)` measured from the body's top-left lands on the output (this is exactly `AvatarHead`'s `.offset(y: -size * 0.22)` inside a centred `size` frame of a `1.6 * size` wide body).
     - Results go into `ArtLoader.shared`'s cache (NEW internal `ArtLoader.store(_ image: UIImage, key: String)` and `cached(key:)`) under `"avatar.body|\(plan.hashValue)|\(W)"` and `"avatar.head|\(plan.hashValue)|\(P)|\(backdrop)"`; work runs on the loader's queue; each render is wrapped in `Perf.begin(.avatarFlatten)` / `Perf.end`.
  3. `AvatarView.swift`:
     - Rename today's `HalfBodyAvatar` struct to `LayeredHalfBodyAvatar` (body unchanged) and move `AvatarArt.hasInk` to `AvatarComposer`.
     - NEW `HalfBodyAvatar` (same properties `look`, `width`): `@Environment(\.self) private var env`, `@Environment(\.displayScale) private var scale`; plan = `AvatarPlan.make(look, in: env)`; nil plan draws `LayeredHalfBodyAvatar(look:width:)`; otherwise the cached image or, while composing, `Color.clear`, then the image with `ArtLoader.fade`. Frame `width × width * AvatarArt.aspect`, `.accessibilityHidden(true)`.
     - NEW `AvatarHead.body`: nil plan draws today's layered code (now with `LayeredHalfBodyAvatar`); otherwise cached head image `resizable().frame(width: size, height: size)`, or while composing `Circle().fill(backdrop).frame(width: size, height: size)`, then the image with `ArtLoader.fade`. `backdrop` resolves with `backdrop.resolve(in: env)`.
     - `AvatarArt.image` and `AvatarArt.hair` stay only for `LayeredHalfBodyAvatar` and switch from `ArtAsset.uiImage` to a synchronous `ArtLoader.decode` on the index URL at the needed width is NOT allowed; instead `LayeredHalfBodyAvatar` loads each layer with `ArtLoaded(source: ArtAsset.source(name), size: ...)`. (Only looks with missing art reach this path.)
- Beats:
  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | head not cached: backdrop disc | none | none |
  | compose end (target ≤ 12 ms) | head image fades in over 180 ms | none | none |
- Reduce Motion: the 180 ms fade stays.
- Do not: composite more than one bitmap per head at draw time; draw `HalfBodyAvatar` at 1.6 times the slot for a head again; resolve `Color` off the main thread (resolve in the plan); cache by `AvatarLook` alone (the backdrop and size change the bitmap).
- Bugs to fix in passing: `AvatarView.swift:147-160` up to 6 full layers plus a gradient mask and two `colorMultiply` passes per head per redraw; `ItemArt.swift:145-148` `UIImage(named:)` 6 to 8 times per avatar body.
- Proof: `which=screens` shot of Customise (Store tab, `-showcase`) and of a company Team tab: heads match the previous artifact (crop, eye line at about 42% of the height, backdrop disc); filmstrip of scrolling the hair picker (`AvatarPickers.swift:144`) at 60 fps with no repeated frames; AvatarFlatten average ≤ 12 ms in `PerfMetricsTests.testRosterScroll`.
- Size: M

---

### 3-G. Smaller, cleaner art files

- Goal: gradients stop banding, cut-outs lose their grey smear, and the art in the bundle drops from about 160 MB to 80 MB or less.
- Files:
  - Create: `native/tools/art_pipeline.py`, `native/design/polish/art/before.json`, `native/design/polish/art/after.json`
  - Change: every `.png` in `native/App/Ledger/Resources/Content/art/` (each is replaced by a `.webp` or `.jpg` of the same stem); repository root `.gitignore` (add the line `native/tools/out/`)
  - Delete: the replaced `.png` files
- Build:
  1. Requires 3-E1 merged (the app must already find `.webp` and `.jpg` by stem through `ArtIndex`), and stage 1's art repairs merged.
  2. The script replaces the deleted `native/tools/add_art.py` (git `96d47ba5^`); `make_app_icon.py` belongs to stage 6 (6.1 replaces the icon) and `slice_sheets.py` has nothing left to slice (the sheets were deleted, `MISSING.md:26`). Python 3 with Pillow and numpy only (both present on the Linux machine; no scipy). Run as `python3 -I native/tools/art_pipeline.py <command>`. Commands:
     - `audit --json <path>`: for `Content/art`, `art/cells`, `Assets.xcassets` and the four face sheets: file count and MB per prefix (text before the first dot), PNG mode (P, RGB, RGBA), how many are fully opaque, total MB. Run once before (`native/design/polish/art/before.json`) and once after (`after.json`).
     - `reencode --dry-run | --apply`: for each `*.png` in `Content/art` (sorted; skips `.jpg`, `.mp4`, `gitkeep`):
       1. `src = Image.open(path)`; `rgba = src.convert("RGBA")`; numpy array `a` (H, W, 4) `uint8`.
       2. If `src.mode == "P"`: deband (step 3). Keep the result only if PSNR against the input is ≥ 36 dB; otherwise keep the input pixels.
       3. If the prefix is one of `trade artifact box icon world flair gold reward goldpack moneypack offer collection badge` and the alpha channel is not all 255: remove the baked shadow (step 4).
       4. If every alpha is 255: save RGB JPEG `quality=88, subsampling=0, optimize=True, progressive=False` as `<stem>.jpg`. Otherwise save WebP `quality=90, alpha_quality=100, method=6` as `<stem>.webp`.
       5. Never resize. Delete the `.png` only after the new file is written and re-opens with Pillow at the same size.
       6. Before starting, abort with a list if any stem already has two image files.
       Prints one line per file: name, old KB, new KB, debanded yes/no, shadow pixels removed, PSNR.
     - `sheet --out native/tools/out/`: contact sheets (6 × 10 tiles of 160 px on `#0B0A09`, each tile before on the left half and after on the right half) of every file that was debanded or lost a shadow, for review.
     - `add <category> <id> <image>`: copies a new picture into `Content/art/<category>.<id>` using the same encode rule (4), so new art never lands as an unoptimised PNG.
  3. Deband (P images): float32 RGB; per channel, separable sliding max and min over radius 8 (window 17, edge-padded; implement with `numpy.lib.stride_tricks.sliding_window_view` along one axis, then the other) give the local range; take the largest range over the three channels; separable box mean radius 8 gives `blur`; weight `w = clip((14 - range) / 6, 0, 1)`; `out = c * (1 - w) + blur * w`; add triangular dither `(rand() + rand() - 1) * 0.5` from `numpy.random.default_rng(0)`; round and clip to 0..255. Alpha is not changed.
  4. Shadow: `core = alpha >= 235`; `near` = core grown by 2 px (separable max radius 2); `sat = max(rgb) - min(rgb)`; `lum = mean(rgb)`; `cand = (alpha > 0) & (alpha < 235) & ~near & (sat < 20) & (lum >= 40) & (lum <= 210)`; `below_right` = OR over k = 3..28 of `core` shifted down by k rows and right by k columns; `shadow = cand & below_right`. Only if `shadow.sum() >= 0.015 * W * H`: set `alpha[shadow] = 0`. Avatar layers, backdrops, premises, equipment, plates and logos are never touched by this step.
  5. Run `audit` (before), `reencode --dry-run`, `reencode --apply`, `sheet`, `audit` (after). Open five contact sheets with the Read tool and confirm no damaged object edge; any file that looks damaged is restored from git and re-encoded with `--no-shadow <name>` (an option that skips step 4 for listed names).
  6. Commit the re-encoded files in one commit and the script plus both JSON reports in another.
- Beats: none. Reduce Motion: not applicable.
- Do not: resize, crop or recolour any picture; touch `art/cells` (already JPEG), the face sheets, `Assets.xcassets` or the MP4 clips; use HEIC (no encoder on Linux) or lossy alpha; commit `native/tools/out/`; run shadow removal on avatar layers (their edges must line up layer to layer).
- Bugs to fix in passing: 533 palette PNGs with visible banding (for example `artifact.card.p.aurora.png`); baked light-grey drop shadows on cut-outs (bread, abacus, chests, bell, storm cloud); 138 opaque RGB PNGs (premises 512x288) stored as PNG; 480 RGBA PNGs at 280 to 460 KB each.
- Proof: `after.json` total for `Content/art` + `art/cells` + `Assets.xcassets` + face sheets ≤ 80 MB (measured here on samples: RGBA cut-outs 5.6 MB to 0.9 MB as WebP, opaque PNGs 47 MB to 19 MB as JPEG); five contact sheets reviewed; `which=screens` with `-showcase -showcase-rich -showcase-gold` shows every picture that showed before (Home, Customise, Store, Luxury, a company page, Cabinet).
- Size: M

---

### 3-H. Lazy pages and long lists

- Goal: a company page builds the tab you see and its neighbours, not all five, and long pages build rows as they scroll in.
- Files:
  - Change: `native/App/Ledger/Design/SegmentPager.swift`, `native/App/Ledger/Design/ScreenKit.swift`, `native/App/Ledger/Design/PhoneKit.swift`, `native/App/Ledger/Features/Phone/NewsView.swift`, `native/App/Ledger/Features/Companies/CompanyClub.swift`, `native/App/Ledger/Features/Companies/HireWorkersView.swift`, `native/App/Ledger/Features/World/WorldCountries.swift`
  - Create: `native/App/LedgerUITests/LazyPagesTests.swift`
  - Delete: none
- Build:
  1. `SegmentPager.paged` (lines 23-37): iterate `Array(items.enumerated())` with `id: \.element`; `let cur: Int = items.firstIndex(of: selection) ?? 0`; for each page `let near: Bool = abs(pair.offset - cur) <= 1`; the page body is `Group { if near { content(pair.element).accessibilityElement(children: .contain).accessibilityIdentifier("segment-page-\(pair.offset)") } else { Color.clear } }` followed by the existing `.frame`, `.environment(\.markerPageActive, ...)`, `.accessibilityHidden`, `.tag(pair.element)`. Same rule in `tapOnly` (lines 39-61): pages farther than one from `cur` draw `Color.clear`. Keep the paged `TabView`, its animation and the swipe exactly as they are.
  2. `ScrollScreen` (`ScreenKit.swift:8-26`): NEW `var lazy: Bool = false`; inside the `ScrollView`, `if lazy { LazyVStack(alignment: .leading, spacing: spacing) { content() } } else { VStack(alignment: .leading, spacing: spacing) { content() } }`, with the same padding and frames applied to both through a `Group`. `PhonePageScroll` (`PhoneKit.swift:157-164`): NEW `var lazy: Bool = false`, passed through.
  3. Long pages, replace the `VStack` that is the direct child of the `ScrollView` with `LazyVStack` with identical `alignment:` and `spacing:` arguments: `NewsView.swift:25`, `CompanyClub.swift:372`, `HireWorkersView.swift:67`, `WorldCountries.swift:189`; and `WorldCountries.swift:81` gets `ScrollScreen(spacing: Theme.Space.m, top: Theme.Space.s, lazy: true)`.
  4. `LazyPagesTests.swift` (UI test, `-showcase -showcase-rich`): open the first company from `home-companies-box`; on Overview assert `segment-page-0` and `segment-page-1` exist and `segment-page-3` and `segment-page-4` do not; swipe left twice; assert `segment-page-4` now exists and `segment-page-0` does not.
- Beats: none new (the pager keeps `Motion.quick`).
- Reduce Motion: unchanged (`tapOnly` keeps its Reduce Motion branch).
- Do not: replace the paged `TabView` with a custom scroll pager (the swipe feel and the swipe-back interplay in `Motion.swift:69` depend on it); make `ScrollScreen` lazy by default (39 screens with short content and `GeometryReader`s rely on eager layout); change `HireOnePage.swift` (stage 7 replaces the hiring flow).
- Bugs to fix in passing: `SegmentPager.swift:23-37` builds every page; `CompanyDetailView.swift:66-80` five pages of unmemoized engine reads re-run on every publish (file unchanged; fixed by step 1); `ScreenKit.swift:8-26` non-lazy long pages.
- Proof: `LazyPagesTests` pass; `PerfMetricsTests.testCompanyPush` (3-L2) ScreenOpen ≤ 100 ms; filmstrip of swiping Overview to Team to Manage at 60 fps with no repeated frames.
- Size: S

---

### 3-I. No live blur, no window colour flip

- Goal: headers stay sharp and cheap while scrolling, and opening a light app no longer re-renders the whole game mid-push.
- Files:
  - Change: `native/App/Ledger/Design/NewLook.swift`, `native/App/Ledger/Features/Season/SeasonView.swift`, `native/App/Ledger/Features/Phone/OutsideChrome.swift`, `native/App/Ledger/LedgerApp.swift`
  - Create: none
  - Delete: none (types inside `OutsideChrome.swift`)
- Build:
  1. `NewLook.swift:412-415` (the `palette == .game` branch of the `AppScreen` header background): replace the two lines (`Rectangle().fill(.ultraThinMaterial)...` and the 0.6 to 0.35 gradient) with one line: `LinearGradient(colors: [Theme.page, Theme.page.opacity(0.94)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: [.top, .horizontal])`. Delete the comment line 413 ("frosted, so rows...") and write `// Opaque, so rows scrolled under the title are hidden without a live blur.`
  2. `NewLook.swift:292-296` (`painted`): becomes a source, `private var paintedSource: ArtSource? { picture.flatMap { ArtIndex.url($0) }.map { .file($0) } }`, and the caller at line 275 draws `ArtLoaded(source: paintedSource, size: CGSize(width: size, height: size)) { phase in ... }`: `.image` the existing painted branch, `.loading` `ArtPlaceholder(shape: .rounded(Theme.Radius.appIcon / 62))`, `.missing` the existing `glyphTile`. Requires 3-E1.
  3. `SeasonView.swift:123`: `.background(.ultraThinMaterial)` becomes `.background(Theme.page.opacity(0.96))`.
  4. `OutsideChrome.swift`: in `OutsideScreen.body` replace `.preferredColorScheme(palette.isLight ? .light : .dark)` with `.environment(\.colorScheme, palette.isLight ? .light : .dark)` and delete `.modifier(LightStatusBar(on: palette.isLight))`. Delete `struct LightStatusBar` (lines 25-37) and `final class StatusBarScheme` (lines 39 to the end of that class).
  5. `LedgerApp.swift`: delete line 9 (`@ObservedObject private var statusBar = StatusBarScheme.shared`); line 65 becomes `.preferredColorScheme(.dark)`.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: replace the blur with another material (`.thinMaterial`, `.regularMaterial`, `.bar`); set `preferredColorScheme` anywhere below the window root; restyle the header (stage 1 and stage 8 own its look); change the light palettes themselves (stage 8 removes them).
- Bugs to fix in passing: `NewLook.swift:414` live blur on 89 `.appScreen` headers; `SeasonView.swift:123` live blur; `OutsideChrome.swift:16-35` and `LedgerApp.swift:9,65` window colour scheme flipped during pushes into News, Atlas, AirStay, TechPro, Marketplace and Luxury.
- Proof: filmstrip of pushing News from the phone grid (`-showcase`): the phone grid sliding away stays dark in every frame; screenshot of the Bank app scrolled 200 pt shows rows hidden under an opaque header, not blurred.
- Size: S

---

### 3-J. Launch hand-off and save on leaving

- Goal: the game opens on a calm hold that cross-fades into Home instead of a bare spinner and a hard cut, and leaving the app saves without stalling.
- Files:
  - Change: `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Core/SaveWriter.swift`, `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/LedgerApp.swift`
  - Create: `native/App/Ledger/Features/Root/LaunchHold.swift`
  - Delete: none
- Build:
  1. Requires 3-A (cached content), 3-D, 3-I, 3-L1.
  2. `GameStore.loadInitialSave()` (312-326): build the whole engine off main:
     ```swift
     let result: Result<GameEngine, Error> = await Task.detached(priority: .userInitiated) { () -> Result<GameEngine, Error> in
         Result {
             let state: GameState = try saves.load()
             let (data, events, marketing) = try GameEngine.loadResources()
             var e = GameEngine(state: state, data: data, events: events, marketing: marketing)
             if e.state.rest["dayHist"] == nil { e.recordDay() }
             return e
         }
     }.value
     switch result {
     case .success(var e):
         if !isShowcase { ProfileStore.adopt(into: &e) }
         engine = e; loadProblem = nil; resetNavigation()
     case .failure(let error):
         noteLoadFailure(error, saves: saves)
     }
     ```
     then `isLoadingSave = false` and the calls that follow today (plus 3-C step 9). `start(with:)` stays for the synchronous paths (they now use the cached content).
  3. DEBUG-only seed for launch measurements, in `GameStore.init` before `else if let saves, saves.hasSave()` (line 259):
     ```swift
     #if DEBUG
     // A real save to load at launch, for launch timing in UI tests.
     if ProcessInfo.processInfo.arguments.contains("-seedSave"), !isShowcase, let saves, let e = try? GameEngine.showcase(wealthy: true) {
         try? saves.save(e.state, summary: saves.summary(of: e.state, trades: e.data.catalog))
     }
     #endif
     ```
  4. `SaveWriter.swift`, NEW methods (keep `flush()` for the paths that must see the file at once):
     ```swift
     /// Writes anything waiting without blocking the caller; `done` runs on the main thread once the file is on disk.
     func flushInBackground(_ done: @escaping () -> Void) {
         timer?.cancel(); timer = nil
         let job: Job? = latest
         latest = nil
         queue.async { [weak self] in
             if let job { self?.write(job) }
             DispatchQueue.main.async(execute: done)
         }
     }

     /// The same, awaited, for flows that move or read save files next.
     func flush() async { await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in flushInBackground { c.resume() } } }
     ```
  5. `GameStore`, NEW:
     ```swift
     /// Saves when the app leaves the screen, inside a background task so the write finishes after suspension starts.
     func saveForBackground() {
         save()
         guard let writer else { return }
         var task: UIBackgroundTaskIdentifier = .invalid
         task = UIApplication.shared.beginBackgroundTask(withName: "ledger.save") { UIApplication.shared.endBackgroundTask(task); task = .invalid }
         let span = Perf.begin(.saveFlush)
         writer.flushInBackground { Perf.end(.saveFlush, span); if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid } }
     }
     ```
     In `applyDay` (3-D step 5.6) replace the temporary `saveNow()` with `saveForBackground()`.
  6. `LedgerApp.swift`: first line of `init()` `Perf.launchBegan()`; line 69 `store.saveNow()` becomes `store.saveForBackground()`.
  7. `LaunchHold.swift`:
     ```swift
     /// The first screen while the saved game loads: the page colour, and a quiet spinner only if loading takes long.
     struct LaunchHold: View {
         @State private var slow = false
         var body: some View {
             ZStack {
                 Theme.page.ignoresSafeArea()
                 if slow { ProgressView().tint(Theme.gold).transition(.opacity) }
             }
             .task { try? await Task.sleep(for: .milliseconds(800)); withAnimation(.easeOut(duration: 0.2)) { slow = true } }
             .accessibilityElement()
             .accessibilityLabel("Loading your game")
         }
     }
     ```
  8. `RootView.swift:20-24`: `ProgressView().tint(Theme.gold)...` becomes `LaunchHold().transition(.opacity)`; the `if let e = store.engine { ... }` branch gets `.transition(.opacity)`; add `.animation(.easeOut(duration: 0.24), value: store.isLoadingSave)` on the `Group`. `GameShell.body` (line 52) gets `.onAppear { Perf.launchEnded() }`; `StartView` branch gets the same, so a first run is measured too.
- Beats (cold launch with a save):
  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | system launch colour, then `LaunchHold` (same colour) | none | none |
  | 800 (only if still loading) | spinner fades in over 200 ms | none | none |
  | save loaded (target ≤ 700 ms from `init`) | `LaunchHold` fades out and Home fades in over 240 ms | none | none |
- Reduce Motion: the same cross-fades (opacity only).
- Do not: call `writer.flush()` (synchronous) on backgrounding; build the engine on the main actor at launch; keep `ProgressView` as the first frame; make `switchCareer`, `parkForNewCareer`, `quitToMenu`, `restoreBackup` or `loadCurrent` async here (stage 6 owns those flows and their feedback; they get `flush() async` ready to use).
- Bugs to fix in passing: `SaveWriter.swift:255-261` `queue.sync` encode and write on the main thread at backgrounding, not inside a background task; `GameStore.swift:347-353` content parse and engine migrations on the main thread at launch; `RootView.swift:20-23` bare spinner and hard cut.
- Proof: filmstrip of a cold launch with `-seedSave` shows page colour, then Home cross-fading in, no spinner frame when loading is under 800 ms; `PerfMetricsTests.testLaunch` (3-L2) Launch ≤ 900 ms on the CI simulator; `SaveFlush` main-thread portion is one call returning in ≤ 2 ms (signpost begin to `flushInBackground` return).
- Size: M

---

### 3-K. Popups register on the frame they are asked for

- Goal: a popup appears on the same frame its condition turns true and is drawn once, not twice.
- Files:
  - Change: `native/App/Ledger/Design/PopupHost.swift`
  - Create: none
  - Delete: none
- Build:
  1. Requires 3-B and 3-L1; start from stage 2's version of this file. Keep `PopupHost.upsert(key:priority:draw:content:onClose:)`, `remove(_:)`, `entries` and `seq` unchanged: `PopupHostTests` and `PopupQueueTests` must pass unchanged.
  2. NEW in the file:
     ```swift
     /// The latest content of one popup. The layer reads `revision`, so a refresh redraws only this popup.
     @Observable final class PopupContentBox {
         @ObservationIgnored var make: () -> AnyView = { AnyView(EmptyView()) }
         @ObservationIgnored var close: () -> Void = {}
         var revision: Int = 0
         @ObservationIgnored private var refreshQueued = false
         /// Asks for one redraw on the next run-loop turn; several asks in one turn give one redraw.
         func queueRefresh() { guard !refreshQueued else { return }; refreshQueued = true; DispatchQueue.main.async { self.refreshQueued = false; self.revision &+= 1 } }
     }

     struct PopupBoxView: View {
         let box: PopupContentBox
         var body: some View { let _ = box.revision; box.make() }
     }

     /// What decides whether a popup is shown and where it queues; the content is not part of it.
     struct PopupSignature: Equatable { var key: String; var active: Bool; var priority: PopupPriority; var draw: String }

     extension PopupDraw {
         var signature: String {
             switch self {
             case .raw: return "raw"
             case .card(let t, let s, let c, let tn, let p): return "card|\(t)|\(s)|\(String(describing: c))|\(String(describing: tn))|\(String(describing: p))"
             }
         }
     }
     ```
  3. `HostedPopupModifier` gets `@State private var box = PopupContentBox()` and `@State private var registered: String?`. In `body`: assign `box.make = { AnyView(make().environment(\.outsidePalette, p).modifier(carried)) }` and `box.close = onClose` (both ignored by Observation, so assigning in `body` publishes nothing); if `registered != nil`, call `box.queueRefresh()`. Then:
     ```swift
     .onChange(of: PopupSignature(key: key, active: active, priority: priority, draw: drawn.signature), initial: true) { old, new in
         guard let host else { return }
         let full: String = uid + "|" + new.key          // uid: @State private var uid = UUID().uuidString
         if let r = registered, r != full || !new.active { host.remove(r); registered = nil }
         if new.active {
             let begin = Perf.begin(.popupShow)
             host.upsert(key: full, priority: new.priority, draw: drawn, content: { [box] in AnyView(PopupBoxView(box: box)) }, onClose: { [box] in box.close() })
             registered = full
             DispatchQueue.main.async { Perf.end(.popupShow, begin) }
         } else if old.active { onDismiss?() }
     }
     ```
     `onChange` runs after the view update, so publishing `entries` there is allowed; the popup is in the host in the same frame, with no `DispatchQueue.main.async` hop.
  4. `PopupRegistration` (lines 141-201) keeps only teardown: `updateUIView` does nothing; `dismantleUIView` removes the registered key. It receives the key through a small NEW `final class PopupRegistrationRef { weak var host: PopupHost?; var key: String? }` held in `@State` by the modifier and updated in the `onChange` above. Delete `Coordinator.sync`, `wasActive`, `current`.
- Beats:
  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | 0 | condition turns true (for example `store.errorText` set) | (the caller's) | (the caller's) |
  | same frame | entry in `PopupHost.entries`; layer draws it with stage 2's entrance | none | none |
- Reduce Motion: unchanged (the layer's Reduce Motion handling belongs to stage 2).
- Do not: upsert on every `body` pass (that republishes `entries` and redraws the whole layer); call `host.upsert` or `host.remove` from inside `body`; change the queue order rules in `PopupQueue`; drop `onDismiss` (callers rely on it when active turns false).
- Bugs to fix in passing: `PopupHost.swift:192-196` registration deferred one run-loop turn and re-upserted on every `updateUIView`, so popups appear a frame late and render twice while open.
- Proof: `PopupHostTests` and `PopupQueueTests` pass unchanged; filmstrip at 60 fps of `-popupGallery`, tap "Compact: buy": the popup's first visible frame is the frame after the tap frame; PopupShow ≤ 17 ms in `PerfMetricsTests.testPopup`.
- Size: M

---

### 3-L1. Signpost API

- Goal: every moment that must stay fluid has a named timer that Instruments and CI can read, in every build.
- Files:
  - Change: `native/App/Ledger/Design/PerfLog.swift` (rewritten)
  - Create: none; Delete: none
- Build:
  1. Rewrite `PerfLog.swift`:
     ```swift
     import Foundation
     import QuartzCore
     import os

     /// Signpost intervals for the moments that must stay fluid, recorded in every build so Instruments and the CI metric test read them.
     enum Perf {
         static let subsystem = "Ledger"
         static let category = "Perf"
         static let signposter = OSSignposter(subsystem: subsystem, category: category)
         enum Span { case dayAdvance, dayCompute, dayApply, screenOpen, tabSwitch, popupShow, imageDecode, avatarFlatten, launch, saveFlush }
         enum Mark { case actRefused }

         static func begin(_ span: Span) -> OSSignpostIntervalState {
             let id = signposter.makeSignpostID()
             switch span {
             case .dayAdvance: return signposter.beginInterval("DayAdvance", id: id)
             case .dayCompute: return signposter.beginInterval("DayCompute", id: id)
             case .dayApply: return signposter.beginInterval("DayApply", id: id)
             case .screenOpen: return signposter.beginInterval("ScreenOpen", id: id)
             case .tabSwitch: return signposter.beginInterval("TabSwitch", id: id)
             case .popupShow: return signposter.beginInterval("PopupShow", id: id)
             case .imageDecode: return signposter.beginInterval("ImageDecode", id: id)
             case .avatarFlatten: return signposter.beginInterval("AvatarFlatten", id: id)
             case .launch: return signposter.beginInterval("Launch", id: id)
             case .saveFlush: return signposter.beginInterval("SaveFlush", id: id)
             }
         }
         static func end(_ span: Span, _ state: OSSignpostIntervalState) { /* same switch with signposter.endInterval("<same name>", state) */ }
         static func event(_ mark: Mark) { switch mark { case .actRefused: signposter.emitEvent("ActRefused") } }
     }
     ```
     (`OSSignposter` takes `StaticString` names, so each name is a literal in its own `case`.)
  2. Launch helpers in the same file: `@MainActor enum Perf` extension with `static func launchBegan()` (stores the state in a private static, only the first call counts) and `static func launchEnded()` (ends it on the next main-queue turn, only once).
  3. `TabSwitchTimer` keeps its two functions and callers (`GameStore.swift:844`, `TabPager.swift:21`) but uses `Perf.begin(.tabSwitch)` / `Perf.end` in all builds; the `Logger` line stays `#if DEBUG`.
  4. NEW `@MainActor enum ScreenOpenTimer { static func begin(_ key: String); static func end(_ key: String) }`: one pending interval per key; `end` closes it on the next main-queue turn.
- Beats: none. Reduce Motion: not applicable.
- Do not: build signpost names from strings at run time; wrap signposts in `#if DEBUG` (3.4 asks for Release too); log per frame.
- Bugs to fix in passing: `PerfLog.swift:1-34` measures only tab switches and only in DEBUG.
- Proof: `swiftc -parse`; CI app-build green; Instruments is not available here, so the values are proven through 3-L2.
- Size: S

---

### 3-L2. Screen-open timers, the CI metric test and the on-device meter

- Goal: every regression in day advance, pushes, popups, pictures and launch shows up as a number on CI, and the owner can see frame rate and dropped frames on the phone.
- Files:
  - Change: `native/App/Ledger/Core/GameStore.swift` (`push`), `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`, `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/Features/Gallery/GalleryPopups.swift` (stage 0 moved the popup gallery there), `.github/workflows/native-ios.yml`
  - Create: `native/App/Ledger/Design/FrameMeter.swift`, `native/App/LedgerUITests/PerfMetricsTests.swift`, `native/tools/perf_compare.py`, `native/design/polish/perf/baseline.json`
  - Delete: none
- Build:
  1. `GameStore.push(_:on:)` (line 792): after the duplicate guard, `ScreenOpenTimer.begin(route.key)`. `CompanyRouteDestination.body` (`CompanyRouteDestinations.swift:23`): add `.onAppear { ScreenOpenTimer.end(route.key) }` to the `Group`.
  2. `FrameMeter.swift`:
     ```swift
     /// Frame rate and dropped frames, measured with a display link, for checking smoothness on a real phone.
     @MainActor @Observable final class FrameClock {
         static let shared = FrameClock()
         private(set) var fps: Double = 0            // average over the last 30 frames
         private(set) var dropped: Int = 0           // frames missed in the last 10 s
         private(set) var worstMs: Double = 0        // longest frame in the last 10 s
         private(set) var recent: [Double] = []      // last 60 frame times in ms
         func start(); func stop()
     }
     ```
     - `CADisplayLink` with `preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)` on `.main` `.common`. Per tick: `interval = link.timestamp - last`; `expected = link.targetTimestamp - link.timestamp`; `missed = max(0, Int((interval / expected).rounded()) - 1)`; keep per-second buckets for 10 s. Published values update 4 times a second, not every frame.
     - `FrameMeterOverlay`: 136 × 46 pt card at top trailing, 8 pt below the safe area, `Theme.page.opacity(0.86)` fill, 1 pt `Theme.borderStrong` edge, corner 10: line 1 `"\(Int(fps)) fps"` (monospaced digits), line 2 `"\(dropped) dropped · worst \(Int(worstMs)) ms"`, and a 60-bar `Canvas` sparkline of `recent` (bars over 1.5 × expected in `Theme.loss`). `.allowsHitTesting(false)`, `.accessibilityHidden(true)`; starts the clock in `onAppear`, stops in `onDisappear`.
     - `enum FrameMeter { static var isOn: Bool }`: true when `UserDefaults.standard.bool(forKey: "ledger.frameMeter")` or the launch argument `-frameMeter`.
  3. `RootView.swift` (after `.overlay { PopupHostLayer(host: popups) }`): `.overlay(alignment: .topTrailing) { if FrameMeter.isOn { FrameMeterOverlay() } }`.
  4. Gallery: add a button row "Frame meter: On" / "Frame meter: Off" (identifier `gallery-frame-meter`) that flips `ledger.frameMeter`; the meter shows from the next screen change. This is how the owner turns it on in a TestFlight build.
  5. `PerfMetricsTests.swift` (`final class PerfMetricsTests: XCTestCase`); each test launches `XCUIApplication()` with the arguments shown and uses `XCTMeasureOptions` with `iterationCount = 5`:
     - `testDayAdvance`: `["-showcase", "-showcase-rich"]`; metrics `XCTOSSignpostMetric(subsystem: "Ledger", category: "Perf", name: "DayAdvance")`, same for `"DayCompute"` and `"DayApply"`; block: tap `next-day`, wait until the button label is "Next day" again (dismiss a daily popup if one appears).
     - `testCompanyPush`: `["-showcase", "-showcase-rich"]`; metrics `ScreenOpen` and `XCTOSSignpostMetric.navigationTransitionMetric`; block: tap the first button inside `home-companies-box`, then back.
     - `testOpenApp`: tap `tab-Phone`, then the Bank icon, then back; metric `ScreenOpen`.
     - `testRosterScroll`: open the first company, swipe to Team, measure `XCTOSSignpostMetric.scrollDecelerationMetric`, `ImageDecode` and `AvatarFlatten` while swiping up 3 times.
     - `testHomeScroll`: Home, `scrollDecelerationMetric` while swiping up 3 times.
     - `testPopup`: `["-popupGallery"]`; metric `PopupShow`; block: tap `gallery-compact-buy`, then cancel.
     - `testLaunch`: `["-seedSave"]`; metrics `XCTApplicationLaunchMetric(waitUntilResponsive: true)` and `XCTOSSignpostMetric(... name: "Launch")`; block: `app.launch()`.
  6. `native/tools/perf_compare.py <xcodebuild-log> <baseline.json> [--write-baseline]`: parses every line matching `measured \[([^\]]+)\] average: ([0-9.]+)` together with the test name before it; `--write-baseline` writes `{ "<test>|<metric>": value }`; otherwise prints a table (metric, value, baseline, target) and exits 1 when a value is above 1.25 × its baseline or above its absolute target from the table below (seconds in the log; convert to ms). Missing metrics (hitch ratios are not reported on every simulator) are printed as "not reported" and do not fail.
  7. `native-ios.yml`: add `perf` to the `which` input description; add a job `perf-metrics` with `if: github.event_name == 'workflow_dispatch' && inputs.which == 'perf'`, copying the `popup` job's runner, Xcode 27 check, `xcodegen generate` and simulator steps, then `xcodebuild test -project Ledger.xcodeproj -scheme Ledger -destination "$DEST" -only-testing:LedgerUITests/PerfMetricsTests 2>&1 | tee perf.log`, then `python3 native/tools/perf_compare.py perf.log native/design/polish/perf/baseline.json`, and upload `perf.log` as artifact `perf-log`. Run it by hand only, batched per stage (Mac minutes are billed tenfold).
  8. First green run: download `perf-log`, run `perf_compare.py perf-log --write-baseline` here, commit `baseline.json`.
- Targets (absolute, used by `perf_compare.py` and by the owner's checklist):
  | Measured thing | Signpost or metric | Target |
  |---|---|---|
  | Day compute, weekday, mid-game group (`-showcase-rich`) | DayCompute | ≤ 150 ms (iPhone 12 class); CI simulator ≤ 300 ms |
  | Day compute, week close or month end | DayCompute | ≤ 600 ms; hard ceiling 1,200 ms so it fits inside stage 4's 1.4 s night |
  | Day result applied on main | DayApply | ≤ 8 ms weekday, ≤ 16 ms week close |
  | Tap to first frame after the result | DayAdvance | ≤ 1,300 ms |
  | Frames dropped on the main thread during the compute | FrameMeter, filmstrip | 0 at 120 Hz |
  | Push to company page | ScreenOpen | ≤ 100 ms |
  | Push to a phone app | ScreenOpen | ≤ 150 ms |
  | Tab switch | TabSwitch | ≤ 50 ms |
  | Popup show | PopupShow | ≤ 17 ms (same frame or the next) |
  | 44 pt thumbnail decode (off main) | ImageDecode | ≤ 4 ms average; 0 ms on the main thread |
  | Avatar head flatten (off main) | AvatarFlatten | ≤ 12 ms; cached draw one image |
  | Launch, `init` to interactive Home with a save | Launch, XCTApplicationLaunchMetric | ≤ 900 ms (simulator ≤ 1,500 ms) |
  | Content parse after the first | (A) | once per process |
  | Save at backgrounding, main-thread part | SaveFlush begin to return | ≤ 2 ms |
  | Scroll hitches, Home and Team tab | scrollDecelerationMetric hitch time ratio | ≤ 5 ms/s where reported |
  | Image memory | NSCache cost limit | ≤ 64 MB; face sheets resident ≤ 5 s after the last crop |
  | Bundled art | `art_pipeline.py audit` | ≤ 80 MB |
  | A toast | ObservationTrackingTests | redraws no tab or engine reader |
- Beats (meter): values refresh every 250 ms; no animation.
- Reduce Motion: the meter has no motion.
- Do not: run `PerfMetricsTests` on every push; fail CI on a metric the simulator did not report; ship the meter on by default; read `FrameClock` from any game screen.
- Bugs to fix in passing: none beyond the missing instrumentation (`PerfLog.swift:1-34`).
- Proof: one `which=perf` run with every metric printed; `baseline.json` committed; a screenshot with `-showcase -frameMeter` showing the meter over Home reading 120 fps (simulator shows its own rate) and 0 dropped at rest; the owner's TestFlight checklist line "Gallery, Frame meter On, play 7 days: dropped stays under 3 per day".
- Size: M

## Order and parallel work (which packages can run at the same time, which files collide)

1. In parallel: 3-A (engine only) and 3-B (app, 222 files) and 3-L1 (`PerfLog.swift`; 3-B does not touch it). 3-B is one atomic commit; nothing else in the app starts until it is merged.
2. After 3-B, in parallel: 3-C, 3-E1, 3-H, 3-K. Their files do not overlap (3-C: GameStore, Missions, ItemMarks, NewMarker, CompaniesView, HomeGoalStrip, HomeView, PhoneAppScreen, LedgerApp; 3-E1: ArtLoader, ArtLibrary, ItemArt, ThumbnailView, FaceSheet, AnimatedArt, InboxMailRow; 3-H: SegmentPager, ScreenKit, PhoneKit, NewsView, CompanyClub, HireWorkersView, WorldCountries; 3-K: PopupHost).
3. After 3-A and 3-C: 3-D (`GameStore.swift`, `MarketPayments.swift`, `OnlineWiring.swift`, NEW `DayCompute.swift`).
4. After 3-E1, in parallel: 3-E2, 3-F, 3-G, 3-I. (3-E2 and 3-I do not share files: `NewLook.swift:294` belongs to 3-I. 3-G touches only `Resources/Content/art` and `native/tools`.)
5. After 3-E2, 3-F and 3-I: 3-E3.
6. After 3-D and 3-I: 3-J (`GameStore.swift` and `LedgerApp.swift` again; `RootView.swift`).
7. After 3-J: 3-L2 (`GameStore.swift` `push`, `RootView.swift` overlay).
Collisions to watch: `GameStore.swift` is edited by 3-B, 3-C, 3-D, 3-J, 3-L2 in that order, never two at once. `LedgerApp.swift` by 3-B, 3-C, 3-I, 3-J in that order. `RootView.swift` by 3-B, 3-J, 3-L2. `NewLook.swift` only by 3-I. One CI `which=build` per wave (spec/README.md, Mac-minute budget); one `which=perf` run at the end of the stage; one `which=screens` run after 3-E2, 3-F and 3-G together.

## Surface coverage

| surface | file | package id |
|---|---|---|
| No 120 Hz plist key | native/App/project.yml:48-107 | stage 0 |
| Single store, app-wide invalidation | native/App/Ledger/Core/GameStore.swift:103-879 | 3-B (3-C quiets the writes) |
| Day advance blocks main thread | native/App/Ledger/Core/GameStore.swift:448-529 | 3-D |
| Engine copy could run off main | native/Engine/Sources/Simulation/GameEngine.swift:10-19 | 3-A |
| No Equatable children, engine passed down | native/App/Ledger/Features/Companies/CompaniesView.swift:285-325 | 3-B (`ScreenSummary` pattern); applied per screen in stages 4 to 9 |
| SegmentPager builds every page | native/App/Ledger/Design/SegmentPager.swift:23-37; Features/Companies/CompanyDetailView.swift:66-80 | 3-H |
| Tab switch destroys the tab | native/App/Ledger/Design/TabPager.swift:16-24 | stage 2 |
| Full-size image decode on main | native/App/Ledger/Design/ArtLibrary.swift:40-49; Design/ItemArt.swift:40-54 | 3-E1, 3-E2, 3-E3 |
| Avatar heads composite 6 full layers | native/App/Ledger/Features/Cosmetics/AvatarView.swift:61-160 | 3-F |
| FaceSheet lazy whole-sheet decode | native/App/Ledger/Design/FaceSheet.swift:40-60 | 3-E1 |
| Live blur in every app header | native/App/Ledger/Design/NewLook.swift:414 | 3-I |
| Window colour scheme flips mid-push | native/App/Ledger/Features/Phone/OutsideChrome.swift:6-35; LedgerApp.swift:9,65 | 3-I |
| Popups register late and upsert on every update | native/App/Ledger/Design/PopupHost.swift:98-196 | 3-K |
| act() always publishes and saves | native/App/Ledger/Core/GameStore.swift:601-610,857-873; Core/Online/OnlineWiring.swift:35-39 | 3-C (3-D adds the day guard) |
| Home onAppear mutations each rebuild | native/App/Ledger/Features/Companies/CompaniesView.swift:51; Features/Goals/HomeGoalStrip.swift:21 | 3-C |
| Phone app built during push under splash | native/App/Ledger/Features/Phone/PhoneAppScreen.swift:43-61; Design/AppLaunchSplash.swift:34-38 | 3-C (markSeen and the visit write leave the push); stage 8 removes `AppLaunchSplash` (8.1) |
| Animated global publish for seen marks | native/App/Ledger/Core/ItemMarks.swift:269-277; Design/NewMarker.swift:89-101 | 3-C |
| Launch parses all content on main | native/App/Ledger/Core/GameStore.swift:312-353; Features/Root/RootView.swift:20-23 | 3-A (parse once), 3-J (off main, hand-off) |
| Main-thread save flush | native/App/Ledger/Core/SaveWriter.swift:255-261; Engine/Sources/SaveSystem/SaveStore.swift:55-63 | 3-J (flush); triple-pass decode: see Deliberately not done |
| CountedFigure ticks at 30 fps | native/App/Ledger/Design/CountedFigure.swift:58-74 | stage 2 |
| Cabinet cards blur every frame | native/App/Ledger/Features/Store/CabinetView.swift:325-380 | stage 9 |
| Non-lazy long lists | native/App/Ledger/Design/ScreenKit.swift:8-26 | 3-H |
| PerfLog times only tab switches | native/App/Ledger/Design/PerfLog.swift:1-34 | 3-L1, 3-L2 |
| Zoom transitions dead behind flag | native/App/Ledger/Features/Root/CompanyRouteDestinations.swift:72-112; Core/GameStore.swift:757-759 | stage 2 (zoom flag); stage 10 (returnInfo stubs) |
| App is iPhone only | native/App/project.yml:112,120; Features/Root/RootView.swift:98-130 | none: iPhone only is the shipped target; nothing slows down because of it; `SidebarShell` dead code goes in stage 10 |
| CloudBackup is dead code | native/App/Ledger/Core/CloudBackup.swift:3 | stage 10 |

## Risks and how each is contained

- A tap during the day does nothing (act refused). Contained: the day's compute target is ≤ 150 ms on weekdays, so the window is short; stage 4 dims Home during the night; system callers that must not lose money (Store prizes, money packs, auction cash and holds, admin, online company sync, leaving, recap, read marks, visits) go through `whenIdle`; every refused act emits `ActRefused`, and the proof run's log must show none from a non-tap path.
- Observation migration breaks a screen at run time (`@Environment(GameStore.self)` crashes when the store is missing). Contained: every place that injected the store before injects it now (`.environmentObject(store)` mapped one to one to `.environment(store)`); the one binding is listed; a `which=screens` run with all main screens follows the push; `memoBox` and the bookkeeping fields are `@ObservationIgnored`, so `memo` cannot loop.
- A background day races with main-thread engine code. Contained: the only shared mutable engine global used during a day (`AccountingLedger.pending`) becomes per thread; memos are locked; `BackgroundDayTests` runs a day in a task against 2,000 concurrent preview postings and must equal the in-place result; the full engine suite's failure set must not grow.
- Re-encoded art damages pictures (debanding smears detail, shadow removal eats edges). Contained: no resize; debanding only where the local range is ≤ 14 levels and only if PSNR stays ≥ 36 dB; shadow removal only on listed cut-out families, only grey low-alpha pixels down-right of the object, only above 1.5% of the image; contact sheets reviewed and a `--no-shadow` escape; originals stay in git history.
- Placeholders flash on screens that showed pictures instantly before. Contained: cached pictures draw on the first frame with no fade (synchronous `NSCache` lookup); the 64 MB budget holds a full roster and a Store page; decodes run 4 at a time at user-initiated priority.
- Light apps show white status-bar text on their light headers between this stage and stage 8. Contained: nothing is public until all stages are done (0.2); stage 8 removes the light palettes.

## Deliberately not done

- Keeping tabs alive and animating the tab change (`TabPager.swift:21`): stage 2 fixed work.
- `CountedFigure` 33 ms loop (`CountedFigure.swift:66-72`): stage 2 fixed work.
- Zoom transitions behind `ledger.zoomOn` (`CompanyRouteDestinations.swift:72-112`): decision 2.2, stage 2.
- `AppLaunchSplash` 500 ms overlay (`AppLaunchSplash.swift:34-38`): decision 8.1 removes it in stage 8.
- Phone home `gateState` and `deskWaitingNow` twice per icon per body, `FixedScreen` measure and scale (`PhoneHome.swift:13, 31, 64-67`, `ScreenKit.swift:28-90`): stage 8 rebuilds the phone home screen (8.1) on a `ScreenSummary`.
- Market live poll valuing every company on main every 15 s (`MarketExchangeLive.swift:81-85`) and Auctions' 2 s poll with three 1 s timelines (`AuctionsApp.swift:43-49, 223, 259, 331`): stage 8 rebuilds Market (8.4) and Auctions (8.3) and must compute these off main through `ScreenSummary`.
- Inbox recomputing `filtered`, `blocks` and `payrollAlerts` per body (`InboxView.swift:112-170`): stage 4 (4.5) moves decisions to Home and rebuilds the Inbox history.
- Home: `NetWorthCard` 365-point path, `HomeGoalStrip` mission reads per body, two `.shadow` blurs on `NextDayDock`, `AdGoldBubble` 1 s timeline, `GeometryReader`s around Home (`CompaniesView.swift:46-50, 76-83`), `CompanyRow` calling `companyLogoID` twice: stage 4 (4.4) rebuilds Home on summaries.
- Cabinet `CardMotion` blur every frame (`CabinetView.swift:325-380`) and the `LootReveal` 60 fps timeline with an animated shadow (`LootReveal.swift:144, 297, 414`): stage 9 rebuilds the cabinet (9.3) and the box opening (9.2); both must pause off screen and run at display rate.
- `HireOnePage.swift` (10 `ForEach`, no lazy stack): stage 7 (7.2) replaces the hiring flow.
- Delayed scroll hacks on open (Goals 0.35 s, Season 0.15 s, LevelLadder, Inbox, GroupView): stage 9 (9.4) rebuilds Goals and the season track, stage 2 owns the arrival motion; the hacks go with those screens.
- `CompanyRouteDestination.backdrop` recomputed for every screen in the stack (`CompanyRouteDestinations.swift:10-21`): stage 7 (7.1) replaces company backdrops with the trade header.
- Async flushes in switch career, park, quit, restore and load (`GameStore.swift:304-446`): stage 6 fixed work ("No main-thread stalls without feedback at New game, Continue, career switch"); 3-J provides `SaveWriter.flush() async` for it.
- Triple-pass save decode (`SaveStore.swift:55-63`): format checks and upgrades (`NativeSaveFormat.check`, `upgrade`) work on the `JSONValue` tree, so a single-pass decode is a save-format change, not fluidity; it already runs off main at launch.
- `backupText()` encoding on main (`GameStore.swift:441-444`): runs once per manual export tap; no frame is at stake during play.
- Branded launch moment and title screen: decision 6.1, stage 6 replaces `LaunchHold`.
- The 120 Hz key: stage 0 fixed work.
- Splitting the store into several objects (map change #3): decision 3.1 keeps one store.
- No signature moment is recorded for this area in the map; this stage adds no new motion, painting, sound or haptic.
