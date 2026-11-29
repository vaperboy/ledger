# Performance map: why Ledger does or does not feel fluid

Read in full: `Core/GameStore.swift` and `GameStore+Admin/Missions/MoneyPacks/Popups.swift`, `Core/SaveWriter.swift`, `Core/CloudBackup.swift`, `Core/UpdateBadges.swift`, `Core/ItemMarks.swift`, `Core/PhoneAlerts.swift`, `Design/PerfLog.swift`, `Design/ArtLibrary.swift`, `Design/ThumbnailView.swift`, `Design/FaceSheet.swift`, `Design/HeldValue.swift`, `Design/CountedFigure.swift`, `Features/Cosmetics/AvatarView.swift`, `Features/Root/RootView.swift`, `Features/Root/CustomTabView.swift`, `Features/Home/HomeView.swift`, `LedgerApp.swift`, `App/project.yml`, `Engine/Sources/Simulation/GameEngine.swift`.
Also read to follow the trace: `Design/TabPager.swift`, `Design/SegmentPager.swift`, `Design/ScreenKit.swift` (ScrollScreen/FixedScreen), `Design/PopupHost.swift`, `Design/MotionFinance.swift`, `Design/Motion.swift`, `Design/ItemArt.swift` (droppedImage, ArtAsset), `Design/AppLaunchSplash.swift`, `Design/NewMarker.swift`, `Design/Glass.swift`, `Design/LiveSparkline.swift`, `Features/Companies/CompaniesView.swift`, `Features/Companies/CompanyDetailView.swift` (first 140 lines), `Features/Home/NextDayDock.swift`, `Features/Phone/PhoneHome.swift`, `Features/Phone/PhoneAppScreen.swift`, `Features/Phone/OutsideChrome.swift`, `Features/Root/CompanyRouteDestinations.swift`, `Features/Root/GamePopups.swift`, `Features/Goals/HomeGoalStrip.swift`, `Engine/Sources/SaveSystem/SaveStore.swift`.
Nothing was built or run; every cost below is an estimate from code, not a measurement. No timing of `nextDay()` exists anywhere (no `measure`/clock use in the engine tests).

---

## 1. Headline

The game does not feel like a 120 fps title for five structural reasons, in order of weight:

1. **One `ObservableObject` holds everything.** `GameStore` has 28 `@Published` properties (`Core/GameStore.swift:104-879`) and 375 `@EnvironmentObject … GameStore` declarations across 221 files observe it. Any change to any of the 28 (a toast, a tab, a seen-mark, the engine) invalidates every live observer: RootView, the shell, the visible tab, every screen still on the navigation stack, every `CompanyRow`, every `NewMarker`, every `HeldValue`.
2. **The day runs synchronously on the main thread**, after a fake 350 ms wait (`GameStore.swift:448-456`). Nothing SwiftUI-driven can animate while `e.nextDay()` runs.
3. **No 120 Hz.** `project.yml` has no `CADisableMinimumFrameDurationOnPhone`. Every SwiftUI animation, `TimelineView(.animation)` and scroll-linked effect is capped at 60 Hz on ProMotion iPhones (Core Animation keeps the cap without this key).
4. **Hidden work on appearance.** Tabs are destroyed and rebuilt on every switch (`TabPager.swift:21 .id(tab)`), Home runs store mutations in `onAppear` each time it is rebuilt, phone apps build their whole content during the push under a 500 ms splash, and paged sub-tabs build every page at once.
5. **Images are decoded at full size on the main thread during body evaluation**, with no downsampling to the 28 to 44 pt slot they are drawn into.

---

## 2. Observation model

### What is published
`GameStore` `@Published` (28): `engine`, `notices`, `redAlerts`, `outcomes`, `decisionPopup`, `errorText`, `isAdvancing`, `reportSheet`, `celebrationQueue`, `homeCliffhanger`, `unlockQueue`, `dayChip`, `lastDayChanges`, `paymentNotice`, `seenMarks`, `visitFresh`, `workerPopup`, `rewardReveal`, `homeEvents`, `dailySheet`, `tab`, `previousTab`, `stacks`, `rootTokens`, `appRequest`, `loadProblem`, `isLoadingSave`, `pendingLoanApply`.

Game state, navigation state, popup queues and "new" markers all share one `objectWillChange`. `applyAdminLevels` even sends `objectWillChange` by hand (`GameStore+Admin.swift:17`).

### Who observes
- 375 `@EnvironmentObject var store: GameStore` sites. Only one other `@EnvironmentObject` type exists (`StartEstimator`, 3 sites).
- 8 types already use `@Observable` (`StoreSession`, `OnlineSession`, `Entitlements`, `PurchaseManager`, `AdCoordinator`, `FriendPlayModel`, `AdminModel`, one in `BoxView.swift:481`), so the Observation framework is already in the app and works on the iOS 17 target.
- 132 views take `engine: GameEngine` as a stored property (e.g. `NetWorthCard(engine:)`, `CompanyRow(engine:)`, `HomeSummary(engine:)`). `GameEngine` is not `Equatable`, and no view in the app uses `.equatable()` or `EquatableView` (0 hits). SwiftUI cannot prove these children unchanged, so every parent re-evaluation re-runs them as well.

### What one change redraws
On Home at rest the observers include: `RootView`, `GameShell`, `PhoneShell`, `TabPager`, `TabContent`, `CompaniesView`, `HomeSummary`, `HomeTopLine`, `NetWorthCard`, two `HeldValue`, `HomeGoalStrip`, `HomePassCard`, `HomeWorldStrip`, up to five `CompanyRow`, `NextDayDock`, `AdGoldBubble`, `PopupLayer`, `TransferChipView` (when shown), the `LevelLock` views and any `NewMarker`. That is about 20 to 25 bodies for a single toast appended to `notices`.

With a navigation stack 3 deep, every pushed `CompanyRouteDestination` (`CompanyRouteDestinations.swift:5`) also observes the store, and NavigationStack keeps them all alive. A change while on a company page re-evaluates the root Home plus every screen in the stack plus, through `SegmentPager`, all five company tabs (see section 6).

`RootView` itself reads `store.popupOpen` (`RootView.swift:27-28`) to set `.scrollDisabled` and `.allowsHitTesting` on the whole tree, so opening or closing any popup toggles two modifiers at the root of the app.

### Mitigations already in place
- `memo(_:)` (`GameStore.swift:113-127`): a per-engine-value cache cleared in `engine.didSet`. 24 `store.memo(` call sites (net worth, history, series, suggestions, team overview, badges, home rows, week profit, group entities, market overview and others). It cuts compute per redraw. It does not cut the number of redraws, and it is cleared on every engine write, including trivial ones like `markRead` or `noteVisit`.
- The engine has its own stamp-based `ReadMemo` (`Engine/Sources/Simulation/NeedsMemo.swift:19`), but only 2 reads use it (`TradeAffordability.swift:66`, `TradePickerReads.swift:42`).
- `ChipFlight` (`MotionFinance.swift:55-60`): the flying money chip has its own object "so showing it does not republish the whole app". This is the right pattern, applied once.
- `TidyMoney` (`GameStore.swift:987-1035`): regexes compiled once, a fast path and a locked 4000-entry cache.

### Places that publish more than they need to
- `act()` (`GameStore.swift:601-610`) always reassigns `engine`, saves and calls `queueNotices()`, even when the closure changed nothing. `syncPlayerCompanies()` (`Core/Online/OnlineWiring.swift:35-39`) calls `act` on every launch, every foreground (`LedgerApp.swift:70`) and after the online task: one full-app publish, one memo wipe and one save per foreground, every time.
- `flushSeenItems()` (`ItemMarks.swift:269-277`) wraps `seenMarks = s` in `Motion.animate(quickAnimation)`. That is an animated transaction on a property every screen observes, so every observer diffs inside an animation and any value that happens to change animates.
- `noteVisit`, `markRead`, `openApp` (`GameStore.swift:647-651, 857-873`) reassign `engine` to record a visit. Opening an app wipes every memo and republishes the whole store just before the push animation starts.

---

## 3. What happens on the main thread when a day advances

Trace from the tap on `NextDayDock` (`Features/Home/NextDayDock.swift:51-54`):

1. `Haptics.tap()`, then `store.nextDay()` (`GameStore.swift:448`).
2. `isAdvancing = true`: first full publish. `NextDayDock` starts a 0.35 s linear ring (`NextDayDock.swift:21-25`). `holdsHomeFigures` becomes true, so `HeldValue` and `NetWorthCard` freeze their figures.
3. `Task.sleep(350 ms)`: an artificial wait so the ring can finish. The ring runs on the main thread and finishes just as the work starts.
4. `advanceOneDay()` (`GameStore.swift:465-529`), all synchronous on `@MainActor`:
   - `seedUpdateMarks()` (`UpdateBadges.swift:118-150`): scans the inbox for the max message id, market events, marketplace days, the news list, and `rivalRows` for every open company, then encodes `UpdateMarks` to `UserDefaults` if anything changed.
   - Reads `dayHistory`, the loan sum, `groupBooksProfit` and `cashIsTight`.
   - **`e.nextDay()`** (`GameEngine.swift:188-217`). Per day: `runDaySlices` (each company whose slot is today runs `CompanyWeek.run`, `EventEngine.spawn`, trend appends), one block of `runWorldProcesses` (6 subsystems per weekday, from economy, markets, luxury and rivals to football leagues, lawsuits, cyber, chains, ventures, awards and government), `endSlice` (string-interpolates a signature for every company transaction, rebuilds the pending JSON), `tradeAndPay` (11 subsystems: engagement, job ads, agency, store orders, manager opening, daily trade, daily orders, market tips, the exchange, projects, payday), `releaseDay`, `recordDay`, `sweepLadder` twice, `sweepCareer`, `sweepLevel`, `syncMissions`, `checkMilestones`, `routeFreshDecisions`, `DailyBeat.ensure`, and three tutorial passes. On day 7 it also adds `closeReportPeriods`, `openWeekReport` (a full `netWorth` valuation) and `runFailureChecks` with `snapshot()` (another valuation plus market history). At month end it adds `MonthEnd.closeMonth` and possibly `closeYear`.
   - The engine is 80,661 lines. Game state is mostly `[String: JSONValue]` (`GameState.rest`, `Company.raw`, `Message.raw`, read through calls like `value("lastW")["D"].double`), so every rule pays for dictionary hashing and enum unboxing. The full engine test suite takes about 30 minutes on Linux (CLAUDE.md), which also points to a heavy per-day simulation.
   - **Estimate (unmeasured):** tens of ms on an ordinary weekday with 1 to 3 companies, and 100 to 300+ ms on a week-close or month-end day in a mid-game group with many companies. That is 6 to 36 dropped frames at 120 Hz, in one block.
   - After the engine: `PlayStreak.record`, `takeCelebrations`, `pendingReportDigest()`, then `engine = e`, the second full publish. `engine.didSet` wipes `memoBox`, calls `ProfileStore.record(PlayerLevel.profile(...))` (JSON-encodes to `UserDefaults` when the profile changed) and `SeasonModel.activate`.
   - `SeasonModel.shared.observe(e.state)` (builds a `SeasonPass.snapshot` of the state) and `StoreSession.shared.receiveLevel`.
   - Haptic and sound, `report(newMessages)`, `save()` (builds a `SaveSummary` and copies the state into the writer: cheap, since the encoding happens later off main).
   - Appends to `celebrationQueue`, then `queueNotices()` and `queueUnlocks()` (`UnlockKit.swift:20-35`, which call `e.pendingNotices()` and `e.pendingUnlocks()`), sets `reportSheet`, starts a `Task` for joint venture, association, supply and startup sync (these run on the main actor too, interleaved with the next frames), builds `e.dailyDigest(fresh:)`, reads `groupBooksProfit` again, runs `bigPayment` (`largestPaymentToday`), then sets `lastDayChanges`, `paymentNotice`, `homeEvents`, `dailySheet` and `dayChip`.
5. `isAdvancing = false`: third publish. All of step 4's assignments land in the same run-loop turn, so SwiftUI coalesces them into one large render. That render recomputes every memo the visible screens use (net worth valuation, health for every company, suggestions, badges, which call `UpdateFeed.count` per launcher app including `claimableGoals`, and team overview).
6. Popups appear one more turn later: `PopupRegistration.updateUIView` defers `c.sync` with `DispatchQueue.main.async` (`PopupHost.swift:192-196`), which upserts into `PopupHost.entries` (another `@Published`) and triggers a second render pass for `PopupHostLayer`.

**Can the UI animate during it? No.** SwiftUI interpolates `withAnimation` values and `TimelineView` frames on the main thread, so the ring, `RollingMoney`, the sparkline and the confetti all stall while steps 4 and 5 run. Only animations that SwiftUI has already handed to Core Animation (some opacity and transform cases) can keep going. The dock's "Running" state is mostly the fake 350 ms sleep, not the real work. The haptic for the new day (`Haptics.nextDay()`, line 483) fires after the engine finishes, so on a slow day it lands hundreds of ms after the finger lifts.

**Can it go off main?** Mostly yes. `GameEngine` is a value type. `GameData`, `EventLibrary`, `MarketingTables` and `FinanceContext` are `Sendable`, and `ReadMemo` is `@unchecked Sendable`. `GameEngine` itself is not marked `Sendable` and holds `NeedsMemo` (a class), so it needs a conformance audit. The loop already copies the engine (`guard var e = engine`), mutates the copy and writes it back, which is exactly the shape for `Task.detached { var e = copy; let out = e.nextDay(); return (e, out) }`. The catch: any `act()` that runs while the day is computing would be overwritten when the result lands. Today `nextDay` guards only against itself, so a background day needs `act()` to refuse or queue while `isAdvancing`.

---

## 4. Save writes

- `SaveWriter` (`Core/SaveWriter.swift`): saves are debounced by 0.5 s on a utility queue, and quick saves collapse into the latest state. JSON encoding and the atomic write run off main. This is fine for play.
- Each write also copies the previous save to `.previous` (`SaveStore.swift:35-38`) and every 4th week writes a backup (encoding the whole state a second time and listing the backups directory). That work is off main.
- **Main-thread flushes:** `saveNow()` calls `writer.flush()`, which does `queue.sync { write(job) }` (`SaveWriter.swift:255-261`). This runs on backgrounding (`LedgerApp.swift:69`), `loadCurrent`, `switchCareer`, `parkForNewCareer`, `quitToMenu` and `restoreBackup`. Encoding a 1 MB-class state (the golden saves run 125 KB to 1.5 MB) blocks the main thread at backgrounding. That is invisible to the player, but with large saves it risks the background watchdog. It is not wrapped in `beginBackgroundTask`.
- `backupText()` (`GameStore.swift:441-444`) encodes the whole state on main.
- Loading (`SaveStore.read`, `SaveStore.swift:55-63`) decodes the file to `JSONValue`, re-encodes the `state` subtree and decodes it again into `GameState`: three passes. At launch this runs detached (good), but `switchCareer`, `restoreBackup` and `loadCurrent` call it on main.
- `CloudBackup` is dead: `CloudConfig.iCloudReady = false` (`CloudBackup.swift:3`), so every path returns early.

---

## 5. Image decode and caching

| Path | Decode | Cache | Problem |
|---|---|---|---|
| `ArtLibrary.image` (`ArtLibrary.swift:40-49`), cells | `UIImage(contentsOfFile:)` + `preparingForDisplay()` **synchronously on main during body** | `NSCache` with no count or cost limit | Full-size decode. Images are drawn at 28 to 44 pt. |
| `ArtLibrary.droppedImage` (`ItemArt.swift:40-54`), 1,370 files / 144 MB in `Content/art` | same, tries `.png` then `.jpg` (two stats on a miss) | `NSCache` and a miss cache | Sampled PNGs are 512x512, 512x563, 768x384: about 1 to 1.2 MB of bitmap each, drawn into 40 pt slots (120 px at 3x). |
| `ArtAsset.uiImage` (`ItemArt.swift:145-148`) | `UIImage(named:)` first, then droppedImage | system and NSCache | `UIImage(named:)` is a catalogue lookup on every call. Avatars call it 6 to 8 times per body. |
| `FaceSheet` (`FaceSheet.swift:40-60`) | `CGImageSourceCreateImageAtIndex` without `kCGImageSourceShouldCacheImmediately`, then `cropping(to:)` | dictionary of crops, locked | The crops share the undecoded parent. The first face drawn decodes the whole 2576x1438 or 2048x2048 or 1696x2528 sheet (about 15 to 17 MB) on main, and ImageIO can purge and re-decode it later. |
| `AvatarArt.hasInk` (`AvatarView.swift:38-54`) | 32x32 CGContext draw on main, once per name | `NSCache` | Fine. |
| `AnimatedClip` (`AnimatedArt.swift:18-22`) | `FileManager.fileExists` on every body evaluation of a large `ItemArt` | none | A synchronous stat per redraw. |

Avatar cost: `AvatarHead` (`AvatarView.swift:147-160`), the "one small round avatar, for every list, row, picker cell", renders a full `HalfBodyAvatar` at 1.6 times the slot. That is up to 6 image layers (back outfit, back hair, base, face, outfit, front hair), each a 512x563 bitmap, plus a `LinearGradient` mask on the face and two `colorMultiply` passes. It then offsets and clips. A staff roster of 20 people composites about 120 full-size layers on every redraw. No flattened cache exists.

What is not there: no downsampling (`CGImageSourceCreateThumbnailAtIndex`), no background decode, no prewarm of the next screen's art, and no cost limit (so under memory pressure the caches can drop and decode again mid-scroll).

---

## 6. Screens, ranked by likely redraw cost

1. **Company page** (`CompanyDetailView.swift:56-90`). `SegmentPager` is a paged `TabView` (`SegmentPager.swift:23-37`) that builds Overview, Team, Manage, Sales and Stats at once. Each is a `ScrollView{VStack}` full of engine reads that are not memoized (`companyHealth`, `tradeName`, `cityName`, `availableSections`, `JointVenturePartnersCard.applies`, `CompanySoftwareSection.applies`). The header computes `companyHealth` again (line 84) and uses the `.ultraThinMaterial` header (see 7). Any publish re-runs all five pages.
2. **Home** (`CompaniesView.swift:17-58`, `HomeView.swift`). About 20 store observers. The healths are memoized but re-sorted on every body (line 24). `NetWorthCard` builds a 365-point `LiveSparkline` path with a `DrawInOnce` mask. `HomeGoalStrip` (`HomeGoalStrip.swift:13,17`) calls `missionEntries` for every period, `GoalsFeed.next` and `openGoalClaims` (which calls `claimableGoals(now: Date())`) on every body, none of them memoized. `NextDayDock` has two `.shadow` blurs over the scrolling page. `AdGoldBubble` runs a 1 s `TimelineView`. `HomeWorldStrip` reads `StoreSession` and the store. Each `CompanyRow` observes the store and calls `engine.companyLogoID` twice.
3. **Phone home** (`PhoneHome.swift`). `FixedScreen` uses a `GeometryReader`, a preference measure and `scaleEffect` (`ScreenKit.swift:28-90`). `gateState(app)` runs `launcherState` with `deskWaitingNow` (an engine call, not memoized) twice per icon per body (`PhoneHome.swift:13, 31, 64-67`). Every icon has `draggable` and `dropDestination`.
4. **Any screen 3 or more deep.** Every `CompanyRouteDestination` in the stack observes the store and recomputes `backdrop` (`CompanyRouteDestinations.swift:10-21`; for `.entity` it calls `GroupEntities.cached`). The cost grows with depth.
5. **Inbox** (`InboxView.swift:112-170`). It uses `List`, which is lazy (good). `filtered(e)`, `blocks`, `payrollAlerts()` and the tutorial guide are recomputed on every body. There are swipe actions on each row and an animation keyed on `list.count`.
6. **Staff rosters, hire flows, worker profile.** `AvatarHead` and `FaceSheet` faces per row (section 5). `HireOnePage.swift` has 10 `ForEach` and no lazy stack.
7. **Customise and avatar pickers** (`AvatarPickers.swift`, `CustomiseView.swift`). These use lazy grids (good), but every cell is a full layered avatar.
8. **Cabinet** (`CabinetView.swift:325-380`). `CardMotion` runs a 20 fps `TimelineView` per card. The `aurora` case re-renders `.blur(radius: 22)` and `.blendMode(.plusLighter)` every frame for every visible card. It is "paused" only on `onDisappear`, not when scrolled off inside a lazy grid that keeps the cell.
9. **Box opening and loot reveal** (`LootReveal.swift:144, 297, 414`). A 60 fps `TimelineView` with `GeometryReader` and a shadow whose radius animates (width times 0.18 for epic). It is capped at 60 Hz by the missing plist key.
10. **Market** (`MarketOverview.swift` uses 6 memos, which is good). `ExchangeLivePage` (`MarketExchangeLive.swift:81-85`) polls every 15 s and computes `Valuation.companyValue` for every open company on main for each poll.
11. **Auctions** (`AuctionsApp.swift:43-49, 223, 259, 331`). It polls `refreshAuctions` every 2 s and runs three 1 s `TimelineView`s inside rows.
12. **News, Atlas, AirStay, TechPro, Marketplace, Luxury** (the outside apps). Opening one flips the window colour scheme (see 8). `NewsView.swift` has 3 ScrollViews and 7 `ForEach` with no lazy stack.
13. **World countries** (`WorldCountries.swift`: 11 `ForEach` in one non-lazy ScrollView) and **Club** (`CompanyClub.swift`: 10 `ForEach`, non-lazy).
14. **Goals** (`GoalsApp.swift:99-101, 119`). `onAppear` runs `refreshSeason` and `syncMissions` (which copies the engine and runs missions twice: `GameStore+Missions.swift:9-16`), then a 0.35 s `asyncAfter` scroll.
15. **Season pass** (`SeasonView.swift:42, 123`). A `.ultraThinMaterial` background (live blur) and a 0.15 s delayed `scrollTo` with a smooth animation on open.

Not read in full: the Group tab internals (`GroupStructureTab`, `GroupBoards`), the Store tab (`StoreApp`, `StoreFeatured`, `StoreLook`), `ReportsView` and the Accounting lists. Grep shows the Store tab uses lazy stacks and 60 s periodic timelines, and Group uses the `groupEntities` memo. They are probably lighter than the list above.

---

## 7. Scroll performance risks

- **Live blur on almost every pushed screen:** `AppScreen` puts `Rectangle().fill(.ultraThinMaterial)` behind the header whenever the palette is `.game` (`NewLook.swift:414`), and 89 `.appScreen(` sites exist. Every scroll frame re-samples the backdrop under the header. This contradicts the shipped release note ("no live blur or heavy shadows") and the comment in `Glass.swift:3-4` that removed blur for exactly this reason.
- **Non-lazy lists:** 106 `ScrollView` and 39 lazy stacks. `ScrollScreen` (`ScreenKit.swift:8-26`, 20 uses, plus `PhonePageScroll`, 19 uses) is `ScrollView { VStack }`, so everything inside is built and laid out up front. That is fine for short pages and costly for rosters, countries, club or news.
- **`GeometryReader` in layout roots:** `FixedScreen` measures through a preference and rescales on every change. Home wraps its whole `ScrollView` in a `GeometryReader` (`CompaniesView.swift:76-83`) plus another one for safe-area insets (`46-50`). There are 48 `GeometryReader` uses overall. Most are in containers, not rows.
- **Shadows:** 17 `.shadow` calls, mostly in Store and popups, plus two on the floating Next Day dock that sits over the scrolling Home. `.elevation()` is a no-op (`Theme.swift:263`), so the cards themselves are flat.
- **`SegmentPager` paged TabView** inside a `NavigationStack` inside a pushed screen: a horizontal page `UIScrollView` with a vertical ScrollView per page, and all pages live.
- **Per-row store observers:** `CompanyRow`, `NewMarker` and `NewGroupMarker` (`NewMarker.swift:83, 111`) observe the store, so any publish during a scroll (a marker flush every 1.2 s while new items are on screen) re-evaluates every visible row.

---

## 8. Things that make a transition hitch

- **Tab switch rebuilds the tab.** `TabPager` (`TabPager.swift:16-24`) shows only the selected tab with `.id(tab)`, which throws away the whole NavigationStack and rebuilds it. There is no transition between tabs, only a hard cut. The comment says this was done so a store change redraws one tab, not five: a workaround for the observation model in section 2.
- **Home `onAppear` work on every return:** `store.refreshPending(); store.endVisits(); store.syncAdminLevels()` (`CompaniesView.swift:51`) and `store.syncMissions()` (`HomeGoalStrip.swift:21`). `refreshPending` calls `pendingReportDigest`, `takeCelebrations`, `queueNotices` and `queueUnlocks`. `syncMissions` runs the mission sync on a copy and again for real. `HomeSummary.task` calls `streak.openToday()` on every rebuild (`HomeView.swift:45-48`).
- **Opening a phone app:** `openApp` mutates the engine (`noteVisit`, line 858), which means a full publish and a memo wipe. Then the push builds the whole app (`PhoneAppContent`) under `AppLaunchSplash`, a 500 ms overlay (`AppLaunchSplash.swift:34-38`). The splash hides the build but does not prevent it: the push animation and the heavy first layout happen in the same frames. `markSeen(app)` runs in `onAppear` (`PhoneAppScreen.swift:58`): it rebuilds `visitFresh` through `freshItemIDs`, which for Competition walks rival rows and 30 review lines per company, and publishes `seenMarks` and `visitFresh`.
- **Light-palette apps flip the window colour scheme mid-push.** `OutsideScreen` sets `.preferredColorScheme(.light)` and `LightStatusBar` (`OutsideChrome.swift:16-35`) toggles `StatusBarScheme.shared.light` in `onAppear`. `LedgerApp` observes it (`LedgerApp.swift:9, 65`) and re-applies `.preferredColorScheme` at the window root, so the whole app, including the screen sliding away, re-renders with a new colour scheme during the transition. It flips back on the pop.
- **Popups appear a run-loop turn late and render twice.** `PopupRegistration` defers `sync` with `DispatchQueue.main.async` and upserts on every `updateUIView` (`PopupHost.swift:141-196`). While a popup is active, every store change re-upserts its `AnyView` closure, which republishes `PopupHost.entries` and redraws `PopupHostLayer`. The popup transition is one generic 0.2 s fade with a 0.94 scale for every popup (`PopupHost.swift:103-117`).
- **Load to Home is a hard cut.** `RootView` swaps a plain `ProgressView` for `GameShell` (`RootView.swift:20-23`) with no transition.
- **Delayed scroll hacks on open:** Goals (0.35 s), Season (0.15 s), LevelLadder, Inbox and GroupView (0.35 s `asyncAfter`). The content visibly jumps after the screen lands.
- **Zoom transitions are built but switched off.** `ZoomSource` and `ZoomDestination` (`CompanyRouteDestinations.swift:72-112`) apply only when `UserDefaults "ledger.zoomOn"` is true, and nothing sets it. This is dead code unless someone flips it by hand.
- **Counting figures tick at 30 fps.** `CountedFigure.count` loops on `Task.sleep(33 ms)` (`CountedFigure.swift:66-72`), even though `CountingText` is already `Animatable` and could be driven by `withAnimation` at display rate.

---

## 9. Launch path, from process start to first interactive frame

1. `LedgerApp.init` (`LedgerApp.swift:15-41`): UIKit appearance proxies, `Entitlements()` (decodes the cached snapshot from `UserDefaults`), `PurchaseManager`, `AdCoordinator`, `OnlineSession`.
2. `@StateObject GameStore()` (`GameStore.swift:248-279`): `SaveStore` init creates 3 directories, `hasSave()`, `UpdateMarks.load("seen")` decode, `ProfileStore` static decode, and first touch of `StoreSession.shared`, which builds the backend and decodes `ServerStoreCache` (`StoreSession.swift:73-85`). `isLoadingSave = true`.
3. First frame: `TermsView` (first run) or a bare `ProgressView` on the page colour. The system launch screen is a plain colour (`INFOPLIST_KEY_UILaunchScreen_BackgroundColor`). There is no branded launch moment.
4. `.task { await store.loadInitialSave() }`: a detached triple-pass decode of the save (good), then **back on main** `start(with:)`. That runs `GameEngine.loadResources()`, which parses `trades.json` (207 KB), `tables`, trade tuning, `countries.json` (112 KB) with the city market overlay, `events.json` (107 KB) and the marketing tables into `JSONValue` and builds the catalogue (`TradeCatalog.swift:29-35`, `CountryBook.swift:23-28`, `EventLibrary.swift:65-68`). None of it is cached between calls: `newGame` and `switchCareer` parse everything again. Then the `GameEngine.init` migrations (`refreshNames`, `backfillCostBases`, `HeldMoney.normalise`, `SupplyMigration.run`), `recordDay` when history is missing, `ProfileStore.adopt` (an engine update and a JSON encode), `engine = e` (`SeasonModel.activate`) and `resetNavigation` (about 15 published assignments).
5. `syncPlayerCompanies()`: an `act`, so another publish and a save.
6. In parallel on the main actor: `purchases.start()`, `OnlineWiring.install` + `online.start()` + `OnlineDirectoryCache.refresh` + a second `syncPlayerCompanies()`, presence and push registration.
7. First Home frame: `CompaniesView` computes `companyHealth` for every live company, the net worth valuation, the 365-day series, suggestions, badges and missions. All memos are cold.

Estimated time to an interactive Home on a mid-game save: the resource parse plus migrations is probably 100 to 300 ms on main after the file read, plus the cold first Home render. Unmeasured.

---

## 10. What PerfLog measures, and earlier speed work

`Design/PerfLog.swift` holds only `TabSwitchTimer`: in DEBUG builds it records an `OSSignposter` interval "TabSwitch" from `selectTab` to the new tab's `onAppear` plus one main-actor turn, and logs milliseconds. Nothing else is instrumented: not the day advance, not pushes, popups, image decode or launch. Release builds measure nothing.

Earlier speed work, from code comments and the history:
- `f99a2e06` "Faster renders": `TidyMoney` regexes compiled once with a cache; `GameStore.memo` for whole-game reads; item markers write `seenMarks` once per screenful; `TextStepStyle` sizes come from a table instead of a `ScaledMetric` per Text; `FixedScreen` cannot flip between two scales; the Claim pulse stops while Home is hidden; art cells are decoded once.
- `a282c8c3` release note: no live blur or heavy shadows (`Glass.swift` became flat), only the open tab is drawn (`TabPager`), no animations in Low Power Mode (`RootView.swift:46`, `PowerMode`), swipe between sub-tabs.
- `ChipFlight` was split out of the store. The initial save loads off main (`GameStore.swift:311`). `droppedImage` decodes once (`ItemArt.swift:50`). Glyph paths are parsed once (`NewLook.swift:73`). The cabinet card motion is capped at 20 fps (`CabinetView.swift:325`). Reports are decoded once per game change (`ReportsView.swift:49`).
- `634ba78d` "home tab no redraw".

All of this treats symptoms of the single-store model (fewer computations per redraw, fewer tabs alive) rather than reducing what each change invalidates.

---

## 11. Other findings

- `TARGETED_DEVICE_FAMILY: "1"` (`project.yml:112`): the app is **iPhone only**. On iPad it runs in compatibility mode, and orientation is portrait only (line 120). `SidebarShell` (`RootView.swift:98-130`) and every `sizeClass == .regular` branch (Home `CompanyTable`, sort menu, `NetWorthCard` 64 pt chart) never show on a device. The brief's "iPhone and iPad" is not true of the build.
- `returnInfo`, `returnTab` and `returnToOrigin` are stubs (`GameStore.swift:757-759`), so `ReturnLine` (`NewLook.swift`) never shows. `open(_:on:)` is deprecated, and a stray `@available(*, deprecated…)` attribute sits on `clearStack` (`GameStore.swift:833-835`).
- `GoldPulse` is a no-op modifier (`MotionFinance.swift:27-30`), and `.elevation()` is a no-op (`Theme.swift:263`).

---

## 12. Changes ranked by fluidity bought

| # | Change | Gain | Risk |
|---|---|---|---|
| 1 | Add `CADisableMinimumFrameDurationOnPhone: true` under `info.properties` in `project.yml` | Every animation, scroll-linked effect and `TimelineView(.animation)` goes from 60 to 120 Hz on ProMotion iPhones | Very low. Uses more battery during animation, and `LootReveal`'s explicit 1/60 interval stays at 60 until raised. |
| 2 | Run the day off main: `Task.detached` on the engine copy, apply the result in one main-actor assignment, block `act()` while `isAdvancing`, and replace the 350 ms sleep with real choreography that plays while the engine works | Removes the biggest single hitch; the day itself can animate | Medium. Needs a `Sendable` audit of `GameEngine`/`NeedsMemo`, an action lock during the day, and care with the `Task` that syncs online stores. Determinism does not change. |
| 3 | Split UI state out of `GameStore`: popups and queues (`notices`, `outcomes`, `redAlerts`, `celebrationQueue`, `unlockQueue`, `reportSheet`, `dailySheet`, `rewardReveal`, `workerPopup`, `errorText`, `decisionPopup`), navigation (`tab`, `stacks`, `rootTokens`, `appRequest`, `previousTab`) and markers (`seenMarks`, `visitFresh`), each in its own `@Observable` | A toast, a push or a marker flush stops redrawing game screens | Medium. Mechanical, but touches many call sites. Navigation bindings move. |
| 4 | Move `GameStore` to `@Observable` (`@Environment(GameStore.self)`) | Per-property tracking: views that read only `tab` or `notices` stop redrawing on engine writes | High on its own: 375 sites, and `engine` is still one property that almost every view reads, so the gain only arrives together with #5 |
| 5 | Precomputed, `Equatable` view models per screen (`HomeModel`, `CompanyPageModel(id)`, `PhoneGridModel`), built once per engine change (off main after #2), with children taking values instead of `engine: GameEngine` | Bodies become cheap, and SwiftUI can skip unchanged children (today 0 views are equatable and 132 take the whole engine) | Medium to high: a large refactor, best done screen by screen starting with Home and Company |
| 6 | Make `SegmentPager` build only the selected page (plus the neighbour during a drag) | Company page work drops by about 5x | Low to medium: the swipe feel must be kept |
| 7 | Image pipeline: downsample to the slot size off main, cache by name and pixel size with an `NSCache` cost limit, prewarm on push; decode `FaceSheet` sheets with `ShouldCacheImmediately` off main and store small crops; flatten `AvatarHead` to one cached bitmap per look and size | Smooth rosters, pickers and first draws; less memory | Low to medium. Placeholders must fade in, not pop. |
| 8 | Stop flipping the window colour scheme for light apps: use status bar style per hosting controller, or `toolbarColorScheme`, and keep `preferredColorScheme` fixed | Removes a full-app re-render mid-push | Low |
| 9 | Replace `.ultraThinMaterial` in the `AppScreen` header (and in `SeasonView`) with an opaque gradient | No per-frame backdrop blur during scrolls on 89 screens | Low. Slight look change. |
| 10 | `PopupRegistration`: upsert only when key, active or priority change, and register synchronously | Popups appear on the same frame and render once | Low to medium: the reason for the async hop (updates during view update) needs a replacement such as `onChange` |
| 11 | Remove the `onAppear` mutations: make `act()` a no-op when state is unchanged; run `syncPlayerCompanies` only when the list differs; call `refreshPending`, `syncMissions` and `syncAdminLevels` after a day or a claim, not on every Home rebuild; stop recording visits through `engine` | Quieter tab switches and pushes, fewer memo wipes and saves | Low |
| 12 | Keep tabs alive (rebuild only on a root-token change) once #3 to #5 make hidden tabs cheap; then add a real cross-tab transition | Instant tab switches and a hand-made tab transition become possible | Medium: only safe after the observation work |
| 13 | Cache `GameEngine.loadResources()` statically and run `start(with:)` off main; add a branded launch-to-Home transition | Faster launch and new game; a deliberate first frame | Low |
| 14 | `CountedFigure`: drive `CountingText` with `withAnimation` instead of a 33 ms sleep loop; remove the animated `seenMarks` publish | 120 Hz counting; no app-wide animated transaction | Low |
| 15 | Instrument with signposts for the day advance (engine, apply, first frame after), push to first frame, popup show, and image decode, in Release too behind a flag | Turns every estimate here into a number | Very low |
| 16 | Wrap backgrounding `saveNow` in `beginBackgroundTask`; never `flush` on main elsewhere (switch career, restore) | No main-thread encode stalls | Low |
