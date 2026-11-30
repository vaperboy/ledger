# Stage 8 (part a). The phone, Bank and the built-in apps

## What the player gets (five lines at most)

- The Phone tab is a gold phone home screen: the game's day and date, three live widgets (bank balance, next bill, market mover) and one family of tinted-glass icons with live badges; an icon grows into its app and Back shrinks it home, with no splash card.
- The Bank is a private bank in black and gold: the balance is the hero with its glowing chart, accounts are cards, every loan is a card whose repaid ring fills, statements are a clean ledger with a running balance.
- Taking a loan is three steps in one sheet ending in "Hold to sign", then the gold Approved moment; paying a loan down rolls both figures and a paid-off loan is sealed "Paid".
- News is a dark front page with a real lead story whose stories slide in; in Rankings your row slides past the players you overtook while your rank rolls; Reviews stars fill one by one.
- Desk, Activity, Expand abroad, Weather and the money-people cards stop being web forms: no system menus, steppers, disclosure triangles or checkboxes, every figure rolls, every control answers with the stage 2 feel.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 8.1 The phone and opening an app. Chosen: **A phone home screen in gold**. It stays a phone home screen: one family of icons on tinted glass with live badges, the game clock and date, and small widgets at the top (bank balance, next bill, market mover). An icon grows into its app with its colour flooding the header (2.2); Back shrinks it home. Remove `AppLaunchSplash`.
- 8.2 Bank and money apps. Chosen: **A private bank in black and gold**. Balance as the hero with its chart, accounts as cards, loans as cards with a repaid ring that fills, statements as a clean ledger with a running balance. A loan ends in a gold card moment (Approved) with the amount rolling into the balance. Transfers show both figures rolling in opposite directions. The forest-and-cream palette goes.
- 8.5 World, news, rankings, friends. Chosen: **Rooms with their own light**. Each World room keeps its own accent on the same dark glass and grows open from its tile. Votes and decrees get small drawn moments (a ballot folding into the box, a seal on a decree). News is a front page with real hierarchy and stories sliding in. In Rankings the player's row slides past those overtaken while the rank rolls. Gifts travel to the friend's avatar. No world map.
  (This stage carries out only the News and Rankings sentences of 8.5. The World rooms, votes, decrees, friends and gifts belong to the World part of stage 8.)

Reading of "the game clock": the engine has no hour of the day, so the phone shows the game's day (weekday, date, "Day 2 of 7"), never the real-world time. The real clock goes.

## Depends on, and what depends on it (stage and package ids)

Depends on:
- Stage 0: `TestHooks` and `TestHookRunner` (`native/App/Ledger/Core/TestHookRunner.swift`, package 0-C2) with `-ui-open`, `-ui-event`, `-ui-slow`, `-ui-reduce-motion`; the filmstrip pipeline (`native/App/LedgerUITests/FilmTests.swift`, `film-list.txt`, 0-E); the screenshot sets (0-F); deployment target iOS 18 (0-A).
- Stages 1 and 2: every DESIGN.md name used below exists: tokens (`MB.*`, `MBAccent`, `PhoneApp.mbAccent`), type (`mbText`, `MBTextRole`, `MBMoneyFormat`), surfaces (`MBGround`, `mbCard`, `mbWell`, `mbFeatureCard`, `mbGlassCard`), components of DESIGN.md section 6 (`mbScreen`, `MBScroll`, `MBHeader`, `MBSegmented`, `MBRow`, the button styles, `MBHoldButton`, `MBChip`, `MBPill`, `MBStatusPill`, `MBSeal`, `MBBadge`, `MBMoney`, `MBHeroFigure`, `MBRollingFigure`, `MBDeltaLabel`, `MBGlowChart`, `MBSparkline`, `MBRingGauge`, `MBBarSlots`, `MBTermCapsules`, `MBCardGrid`, `MBPortrait`, `MBCrestWell`, `mbSheet`, `mbSheetFooter`, `mbConfirm`, `MBEmptyState`, `MBSkeletonCard`, `MBSlider`, `MBStepper`, `MBField`, `MBAppIcon`, `MBNewDot`), the motion kit (`MBMotion`, `mbStagger`, the named animations of 7.2, `MBAmbient`), and stage 2's grow pieces in `Design/Motion/MBGrow.swift` (package 2-J: `mbGrowSource(_:)`, `mbGrowDestination(_:)`, `MBGrowRegistry`, `mbPageUnder(_:)`, `mbTravelSource(id:text:)`, `mbTravelTarget(id:font:)`, `\.mbZoomNamespace`; 2-J also deleted `AppLaunchSplash` and `ZoomSwitch`), `MBHaptics`/`MBFeel` and `MBSound`/`MBSoundCue`, icons (`MBIcon`, `MBIconView`). If one of them is missing when this stage starts, stop and build it first exactly as DESIGN.md specifies it; it is not this stage's to redesign.
- Stage 3: `GameStore` is `@Observable` and read with `@Environment(GameStore.self)` (3-B); `protocol ScreenSummary` and `GameStore.summary(_:_:)` in `native/App/Ledger/Core/ScreenSummary.swift` (3-B); `GameEngine: Sendable` (3-A); the image loader (3-E1); no window colour flip (3-I).
- Stage 5: `MBEventCenter` (`post(_:)`, `stage`), `MBEvent`, `MBToast` routing of `GameStore.show(_:tone:)` and `GameStore.tell(_:_:tone:)`, `MBMomentStage`/`MBMomentCard` with layout `.contract`.
- Stage 6: the coach anchors (`.coachAnchor(...)`) are kept as calls; stage 6 replaces what they feed (`MBSpotlight`). Settings (`SettingsView`) keeps its `.appScreen` line in `PhoneAppContent` until stage 6 changes it.

Depended on by:
- Stage 8, brand-apps part (decision 8.3, package 8b-H needs 8a finished): uses the splash-free `PhoneAppScreen`, the grow-from-icon open, the header help button (`\.mbHeaderHelp`) and `MBAppIcon` in receipts; it relies on 8a-A deleting `PhoneApp.outsidePalette` and `PhoneApp.splashPalette` before it deletes the brand palettes. Stage 10 deletes `Features/Phone/OutsideChrome.swift` and `Design/OutsidePalettes.swift` (this stage removes News, the last `outsideScreen` caller in this slice).
- Stage 8, Market part (decision 8.4): keeps calling `FundManagerCard(engine:)` (signature unchanged by 8a-F); its Market Invest tab is the target of the Bank's Investments card (8a-B).
- Stage 8, World part (decision 8.5): restyles `GovernmentNewsSection`, which 8a-I keeps calling as `GovernmentNewsSection(engine: e)` inside the News pages.
- Stage 6: rebuilds `PlanStatement` inside the one founding flow.
- Stage 10: deletes `Design/PhoneKit.swift` (`CardSection`, `HeroFigure`, `NoteCard`, `RowLine`, `LinkLabel`, `FigureCard`, `GreyOutlineButtonStyle`, `PhonePageScroll`) once no caller is left, and gives the main screens of this stage their own empty-state drawings (`empty<ScreenName>`).

## Work packages

Rules for every package:
- Code comments say what and why in one or two lines. Never name a stage, a package, a plan, a request or a decision in code.
- Before every push run `swiftc -parse` on each changed app file. The app compiles only on macOS CI: batch pushes, one CI run per package group (see Order). Local commits only; the lead integrates and pushes to the polish branch.
- Keep every existing `accessibilityIdentifier` named in a package (UI tests and tours read them). New identifiers are listed where they are added.
- No view `body` calls `GameEngine`. Each screen reads one summary through `store.summary("<key>") { <Name>Summary.make($0) }` (stage 3-B). Every summary type is a `struct` conforming to `ScreenSummary`, named `<Screen>Summary`, with `static func make(_ e: GameEngine) -> <Screen>Summary`, and holds only values (numbers, strings, ids, `Currency` (made `Equatable` by 8a-A step 1), small arrays). Child views take the summary or a part of it, conform to `Equatable` and are wrapped in `.equatable()`.
- No `Haptics.*`, `Motion.*`, `PressableStyle`, `moneyFlash`, `moneyTravel`, `Theme.*`, `OutsidePalette`/`P.*`, `Font.*`, `.font(.system`, `Color(hex:`, `GlyphView`, `LedgerGlyph`, `Menu(`, `Stepper(`, `Toggle(`, `DisclosureGroup(`, `ProgressView(`, `.centerSheet(`, `.confirmAction(`, `.hostedPopup(` remains in a file this stage rewrites. Old shared components (`CardSection`, `LedgerRow`, `FlatRow`, `SharpTable`, `StatStrip`, `KeyFigures`, `SegmentedPill`, `SegmentPager`, `EmptyState`, `Card`, `IconCircle`) are replaced by the DESIGN.md component named in each step; they are not deleted here (other screens still use them).
- Money text: `MBMoney` for a static amount, `MBRollingFigure` for one that can change, both formatted by `MBMoneyFormat` with the `Currency` the old code used (`e.homeCurrency`, or the company's `e.currency(for:)`). No `tidyShort`/`tidyDisplay`/`store.short`/`store.money` text in rewritten views except inside a summary's `make` for sentences (captions that contain an amount inside words).
- "Toast" below means: call `store.show(text, tone:)` or `store.tell(title, text, tone:)` exactly as today; stage 5 renders it as `MBToast` with its own haptic and sound. A package never plays a haptic or sound for a toast it posts.

---

### 8a-A. Phone home, the icon family and opening an app

- Goal: the phone feels like a gold phone: the day and date, three live widgets, one family of tinted-glass icons with badges, and an icon that grows into its app with no splash card.
- Files:
  - Create: `native/App/Ledger/Features/Phone/PhoneHomeSummary.swift`, `native/App/Ledger/Core/Reminders.swift`
  - Change: `native/App/Ledger/Features/Phone/PhoneHome.swift` (rewrite), `native/App/Ledger/Features/Phone/PhoneAppScreen.swift`, `native/App/Ledger/Features/Phone/PhoneApps.swift`, `native/App/Ledger/Features/Phone/PhoneAppHelp.swift`, `native/App/Ledger/Core/UpdateBadges.swift`, `native/App/Ledger/Core/GameStore.swift` (only the additions and deletions named in steps 4 and 10), `native/App/Ledger/Core/TestHookRunner.swift`, the file that declares `enum NavRoute` (`native/App/Ledger/Design/Navigation/NavigationRoutes.swift`; `native/App/Ledger/Design/NavigationRoutes.swift` if stage 2 has not moved it), `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`, `native/App/Ledger/Design/Motion/MBGrow.swift`, `native/App/Ledger/Design/Components/MBScreen.swift`, `native/App/Ledger/Design/OutsidePalettes.swift` (only the `extension PhoneApp` block, step 7)
  - Delete: `native/App/Ledger/Core/PhoneAlerts.swift` (its live part moves to `Reminders.swift`); `native/App/Ledger/Design/AppLaunchSplash.swift` only if 2-J left it in place
- Build:
  1. `PhoneHomeSummary.swift` (NEW): `struct PhoneHomeSummary: ScreenSummary` with:
     - `dayTitle: String`: weekday short name, day number, month short name, from `GameCalendar.date(week: e.state.week, dayOffset: e.state.day)` (the same call `PhoneHome.dateLine` uses today), for example "Tue 2 Feb". Weekday short names `["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]` indexed `d.weekday % 7`; month short names `["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]` indexed `d.month % 12`.
     - `dayLine: String`: `"Day \(e.state.day + 1) of 7 · \(d.year)"`.
     - `currency: Currency` = `e.homeCurrency`; `balance: Double` = `e.state.accountBalance`; `balanceSpark: [Double]`: walk `e.state.statement` from the start (newest first), keep the first `balanceAfter` seen for each `week * 7 + day`, stop after 14 distinct days, reverse to oldest first.
     - `bill: PhoneBillLine?` (NEW nested struct: `title: String`, `amount: Double`, `whenText: String`, `isDue: Bool`) from `e.financeOverview().upcoming.first`: `title` = `o.title.tidyText`, `amount` = `o.amount`, `whenText` = `"today"` when `o.daysAway <= 0`, `"tomorrow"` when 1, else `"in \(o.daysAway) days"`; `isDue` = `o.daysAway <= 1`.
     - `mover: PhoneMoverLine?` (NEW nested struct: `title`, `detail`, `text`, `isGain: Bool`) from `e.marketMovers(limit: 1).first`: `title` = `m.title.tidyText`, `detail` = `m.detail.tidyText`; `text` = for `.marketShare` `String(format: "%+.1f pts", m.change * 100)`, for `.investment` `String(format: "%+.1f%%", m.relativeChange * 100)` with U+2212 in place of a leading hyphen; `isGain` = `m.isGain`. `nil` when the Market app is locked (`PhoneApp.market.launcherState(e, waiting: false)` is not `.open`).
     - `gates: [PhoneApp: GateVisibility]`: `app.launcherState(e, waiting: false)` once per app in `PhoneApp.launcher`.
     - `deskWaiting: Bool` = `e.deskWaiting(realDay: GameStore.calendarDay())`.
     - `static func make(_ e: GameEngine) -> PhoneHomeSummary`. Key `"phone.home"`.
     - `Currency` (engine, `Countries/Currency.swift:20`) is not `Equatable`, and every summary of this stage holds one. Add in this file, once for the whole stage: `extension Currency: @retroactive Equatable { public static func == (a: Currency, b: Currency) -> Bool { a.country.currencyCode == b.country.currencyCode && a.rate == b.rate } }` with the comment `// Summaries compare the currency they format with; code and rate identify it.` The currency code text is `currency.country.currencyCode`.
     - `GateVisibility` must be `Equatable` for the summary; it already is compared with `==` in `PhoneApps.swift:222`. If it is not `Sendable`, add `extension GateVisibility: @unchecked Sendable {}` in this file with the comment `// A plain enum of strings; safe to keep in a summary.`
  2. `PhoneHome.swift` (rewrite). Keep the `NavigationStack(path:)` binding, `.companyRouteDestinations()`, `PhonePath` and `PhoneLayout` exactly as they are. The `home` view:
     - Reads `let s = store.summary("phone.home", PhoneHomeSummary.make)` and `let badges = store.phoneBadges`. With no engine, `s` is nil: show the grid with every app open and no widgets and no date (today's no-engine behaviour).
     - Final state per app: `let waiting = (badges[app] ?? 0) > 0 || (app == .desk && s.deskWaiting)`; `state = (waiting && app != .admin) ? .open : s.gates[app] ?? .open`; apps whose state is `.hidden` are not shown. This replaces `gateState` (no engine call per icon).
     - Layout, inside `MBScroll` (side padding `MB.Space.page`, max width 560), background `MBGround()`, bottom inset `MB.Space.tabBarClearance`, navigation bar hidden, `.id(store.rootToken(.phone))`, `.onAppear { store.endVisits() }`, identifier `phone-home` (all kept from today):
       1. Day block, top padding `MB.Space.xl`, leading aligned: `Text(s.dayTitle).mbText(.heroFigure)` and under it `Text(s.dayLine).mbText(.caption)`. One accessibility element: "Tuesday 2 February, day 2 of 7". No `TimelineView`, no real clock.
       2. Widgets, `MB.Space.l` below, as an `MBCardGrid` with items in this order: `"w.balance"` `.half`; `"w.bill"` `.half`; `"w.mover"` `.full` `.strip` (only when `s.mover != nil`).
          - Balance widget (`PhoneBalanceWidget`, NEW private view): `mbCard()`; top row `MBAppIcon(app: .bank, size: 28, badge: nil)` and `Text("Bank").mbText(.caption)`; then `MBRollingFigure(value: s.balance, currency: s.currency, role: .cardFigure, kind: .amount)`; bottom-right `MBSparkline(points: s.balanceSpark, tone: (s.balanceSpark.last ?? 0) >= (s.balanceSpark.first ?? 0) ? .gain : .loss)` 64 x 30, hidden from accessibility. Accessibility: one element "Bank balance, <spoken amount>". Identifier `phone-widget-bank`.
          - Bill widget (`PhoneBillWidget`, NEW private view): `mbCard()`; top row `MBIconView(.calendar, size: MB.Icon.s, color: MB.brass)` in a 28 pt `mbWell` circle and `Text("Next bill").mbText(.caption)`; with a bill: `Text(bill.title).mbText(.name).lineLimit(1)`, `MBMoney(amount: bill.amount, currency: s.currency, role: .rowFigure, kind: .cost)`, `Text(bill.whenText).mbText(.caption)`; when `bill.isDue`, `MBStatusPill(text: "Due", state: .tight)` at the top-right. Without a bill: `MBIconView(.check, size: MB.Icon.s, color: MB.gain)` and `Text("No bills due").mbText(.caption)`. Identifier `phone-widget-bill`.
          - Mover widget (`PhoneMoverWidget`, NEW private view): `mbCard()` in a row: `MBAppIcon(app: .market, size: 28, badge: nil)`, title `name` and detail `caption` (one line each), trailing `MBPill(text: mover.text, direction: mover.isGain ? .up : .down)`. Identifier `phone-widget-market`.
          - Taps: balance and bill widgets open the Bank, the mover widget opens the Market, each through step 4 with `slot: "widget"`. The widget card uses `MBPressStyle`.
       3. Icon grid, `MB.Space.xl` below: `LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: 4), spacing: MB.Space.l)`. Each cell: `MBAppIcon(app: app, size: 60, badge: badges[app] ?? 0)` (locked state when `state` is `.locked`; the 6 pt `MB.brassHi` "something new" dot instead of a count when `app == .desk && s.deskWaiting` and the badge is 0), the label `Text(app.title).mbText(.micro, color: MB.inkSoft).lineLimit(1)` (`MB.inkFaint` when locked), 4 pt between icon and label. Keep `.coachAnchor(.phoneBank, enabled: app == .bank)`, `.coachAnchor(.phoneInbox, enabled: app == .inbox)` on the cell and `.coachAnchor(.phoneGrid)` on the grid, the `.draggable(app.rawValue)` and `.dropDestination(for: String.self)` reorder (its animation becomes `withAnimation(MBMotion.enter)`, its haptic `MBHaptics.play(.tick)`). Identifier per icon stays `phone-app-\(app.title)`; accessibility label `app.title`, value "\(n) new" when badged, "Today's question is waiting" for the desk dot, hint "Locked. " + reason when locked.
     - Open tap: `store.zoomSlots[NavRoute.app(app).key] = ""` then `path.append(.app(app))`. No haptic at the tap (`mbGrowDestination` plays `open` when it settles, DESIGN.md 7.4). The icon carries `.mbGrowSource(.app(app))` and its label `Text` keeps `.mbTravelSource(id: "name-app.\(app.rawValue)", text: app.title)` (both added by 2-J on the old `AppIcon`). The `home` root keeps `.mbPageUnder(.phone)` (2-J).
     - Locked tap: `MBAppIcon`'s own locked response (the `shake` and the `refuse` haptic and sound, DESIGN.md 12.4), then `store.tellLocked(app, reason: reason)` so the reason shows as a toast (tone "n", style "locked", which plays no sound of its own: "Needed from DESIGN.md" item 16).
     - Wake entrance (signature "icons settle from the clock"): the first time `home` appears in a launch (a `static var played = false` on a NEW `enum PhoneHomeEntrance`), the day block, the widget grid and each icon row enter with `rowStagger`: day block index 0, widget grid index 1, icon row r (0-based) index `r + 2`, capped at 12 by `mbStagger`. Later appearances show at once.
     - Unlock sweep (signature "the tile un-greys"): `PhoneLayout` gains `static let seenOpenKey = "phone.seenOpenApps"` and `static func seenOpen() -> Set<PhoneApp>` / `static func markSeenOpen(_ apps: Set<PhoneApp>)` storing a comma-joined string of raw values in `UserDefaults.standard`. When the key is absent, seed it with every app whose state is `.open` and play nothing (an existing player sees no sweep for apps open long ago). On each appearance, `newlyOpen = open apps - seenOpen()`; each icon in `newlyOpen` plays the unlock beats below once, then `markSeenOpen(seenOpen() ∪ newlyOpen)`. An icon in `newlyOpen` also keeps a 1.5 pt `MB.brassHi` rim with shadow `MB.glowHot` (10.4 "Feature unlocked by level") until the app is first opened: keep a second set under `"phone.rimApps"` written when the sweep plays and cleared for an app in `PhoneAppScreen.onAppear`.
  3. `MBAppIcon` is used exactly as DESIGN.md 12.4 specifies (tinted glass, accent glyph, `MBBadge`, locked state). If `native/App/Ledger/Design/Components/MBAppIcon.swift` does not exist, create it exactly per DESIGN.md 12.4 with `extension PhoneApp { var mbIcon: MBIcon }` holding the glyph table of 12.4. No painted `phoneicon.*` art.
  4. Grow slots (the widgets are a second source for an app). In `Design/Motion/MBGrow.swift` give stage 2's `mbGrowSource(_ route: NavRoute)` a second parameter `slot: String = ""` (existing callers unchanged): the id it passes to `.matchedTransitionSource(id:in:)` and registers in `MBGrowRegistry` becomes `route.key + (slot.isEmpty ? "" : "#" + slot)`. In `Core/GameStore.swift` add NEW stored `var zoomSlots: [String: String] = [:]` with the comment `// Which control a route was opened from, so the grow starts from that control.` In `mbGrowDestination(_ route:)` the source id it checks in `MBGrowRegistry` and passes to `.navigationTransition(.zoom(sourceID:in:))` becomes `route.key + suffix`, where `suffix` is `"#" + slot` when `store.zoomSlots[route.key]` is a non-empty `slot`, else empty (read once, with the `grows` flag, when the destination is first built). Icons use `.mbGrowSource(.app(app))`, widgets `.mbGrowSource(.app(.bank), slot: "widget")` and `.mbGrowSource(.app(.market), slot: "widget")`; before pushing, each tap sets `store.zoomSlots[route.key]` to its slot string ("" for icons).
  5. `PhoneAppScreen.swift`:
     - Delete `PhoneBackdrop` and `AppIcon` (replaced by `MBGround` and `MBAppIcon`).
     - `PhoneAppScreen.body`: for every app (Profile included) `PhoneAppContent(app: app)` with `.markerBudget()`, `.environment(\.mbHeaderHelp, app.helpText.map { MBHeaderHelp(title: app.title, text: $0, key: FirstRunFlags.appHelp(app.rawValue)) })`, the existing coach overlay (`Color.clear.frame(height: 88)...coachAnchor(.appHeader, enabled: store.showsApp(app))`), `.onAppear { store.markSeen(app); PhoneLayout.clearRim(app) }` (NEW `static func clearRim(_ app: PhoneApp)` in `PhoneLayout`) and the existing `.onChange(of: store.engine?.state.day)`. Remove `.appFirstOpenHelp(app)` (and `AppLaunchSplash` if 2-J left it).
     - `PhoneAppContent`: `case .desk: DeskApp()` (8a-H adds the screen chrome inside `DeskApp`). Every other case unchanged.
  6. Header help (replaces the polling first-open sheet; signature "the clerk leans in" is not done, see the end). In `Design/Components/MBScreen.swift` add NEW `struct MBHeaderHelp: Equatable { var title: String; var text: String; var key: String }` and environment key `\.mbHeaderHelp: MBHeaderHelp?` (default nil). `MBHeader` reads it: when non-nil and the trailing slot holds fewer than two buttons, it adds `MBRoundButton(icon: .info, label: "What this app does")` as the first trailing button. When `FirstRunFlags.seen(help.key)` is false, a 1.5 pt `MB.brassHi` ring around the button runs the `liveDot` loop (opacity 1 to 0.4, 1.6 s, DESIGN.md 7.8, paused by the 7.8 rules). Tapping it calls `FirstRunFlags.mark(help.key)` and opens `mbSheet(isPresented:title: help.title, detent: .fit)` whose content is `Text(help.text).mbText(.body)` and an `mbSheetFooter` with `Button("Got it")` in `MBPrimaryButtonStyle(size: .regular)`.
     `PhoneAppHelp.swift`: keep `extension PhoneApp { var helpText: String? }` unchanged; delete `AppFirstOpenHelp` and `appFirstOpenHelp(_:)`.
  7. `PhoneApps.swift`: keep `PhoneApp`, `PhoneSection` (it still orders `PhoneApp.launcher`), `GateVisibility.lockText`, `gate`, `levelFeature`, `visibility`, `PhoneUnlocks`, `launcherState`. Run `grep -rn "\.tint\b" native/App/Ledger | grep -v "Features/Phone/PhoneApps.swift"` restricted to `PhoneApp` receivers (`app.tint`, `PhoneApp.<case>.tint`): if the only remaining caller after this package is `Features/Home/NextDayDock.swift:33`, keep `extension PhoneApp { var tint }`; if there is none, delete it. Keep `glyph` and the `extension Glyph` constants (still read by `NextDayDock` and `DeskApp` until those are rebuilt). In `Design/OutsidePalettes.swift` delete the `extension PhoneApp { var outsidePalette: OutsidePalette?; var splashPalette: OutsidePalette? }` block (lines 147-172): its only reader was the splash (checked: `grep -rn "splashPalette\|\.outsidePalette\b"` lists no other use). The rest of that file stays for 8b and stage 10.
  8. `UpdateBadges.swift`: add NEW `static func freshMessageCounts(_ e: GameEngine, marks: UpdateMarks) -> [PhoneApp: Int]` that walks `e.state.inbox` once, computes `app(of: m)` once per message and counts messages with `m.id > (marks.ints["m." + app.rawValue] ?? Int.max)`. `count(_:_:marks:)` gains a parameter `messages: [PhoneApp: Int]` and uses `messages[app] ?? 0` wherever it called `freshMessages(e, app, marks: marks).count`. `phoneBadges` computes `freshMessageCounts` once inside its memo and passes it to every `count` call. `freshMessages` stays for its other callers. `markSeen` is unchanged (it already writes only on change).
  9. `GameStore.swift`, `tellLocked(_:reason:)` (line 682) stays as it is (tone "n", `style = "locked"`); the refusal cue belongs to the icon.
  10. `GameStore.swift:969`: delete `var phoneAlerts: [PhoneAlert] { ... }` (nothing reads it). Create `Core/Reminders.swift` holding the `Reminders` enum moved unchanged from `PhoneAlerts.swift` (with its `import SwiftUI`, `import UserNotifications`, `import GameCore`, `import Simulation`), then delete `PhoneAlerts.swift` (`PhoneAlert` and `PhoneAlerts` go).
  11. `TestHookRunner.swift`: add `TestEvent` case `bankLoanApproved = "bank.loanApproved"` (`changesGame` false): `eventCenter.post(MBEvent(id: "loan.approved.test", level: .moment, family: .dealSigned, title: "Loan approved", text: "Northgate Bank lent you £48,000 over 36 months at 6.40% a year.", amount: 48_000, currencyCode: "GBP", companyID: nil, face: nil, crest: nil, layout: .contract, seal: "Approved", painting: "moment.loan", feel: .momentRise, sound: .momentRise, link: nil, choices: [], messageID: nil))` (get the center the way stage 5 exposes it to `TestHookRunner`). Add route `abroad:<trade id>`: find the first live company of that trade (same lookup as `company:`), `store.selectTab(.company)`, `store.openCompany(id)`, then `store.push(.abroad(id))`. Add route `market:invest`: `store.selectTab(.phone)`, then `store.openMarket(tab: .invest)`.
  12. `NavRoute`: add NEW `case abroad(Int)` with comment `/// Choosing a country to open a company abroad.` and `key` `"abroad.\(id)"`. `CompanyRouteDestination.body`: `case .abroad(let id): AbroadOptionsView(companyID: id)`. `NavRoute.companyID` (if it switches over cases) returns `id` for `.abroad`.
- Beats:

  Wake entrance (first Phone appearance in a launch):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Day block: opacity 0 to 1, y 8 to 0 on `MBMotion.enter` | none | none |
  | 35 | Widget grid enters the same way | none | none |
  | 70 | Icon row 1 | none | none |
  | 105, 140, 175, 210 | Icon rows 2 to 5 | none | none |
  | about 600 | Last row settled | none | none |

  Opening an app (DESIGN.md 7.4; the system drives the container zoom):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Tap; icon or widget sinks to 0.94 (`pressDown`) and releases; push starts | none | none |
  | 0 to 168 | Full-screen flood of the app's `mbAccent.color` at opacity 1.0 | none | none |
  | 168 to 357 | Flood fades to the header flood (accent @22% to clear at 140 pt); title and figure copies travel on `MBMotion.zoom` | none | none |
  | 380 | Destination settles | `open` | none |
  | Back | Shrink into the same icon or widget; page under returns from 1.04 / 0.3 dim | `close` when the pop completes | none |

  Unlock sweep (an app first seen open):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | A grey copy of the icon (saturation 0, opacity 0.5) sits over the coloured icon and fades to 0 over 600 ms `easeInOut`; the lock glyph leaves (scale 1 to 0.6, y 0 to 6, opacity to 0 on `MBMotion.exit`) | none | none |
  | 150 | One sheen band (`MB.sheen`, 14% of the width, 105 degrees, `.plusLighter`) crosses the tile from x -40% to 140% in 600 ms `easeOut` | none | none |
  | 150 | The 1.5 pt `MB.brassHi` rim fades in (0.2 s) and stays until first opened | none | none |

- Reduce Motion: wake entrance: everything fades in together in 0.15 s. Opening: DESIGN.md 7.4 RM (0.15 s cross-fade, no flood, no travel). Unlock: the grey copy and the lock cross-fade out in 0.15 s, no sheen; the rim shows.
- Do not: keep any real-world clock or `TimelineView` on the phone; draw painted `phoneicon.*` art or white glyphs; call `launcherState` or `deskWaitingNow` inside `body`; play a haptic on the icon tap (the grow's `open` is the one cue); auto-open a help sheet on first visit; add section labels or a dock (an iPhone home has neither); give the same app two sources with the same id (always pass `slot` for widgets); write a second grow modifier next to `mbGrowSource`; change `PhoneLayout.key` (`phoneAppOrder`) or the saved order.
- Bugs to fix in passing:
  - `Features/Root/CompanyRouteDestinations.swift:75-77`: the zoom gated by the never-set `ledger.zoomOn` (stage 2 deletes `ZoomSwitch`; confirm no `ZoomSwitch` remains, delete it here if it does).
  - `Features/Phone/PhoneAppScreen.swift:48-52` and `Design/AppLaunchSplash.swift:3-64`: splash on every open, dark Bank splash over a cream page (removed by 2-J; confirm `grep -rn AppLaunchSplash native/App/Ledger` prints nothing after this package).
  - `Design/NewLook.swift:273-274`: painted icon art never drawn; resolved by `MBAppIcon`, which uses no painted art.
  - `Features/Phone/PhoneHome.swift:13, 31-32, 64-67`: `gateState` up to three times per icon, each reading `phoneBadges` and `deskWaitingNow` (an engine call).
  - `Features/Phone/PhoneHome.swift:71-75`: real clock stacked over the game date.
  - `Features/Phone/PhoneAppHelp.swift:38-46`: help polled with `Task.sleep` 12 times.
  - `Core/UpdateBadges.swift:57-60`: `freshMessages` filters the whole inbox once per app.
  - `Core/PhoneAlerts.swift:18-35` and `Core/GameStore.swift:969`: dead `PhoneAlerts` and `phoneAlerts`.
- Proof:
  - Screenshot `M01-phone-home` (`-showcase -ui-open phone`): day block "Tue 2 Feb" style with "Day N of 7 · year", three widgets (balance with sparkline, next bill, market mover), tinted-glass icons with badges, no clock, no section labels.
  - Screenshot `M02-phone-locked` (`-showcase -showcase-level 2 -ui-open phone`, a low level so Rankings is locked): a locked icon greyed with the small lock, label in `MB.inkFaint`.
  - Filmstrip `testF8A_01_OpenBank` [4 s, slow 4]: launch `-ui-open phone`, tap `phone-app-Bank`; the strip shows the icon growing, a brass flood that settles into the header, no splash card in any frame.
  - Filmstrip `testF8A_02_OpenBankReduced` [3 s, slow 4]: same with `-ui-reduce-motion YES`; a cross-fade, no zoom.
  - Filmstrip `testF8A_03_PhoneWake` [3 s, slow 4]: launch on Home, tap `tab-Phone`; rows enter 35 ms apart top to bottom.
  - Filmstrip `testF8A_04_Unlock` [3 s, slow 4]: launch `-ui-open phone -phone.seenOpenApps bank,stats,inbox`; every other open icon un-greys with one sheen.
- Size: L

---

### 8a-B. Bank: the private bank shell, balance hero and accounts

- Goal: the Bank opens as a black-and-gold private bank: the balance is the hero with a glowing chart, the accounts are cards, and the forest-and-cream page is gone.
- Files:
  - Create: `native/App/Ledger/Features/Phone/BankSummary.swift`
  - Change: `native/App/Ledger/Features/Phone/BankApp.swift` (rewrite), `native/App/Ledger/Features/Phone/BankAccountView.swift` (rewrite)
  - Delete: none
- Build:
  1. `BankSummary.swift` (NEW):
     - `struct BankHomeSummary: ScreenSummary`: `isOpen: Bool` (`e.bankAccount(.personal) != nil`), `currency: Currency` (`e.homeCurrency`), `balance`, `available`, `overdraftLimit`, `overdraftUsed` (from `BankAccountDetail`), `monthChange: Double?`, `chart: [Double]`, `chartLabels: [String]`, `chartRange: ClosedRange<Double>`, `dueWithin30Days: Double` and `covered: Bool` (from `e.bankAccounts()`), `investments: Double` (the `.investments` row of `e.bankAccounts().rows`), `fundBalance: Double?` (`e.fundManager?.balance`). Key `"bank.home"`.
     - Chart points: walk `e.state.statement` (newest first), keep the first `balanceAfter` per `week * 7 + day`, stop at 30 distinct days, reverse to oldest first; `chartLabels` = 4 labels for the points at index 0, n/3, 2n/3 and the last, each `GameCalendar.dateString(week:dayOffset:)` of that day; the last label is "Today". `chartRange` = `min...max` of the points, widened by 2% of the span on both sides (by 1 when the span is 0).
     - NEW `@MainActor @Observable final class BankDisplay { static let shared = BankDisplay(); var heldBalance: Double? }` with the comment `/// Holds the shown balance while the loan moment plays, so the new money rolls in afterwards.`
  2. `BankApp.swift`: keep `BankTab`, `BankRequest`, `BankFmt`, `BankGlyph` (callers outside this file: `Design/FinanceKit.swift:183`, `Features/Companies/CompanySupplierRecords.swift`, `Features/Inbox/InboxView.swift:200`). `BankApp.body`: `BankAccountScreen(tab: $tab)` with `.mbScreen(title: "Bank", subtitle: "Private banking", accent: PhoneApp.bank.mbAccent, showsBack: true)`, `.onAppear { take() }`, `.onChange(of: store.appRequest) { _, _ in take() }`. Delete the `P` palette, `ReturnLine`, `AppHeader`, `ledgerBackground`, the `safeAreaInset` band, the `outsidePalette` environment, the popup-close dismissal, and `BankCard` (after 8a-C and 8a-E have removed their uses, see Order). `take()` unchanged.
  3. `BankAccountView.swift`, `struct BankAccountScreen: View` with `@Binding var tab: BankTab` (the `id` parameter goes; the screen is always `.personal`), `@Environment(MBEventCenter.self) private var events`, `@State private var givingOpen = false`. Body:
     - `let s = store.summary("bank.home", BankHomeSummary.make)`. Closed (`!s.isOpen`): `MBEmptyState(drawing: .nothingYet, title: "This account is closed.", action: nil)` centred.
     - Else an `MBScroll` with, in order:
       1. Hero card, `mbCard()` full width: `MBHeroFigure(label: s.balance < 0 ? "Overdrawn" : "Your account", amount: BankDisplay.shared.heldBalance ?? s.balance, currency: s.currency, unit: s.currency.country.currencyCode, delta: s.monthChange, deltaCaption: "this month")`; when `s.overdraftUsed > 0`, `MBStatusPill(text: "Overdraft", state: .bad)` at the top-right; below, `MB.Space.m` gap, `MBGlowChart(points: s.chart, range: s.chartRange, labels: s.chartLabels)` (its own empty state for fewer than 2 points). Identifier `bank-balance` on the figure.
       2. Accounts, `MBCardGrid` items: `"acc.available"` `.half`: `Text("Available").mbText(.caption)`, `MBMoney(amount: s.available, currency: s.currency, role: .cardFigure, kind: .amount)`, and `Text("Overdraft limit " + amount).mbText(.caption)` when `s.overdraftLimit > 0`; `"acc.due"` `.half`: "Due in 30 days", `MBMoney(... s.dueWithin30Days, role: .cardFigure, kind: .cost)`, `MBStatusPill(text: s.covered ? "Covered" : "Short", state: s.covered ? .ok : .bad)`; `"acc.invest"` `.half`: "Investments", `MBMoney(... s.investments, .cardFigure, .amount)`, chevron `MBIcon.chevron`, tap `store.openMarket(tab: .invest)`, identifier `bank-investments`; `"acc.fund"` `.half` only when `s.fundBalance != nil`: "Fund manager", `MBMoney`, chevron, same tap, identifier `bank-fund`. (Without the fund card the investments card is alone in its row and takes the full width, by `MBGridLayout`.)
       3. `MBSegmented(selection: $tab, items: BankTab.allCases, title: { $0.rawValue }, style: .tabs, label: "Bank", identifier: { "bank-tab-\($0.rawValue)" })` (item identifiers `bank-tab-Loans`, `bank-tab-Statements`; the `identifier` parameter is "Needed from DESIGN.md" item 1).
       4. The selected tab only: `.loans`: `BankLoansTab()` (8a-C); `.statements`: `BankStatementsTab()` (8a-E) then the giving row: `mbCard()` holding `MBRow` (leading `MBIcon.gift` in a 36 pt `mbWell` circle, title "Giving back", chevron), `MBPressStyle`, identifier `bank-giving`, setting `givingOpen = true` (`.navigationDestination(isPresented: $givingOpen) { GivingView() }`, kept).
       The tab content carries `.id(tab)` and `.transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: tab == .statements ? 12 : -12)), removal: .opacity))`; the change of `tab` is wrapped in `withAnimation(MBMotion.enter)` by `MBSegmented`'s binding (`MBSegmented` plays `select`).
     - Keep `clearLoanDot()` on appear and on tab change exactly as today.
     - The held balance (signature "the amount rolls into the balance"): `.onChange(of: events.stage == nil) { _, clear in if clear, BankDisplay.shared.heldBalance != nil { BankDisplay.shared.heldBalance = nil } }`. Setting it to nil changes `MBRollingFigure`'s value, which rolls on `MBMotion.roll` with its delta label; `feedback: false` (the moment already played its haptic and sound). Also `.onDisappear { BankDisplay.shared.heldBalance = nil }`, so a missed signal never freezes the balance past leaving the Bank.
  4. `BankTransactionRow` moves to `BankStatementsTab.swift` (8a-E owns it); delete it from this file.
- Beats (balance after the loan moment is dismissed):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Moment card exits (DESIGN.md 7.3); `stage` becomes nil | none | none |
  | 0 to 500 | Hero digits roll from the held balance to the new balance on `MBMotion.roll`, gain flash 120 ms in, 480 ms out | none | none |
  | 0 to 900 | `MBDeltaLabel` "+£48,000" rises 12 pt and fades | none | none |

- Reduce Motion: the digits cross-fade in 0.15 s, the colour flash stays, the delta label fades in and out in place; tab content cross-fades 0.15 s with no offset.
- Do not: keep any forest, cream or `IvoryPanel` surface; flip the colour scheme; draw a bank crest or logo (no new art); show two back buttons; build the hidden tab; read `e.bankAccount` in `body`.
- Bugs to fix in passing:
  - `Features/Phone/BankApp.swift:48`: `ReturnLine(tab: .company)` that never renders in the phone stack.
  - `Features/Phone/BankApp.swift:51-53` (and `Design/NewLook.swift:405,417`, left for stage 10): palette swap to `.forest`.
  - `Features/Phone/BankAccountView.swift:14`: `e.bankAccount(id)` on every body.
  - `Features/Phone/BankAccountView.swift:41`: bare `EmptyState("This account is closed.")`.
- Proof: screenshot `M03-bank` (`-showcase -ui-open app:bank`): dark ground with a brass header flood, hero balance in light numerals with the raised £ and the glowing 30-day chart, the accounts cards, the Loans/Statements segmented control, no cream anywhere.
- Size: M

---

### 8a-C. Bank: loans as cards, the loan sheet and paying back

- Goal: every loan is a card whose repaid ring fills; paying an instalment, part or all rolls the account down and the debt down, and a paid-off loan is sealed "Paid".
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/BankView.swift` (rewrite), `native/App/Ledger/Features/Phone/BankLoanDetail.swift` (rewrite)
  - Delete: `native/App/Ledger/Features/Phone/BankMoveSheets.swift` (`BankPay.instalment` moves into `BankLoanDetail.swift`; `BankPay.early` has no caller and goes)
- Build:
  1. `BankView.swift`: NEW `struct BankLoansSummary: ScreenSummary` (key `"bank.loans"`): `currency: Currency` (`e.homeCurrency`), `owed`, `monthly`, `missed: Int` (sums over `e.state.loans.filter { $0.balance > 0 }` as today), `creditWord` (`Banking.creditWord(e.state.credit)`), `bankRateText` (`"Bank rate " + Currency.percent(e.state.economy.policyRate, decimals: 2)`), `loans: [LoanCardSummary]`. NEW `struct LoanCardSummary: Equatable, Sendable, Identifiable`: `id`, `name`, `balance`, `repaid: Double` (`1 - balance / originalAmount` clamped 0...1, 0 when `originalAmount` is 0), `line: String` (`"\(rate) · \(monthly) a month" + " · \(n) months to go"` when known, from `e.loanPayoff(loanID:)`), `interestLine: String` (`"About \(x) interest still to come"` when `interestLeft > 0`, else empty), `missed: Int` (`l.int("miss")`), `currency: Currency` (home, or the company's for a company loan, as `loanRow` computes it today).
  2. `struct BankLoansTab: View` (no parameters; `account`, `loans` and every `.investments` branch go; `BankAccountLoans` merges into it). State: `@State private var applying = false`, `@State private var prefill: Double?`, `@State private var openLoan: LoanSheetItem?` (NEW `struct LoanSheetItem: Identifiable { let id: Int }`). Body, a `VStack(spacing: MB.Space.gutter)`:
     1. `Button("Apply for a loan") { prefill = nil; applying = true }` in `MBPrimaryButtonStyle(size: .large)`, identifier `bank-apply-loan`.
     2. "You owe" card, `mbCard()`: `Text("You owe").mbText(.cardTitle)`; when `owed > 0`, `MBRollingFigure(value: owed, currency:, role: .bigFigure, kind: .cost)` and `Text("\(monthly) a month").mbText(.caption)`; when 0, `Text("Nothing").mbText(.bigFigure, color: MB.ink)`. Right column: `Text(creditWord).mbText(.name)` over `Text(bankRateText).mbText(.caption)`. When `missed > 0`: `MBStatusPill(text: "\(missed) missed", state: .bad)` top-right and one line `Text("Pay it before the next week: a missed payment adds a penalty and hurts your credit.").mbText(.caption, color: MB.loss)`.
     3. Loan cards, one per loan, `mbCard(lift: loans.count > 8 ? .flat : .card)`, `MBPressStyle`, identifier `bank-loan-\(id)`, tap `openLoan = LoanSheetItem(id: id)`: `HStack(spacing: MB.Space.l)`: `MBRingGauge(value: repaid, label: "Repaid", tone: missed > 0 ? .loss : .brass, size: 64)`; then `VStack(alignment: .leading)`: `Text(name).mbText(.name)`, `Text(line).mbText(.caption)`, `Text(interestLine).mbText(.caption)` when non-empty; trailing `VStack(alignment: .trailing)`: `MBRollingFigure(value: balance, currency:, role: .cardFigure, kind: .cost)` and `Text("left to pay").mbText(.micro)`; `MBIconView(.chevron, size: 14, color: MB.inkFaint)`. When `missed > 0`: `MBStatusPill(text: "\(missed) missed", state: .bad)` at the top-right. Accessibility: one element "Car loan, 42 percent repaid, 8,400 pounds left to pay, 1 missed instalment".
     4. No loans: `MBEmptyState(drawing: .nothingYet, title: "You owe nothing.", action: nil)` inside an `mbCard()`.
     5. `.mbSheet(isPresented: $applying, title: "Loan", detent: .full) { BankLoanApplyFlow(prefill: prefill) }` and `.mbSheet(item: $openLoan, title: "Loan", detent: .full) { LoanDetailSheet(loanID: $0.id) }`; `openWithAmount()` on appear and on `store.pendingLoanApply` change, unchanged except the `.investments` guard goes.
     6. Delete `RepayLoanSheet` from this file.
  3. `BankLoanDetail.swift`: `struct LoanDetailSheet: View` with `var loanID: Int`, `@State private var step: LoanSheetStep = .overview` (NEW `enum LoanSheetStep { case overview, instalment, payPart, payOff }`), `@State private var shown: LoanDetailSummary?`, `@State private var schedule: [LoanScheduleRow]?`, `@State private var payPart: Double = 0`, `@State private var quote: LoanPayoffQuoteValue?` (NEW private struct: `balance`, `accrued`, `total`), `@State private var offer: Double = 0.01`, `@State private var reply: BankReply?` (NEW private struct: `text: String`, `counter: Double?`, `good: Bool?`), `@State private var paidOff = false`.
     - NEW `struct LoanDetailSummary: ScreenSummary` (built with key `"bank.loan.\(loanID)"`): from `e.loanRecords(companyID:)` once (fixes the double read): `name`, `number`, `balance`, `principal`, `repaid`, `rateText`, `periodText`, `instalment`, `thisMonthSettled`, `nextInstalmentText`, `lender`, `borrowerName`, `arrangementFee`, `personallyGuaranteed`, `missedInstalments`, `currency`, `accountBalance` (`e.state.cash`), `guarantee: GuaranteeLine?` (NEW: `guaranteed: Bool`, `unavailable: String?`, `counter: Double?`, `lastOffer: Double`, from `e.guaranteeTerms(loanID:)`). When the loan is gone (paid off), `make` returns nil; the view keeps the last non-nil value in `shown` so the paid-off sequence can finish.
     - Every step sits in one container with `.id(step)` and `.transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 12)), removal: .opacity.combined(with: .offset(x: -12))))`; changing `step` is wrapped in `withAnimation(MBMotion.enter)`. Steps other than `.overview` start with `MBRoundButton(icon: .back, label: "Back")` that returns to `.overview`.
     - `.overview`:
       1. Centred: `MBRingGauge(value: repaid, label: "Repaid", tone: missedInstalments > 0 ? .loss : .brass, size: 96)`; under it `MBRollingFigure(value: balance, currency:, role: .heroFigure, kind: .cost)` and `Text("left to pay of " + principal).mbText(.caption)`. When `paidOff`, `MBSeal(text: "Paid")` sits centred over the ring.
       2. Two buttons in a row: `Button("Pay off early") { enterPayOff() }` and `Button("Pay back part") { step = .payPart }`, both `MBSecondaryButtonStyle(size: .regular)`, identifiers `loan-payoff`, `loan-pay-part`.
       3. Terms card, `mbCard(lift: .flat)` of `MBRow`s in this order (title, trailing text): "Interest rate" rateText; "Repayment period" periodText; "Monthly payment" instalment (subtitle "This month's is paid" when settled); "Next payment" nextInstalmentText; "Lender" lender; "Borrower" borrowerName; "Paid out into" "Your account" (subtitle "Arrangement fee £X" when > 0.5); "Guarantee" "You are personally liable" in `MB.caution` when guaranteed; "Missed instalments" in `MB.loss` when > 0.
       4. Schedule: `Button(schedule == nil ? "Repayment schedule" : "Hide schedule")` in `MBQuietButtonStyle`, identifier `loan-schedule`. Opening reads `store.engine?.loanSchedule(loanID:)` once into `schedule` (in the button action, not in body). Rows: a `LazyVStack` of `MBRow` (title `r.dateText`, subtitle "Payment \(r.number)", trailing `MBMoney(.rowFigure, .cost)` of `r.payment`, trailing caption "Left " + `r.balance`), the first 12 entering with `rowStagger`; `Text("At today's rate. The bank re-works the instalment each month at that month's rate.").mbText(.caption)`. Empty schedule: `MBEmptyState(drawing: .nothingYet, title: "Nothing is left to schedule.", action: nil)`.
       5. Guarantee card when `guarantee != nil`, `mbCard(lift: .flat)`: `Text("Personal guarantee").mbText(.cardTitle)`; the existing explanation sentence `body`; when `unavailable` is set, that text in `MB.caution` `caption`, identifier `loan-guarantee-unavailable`; else `Text("Extra margin you offer").mbText(.caption)`, `MBStepper(value: $offer, range: 0.001...0.05, label: "Extra margin", step: 0.001, format: { Currency.percent($0, decimals: 2) + " a year" })`, the standing counter line when `counter != nil`, and `MBHoldButton(title: "Hold to make the offer", doneTitle: "Offer made", tone: .gold, action: makeOffer)` (identifier `loan-guarantee-offer`). `offer` is set from `counter ?? lastOffer` in `.task` once. The bank's reply (signature "the banker's counter slides in"): when `reply` is set, a `mbWell` row: `MBIconView(.bank, size: MB.Icon.m, color: MB.brass)` in a 36 pt circle and `Text(reply.text).mbText(.body)`, identifier `loan-guarantee-answer`, entering with `cardIn`; when `reply.counter` is set the percent inside it is a separate `Text` with `.contentTransition(.numericText(value: counter))`.
       6. Footer `mbSheetFooter`: when `!thisMonthSettled`: `Button("Pay this month's instalment") { step = .instalment }` in `MBPrimaryButtonStyle(size: .regular)`, identifier `loan-pay-instalment`; when settled: the `caption` "This month's instalment is paid. It is not taken again on the due date." and no button.
     - `.instalment`: `Text("Pay this month's instalment now").mbText(.cardTitle)`; two `mbWell` tiles side by side: "Your account" `MBRollingFigure(value: accountBalance, role: .cardFigure, kind: .amount, feedback: true)` and "Left to pay" `MBRollingFigure(value: balance, role: .cardFigure, kind: .cost, feedback: false)`; `Text("\(instalment) is taken today. It is not taken again at month end, and the loan keeps its schedule.").mbText(.caption)`; `MBHoldButton(title: "Hold to pay " + instalment, doneTitle: "Paid", tone: .gold, action: payInstalment)`. `payInstalment` calls `BankPay.instalment(store, loanID:)`; on `.paid` the two tiles roll in place (the summary changed: the account down with the `moneyOut` haptic and `coinOut` sound at its size, the debt down), then after the roll (`withAnimation(MBMotion.enter, completionCriteria: .logicallyComplete)` completion, not a sleep) the step returns to `.overview`.
     - `.payPart`: three `MBChip`s "One instalment", "Half", "All" (setting `payPart` to `min(balance, instalment)`, `(balance / 2).rounded()`, `balance`); `MBField(text:prefix:suffix:message:isAmount: true)` bound to `payPart` as an amount with the currency symbol as `prefix`, identifier `loan-part-amount`; three `mbWell` tiles: "You pay now" (`min(payPart, balance)`), "Left after" (`max(0, balance - pay)`), "Available" (`accountBalance`, digits `MB.loss` plus `MBStatusPill(text: "Short", state: .bad)` when `accountBalance < pay`), all `MBRollingFigure(.cardFigure, feedback: false)`, so "Left after" rolls down as the amount grows; `MBHoldButton(title: pay > 0 ? "Hold to pay back " + pay : "Choose an amount", doneTitle: "Paid", tone: .gold, action: repayPart)`, disabled when `pay <= 0` or short (blocked reason "Not enough in your account."). `repayPart`: `store.act { $0.repayLoan(id: loanID, amount: pay) } == true` → toast as today (`"\(name) is paid off."` or `"\(amount) paid back."`, tone "good") and, when paid in full, the paid-off sequence; else back to `.overview`. False → toast "Not enough money to pay that back." tone "warn".
     - `.payOff`: `enterPayOff()` reads `store.engine?.loanPayoffQuote(loanID:)` once into `quote` (nil → toast "That loan is already paid off." tone "n", stay on overview) then `step = .payOff`. Content: `MBRow`s "Balance", "Interest since the last month end", `MBHairline`, "Total" as `MBMoney(.bigFigure, .cost)`; `Text("There is no early repayment fee, the interest still to come is saved and the loan ends today.").mbText(.caption)`; "Available" tile as in `.payPart`; `MBHoldButton(title: "Hold to pay off " + total, doneTitle: "Paid off", tone: .gold, action: payOff)`, disabled when `accountBalance < total`. `payOff`: `store.act { $0.payOffLoan(loanID: id) } ?? false`; true → toast "\(name) is paid off." tone "good", then the paid-off sequence; false → toast "Not enough money to pay \(name) off now." tone "warn".
     - Paid-off sequence: `paidOff = true`; `step = .overview`; the ring settles to 1.0 (`gaugeSettle`); `MBSeal(text: "Paid")` lands on the ring with `sealLand` (haptic `sealThud`, sound `stamp`); 1.2 s after the seal lands (driven by the seal's `withAnimation` completion plus a `keyframeAnimator` hold, not `Task.sleep`) the sheet closes; the card leaves the Loans tab with `cardOut` because the summary no longer lists it.
     - `makeOffer`: `store.act { $0.offerGuaranteeRelease(loanID: id, extraMargin: offer) }`: `.released(m)` → `reply = BankReply(text: "The bank agreed: the guarantee is released for \(pct) a year extra.", counter: nil, good: true)`, haptic `outcomeGood`, sound `outcomeGood`, toast "The personal guarantee is released." is NOT posted (the reply says it); `.counter(m, isFinal)` → `offer = m`, reply with `counter: m`, haptic `tick`; `.refused`, `.walkedAway`, `.notPossible(why)` → reply with the existing sentence, haptic `outcomeBad`, sound `outcomeBad`.
     - `BankPay` (moved from `BankMoveSheets.swift`): keep only `instalment(_:loanID:)` with its toasts; remove its `Haptics.*` calls.
     - Delete `LoanSummaryPanel`, the `GeometryReader` bar, `PopupSection`, `FlatRow`, `SharpTable`, `PopupOptionButton`, `.confirmAction`, `.centerSheet`, `.popupFooter` uses, and the system `Stepper`.
- Beats (paying part of a loan, from the hold landing):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `MBHoldButton` lands (scale 0.96 to 1 on `MBMotion.reward`) | `holdLand` | `stamp` |
  | 16 (next frame) | Engine applied; "Your account" rolls down, "Left after" and "Left to pay" settle; loss flash on the account tile | `moneyOut` (size of the payment) | `coinOut` (size) |
  | 0 to 900 | Delta label "−£1,200" rises from the account tile | none | none |
  | about 500 | Roll complete; step slides back to the overview (12 pt, `MBMotion.enter`); the ring settles to its new value on `MBMotion.gauge` | none | none |

  Paid off:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Hold lands | `holdLand` | `stamp` |
  | 16 | Figures roll to zero | `moneyOut` (size) | `coinOut` (size) |
  | 400 | Ring settles to 100% (`gaugeSettle`) | none | none |
  | 1,000 | `MBSeal("Paid")` lands (`sealLand`, dust burst 0.4 s) | `sealThud` | `stamp` |
  | 2,200 | Sheet leaves (`sheetOut`); the loan card leaves the list (`cardOut`) | `close` | none |

- Reduce Motion: step changes cross-fade 0.15 s; figures cross-fade with their colour flash; ring jumps with the number cross-fading; the seal fades in 0.15 s with `sealThud` and `stamp` kept; the sheet fades out.
- Do not: open a second sheet from the loan sheet (pay back part is a step, DESIGN.md 6.10); use `mbConfirm` inside the sheet (the hold is the confirmation); use the system `Stepper`; compute `loanRecords` or `loanSchedule` in `body`; keep a "Done" or "Close" button in addition to the sheet's close; play `success`-style haptics for a payment (it is `moneyOut`, DESIGN.md 8.4.6); draw a "PAID IN FULL" stamp, perforation or tear (no paper, decision 2.4).
- Bugs to fix in passing:
  - `Features/Phone/BankView.swift:11` unused `loans:` parameter; `:38` and `:191` dead `.investments` branches.
  - `Features/Phone/BankView.swift:89-97`: loan row tap with no feedback, `loanPayoff` per row in body.
  - `Features/Phone/BankView.swift:130-131`: nested `Group { Group {} }`.
  - `Features/Phone/BankLoanDetail.swift:23, 85`: `loanRecords` twice per body.
  - `Features/Phone/BankLoanDetail.swift:126-138`: schedule table not lazy.
  - `Features/Phone/BankLoanDetail.swift:26`: bare "This loan is paid off." text.
  - `Features/Phone/BankLoanDetail.swift:168`: system `Stepper` for bargaining.
  - `Features/Phone/BankMoveSheets.swift:9`: `BankPay.early` has no caller.
- Proof:
  - Screenshot `M05-bank-loans` (`-showcase -ui-open app:bank`): loan cards with rings at their repaid share. If the showcase save holds no loan, the shot is taken after the test applies for one (8a-P step 3).
  - Screenshot `M06-loan-sheet`: tap `bank-loan-<first id>`; the 96 pt ring, the balance, the terms rows.
  - Filmstrip `testF8A_05_PayPart` [5 s, slow 4]: open the loan sheet, tap `loan-pay-part`, tap the "Half" chip, press-and-hold the hold button 1.5 s; the strip shows "Left after" rolling when the chip is tapped, the hold ring filling, both figures rolling down, the slide back.
- Size: L

---

### 8a-D. Bank: applying for a loan and the Approved moment

- Goal: borrowing is three clear steps in one sheet that end in "Hold to sign", then the gold Approved moment, then the money rolls into the balance.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/BankLoanApply.swift` (rewrite)
  - Delete: none
- Build:
  1. `struct BankLoanApplyFlow: View` keeps `var prefill: Double?` and the engine calls `loanAssessment(kind:companyID:)`, `loanApplicationQuote(kind:amount:termMonths:companyID:)`, `loanAgreement(kind:amount:termMonths:companyID:)`, `applyForLoan(kind:amount:termMonths:companyID:documents:agreed:payInto:)` with `kind = "cons"`. State: `step` (1...3), `amount`, `term`, `payInto`, `name`, `proof`, `papers`, `refusal: String?`, NEW `@State private var assessment: LoanAssessment?` (read once in `.task` from `store.engine`), NEW `@State private var quote: LoanApplicationQuote?`, NEW `@State private var clauses: [LoanClause] = []` (read when step 3 is entered), `@State private var showSchedule = false`, `@Environment(MBEventCenter.self) private var events`. Remove `burst`, `agreed`, `approved`, `pending` and `StepDots`, `LoanAgreeBox`, `IvoryPanel`, `DisclosureGroup`, `AppHeader`, the "Done" button and the approved banner.
  2. Quote off the drag path: `.task(id: QuoteKey(amount: amount, term: term))` (NEW private `struct QuoteKey: Equatable`) does `try? await Task.sleep(nanoseconds: 50_000_000); guard !Task.isCancelled, let e = store.engine else { return }; quote = e.loanApplicationQuote(kind: kind, amount: amount, termMonths: term, companyID: nil)`. Body shows the last `quote`; while it is nil the figure tiles show `MBSkeletonCard`-style `mbWell` blocks.
  3. Top of the sheet content (every step): a row with `MBRoundButton(icon: .back, label: "Back")` (only for steps 2 and 3; it goes back one step), then `MBTermCapsules(total: 3, done: step)` with `.accessibilityLabel("Step \(step) of 3")`, then the step title `screenTitle`: "What the bank can offer" / "Choose your loan" / "Sign the loan". The swipe-back gesture steps back as today (`swipeBackEnabled(canStep:step:)` stays if `mbSheet` keeps it; otherwise the drag-down closes the sheet). Both directions animate: `withAnimation(MBMotion.enter) { step = n }`; the step container has `.id(step)` and the transition offset x +12 (forward) / -12 (back) with opacity.
  4. Step 1, approved assessment: `mbFeatureCard()`: `Text("Maximum approved amount")` 12/800 in #2A1E0B (the DESIGN.md 5.5 label recipe), `MBMoney(amount: a.maximum, currency:, role: .heroFigure, kind: .amount)` coloured #1F1607 (5.5 figure ink), identifier `bank-loan-maximum`. Below, `mbCard(lift: .flat)` of `MBRow`s: "Interest rate", "Repayment period", "Monthly at the maximum" (subtitle "over N months"), "Arrangement fee" (subtitle "taken when the money is paid out"), "Your credit band", and "Guarantee: you are personally liable" when `a.personalGuarantee`. Conditions: `mbWell` with each `c.tidyText` as `body` lines. Then `Button("Choose an amount") { startChoosing() }` in `MBPrimaryButtonStyle(size: .large)`, identifier `bank-loan-choose`. Refused assessment: `mbCard()` with `MBIconView(.warning, size: MB.Icon.m, color: MB.caution)` in a 44 pt `mbWell` circle, `Text("The bank would not lend now").mbText(.cardTitle)`, the refusal `body`, and `Button("Close")` in `MBSecondaryButtonStyle(size: .regular)` that closes the sheet.
  5. Step 2:
     - Amount card `mbCard()`: `Text("Borrow").mbText(.caption)`; `MBRollingFigure(value: amount, currency:, role: .heroFigure, kind: .amount, feedback: false)` identifier `bank-loan-amount`; when `maximum > minimum`, `MBSlider(value: $amount, range: minimum...maximum, step: max(1, (maximum / 100).rounded()), marks: [])` identifier `bank-loan-slider`, and min/max `micro` labels; a row of four `MBChip`s "25%", "50%", "75%", "Maximum" (selected when `amount` equals that fraction after rounding), identifiers `bank-loan-chip-25%`, `bank-loan-chip-50%`, `bank-loan-chip-75%`, `bank-loan-chip-maximum`; `Text("The bank approved up to \(max). You can borrow less.").mbText(.caption)`.
     - Term card `mbCard()`: `Text("Repayment period").mbText(.cardTitle)`, `Text("\(term) months").mbText(.cardFigure).contentTransition(.numericText(value: Double(term)))`, `MBSlider(value: termBinding, range: Double(minTerm)...Double(maxTerm), step: 1, marks: [(Double(a.defaultTermMonths), "Usual")])`.
     - Payout (only when `a.payoutAccounts.count > 1`): `Text("Pay the loan into").mbText(.caption)` and one `MBChip` per account (title `acc.name`), selected when `payInto == acc.id`.
     - Figures: three `mbWell` tiles in a row: "Each month" (`quote.monthlyPayment`, `.cost`), "Interest in all" (`quote.totalInterest`, `.cost`), "Paid out" (`quote.disbursal`, `.change`), each `MBRollingFigure(role: .cardFigure, feedback: false)`.
     - `Button("Continue") { enterStep3() }` in `MBPrimaryButtonStyle(size: .large)`, disabled with the existing `blockedReason` text (DESIGN.md disabled rule shows it as a toast with `refuse`), identifier `bank-loan-continue`. `enterStep3` reads `clauses = e.loanAgreement(...)` then animates to step 3.
  6. Step 3:
     - Loan card `mbCard(lift: .flat)` of `MBRow`s: "Loan amount", "Loan term", "Arrangement fee (rate)" (trailing in `MB.loss` with U+2212 when > 0), "Paid into", `MBHairline`, "Paid out" (`MBMoney(.bigFigure, .change)`), "Guarantee" when guaranteed.
     - Repay card `mbCard(lift: .flat)`: "Repayment amount", "Interest in total", "Interest rate a year", "First payment due", `MBHairline`, "Monthly instalment" (`MBMoney(.bigFigure, .cost)`).
     - Schedule: `Button(showSchedule ? "Hide repayment schedule" : "Repayment schedule")` in `MBQuietButtonStyle`; rows from `quote.schedule` as a `LazyVStack` of `MBRow` (date, "Payment N", pay, "Left" caption).
     - Papers card, always shown, `.id("loan-papers")`, `mbCard()`: `Text("Your papers").mbText(.cardTitle)`; `MBField(text: $name, prefix: nil, suffix: nil, message: nil, isAmount: false)` with placeholder "Full name", identifier `bank-loan-name`; when `quote.needsIncomeProof`: `Text("Proof of income").mbText(.caption)` and `WrapRow` of `MBChip`s None / Payslips / Last tax return / Bank statements; when `quote.needsCompanyPapers`: "Company papers" and chips None / Registration certificate / Company accounts (labels from the existing `LoanStepPapers.label` functions, kept as private statics); `Text("The bank checks these against its records and may turn the application down.").mbText(.caption)`.
     - Agreement: `mbWell` with `Text("Loan agreement").mbText(.cardTitle)` and each clause as `Text(c.title).mbText(.bodyStrong)` over `Text(c.body.tidyText).mbText(.caption)`.
     - Refusal (when `refusal != nil`): `mbCard()` with `MBStatusPill(text: "Turned down", state: .bad)` and the refusal `body`.
     - `Text("Holding to sign accepts the loan agreement above.").mbText(.caption)` then `MBHoldButton(title: "Hold to sign", doneTitle: "Signed", tone: .gold, action: apply)`, identifier `bank-loan-sign`.
     - The content is inside a `ScrollViewReader`.
  7. `apply()`: `BankDisplay.shared.heldBalance = store.engine?.state.accountBalance`; `let docs = LoanDocuments(fullName: name, incomeProof: proof, companyPapers: papers)`; result of `store.act { $0.applyForLoan(kind: kind, amount: amount, termMonths: term, companyID: nil, documents: docs, agreed: true, payInto: payInto) }`:
     - `.approved(let loanID, _, let disbursed)`: read `lender` from `store.engine?.loanRecords(companyID: nil).first { $0.id == loanID }?.lender ?? "The bank"`; close the sheet; `events.post(MBEvent(id: "loan.approved.\(loanID)", level: .moment, family: .dealSigned, title: "Loan approved", text: "\(lender) lent you \(amountText) over \(term) months at \(rateText) a year.", amount: disbursed, currencyCode: store.engine?.homeCurrency.country.currencyCode, companyID: nil, face: nil, crest: nil, layout: .contract, seal: "Approved", painting: "moment.loan", feel: .momentRise, sound: .momentRise, link: nil, choices: [], messageID: nil))`. The moment waits for the sheet to close (DESIGN.md 10.2 line 3) and plays `momentRise` with the `sealThud`/`stamp` at the seal. No toast (the moment says it). Delete `Haptics.option()`, the toast and the `MoneyBurst`.
     - `.refused(let why)`: `BankDisplay.shared.heldBalance = nil`; `refusal = why`; `withAnimation(MBMotion.enter) { proxy.scrollTo("loan-papers", anchor: .top) }`; the papers card plays `shake`; `MBHaptics.play(.refuse)`; `MBSound.play(.refuse)`.
     - `nil`: `BankDisplay.shared.heldBalance = nil`; toast "The bank could not be reached." tone "bad".
  8. Prefill (deep link from `store.openBank(..., applyLoan:)`): as today, when `prefill` is set and the assessment is approved, `startChoosing()` and clamp `amount` to the prefill; step 2 shows directly (no step 1 frame first).
- Beats (from the hold landing on step 3 to the money in the balance; moment beats are DESIGN.md 7.2 `momentRise`):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `MBHoldButton` lands, label "Signed" | `holdLand` | `stamp` |
  | 16 | Engine approves; sheet leaves (`sheetOut`, about 320 ms) | `close` | none |
  | 350 | Moment stage appears (`momentRise` 0.00): vault painting `moment.loan` behind the black glass card | `momentRise` | `momentRise` |
  | 1,200 | Thread meets; `MBSeal("Approved")` lands | `sealThud` | `stamp` |
  | 1,450 to 2,150 | Figure rolls from 0 to the amount | `moneyIn` ticks at the size (DESIGN.md 7.2 row 1.10) | none |
  | 2,150 | Underline finishes | `figureLand` | `figureLand` |
  | Continue | Card exits; the Bank hero rolls from the held balance to the new one (8a-B beats) | none | none |

  Refusal at signing:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Hold lands | `holdLand` | `stamp` |
  | 16 | Refusal card enters (`cardIn`); scroll to the papers card on `MBMotion.enter` | `refuse` | `refuse` |
  | 350 | Papers card `shake` (0.3 s) | none | none |

- Reduce Motion: step changes cross-fade 0.15 s; figures cross-fade; the moment plays its RM version (DESIGN.md 7.2: one cross-fade to the final frame, `momentRise` and `sealThud` haptics and sounds kept); the shake becomes the opacity pulse of `shake`'s RM.
- Do not: keep the "I agree" checkbox, the `DisclosureGroup`, step dots, two back affordances or a Done button; call the quote in `body`; post the moment while the sheet is still open (post after closing; the queue holds it anyway); fly a money chip; show a toast for the approval; use `Haptics.option()`.
- Bugs to fix in passing:
  - `Features/Phone/BankLoanApply.swift:31-32`: assessment and quote recomputed on every body (every slider tick).
  - `Features/Phone/BankLoanApply.swift:89`: `loanAgreement` rebuilt on each step-3 body.
  - `Features/Phone/BankLoanApply.swift:86, 101`: forward steps cut without animation.
  - `Features/Phone/BankLoanApply.swift:34-36`: back chevron and Done button at once.
  - `Features/Phone/BankLoanApply.swift:124`: `Haptics.option()` (a selection tick) for the approval; DESIGN.md 8.4.6 makes it `sealThud`.
  - `Features/Phone/BankLoanApply.swift:177-188` and `:513-524`: duplicated refusal and approval banners.
  - `Features/Phone/BankLoanApply.swift:490-494`: papers hidden in a disclosure, so first-timers never see them.
  - `Features/Phone/BankLoanApply.swift:572-580`: schedule table not lazy.
- Proof:
  - Screenshots `M07-loan-offer`, `M08-loan-choose`, `M09-loan-sign` (tap `bank-apply-loan`, then `bank-loan-choose`, then `bank-loan-continue`): gold offer card; amount and term sliders with rolling figures; papers card visible, "Hold to sign".
  - Filmstrip `testF8A_06_LoanApproved` [12 s, slow 4]: `-ui-open app:bank`, the three taps above, `press(forDuration: 1.5)` on `bank-loan-sign`, tap anywhere after 3 s (Continue); frames show the sheet leaving, the vault painting, the Approved seal, the figure rolling, then the Bank hero rolling up.
  - Filmstrip `testF8A_07_LoanApprovedReduced` [4 s, slow 4]: `-ui-reduce-motion YES -ui-event bank.loanApproved`; a single cross-fade to the final moment frame.
- Size: L

---

### 8a-E. Bank: statements as a clean ledger, the costs donut and the transaction page

- Goal: a statement reads like a private-bank ledger: period figures that roll, every line with its category mark and the running balance, and a costs donut that sweeps in.
- Files:
  - Create: `native/App/Ledger/Design/Charts/MBDonut.swift`
  - Change: `native/App/Ledger/Features/Phone/BankStatementsTab.swift` (rewrite), `native/App/Ledger/Features/Phone/BankTransactions.swift`
  - Delete: none
- Build:
  1. `MBDonut.swift` (NEW, as proposed under "Needed from DESIGN.md"): `struct MBDonut: View` with `slices: [MBDonut.Slice]` (`struct Slice: Equatable, Identifiable { let id: String; let label: String; let value: Double; let color: Color }`), `centre: String` (already formatted), `centreCaption: String`. 132 x 132; one `Canvas` drawing each slice as an arc of line width 18 with 1.5 degree gaps, round caps off, from 12 o'clock clockwise; centre `Text(centre).mbText(.rowFigure)` over `Text(centreCaption).mbText(.micro)`. First appearance: the whole ring is masked by `Circle().trim(from: 0, to: p)` rotated -90 degrees with p 0 to 1 on `MBMotion.draw` (0.6 s). A change of slices cross-fades 0.25 s. Accessibility: one element, label "Costs", value "Wages 42 percent, Rent 18 percent, ...". RM: fades in 0.15 s.
  2. `BankStatementsTab.swift`: `struct BankStatementsTab: View` with no parameters (`account` and `detail` go). State: `kind: ReportKind = .week`, `back = 0`, `yearlyCosts = false`, `@State private var direction: Int = 0` (-1 earlier, +1 later).
     - NEW `struct BankStatementSummary: ScreenSummary` built with key `"bank.statement.\(kind.rawValue).\(back)"` through `store.summary(key) { BankStatementSummary.make($0, kind: kind, back: back) }`: `count` (`e.reports(kind).count`), `title`, `range`, `opening`, `moneyIn`, `moneyOut`, `closing`, `currency`, `lines: [StatementLineSummary]` (NEW: `id`, `label`, `dateText`, `amount`, `icon: MBIcon`, `balance: Double?`), `moreText: String?`, `hasStatement: Bool`. `make` takes the report at `max(0, count - 1 - back)` and calls `e.bankStatement(.personal, kind:, reportID:)` once. `lines` = the first 200 of `s.lines` (newest first); running balance: `running = s.closing`; for each line in order, `balance = running`, then `running -= amount`; after the loop, if `abs(running - s.opening) > 1` set every `balance` to nil (company movements are mixed into the list and do not move the account; then no running balance is shown rather than a wrong one). `moreText` = "The latest 200 of N movements." when more. Category icon from `t.category` (NEW `static func icon(_ id: String) -> MBIcon` in `BankTxGlyphs`): sales `.coinIn`, purchases `.till`, payroll `.team`, rent `.home`, marketing `.chartUp`, insurance `.shield`, running `.settings`, interest and loans `.bank`, tax `.document`, accounting `.document`, fines `.gavel`, equipment `.wrench`, owner `.person`, anything else `.coin`.
     - NEW `struct BankCostsSummary: ScreenSummary` (key `"bank.costs"`): from `e.financeOverview()` once: `month: [FinanceLine]`, `monthTotal`, `year: [FinanceLine]`, `yearTotal`, `currency`.
     - Layout, `VStack(spacing: MB.Space.gutter)`:
       1. `MBSegmented(selection: $kind, items: ReportKind.allCases, title: { $0.title }, style: .tabs, label: "Statement period")`; changing `kind` sets `back = 0`.
       2. Statement card `mbCard()` (no statement yet: `MBEmptyState(drawing: .nothingYet, title: "No \(kind.rawValue) has closed yet. The first statement appears at the end of the first \(kind.rawValue).", action: nil)`): a header row `MBRoundButton(icon: .back, label: "Earlier statement")` (disabled when `back >= count - 1`), centred `Text(title).mbText(.cardTitle)` over `Text(range).mbText(.caption)`, `MBRoundButton(icon: .chevron, label: "Later statement")` (disabled when `back == 0`); identifiers `bank-statement-earlier`, `bank-statement-later`. Then a 2 x 2 grid of `mbWell` tiles: "Opening", "Money in" (`.change`, gain), "Money out" (`.cost`), "Closing" (digits `MB.loss` when negative), each `MBRollingFigure(role: .cardFigure, feedback: false)`. Then the ledger: a `LazyVStack(spacing: 0)` of `MBRow`: leading `MBIconView(line.icon, size: MB.Icon.s, color: MB.inkSoft)` in a 36 pt `mbWell` circle; title `line.label.tidyText`; subtitle `line.dateText`; trailing `MBMoney(amount: line.amount, currency:, role: .rowFigure, kind: .change)`; trailing caption "Balance " + `line.balance` when non-nil; `MBHairline` between rows. Empty lines: `MBEmptyState(drawing: .nothingYet, title: "No movements kept for this period.", action: nil)`. `moreText` as `caption` under the list.
          Earlier/Later: set `direction`, then `withAnimation(MBMotion.enter) { back += 1 }` (or `-= 1`). The ledger and the title block carry `.id(back)` with `.transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: direction < 0 ? -24 : 24)), removal: .opacity.combined(with: .offset(x: direction < 0 ? 24 : -24))))`; the first 12 rows of the new period enter with `rowStagger`. The tiles do not move; their digits roll.
       3. Costs card `mbCard()`: `Text("Where the money goes").mbText(.cardTitle)` with trailing `MBSegmented(selection: $yearlyCosts, items: [false, true], title: { $0 ? "This year" : "This month" }, style: .range, label: "Costs period")`; empty: `MBEmptyState(drawing: .nothingYet, title: "No costs booked yet.", action: nil)`; else `HStack`: `MBDonut(slices:centre:centreCaption: "Total")` with the five largest lines in `MB.brassHi`, `MB.info`, `MB.gain`, `MB.series4`, `MB.series5` and the rest summed into one slice "Other" in `MB.inkFaint`; beside it a legend of the same six entries (6 pt dot in the slice colour, `caption` label, `micro` percent with `.monospacedDigit()`), `ForEach` by `id`, not offset. Under it every line as `MBRow` (title label, trailing `MBMoney(.rowFigure, .cost)`).
     - Move `BankTransactionRow` here (from `BankAccountView.swift`) as the `MBRow` recipe above, taking a `StatementLineSummary`. Delete the `palette` array, `StatStrip`, `SegmentedPill`, `SegmentedChoice`, `Chart`/`SectorMark`, `BankCard` uses.
  3. `BankTransactions.swift`, `BankTransactionDetailScreen` (reached from `Features/Companies/CompanySupplierRecords.swift:130`; signature `init(companyID:transactionID:)` unchanged):
     - NEW `struct TransactionDetailSummary: ScreenSummary` (key `"bank.tx.\(companyID).\(transactionID)"`): `companyName`, `currency`, `found: Bool`, `label`, `categoryText` ("category · date"), `amount`, `icon: MBIcon`, `fields: [(String, String)]` as `[TxField]` (NEW `struct TxField: Equatable, Sendable { let label: String; let value: String }`), `account`, `note: String`, `link: TxLinkSummary?` (NEW: `title`, `subtitle`, `icon`).
     - Layout: `.mbScreen(title: "Transaction", subtitle: companyName, accent: MBAccent.brass, showsBack: true)`, `MBScroll`: header `mbCard()`: `MBIconView(icon, size: MB.Icon.m, color: MB.brass)` in a 44 pt `mbWell` circle, `Text(label).mbText(.name).lineLimit(2)`, `Text(categoryText).mbText(.caption)`, trailing `MBMoney(amount:, role: .cardFigure, kind: .change)`; fields `mbCard(lift: .flat)` of `MBRow`s plus "Account"; note: `Text("Note").mbText(.caption)`, `MBField(text: $note, prefix: nil, suffix: nil, message: nil, isAmount: false)` multi-line (1 to 4 lines, placeholder "Add a note for the books", identifier `bank-tx-note`), and `Button("Save note")` in `MBSecondaryButtonStyle(size: .regular)`, identifier `bank-tx-save-note`, enabled only when `note != summary.note`, with an `MBNewDot` at its leading edge while there are unsaved changes (the unsaved cue); the linked record as an `MBRow` in a card (identifier `bank-tx-link`). Not found: `MBEmptyState(drawing: .nothingFound, title: "This transaction is no longer in the ledger. Older rows are folded together as the ledger grows.", action: nil)`.
     - `save()` unchanged except: remove `Haptics.*`; the toasts stay ("Note saved.", "Note removed.", "The note could not be saved." warn).
     - `BankTxGlyphs.category(_:)` (path strings) stays for `CompanySupplierRecords`; the NEW `icon(_:)` sits beside it.
- Beats (Earlier):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Tap Earlier (`MBRoundButton` press 0.94) | `tick` | `tap` |
  | 0 to 320 | Old title and ledger slide 24 pt right and fade (`MBMotion.exit`); new ones arrive from 24 pt left on `MBMotion.enter` | none | none |
  | 0 to 500 | Four tiles' digits roll to the new period | none | none |
  | 0 to 420 | First 12 ledger rows enter 35 ms apart (`rowStagger`) | none | none |

  Donut first appearance: 0 to 600 ms the ring draws clockwise from 12 o'clock (`MBMotion.draw`), no haptic, no sound.
- Reduce Motion: period change cross-fades 0.15 s, digits cross-fade, no stagger; the donut fades in 0.15 s.
- Do not: call `e.reports`, `e.bankStatement` or `e.financeOverview` in `body`; show a running balance that does not reconcile with the opening balance; use `ForEach` with `id: \.offset`; build all 200 rows eagerly (lazy only); use Swift Charts here; draw a printed slip, perforation or margin handwriting (no paper, decision 2.4).
- Bugs to fix in passing:
  - `Features/Phone/BankStatementsTab.swift:20, 26, 71`: three engine reports per body.
  - `Features/Phone/BankStatementsTab.swift:58-62`: 60 rows not lazy.
  - `Features/Phone/BankStatementsTab.swift:67`: palette array rebuilt per access, with raw `Color(red:)`.
  - `Features/Phone/BankStatementsTab.swift:102`: legend `ForEach id: \.offset`.
  - `Features/Phone/BankAccountView.swift:59-66`: transaction rows without the category glyph although `BankTxGlyphs` exists.
  - `Features/Phone/BankTransactions.swift:86-94`: no unsaved-changes cue on the note.
- Proof:
  - Screenshot `M04-bank-statements` (`-ui-open app:bank`, tap `bank-tab-Statements`): four rolling tiles, ledger rows with category marks and "Balance" captions, the donut with its legend.
  - Screenshot `M10-bank-tx-detail` (`-ui-open company:cafe:finances`, `seekID("supplier-record-purchase")`, tap it): the dark transaction page. If the row is not found the test writes `SKIPPED-M10` and the owner checks the screen on TestFlight.
  - Filmstrip `testF8A_08_StatementEarlier` [3 s, slow 4]: tap `bank-statement-earlier`; frames show the slide and the digits rolling.
- Size: M

---

### 8a-F. Money people: fund manager, hosting a deal, lending a piece

- Goal: the fund manager is a person with a face and a balance that rolls when money moves; hosting and lending pick from sheets of rows, not dropdown menus.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/MoneyPeopleActions.swift` (rewrite)
  - Delete: none
- Build:
  1. Keep the three public signatures: `HostingSection(engine:onlyRival:)` (caller `Features/Companies/GroupEntityDeals.swift:73`), `LendPieceSection(engine:piece:)` (caller `Features/Phone/LuxuryVault.swift:168`), `FundManagerCard(engine:)` (caller `Features/Market/MarketApp.swift:118`). Inside each, `engine` is read only to build a summary in `.task(id: store.engine?.state.week ?? 0)` plus after every action; `body` reads the summary only.
  2. Faces for fund managers (none exist in the engine): NEW `private func managerFace(_ id: Int) -> String { FaceKey(sheet: .suits, cell: Int(FaceCatalog.stableHash("fundmanager.\(id)") % 169)).string }`; shown as `MBPortrait(face: .face(managerFace(id)), mood: nil, size: .s)` (36 pt) for candidates and `.m` (56 pt) for the hired manager.
  3. `FundManagerCard`:
     - NEW `struct FundManagerSummary: Equatable` (`hired: FundManagerLine?` with `id`, `name`, `mandateTitle`, `feeText`, `balance`, `cost`, `result`; `candidates: [FundCandidateLine]` with `id`, `name`, `line` ("Age 41 · strong CV · fee 1.0%"); `cash: Double`; `currency: Currency`), built from `engine.fundManager`, `FinanceManager.candidates(engine.state)`, `engine.state.cash`, `engine.homeCurrency`.
     - Hired: `mbCard()`: `MBPortrait(.m)`, `Text(name).mbText(.name)`, `Text("Fund manager · \(mandate) · fee \(fee) a year").mbText(.caption)`; two figures side by side ("Managed" and "Your account"), each `MBRollingFigure(role: .cardFigure)`: "Managed" `kind: .amount, feedback: false`, "Your account" `kind: .amount, feedback: true`; `MBPill(text: result text, direction: result >= 0 ? .up : .down)` with `caption` "on \(cost) handed over". Move money card `mbCard()`: `MBField` amount (prefix currency symbol, identifier `fund-amount`), then `Button("Add")` and `Button("Take out")` in `MBSecondaryButtonStyle(size: .regular)` side by side (identifiers `fund-add`, `fund-take-out`), `Button("Let go")` in `MBQuietButtonStyle` with `MB.loss` text (identifier `fund-let-go`); the tax caption. Add and Take out run the existing engine calls (`addToFundManager`, `withdrawFromFundManager`) with their toasts; on success both figures roll in opposite directions (signature "transfers show both figures rolling in opposite directions"); remove `Haptics.*`. Let go: `pending = PendingAction(... destructive: true)` (existing text) shown with `.mbConfirm($pending)`.
     - Not hired, no candidates: `mbCard()` with `MBRow` (leading `MBIcon.person` well, title "Let a professional invest for you", subtitle the existing sentence) and `Button("Meet fund managers")` in `MBSecondaryButtonStyle(size: .regular)`, identifier `fund-meet`, running `fundManagerCandidates()` with its toasts.
     - Candidates: `mbCard()`: `Text("Mandate").mbText(.caption)`, `MBSegmented(selection: $mandate, items: FinanceManager.Mandate.allCases, title: { $0.title }, style: .tabs, label: "Mandate")`, the mandate note `caption`, `MBField` amount; then one `mbCard(lift: .flat)` per candidate: `MBPortrait(.s)`, name `name`, line `caption`, trailing `Button("Hire")` in `MBSecondaryButtonStyle(size: .small)`, identifier `fund-hire-\(id)`; the cards enter with `rowStagger` (signature "CVs fanned with portraits" is carried by the faces and the stagger). Hire uses the existing `PendingAction` with `.mbConfirm($pending)`; success toast as today.
  4. `HostingSection`: `mbCard()` titled `Text("Host a deal").mbText(.cardTitle)`; each guest an `MBRow` (leading `MBIcon.team` well, title `g.title.tidyMoney`, subtitle `g.detail` + " · hosted lately" when so) with trailing `Button("Host")` in `MBSecondaryButtonStyle(size: .small)` (identifier `host-\(index)`). Tapping Host opens `mbSheet(item: $hostingGuest, title: "Where to host", detent: .fit)` listing each venue as an `MBRow` (leading the venue's picture through `MBArt` 36 pt radius `slot` when the piece has art, else `MBIcon.diamond` well; title `v.item.name`; trailing `MBMoney(.rowFigure, .cost)` of `engine.hostingCost(pieceID:)`); tapping a venue closes the sheet and sets the existing `pending` (`askToHost`), shown with `.mbConfirm($pending)`. Results and toasts unchanged; remove `Haptics.*`.
  5. `LendPieceSection`: lent: `MBStatusPill(text: "Away until " + month, state: .closed)` and `Text("Lent to \(name)").mbText(.caption)`. Lendable: `Button("Lend to a manager or star worker")` in `MBSecondaryButtonStyle(size: .regular)` opening `mbSheet(isPresented:title: "Lend to", detent: .fit)` listing `engine.rewardCandidates` as `MBRow`s (title `r.name`, subtitle `r.companyName` + " · manager" when `isManager` + " · rewarded lately" when so); tapping one runs `lend(r)` (existing) and closes the sheet. On success the piece row's status pill changes with a 0.15 s cross-fade.
- Beats (Add money to the fund manager):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Tap Add (press 0.97, release) | `press` | `tap` |
  | 16 | "Your account" rolls down, loss flash; "Managed" rolls up, gain flash, both on `MBMotion.roll` | `moneyOut` (size) | `coinOut` (size) |
  | 0 to 900 | Two delta labels: "−£5,000" over the account, "+£5,000" over the managed figure | none | none |

  Take out mirrors it (`moneyIn`, `coinIn`).
- Reduce Motion: figures cross-fade with their colour flashes; delta labels fade in place; candidate cards fade in together.
- Do not: use `Menu`, `SegmentedPill`, `AmountField`, `QuietButton`, `IconCircle`; draw an invitation, envelope or keys (no paper, no new art); invent a portrait source other than the deterministic face above.
- Bugs to fix in passing:
  - `Features/Phone/MoneyPeopleActions.swift:30-42`: system `Menu` for venues; `:94-106`: system `Menu` for people.
  - `Features/Phone/MoneyPeopleActions.swift:149`: fund balance with no roll.
  - `Features/Phone/MoneyPeopleActions.swift:202`: candidates with a generic person glyph and no face.
  - `Features/Phone/MoneyPeopleActions.swift:36, 101, 150`: `.font(.system(size: 12.5 ...))` one-off fonts.
- Proof: screenshot `M11-fund-manager` (`-ui-open market:invest`, then `tapID("invest-fund-manager")`, `Features/Market/MarketInvest.swift:33`): faces on the candidates, or the hired manager's portrait and two figures. Owner checklist: Add on TestFlight shows both figures rolling opposite ways with one money haptic.
- Size: M

---

### 8a-G. Activity: where the money went

- Goal: searching and filtering the money feed is instant and calm: chips in the game's style, the totals roll, the matching lines fade in, and nothing stalls per keystroke.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/ActivityView.swift` (rewrite), `native/App/Ledger/Features/Stats/StatsApp.swift` (line 107 only)
  - Delete: none
- Build:
  1. NEW `struct ActivitySummary: ScreenSummary` (key `"activity"`): `rows: [ActivityRow]` built once per engine change with the existing `rows(_:)` logic (300 own lines + `e.companyMovements()`, classified and sorted), each `ActivityRow` (NEW, `Equatable, Sendable, Identifiable`) holding `id`, `week`, `day`, `label` (already `tidyText`), `lowerText` (label, who and kind title lowercased once, for search), `amount`, `amountText` (formatted once with the company's or home currency, as today), `who`, `scope` (as a NEW `enum ActivityScope: Hashable, Sendable { case you, company(Int) }`), `kind` (the existing `Kind`, made `Sendable`), `subtitle` (who · why · balance), `currencyCode`; `scopes: [(String, ActivityScope?)]` (All accounts = nil, You, each open-or-closed company); `currency: Currency` (home). The `Kind` enum and `classify` move into the summary file section unchanged.
  2. View state: `scope: ActivityScope?`, `kind: Kind?`, `query: String`, NEW `@State private var applied: String = ""` (the debounced query), NEW `@State private var visible: [ActivityRow] = []`, `@State private var filterKey = 0`. `.task(id: query) { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; applied = query }`. `.task(id: FilterKey(scope, kind, applied, summaryRowCount))` computes `visible` (filter on `lowerText`) off `body` and increments `filterKey` inside `withAnimation(MBMotion.enter)`.
  3. Layout: `.mbScreen(title: "Where the money went", subtitle: "", accent: PhoneApp.stats.mbAccent, showsBack: true)`; `MBScroll`:
     - `MBField(text: $query, prefix: nil, suffix: nil, message: nil, isAmount: false)` with leading `MBIcon.magnifier` and placeholder "Search what, who or why", identifier `activity-search`.
     - Two horizontal `ScrollView`s of `MBChip`s: accounts (identifiers `activity-account-<title>`), kinds starting with "Everything" (identifiers `activity-kind-<title>`).
     - Totals card `mbCard()`: three `mbWell` tiles "Came in" (`.change`, gain), "Went out" (`.cost`), "Lines" (count, `cardFigure` with `.contentTransition(.numericText(value:))`), money tiles `MBRollingFigure(role: .cardFigure, feedback: false)`.
     - Feed: one `mbCard(lift: .flat)` holding a `LazyVStack(spacing: 0)` grouped by day as today: day header `Text(date).mbText(.cardTitle)` with `.isHeader`; rows `MBRow`: leading `MBIconView(amount >= 0 ? .coinIn : .coinOut, ...)` in a 36 pt `mbWell` circle tinted `MB.gain` or `MB.inkSoft`, title `label` (3 lines), subtitle `subtitle`, trailing `MBMoney(amount:, role: .rowFigure, kind: .change)`. The feed carries `.id(filterKey)` with `.transition(.opacity)`; the first 12 rows enter with `rowStagger`.
     - The retention caption at the end.
     - Empty: never moved: `MBEmptyState(drawing: .nothingYet, title: "Nothing has moved yet. Sales, tax, wages, loans and purchases are listed here as they happen.", action: nil)`; no match: `MBEmptyState(drawing: .nothingFound, title: "No movement matches. Clear the search or choose another account or kind.", action: nil)`.
  4. `StatsApp.swift:107`: `ActivityView().appScreen(title: "Where the money went")` becomes `ActivityView()` (the screen now carries its own `mbScreen`).
- Beats (a chip tap):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Chip pressed 0.97, selected fill on release | `tick` (MBChip) | `tap` (MBChip) |
  | 0 to 150 | Old feed fades out | none | none |
  | 150 to 570 | New feed: first 12 rows `rowStagger` | none | none |
  | 0 to 500 | Totals roll | none | none |

- Reduce Motion: feed cross-fades 0.15 s, no stagger; totals cross-fade.
- Do not: filter or sort in `body`; filter on every keystroke (150 ms debounce); use `ForEach` with `id: \.offset`; draw ledger tape or folding paper (no paper).
- Bugs to fix in passing: `Features/Phone/ActivityView.swift:64-80, 94`: up to 300 plus all company rows built, lowercased, classified and sorted on every body and keystroke; `:374`: chips `ForEach id: \.offset`.
- Proof: screenshot `M12-activity` (`-ui-open app:stats`, tap `stats-money`): search field, `MBChip` rows, three tiles, grouped feed. Filmstrip `testF8A_09_ActivityFilter` [3 s, slow 4]: tap `activity-kind-Wages`; fade then stagger.
- Size: M

---

### 8a-H. Desk: today's question, the weekly plan and the notebook

- Goal: the Desk is the player's own small brass desk: today's question answered in place with chips, planned weeks as filled ticks, chapters that open smoothly.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/DeskApp.swift` (rewrite)
  - Delete: none
- Build:
  1. Delete `enum RealDay`. Every "today" is `GameStore.calendarDay()` (the trusted clock the badge already uses).
  2. NEW `struct DeskSummary: ScreenSummary` (key `"desk.\(GameStore.calendarDay())"`): `isOpen` (`e.deskOpen`), `today: DeskTodaySummary?` (NEW: `kind`, `title`, `text`, `options: [String]`, `picked: Int?`), `playingOut: [String]` (`e.deskPlayingOut`), `pages: [DeskChapterSummary]` (NEW: `id`, `name`, `blurb`, `need`, `count`, `finished`, `fact`, `stories: [DeskStorySummary]` with `id`, `title`, `dateText`, `chosen`, `result`, `luckLine: String?`), `covers: [String]`, `storyCount`, `plan: WeeklyPlanSummary?` (NEW: `planned`, `toNext: Int?`, `perkText`, `openMessageID: Int?`, `results: [WeeklyResultLine]` with `title`, `companyName`, `change: Double?`, `dateText`), all from `e.deskToday(realDay:)` (called once), `e.deskPages()`, `e.deskCovers()`, `e.weeklyPlanOpen`, `e.weeklyPlan`, `e.weeklyPlanResults.prefix(4)`.
  3. `DeskApp.body`: `.mbScreen(title: "Desk", subtitle: PhoneApp.desk.subtitle, accent: PhoneApp.desk.mbAccent, showsBack: true)`; `.task { if let e = store.engine, e.deskOpen, e.deskToday(realDay: GameStore.calendarDay()) == nil { store.act { $0.deskOpenToday(realDay: GameStore.calendarDay()) } } }` (writes only when today's question is not yet opened). `MBScroll`:
     - Not open: `MBEmptyState(drawing: .nothingYet, title: "The Desk opens after a few weeks of trading. One small question a day, never a rush.", action: nil)`.
     - Today card `mbCard()` (identifier `desk-today`): `Text(kind).mbText(.caption)`, `Text(title).mbText(.cardTitle)`, `Text(text).mbText(.body)`. Unanswered: a `WrapRow` of `MBChip`s, one per option (identifiers `desk-choice-\(i)`; the old `desk-decide` button goes because the answers are on the card). Answered: the card is folded to `Text("You chose: \(label)").mbText(.name)` and `Text("It plays out over the next few days and the result will be in your Inbox. A new question tomorrow.").mbText(.caption)`. Nothing today: `MBEmptyState(drawing: .nothingYet, title: "Nothing on the desk today. Come back tomorrow.", action: nil)`.
     - Pick (replaces `DeskChoicePopup`, deleted): the chip pressed holds its selected fill 150 ms while the other chips fade to 0.3; then `store.act { $0.deskChoose(option: i, realDay: GameStore.calendarDay()) }`; on a result, the card plays `fold` into the answered state and the toast `store.tell(c.chosen, c.told, tone: "good")` is posted (as today); remove `Haptics.success()`.
     - Playing out `mbCard(lift: .flat)`: `MBRow`s with leading `MBIcon.hourglass` well, title the story, subtitle "You will hear in the morning Inbox."; a newly added title enters with `cardIn`.
     - `WeeklyPlanCard` (same file, keeps the name and `showsHistory` parameter; no other caller): `mbCard()`: `Text("Weekly plan").mbText(.cardTitle)`; `Text("\(planned) weeks planned").mbText(.name)` with `caption` "\(toNext) more for the next step"; `MBTermCapsules(total: planned + (toNext ?? 0), done: planned)` with accessibility "\(planned) of \(total) weeks planned" (signature "planned weeks as filled ticks"); `perkText` caption; with `openMessageID`: `Button("Plan this week") { store.openMessage(id) }` in `MBSecondaryButtonStyle(size: .regular)`; else the existing caption. Results: `MBRow`s (title, subtitle company and the takings sentence, trailing `MBPill(text: "+4%", direction:)` when `change` is set, `.flat` with "too early" otherwise), `rowStagger`.
     - Notebook card `mbCard()`: leading `MBIconView(.document, size: MB.Icon.l, color: cover colour)` (cover colour from `MB.cover(name)`, NEW, see "Needed from DESIGN.md"); `Text("\(n) stories kept").mbText(.name)`; covers caption; cover choices as `MBChip`s with a 12 pt dot of the cover colour as the chip icon (selection stored in `@AppStorage("desk.cover")` as today). Chapters: each an `MBRow`-like button: title `name`, subtitle `blurb`, trailing `MBRingGauge(value: count/need, label: name, tone: finished ? .gain : .brass, size: 28)` and `Text(finished ? "Complete" : "\(count) of \(need)").mbText(.caption)`; tap toggles `openChapters` inside `withAnimation(MBMotion.enter)` with `MBHaptics.play(.tick)`; open: "What this chapter taught" + fact (finished), stories as indented lines on a 1 pt `MB.hair` leading rule entering with `rowStagger`; "You: \(chosen)" in `MB.brass`.
  4. Delete `NotebookCover.color` (replaced by `MB.cover(_:)`); keep `NotebookCover.title`. `EffectArrow` (same file) has no other caller after this rewrite: delete it. Keep `extension Glyph { static let deskNotebook }` (read by `PhoneApp.glyph`). Keep `extension GameStore { var deskWaitingNow }` (still used by other callers if any; if `grep -rn deskWaitingNow native/App/Ledger` shows no caller after 8a-A, delete it).
- Beats (answering today's question):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Chip released, fills `MB.selectedTop` | `tick` | `tap` |
  | 0 to 150 | Other chips fade to 0.3 | none | none |
  | 150 | Engine applied; card `fold`s to the answered line (height on `MBMotion.enter`, question out 0.15 s, line in 0.15 s from 270) | none | none |
  | 150 | Toast arrives (stage 5 plays `toast`) | none | (toast) |
  | 300 | Playing-out row enters (`cardIn`) | none | none |

- Reduce Motion: the fold is a 0.15 s cross-fade (height jumps); chapter rows fade together; capsules appear at once.
- Do not: open a popup for the question; mutate the engine in `onAppear` unconditionally; keep two definitions of today; draw leather, embossing or index cards (no paper, no new art); use `ProgressLine`.
- Bugs to fix in passing:
  - `Features/Phone/DeskApp.swift:15` vs `:11`: `RealDay.today` vs `GameStore.calendarDay()`.
  - `Features/Phone/DeskApp.swift:54`: engine mutated on every appear.
  - `Features/Phone/DeskApp.swift:56-57, 63`: `deskToday` called twice per body; `deskPages`, `deskCovers` per body.
  - `Features/Phone/DeskApp.swift:152-153`: chapter toggle not animated.
  - `Features/Phone/DeskApp.swift:21-26`: one-off hex cover colours.
- Proof: screenshot `M13-desk` (`-ui-open app:desk`): the today card with option chips, the weekly plan capsules, the notebook with ring gauges. Filmstrip `testF8A_10_DeskPick` [3 s, slow 4]: tap `desk-choice-0`; frames show the other chips fading and the fold.
- Size: M

---

### 8a-I. News: the front page, the paper's archive and player news

- Goal: News is a dark front page with real hierarchy (one lead, a two-column week, an archive) whose stories slide in when a new edition arrives, under the paper's ivory accent.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/NewsView.swift` (rewrite), `native/App/Ledger/Features/Phone/PlayerNewsSection.swift` (rewrite)
  - Delete: none
- Build:
  1. NEW `struct NewsFrontSummary: ScreenSummary` (key `"news.front"`): `paperName`, `dateLine` (`GameCalendar.dateString(week:)` of this week), `weatherLine` ("Sunny, 18° in London", with `WeatherText` and `WeatherCity` from `NewsWeather.swift`, one `weatherForecast` call), `weatherIcon: MBIcon` (sun `.sun`, rain `.rain`, snow/cold `.snow`, storm `.storm`, else `.cloud`), `imageWord` (`e.publicImageWord`), `lead: NewsLeadSummary?` (NEW: `headline`, `standfirst`, `brief: [String]`, `dateline` sentence case, e.g. "Front page · 2 Feb 2027", `isBad: Bool` when the lead news item's tone is "bad" or the front page's headline matches a bad item), `week: [NewsStorySummary]` (NEW: `id` = `UpdateFeed.newsKey(n)`, `text`, `kicker`, `tone`), `earlier: [NewsStorySummary]` (with `dateText`), `edition: String` (`UpdateFeed.newsSignature(e)`), `weatherOpen: Bool` (`Gates.isOpen(.weather, e.state, data: e.data)`). `make` holds today's `frontPage`/`lead` logic unchanged (tips skipped, subjects de-duplicated), sorting once.
  2. `NewsView.body`: `.mbScreen(title: s.paperName, subtitle: s.dateLine, accent: PhoneApp.news.mbAccent, showsBack: true)` (no `outsideScreen`, no light status bar, no `OutsideBack`). `MBScroll`:
     - Weather strip under the header: `HStack`: `MBIconView(s.weatherIcon, size: MB.Icon.s, color: MB.inkSoft)` and `Text(s.weatherLine).mbText(.caption)`.
     - `MBSegmented(selection: $section, items: shownSections, title: { $0.shortTitle }, style: .tabs, label: "Section", identifier: { "news-section-" + $0.shortTitle.lowercased() })` with NEW `shortTitle`: "World", "Players", "Government", "Weather"; item identifiers stay `news-section-world`, `news-section-players`, `news-section-government`, `news-section-weather`. Only the selected section is built (`.id(section)`, opacity transition on `MBMotion.enter`).
     - World section:
       1. Lead card `mbCard()` full width (identifier `news-lead`): `Text(lead.dateline).mbText(.caption, color: MB.inkSoft)`; when `isBad`, `MBStatusPill(text: "Warning", state: .bad)` at the top-right; `Text(lead.headline).mbText(.momentTitle)` with `.isHeader`; `Text(lead.standfirst).mbText(.body, color: MB.inkSoft)` when non-empty; brief lines each a `HStack` of a 6 pt `PhoneApp.news.mbAccent.color` dot and `Text(line).mbText(.caption)`.
       2. "This week": `Text("This week").mbText(.cardTitle)`, then a two-column `LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter)` of story cards `mbCard(lift: .flat)`: kicker `Text(kicker).mbText(.caption, color: toneColor)` with a 12 pt icon (`.warning` `MB.loss` for "bad", `.chartUp` `MB.gain` for "good", `.newspaper` `MB.inkSoft` otherwise), `Text(text).mbText(.cardTitle)`; `MBNewDot` at the top-right when `store.isNew(.news, "n" + id)` (the same key the old `newMarker` used).
       3. "Earlier": one `mbCard(lift: .flat)` with a `LazyVStack` of `MBRow` (title the story text in `body`, subtitle `dateText`), new ones with `MBNewDot`.
       4. Footer: `MBRow` in a card: title "How the paper sees you", trailing `Text(s.imageWord).mbText(.name, color: PhoneApp.news.mbAccent.color)`, chevron, identifier `news-paper-link`, pushing the paper page. Under it `Text("Source: the newsroom. Weather, banks, markets and the economy, and what happens to your companies.").mbText(.caption)`. (The link and source note move from above the lead to below the archive.)
       5. No news: `MBEmptyState(drawing: .nothingYet, title: "No news yet. Headlines appear as the weeks go by.", action: nil)`.
     - Players: `PlayerNewsSection()`. Government: `GovernmentNewsSection(engine: e)` unchanged (World part of stage 8). Weather (when `weatherOpen`): `WeatherSection()` (8a-J).
     - New edition (signature "stories sliding in"): `@AppStorage("news.lastEditionSeen") private var lastEdition = ""`. On appear of the World section, when `s.edition != lastEdition` and `s.lead != nil`, play the edition beats below, then set `lastEdition = s.edition`. Otherwise everything shows at once.
     - Keep `take()` (`store.takeNewsPlayersRequest()` → `.players`) and identifier `news-app`.
  3. Paper page (`paperPage`, pushed by `navigationDestination(isPresented: $showPaper)`): NEW `struct NewsPaperSummary: ScreenSummary` (key `"news.paper"`): `imageWord`, `words: [(axis, word)]` as a struct array, `pages: [PaperPageSummary]` (`id` = week, `dateText`, `headline`, `deck`, `side`). View: `.mbScreen(title: paperName, subtitle: "The local business paper", accent: PhoneApp.news.mbAccent, showsBack: true)`, no `preferredColorScheme`; `MBScroll`: card "How the paper sees you" with `MBRow`s (axis, word) and the overall word as an `MBStatusPill(text: imageWord, state: .live)`; then a `LazyVStack` of `mbCard(lift: .flat)` per front page: `dateText` caption, headline `cardTitle`, deck `body` `MB.inkSoft`, side lines `caption`. No page: `MBEmptyState(drawing: .nothingYet, title: "No front page yet. The first issue is printed at the end of a week with something to report.", action: nil)`.
  4. `PlayerNewsSection.swift`: `struct PlayerNewsSection: View` with no parameters (reads `store.engine` only inside `load()` and a NEW `PlayerNewsContext: Equatable` of `viewerTrades: Set<String>` and `country: String` built in `.task`). `rows` computed in `load()` and on filter change into `@State private var shown: [PlayerNewsLine]` (NEW: `id`, `kicker`, `country`, `age`, `text`, `playerID`, `isFriend`), never in `body`.
     - Layout: source caption; "worth a look" lines as `MBRow`s with leading `MBIcon.bell` well in `MB.brass` (and the "Open your profile to answer" row as `MBQuietButtonStyle`); filter `MBChip`s (identifiers `news-filter-<raw>`); items as `mbCard(lift: .flat)` rows (kicker `caption` in the accent colour, country and age `micro`, sentence `body`); friend rows push `PlayerProfileView(playerID:)` as today with `MBPressStyle`; new rows since the last load enter with `cardIn`; friend activity rows the same; the footer caption.
     - States: loading (`!loaded`): three `MBSkeletonCard(kind: .strip)`; offline (`online.offline` and nothing loaded): `MBEmptyState(kind: .error)` with "Try again" running `load()`; empty: per-filter sentence in `MBEmptyState(drawing: .nothingYet, ...)`.
     - `load()`: set `loaded = true` once, after `events` is fetched (delete the second assignment); call `online.syncWorld(store:)` and `session.refreshAuctions()` only when the last sync is older than 60 s (NEW `@State private var lastSync: Date?`).
- Beats (a new edition, World section appears):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Lead card `cardIn` (opacity, y 24 to 0, scale 0.96 to 1 on `MBMotion.enter`) | none | none |
  | 400 | When `isBad`: `edgeFlash` in `MB.loss` on the lead card; the Warning pill fades in 0.15 s | none | none |
  | 200 | "This week" story cards `rowStagger`, 35 ms apart, at most 12 | none | none |
  | 620 | Earlier card fades in 0.15 s | none | none |

- Reduce Motion: everything fades in together in 0.15 s; the edge flash stays (colour, not movement).
- Do not: keep the newsprint palette, serif or italic type, the red rule, uppercase tracked kickers or the light status bar; build hidden sections (player news must not hit the network unless shown); call `weatherForecast` more than once per summary; use `ForEach` with `id: \.offset`; fold or unfold paper.
- Bugs to fix in passing:
  - `Features/Phone/NewsView.swift:23, Design/SegmentPager.swift`: the paged `TabView` builds every section, so `PlayerNewsSection`'s network `.task` runs unseen.
  - `Features/Phone/NewsView.swift:43` and `NewsWeather.swift`: `weatherForecast` in the masthead and again per card.
  - `Features/Phone/NewsView.swift:116`: section chips with no haptic (now `MBSegmented`, `select`).
  - `Features/Phone/NewsView.swift:147-155`: news filter and sort per body; `:192, 222, 261, 297, 305, 310`: `id: \.offset`.
  - `Features/Phone/NewsView.swift:285-287`: paper page forced light.
  - `Features/Phone/PlayerNewsSection.swift:66-84`: chip code duplicated from `NewsView`; `:181, 187`: `loaded` set twice; `:182-186`: world and auctions synced on every appear; `:23-30`: `rows` per body.
- Proof: screenshots `M14-news` (`-ui-open app:news`), `M15-news-players` (tap `news-section-players`), `M16-news-paper` (tap `news-paper-link`). Filmstrip `testF8A_11_NewsEdition` [3 s, slow 4]: launch `-ui-open app:news -news.lastEditionSeen none`; the lead card rises, the week's stories stagger in.
- Size: L

---

### 8a-J. Weather: a living sky over the now card

- Goal: the weather page has a sky: rain, drifting cloud, sun or a storm flash behind the temperature, warnings that read as warnings, and no fake data.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/NewsWeather.swift` (rewrite)
  - Delete: none
- Build:
  1. Keep `enum WeatherText` and `enum WeatherCity` unchanged (8a-I reads them).
  2. NEW `struct WeatherSummary: ScreenSummary` (key `"news.weather.\(country ?? "")"`): `countries: [WeatherPlace]` (NEW: `code`, `label` "City, Country"), `selected: String`, `warnings: [WeatherWarningLine]` (NEW: `id`, `title`, `kind`, `names`), `now: WeatherNowLine` (NEW: `city`, `kind`, `temperature`, `word`, `rainyLine`, `normalNote`), `ahead: [WeatherWeekLine]` (NEW: `id` = week, `dateText`, `kind`, `word`, `uncertain`, `range`, `isStorm`), `companies: [WeatherCompanyLine]` (NEW: `id`, `name`, `kind`, `effects`, `customers: Double?` = `line.weather`). `make(_ e:, country:)` calls `e.weatherForecast(countryCode:)` once and `e.bigWeatherWarnings()` once.
  3. `struct WeatherSection: View` with no parameters (8a-I calls `WeatherSection()`), `@State private var chosen: String?`; `.onAppear { store.noteVisit("weather") }` kept; identifier `weather-app`. Layout `VStack(spacing: MB.Space.gutter)`:
     - Warnings: per warning `mbCard()` with a 2 pt `MB.caution` leading accent line, `MBIconView(.storm/.sun/.rain, ...)` in a 44 pt `mbWell` circle in `MB.caution`, `MBStatusPill(text: "Warning", state: .tight)`, title `name`, `Text("Can hit: " + names).mbText(.caption)`; `MBNewDot` when new (key `"w" + title`, as the old marker).
     - City choice (only with more than one country): a horizontal row of `MBChip`s, one per place (identifiers `weather-city-<code>`), replacing the `Menu` (`weather-city-switcher` goes).
     - Now card `mbCard()`, height 220, with `WeatherSky(kind: now.kind)` (NEW private view) as its background clipped to the card: `Text(now.city).mbText(.cardTitle)`, `MBIconView(icon(now.kind), size: MB.Icon.l, color: MB.ink)`, temperature `Text("\(Int(t))").mbText(.heroFigure)` with a "°" unit run in `caption` (DESIGN.md 3.4 unit rule), `Text(now.word).mbText(.name, color: MB.inkSoft)`, `Text(now.rainyLine + " · " + now.normalNote).mbText(.caption)`. One accessibility element: "London, 18 degrees, sunny, 2 rainy days this week, usual for the month".
     - `WeatherSky`: one `Canvas` inside `TimelineView(.animation(minimumInterval: 1.0 / 30))`, running only while `MBAmbient.isRunning` and the card is visible (`onScrollVisibilityChange(threshold: 0.2)`); otherwise it draws its first frame once. Tint: top of the card a vertical gradient from a condition colour @18% to clear (sun `MB.brassHi`, rain and storm `MB.info`, snow `MB.ink`, cloud `MB.inkFaint`). Layers by kind: sun/heat: a radial glow 160 pt at the top-right whose opacity breathes 0.6 to 1.0 over 6 s; cloud/mixed: 3 soft discs (radius 40 to 60, `MB.ink` @6%) drifting 12 pt over 14 s; rain: 40 seeded streaks (1 pt, 10 pt long, `MB.info` @35%) falling at 260 pt/s with a 12 degree slant; snow/cold: 30 seeded dots (radius 1 to 2, `MB.ink` @50%) falling at 30 pt/s with a 6 pt sideways sway; storm: rain plus one flash (the whole card overlay `MB.inkBright` 0 to 0.22 to 0 over 0.3 s) every 6 s. Hidden from accessibility.
     - "The weeks ahead" card: `MBRow`s (leading weather icon well, `MB.loss` for storms; title "Week of " + date; subtitle word + " · uncertain"; trailing range `rowFigure` with `.monospacedDigit()`). Empty: `Text("The forecast for the weeks ahead arrives on Monday.").mbText(.body, color: MB.inkSoft)`.
     - "Your companies here" card: `MBRow`s (leading weather icon well; title name; subtitle effects; trailing `MBPill(text: WeatherText.pct(customers), direction: customers >= 1 ? .up : .down)` when `abs(customers - 1) >= 0.03`). No company: the existing sentence. No reading: "Its first weather reading arrives on Monday".
     - Delete `WeatherHourlyCard` ("Typical day (illustration, not a forecast)", fake data), `WeatherCityBar`, `IconCircle`/`GlyphView` uses.
- Beats: ambient only (no player-caused beat). Storm flash: 0 ms overlay 0 to 0.22 in 60 ms, to 0 by 300 ms, repeating every 6 s; no haptic, no sound (ambient loops are silent, DESIGN.md 8.4.4 and 9.1).
- Reduce Motion: `WeatherSky` draws one still frame (no fall, drift, breathing or flash); the tint stays. Low Power Mode: the same still frame.
- Do not: run the sky `TimelineView` off screen, in Low Power Mode or with Reduce Motion; draw more than one particle `Canvas` on the page; show invented hourly data; use a system `Menu`.
- Bugs to fix in passing: `Features/Phone/NewsWeather.swift:135-157` fake typical-day row; `:308, 330, 354` `weatherForecast` once per card (and the masthead); `:270-287` system `Menu` for the city.
- Proof: screenshot `M17-news-weather` (`-ui-open app:news`, tap `news-section-weather`): the sky behind the now card. Filmstrip `testF8A_12_WeatherSky` [2 s, slow 1]: frames show the sky moving; `testF8A_13_WeatherSkyReduced` [2 s, slow 1] with `-ui-reduce-motion YES`: identical frames.
- Size: M

---

### 8a-K. Rankings: your row climbs past the players you overtook

- Goal: opening Rankings after a climb shows your row sliding up past the players you passed while your rank rolls down, with a glint for the top three.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/RankingsApp.swift` (rewrite), `native/App/Ledger/Features/Phone/RankingRecords.swift` (rewrite)
  - Delete: none
- Build:
  1. `RankingsApp.body`: `RankingsBoards()` with `.mbScreen(title: "Rankings", subtitle: PhoneApp.rankings.subtitle, accent: PhoneApp.rankings.mbAccent, showsBack: true)`; identifier `rankings-app`.
  2. `RankingsBoards`: state `kind`, `others`, `loaded`, `realCount` as today, NEW `@State private var board: RankBoardSummary?`, NEW `@State private var replay: RankReplay?` (NEW private struct: `before: [RankRowLine]`, `oldRank: Int`), NEW `@Namespace private var rowsNS`. NEW `struct RankRowLine: Equatable, Identifiable` (`id`, `rank`, `name`, `valueText`, `fraction`, `isYou`, `avatar: RankAvatar` (NEW enum: `.directory(PlayerProfile)` when found, `.name(String, isYou: Bool)`), `showsFigure`). `RankBoardSummary` (`Equatable`): `heroRank: Int?`, `heroContext`, `count`, `top: [RankRowLine]`, `around: [RankRowLine]`, `you: RankRowLine?`. Built in `load()` and on `kind` change, never in `body`: `Leaderboards.view(kind, me:, others:)`; avatars looked up in a dictionary built once per load: `Dictionary(OnlineDirectoryCache.players.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })`; `BoardProfiles.privacy` per row inside the build.
  3. Publish once per week: `load()` calls `Self.service.publish(me)` only when `UserDefaults.standard.integer(forKey: "rankings.publishedWeek") != e.state.week`, then stores the week. `.task(id: e.state.week)` stays for loading.
  4. Layout: `MBSegmented(selection: $kind, items: LeaderboardKind.allCases, title: { $0 == .netWorth ? "Net worth" : "Trading result" }, style: .tabs, label: "Board", identifier: { "board-kind-\($0.rawValue)" })`, item identifiers `board-kind-netWorth`, `board-kind-tradingResult`; only the selected board is built. `MBScroll`:
     - Hero `mbCard()` (identifier `board-hero`): `Text(kind == .netWorth ? "Your place by net worth" : "Your place by trading result").mbText(.cardTitle)`; rank `Text("#\(rank)").mbText(.heroFigure).contentTransition(.numericText(value: Double(rank)))`, "Not placed" in `bigFigure` when nil; `heroContext` caption. Loading: `MBSkeletonCard(kind: .hero)`.
     - Offline (loaded, `realCount == 0`, `online.offline`): `MBEmptyState(kind: .error)` "You are offline, so other players could not be loaded." with "Try again".
     - "Top N" card and "Around you" card (titles `cardTitle`), each a `VStack(spacing: 0)` of rows: rank `Text("\(rank)").mbText(.rowFigure, color: isYou ? MB.brassHi : MB.inkSoft).contentTransition(.numericText(value: Double(rank)))` width 36; avatar 36 pt (`PlayerAvatar(player:size: 36)` or `PlayerBackdropTile(...)` as today, or `PlayerAvatar(name:isYou:size: 36)`); name `name` (`MB.brassHi` for you, "You"); trailing value `rowFigure` (trading result in `MB.change`); under the name a 3 pt capsule `MB.well` with fill `fraction` (`MB.brassHi` for you, `MB.inkFaint` others) when `showsFigure`. Your row has the selected recipe behind it (`MB.selectedTop` to `MB.selectedBottom`, edge `MB.selectedEdge`, radius `MB.Radius.control`). Each row carries `.matchedGeometryEffect(id: line.id, in: rowsNS)`. Other rows push `profileCard(x)` with `MBPressStyle` (identifiers `board-row-<rank>`, yours `board-you`).
     - Captions and `RankingRecords()` after the lists.
     - Pinned your row (`safeAreaInset(edge: .bottom)`, identifier `board-your-row`): `MB.chromeTop` to `MB.chromeBottom` capsule bar with lift `.chrome`, rank `rowFigure` `MB.brassHi`, avatar 32, "You", value.
  5. The climb (signature): keys `"rankings.lastRank.\(kind.rawValue)"` and `"rankings.lastWeek.\(kind.rawValue)"` in `UserDefaults.standard`. After a load, when `you` exists, `lastWeek != e.state.week`, and `lastRank > you.rank` (a climb): build `replay.before` from the displayed list (top then around) by removing your row and inserting it at the index where `lastRank` would sit (`firstIndex { $0.rank >= lastRank }`, or the end when none), giving every other row whose rank is in `you.rank ... lastRank - 1` the rank `rank - 1` (they were one place higher before you passed them); show `before` first with the hero at `lastRank`. Then play the beats below and store `lastRank = you.rank`, `lastWeek = e.state.week`. Otherwise (first visit, same week, or a fall) store the values and show the board at once. A fall shows at once with no motion.
  6. `RankingRecords.swift`: NEW `struct RankingRecordsSummary: ScreenSummary` (key `"rankings.records"`): `rankTitle`, `inHall`, `retired: [(name, dateText)]` as a struct array (last 3, newest first). View: `mbCard()` "Hall of Fame": `MBRow` (leading `MBIcon.trophy` well in `MB.brass`, title `rankTitle`, subtitle "You are in the Hall of Fame" / "Not in the Hall of Fame yet"); `MBNewDot` before the title when `rankTitle` differs from `UserDefaults "rankings.lastRankTitle"` (then store it on disappear). "Retired from your companies" card of `MBRow`s (title name, trailing date `caption`). Identifier `rankings-records`.
- Beats (a climb from 14 to 9):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Board shows the "before" order; your row at its old place, hero "#14" | none | none |
  | 400 | `withAnimation(MBMotion.enter)` swaps to the real order: your row travels up by matched geometry past the five rows; their rank numbers roll down by one (`numericText`) | `select` | `select` |
  | 400 to 900 | Hero rank rolls #14 to #9 (`MBMotion.roll`) | none | none |
  | 900 | Hero settles | `figureLand` | `figureLand` |
  | 950 | Only when the new rank is 1 to 3: one sheen band crosses your row (0.6 s `easeOut`, `MB.sheen` @34%) | none | none |

- Reduce Motion: no travel; the list cross-fades from "before" to "after" in 0.15 s at 400 ms; the ranks cross-fade; haptics and sounds kept.
- Do not: search `OnlineDirectoryCache.players` per row; publish on every open; build both boards; animate a fall; run the climb twice in the same week.
- Bugs to fix in passing: `Features/Phone/RankingsApp.swift:132` linear avatar lookup per row; `:106` privacy per row in body; `:40` both board pages built; `:42, 169` publish on every open; `:83` hero "…" while loading (now a skeleton).
- Proof: screenshot `M18-rankings` (`-ui-open app:rankings`). Filmstrip `testF8A_14_RankClimb` [4 s, slow 4]: launch `-ui-open app:rankings -rankings.lastRank.netWorth 60 -rankings.lastWeek.netWorth -1`; your row travels up, the passed ranks roll, the hero rolls to the real rank. `testF8A_15_RankClimbReduced` [3 s, slow 4] with `-ui-reduce-motion YES`.
- Size: M

---

### 8a-L. Reviews: stars that fill one by one

- Goal: a company's reviews open on a big rating whose stars fill one by one, a five-slot histogram and review cards; every trade's absence is explained.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBStarRow.swift`
  - Change: `native/App/Ledger/Features/Phone/CompetitionApp.swift`, `native/App/Ledger/Features/Phone/CompetitionReviews.swift` (rewrite)
  - Delete: none
- Build:
  1. `MBStarRow.swift` (NEW, as proposed under "Needed from DESIGN.md"): `struct MBStarRow: View` with `rating: Double`, `size: CGFloat` (16 or 24), `animated: Bool`. Five stars side by side, gap 3: each an `MBIconView(.star, size: size, color: MB.inkFaint)` with, over it, the same symbol's filled variant `star.fill` in `MB.brassHi` masked from the left to the star's fill fraction (`min(1, max(0, rating - index))`). When `animated`, the fills appear star by star 90 ms apart on `MBMotion.enter` (opacity and scale 0.8 to 1 of the fill layer), with `MBHaptics.play(.tick)` as each full star lands (at most 5). Accessibility: one element "4.3 out of 5 stars". RM: all fills fade in together 0.15 s, no ticks.
  2. `CompetitionApp.swift`: `.appScreen(...)` becomes `.mbScreen(title: "Reviews", subtitle: PhoneApp.competition.subtitle, accent: PhoneApp.competition.mbAccent, showsBack: true)`; keep `reviewCompanies(_:)` and `lineKey(_:_:_:)`; add NEW `static func excludedCount(_ e: GameEngine) -> Int` (open companies whose family is `fin`, `energy` or `club`).
  3. `CompetitionReviews.swift`:
     - Keep `extension Glyph { static let reviewStar }` only while another caller exists (`grep`); `StarRatingView` keeps its name and parameters (caller `Features/Companies/CompanyCustomers.swift:38`) and its body becomes `HStack { MBStarRow(rating: rating, size: size >= 18 ? 24 : 16, animated: false); if showsNumber { Text(String(format: "%.1f / 5", rating)).mbText(.caption).monospacedDigit() } }`.
     - NEW `struct ReviewsSummary: ScreenSummary` (key `"reviews.\(companyID)"`): `companies: [(id, name)]` as a struct array, `chosenID`, `excludedNote: String?` ("Banks, energy companies and clubs have no customer reviews." when `excludedCount > 0`), `enough`, `rating`, `word`, `count`, `histogram: [Int]` (5), `lines: [ReviewCardLine]` (NEW: `id`, `stars`, `whenText`, `text` (`tidyMoney`), `whoText` (flag + who, age), `isNew` from `CompetitionApp.lineKey`). `make` calls `e.reviewSummary(co, limit:)` once.
     - Layout `MBScroll`: company chips (`MBChip` per company, identifiers `competition-business-<id>`; the `Menu` and `BusinessPickerLabel` go; delete `BusinessPickerLabel` if `grep` finds no other caller); `excludedNote` caption; rating card `mbCard()`: `Text(String(format: "%.1f", rating)).mbText(.heroFigure).contentTransition(.numericText(value: rating))` with "out of 5" `caption` unit, `MBStarRow(rating: rating, size: 24, animated: true)` (animated on first appearance and on each company change), `Text(word + " · " + count).mbText(.body, color: MB.inkSoft)`; not enough: `Text("No rating yet").mbText(.bigFigure, color: MB.inkSoft)` and the count caption. Histogram card: `MBBarSlots(values: histogram as Double, labels: ["1★","2★","3★","4★","5★"], currentIndex: Int(rating.rounded()) - 1)`. "What customers say": a `LazyVStack` of `mbCard(lift: .flat)` review cards: `MBStarRow(rating: Double(stars), size: 16, animated: false)`, `whenText` `caption`, text `body`, who `caption`; `MBNewDot` and `cardIn` on first appearance for `isNew` lines (keep the `store.isNew(.competition, key)` read through the summary).
     - States: no companies: `MBEmptyState(drawing: .nothingYet, title: "Reviews arrive once a business is open and customers come.", action: nil)`; no reviews: `MBEmptyState(drawing: .nothingYet, title: "No reviews yet. Customers write once they have bought.", action: nil)`.
     - Company change: the chip plays its own `tick` and `tap`; the rating digits roll; stars refill; review list `.id(chosenID)` with opacity transition and `rowStagger` for the first 12.
- Beats (opening or switching to a company rated 4.3):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Rating digits roll to 4.3 | none | none |
  | 0, 90, 180, 270 | Stars 1 to 4 fill | `tick` at each | none |
  | 360 | Star 5 fills to 30% | none | none |
  | 0 to 420 | Histogram slots grow 35 ms apart (`MBBarSlots`) | none | none |
  | 150 to 570 | Review cards `rowStagger` | none | none |

- Reduce Motion: stars, slots and cards fade in together 0.15 s; no ticks.
- Do not: render stars as unicode text; keep two star renderings; silently drop excluded trades; use `ProgressLine` or a `Menu`.
- Bugs to fix in passing: `Features/Phone/CompetitionReviews.swift:19, 147` two star renderings (unicode text); `:7` `Glyph.reviewStar` used only in empty states; `Features/Phone/CompetitionApp.swift:21` trades excluded silently; `CompetitionReviews.swift:146` one-off serif 44 pt font.
- Proof: screenshot `M19-reviews` (`-ui-open app:competition`). Filmstrip `testF8A_16_ReviewStars` [3 s, slow 4]: the stars fill one by one.
- Size: M

---

### 8a-M. Expand abroad: choosing a country

- Goal: choosing a country to expand into is a short list of country rows with costs, a detail card that slides in, and a confirmed register, not a pricing table.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Phone/ExpandAbroadView.swift` (rewrite)
  - Delete: none
- Build:
  1. `AbroadOptionsView(companyID:country:)` signature unchanged (callers `Features/Companies/EntityAbroad.swift:46`, `Features/World/WorldCountries.swift:91`, and `NavRoute.abroad` from 8a-A).
  2. NEW `struct AbroadSummary: ScreenSummary` (key `"abroad.\(companyID)"`): `found` (company exists and is live), `companyName`, `weakBrand` (`co.reputation < 35`), `liquid` (`Payments.liquid(e.state)`), `homeCurrency`, `options: [AbroadOptionLine]` (NEW: `code`, `name`, `costText` formatted with `e.context.currency(code, e.state)` once, `cost: Double`, `weeks: Int`, `note` ("You operate here" / "Head-office desk" / ""), `affordable`, `hasDesk`, `currencyCode`). `make` calls `e.abroadOptions(companyID:)` and `Abroad.foreignCountries` once.
  3. Layout: `.mbScreen(title: "Where to?", subtitle: "Pick the country for \(companyName)", accent: MBAccent.brass, showsBack: true)`; `MBScroll`:
     - `MBHeroFigure(label: "Cash and savings", amount: liquid, currency: homeCurrency, unit: code, delta: nil, deltaCaption: "Registration and share capital come from this.")` in an `mbCard()`.
     - Weak brand: `mbCard()` with `MBStatusPill(text: "Brand too weak", state: .tight)` and the existing sentence "Build \(name)'s reputation at home first. A new company starts low, so this usually clears after its first weeks of trading."
     - Countries card `mbCard()`: `MBRow` per option (title `name`, subtitle `"\(weeks) weeks to register" + (note.isEmpty ? "" : " · " + note)`, trailing `costText` as `rowFigure` in `MB.caution` when not affordable, selected state = the `MBChip` selected recipe behind the row), identifiers `abroad-country-<code>`, tap sets `chosen` inside `withAnimation(MBMotion.enter)` with `MBHaptics.play(.select)`. No options: `MBEmptyState(drawing: .nothingYet, title: "This trade cannot be opened in any other country.", action: nil)`.
     - Detail card (when `chosen` is set), `.id(chosen)` with `cardIn` on first insertion and an opacity-plus-12 pt cross-slide when the country changes: `Text("Open in \(name)").mbText(.cardTitle)`; `MBRow` "Registration about N weeks" (leading `.hourglass`, subtitle the desk note); `MBRow` with leading `.check` in `MB.gain` "Covered by cash and savings" or `.warning` in `MB.caution` "More than your cash and savings today" (subtitle "Registration would fail until you have the money."); `Button("Register in \(name) for about \(costText)")` in `MBPrimaryButtonStyle(size: .large)`, disabled with blocked reason "Build the brand's reputation at home first." when weak, identifier `abroad-register`.
     - The brand note: `Text("Brand carried over: about 55% of reputation, 40% of awareness.").mbText(.caption)` and `MBRoundButton(icon: .info, label: "Expanding abroad")` opening an `.fit` `mbSheet` with the existing full sentence.
     - Register: the existing `PendingAction` (title, message, button "Register", amount, currency) shown with `.mbConfirm($pending)`; on confirm the existing `store.act { $0.expandAbroad(...) }` switch with its toasts (remove `Haptics.*`) and `store.openCompany(id)` on success.
     - Missing or closed company: `MBEmptyState(drawing: .nothingFound, title: "This company is no longer open, so it cannot expand.", action: nil)` (replaces the wrong "Your first week's data arrives on Monday").
- Beats (choosing a country):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Row tapped; selected background moves to it | `select` | `select` |
  | 0 to 400 | Detail card enters (`cardIn`) or cross-slides 12 pt to the new country | none | none |

- Reduce Motion: the detail card fades 0.15 s.
- Do not: draw a globe, map, route line or passport stamp (decision 8.5: no world map; no paper); keep `SharpTable`, `InfoLine`, `HeroFigure` or `PrimaryAction`; compute `context.currency` in `body`.
- Bugs to fix in passing: `Features/Phone/ExpandAbroadView.swift:49` wrong fallback copy for a missing company; `:38, 66` row select with no feedback and a detail card that pops in; `:36, 61` `abroadOptions` and `context.currency` per row per body.
- Proof: screenshot `M20-abroad` (`-ui-open abroad:cafe`, then tap the first `abroad-country-*`): the rows and the detail card.
- Size: S

---

### 8a-P. Proof: shots and filmstrips for this stage

- Goal: every screen and moment of this stage is shown in one screenshot run and one filmstrip run so it can be checked without a Mac.
- Files:
  - Create: `native/App/LedgerUITests/ScreenShotsStage8a.swift`, `native/design/polish/proof/stage-8a/runs.txt`
  - Change: `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`, `native/App/LedgerUITests/ScreenShotsTests.swift` (only `extraArguments(for:)`)
  - Delete: none
- Build:
  1. `ScreenShotsTests.extraArguments(for:)`: `"M"` gives `[]` (the showcase game as is).
  2. `ScreenShotsStage8a.swift`: `extension ScreenShotsTests { func testM_PhoneAndBank() }` using only the helpers 0-F lists (`screen`, `page`, `popup`, `seekID`, `tapID`, `ok`, `has`, `clearPopups`). Each shot opens by URL from Home (`clearPopups()`, then `_ = tapBack()` until no Back button, at most 4 times, then `app.open(URL(string: "ledger://test/open?route=<route>")!)`): `M01-phone-home` route `phone`; `M03-bank` `app:bank`; `M04-bank-statements` `app:bank` then `tapID("bank-tab-Statements")`; `M05-bank-loans` and `M06-loan-sheet` `app:bank` then `tapID("bank-loan-<id>")` with the first `bank-loan-` button found by `seekID`; `M07`, `M08`, `M09` loan steps by `tapID("bank-apply-loan")`, `tapID("bank-loan-choose")`, `tapID("bank-loan-continue")`; `M10-bank-tx-detail` as in 8a-E; `M11-fund-manager` `market:invest` then `tapID("invest-fund-manager")`; `M12-activity` `app:stats` then `tapID("stats-money")`; `M13-desk` `app:desk`; `M14-news`, `M15-news-players`, `M16-news-paper`, `M17-news-weather` `app:news` then the identifiers of 8a-I and 8a-J; `M18-rankings` `app:rankings`; `M19-reviews` `app:competition`; `M20-abroad` `abroad:cafe`. `M02-phone-locked` runs in a second method `testM2_PhoneLocked` launched with `-showcase-level 2` (add `"M2"` to `extraArguments` giving `["-showcase-level", "2"]` after the base showcase arguments, so the later value wins).
     Step 3 (no loan in the save): if no `bank-loan-` button exists for `M05`, the test applies for a loan first: `bank-apply-loan`, `bank-loan-choose`, `bank-loan-continue`, `app.buttons["bank-loan-sign"].press(forDuration: 1.5)`, wait 4 s, tap the screen centre (Continue), then shoots.
  3. `FilmTests.swift`: add the clip methods named in each package's Proof (`testF8A_01_OpenBank` to `testF8A_16_ReviewStars`), each following the 0-E helper rules (`launch([...])`, `hold(1.5)`, trigger, `hold(window)`), with the launch arguments and triggers given there; long presses use `press(forDuration: 1.5)`.
  4. `film-list.txt`: append one line per clip: `testF8A_01_OpenBank 4 4`, `testF8A_02_OpenBankReduced 3 4`, `testF8A_03_PhoneWake 3 4`, `testF8A_04_Unlock 3 4`, `testF8A_05_PayPart 5 4`, `testF8A_06_LoanApproved 12 4`, `testF8A_07_LoanApprovedReduced 4 4`, `testF8A_08_StatementEarlier 3 4`, `testF8A_09_ActivityFilter 3 4`, `testF8A_10_DeskPick 3 4`, `testF8A_11_NewsEdition 3 4`, `testF8A_12_WeatherSky 2 1`, `testF8A_13_WeatherSkyReduced 2 1`, `testF8A_14_RankClimb 4 4`, `testF8A_15_RankClimbReduced 3 4`, `testF8A_16_ReviewStars 3 4`.
  5. `proof/stage-8a/runs.txt`: one line per CI run, `<run id> <workflow> <which> <result> <one line>`.
- Beats: none of its own.
- Reduce Motion: the `Reduced` clips above.
- Do not: shoot by coordinates (except the single centre tap for Continue); add sleeps beyond the 0-E/0-F rules; rename existing shot sets.
- Bugs to fix in passing: none.
- Proof: one `which=screens` run gives `M01` to `M20` with no `SKIPPED-` file except an allowed `SKIPPED-M10`; one proof run gives the 16 strips, cut with `native/tools/filmstrip.sh <run id> native/design/polish/proof/stage-8a`, each opened with the Read tool and checked against its package's beats table. Owner TestFlight checklist: the icon open and Back shrink feel continuous; the loan Approved moment haptics (`momentRise`, `sealThud`) and sounds; paying a loan plays one money haptic; star ticks in Reviews; no sound anywhere in News, Weather or Activity except control taps.
- Size: M

## Order and parallel work (which packages can run at the same time, which files collide)

1. 8a-A first (it removes the splash, adds `NavRoute.abroad`, the grow slots, `\.mbHeaderHelp` and the test hook cases that later proofs use). It is the only package that edits `GameStore.swift`, `TestHookRunner.swift`, the `NavRoute` file, `CompanyRouteDestinations.swift`, `MBGrow.swift`, `MBScreen.swift` and `PhoneAppScreen.swift`.
2. Then in parallel, each on its own files: 8a-C (`BankView.swift`, `BankLoanDetail.swift`, `BankMoveSheets.swift`), 8a-E (`BankStatementsTab.swift`, `BankTransactions.swift`, `Design/Charts/MBDonut.swift`), 8a-F (`MoneyPeopleActions.swift`), 8a-G (`ActivityView.swift`, one line of `StatsApp.swift`), 8a-H (`DeskApp.swift`), 8a-I (`NewsView.swift`, `PlayerNewsSection.swift`), 8a-J (`NewsWeather.swift`), 8a-K (`RankingsApp.swift`, `RankingRecords.swift`), 8a-L (`CompetitionApp.swift`, `CompetitionReviews.swift`, `Design/Components/MBStarRow.swift`), 8a-M (`ExpandAbroadView.swift`).
3. 8a-B after 8a-C and 8a-E: it calls their new no-argument `BankLoansTab()` and `BankStatementsTab()`, and deletes `BankCard` only once they no longer use it. 8a-D after 8a-B: it sets `BankDisplay.shared.heldBalance`, which 8a-B creates.
4. 8a-P last; it can be written alongside step 2 but runs only after everything is merged.

Interface contracts between packages (keep exactly): `BankLoansTab()`, `BankStatementsTab()`, `WeatherSection()`, `PlayerNewsSection()`, `WeatherText`, `WeatherCity`, `BankDisplay.shared.heldBalance`, `LoanDetailSheet(loanID:)`, `BankLoanApplyFlow(prefill:)`, `AbroadOptionsView(companyID:country:)`, `FundManagerCard(engine:)`, `HostingSection(engine:onlyRival:)`, `LendPieceSection(engine:piece:)`, `StarRatingView(rating:size:showsNumber:)`, `BankTransactionDetailScreen(companyID:transactionID:)`.

Collisions outside this stage: `Features/Stats/StatsApp.swift` (8a-G changes line 107 only; if stage 4 has rewritten the Stats screen, apply the same change to wherever it pushes `ActivityView`); `Core/GameStore.swift` (8a-A, three small edits); `Design/Components/MBScreen.swift` and `Design/Motion/MBGrow.swift` (additions only). CI batches: push A alone; then C, E to M together; then B and D together; then P.

## Surface coverage

| surface | file | package id |
|---|---|---|
| PhoneHome | Features/Phone/PhoneHome.swift:6 | 8a-A |
| AppIcon | Features/Phone/PhoneAppScreen.swift:14 | 8a-A |
| PhoneAppScreen + AppLaunchSplash | Features/Phone/PhoneAppScreen.swift:43 | 8a-A (the splash file itself is deleted by stage 2, 2-J; 8a-A rebuilds the screen around the grow) |
| AppFirstOpenHelp | Features/Phone/PhoneAppHelp.swift:22 | 8a-A |
| BankApp | Features/Phone/BankApp.swift:30 | 8a-B |
| BankAccountScreen | Features/Phone/BankAccountView.swift:7 | 8a-B |
| BankLoansTab / BankAccountLoans | Features/Phone/BankView.swift:7 | 8a-C |
| LoanDetailSheet | Features/Phone/BankLoanDetail.swift:8 | 8a-C |
| RepayLoanSheet | Features/Phone/BankView.swift:120 | 8a-C |
| BankLoanApplyFlow | Features/Phone/BankLoanApply.swift:6 | 8a-D |
| BankStatementsTab | Features/Phone/BankStatementsTab.swift:8 | 8a-E |
| BankTransactionDetailScreen | Features/Phone/BankTransactions.swift:27 | 8a-E |
| PlanStatement | Features/Phone/PlanStatement.swift:8 | stage 6 (it is part of the new-company set-up, which decision 6.3 replaces with one founding flow) |
| ActivityView | Features/Phone/ActivityView.swift:5 | 8a-G |
| DeskApp | Features/Phone/DeskApp.swift:33 | 8a-H |
| DeskChoicePopup | Features/Phone/DeskApp.swift:202 | 8a-H (deleted; answers on the card) |
| WeeklyPlanCard | Features/Phone/DeskApp.swift:217 | 8a-H |
| HostingSection | Features/Phone/MoneyPeopleActions.swift:8 | 8a-F |
| LendPieceSection | Features/Phone/MoneyPeopleActions.swift:78 | 8a-F |
| FundManagerCard | Features/Phone/MoneyPeopleActions.swift:122 | 8a-F |
| NewsView | Features/Phone/NewsView.swift:7 | 8a-I |
| Paper page | Features/Phone/NewsView.swift:277 | 8a-I |
| PlayerNewsSection | Features/Phone/PlayerNewsSection.swift:7 | 8a-I |
| WeatherSection | Features/Phone/NewsWeather.swift:7 | 8a-J |
| RankingsBoards | Features/Phone/RankingsApp.swift:20 | 8a-K |
| RankingRecords | Features/Phone/RankingRecords.swift:7 | 8a-K |
| CompetitionReviews | Features/Phone/CompetitionReviews.swift:29 | 8a-L |
| AbroadOptionsView | Features/Phone/ExpandAbroadView.swift:8 | 8a-M |

Non-surface items of the map report: `Design/PhoneKit.swift` components: stage 10 (deleted when no caller is left; this stage removes every use in the files it owns); `Core/UpdateBadges.swift`: 8a-A; `Core/PhoneAlerts.swift`: 8a-A; `Features/Phone/OutsideChrome.swift`: stage 8 brand-apps part (this stage removes its last use in this slice, News); `Features/Phone/BankMoveSheets.swift`: 8a-C; `GovernmentNewsSection` inside News: stage 8 World part.

## Risks and how each is contained

- The grow transition with a second source per route (widgets) relies on `matchedTransitionSource` ids that differ by a slot suffix. Contained: `mbGrowDestination` zooms only when `MBGrowRegistry` holds the exact id, else it uses the system slide (2-J's rule), so a wrong slot can never break navigation; 8a-A's proof films an icon open, and the owner checks a widget open on TestFlight.
- The running balance may not reconcile because `accountLines` mixes company movements into the personal statement. Contained: 8a-E checks the reconstructed opening against the statement's opening and hides the balance column for that period when they differ by more than 1, rather than showing a wrong figure.
- Holding the shown balance across the loan moment depends on `MBEventCenter.stage` becoming nil after Continue. Contained: `BankDisplay.heldBalance` is cleared on refusal and failure, and also in `BankAccountScreen.onDisappear`, so a missed signal can never freeze the balance beyond leaving the Bank.
- Removing the "I agree" checkbox changes what "agreed" means for the engine. Contained: the hold to sign is the explicit act and the caption above it says so; `applyForLoan` still receives `agreed: true` only from the landed hold.
- DESIGN.md does not pin some component signatures (`MBSegmented` items, `MBStepper` step and format, `MBRow` trailing caption, `MBField` lines). Contained: the exact forms used here are listed under "Needed from DESIGN.md"; the first package that needs one adds it in the component's own file exactly as listed and no package invents a local variant.

## Deliberately not done

- AppIcon signature, painted `phoneicon.*` art: decision 8.1 chose one family of tinted-glass icons (DESIGN.md 12.4: no painted icons).
- PhoneHome gap "no dock, no sections": decision 8.1 keeps a phone home screen of one icon family; a dock and section labels were not chosen. `PhoneSection` stays only as the launcher order.
- AppFirstOpenHelp signature (a clerk or editor leaning in with a speech bubble): no new character art (decision 1.3 limits new painting to the 30 moment paintings); the help moves behind a header info button instead.
- BankApp signature (bank crest in the band, balance stamped like a passbook): no new crest art and no paper (decisions 1.3 and 2.4); the brass header flood and the rolling hero carry the bank's identity.
- BankAccountScreen signature (a teller-printed slip slides up under the balance): no receipts or paper anywhere (decision 2.4); the balance rolls with its delta label instead.
- BankLoansTab signature (promissory notes, ink-filling bars, a red MISSED rubber stamp): decision 8.2 chose loan cards with a repaid ring; a missed instalment is an `MBStatusPill` and a loss-toned ring.
- LoanDetailSheet signature ("PAID IN FULL" stamp and a torn perforation; a desk negotiation scene): no paper or tearing (2.4); paid off lands `MBSeal("Paid")`, the banker's counter slides in as a reply card.
- RepayLoanSheet signature (coins sliding from Available into the loan): no flying coins (2.4); the figures roll instead.
- BankLoanApplyFlow signature (an APPROVED stamp thumps on a sheet sliding across a desk; a banded bundle of notes drops into the balance): decision 8.2 chose the gold card moment (Approved) with the amount rolling into the balance; no paper, no notes.
- BankStatementsTab signature (a statement slip printing line by line out of a slot): no paper (2.4); periods cross-slide and the rows stagger in; the donut sweep is done.
- BankTransactionDetailScreen signature (torn receipt edge, handwritten margin note): no paper or handwriting (2.4).
- PlanStatement (receipt tally, reserve line glowing): stage 6 owns the founding flow (decision 6.3).
- ActivityView signature (ledger tape, lines folding like paper): no paper (2.4); filtering fades and staggers.
- DeskApp signature (a leather notebook whose cover embosses): no leather, paper or embossing textures (2.4, 1.3); the cover colour tints the notebook icon and chips.
- DeskChoicePopup signature (options as index cards sliding into the notebook): no popup (the question is answered on its card, as decision 4.5 does for Home decisions) and no paper.
- WeeklyPlanCard "next perk unlocks with a seal": a perk is not a deal or milestone, and `MBSeal` is reserved for those (DESIGN.md 6.4); the perk text and capsules show progress.
- HostingSection signature (engraved invitation into an envelope): no paper (2.4).
- LendPieceSection signature (keys handed over): no new art; the piece shows an "Away" status pill.
- FundManagerCard "live sparkline against the index": the engine keeps no history of the managed balance, so there is nothing true to draw; the balance rolls and the result pill shows the return.
- NewsView signature (a paper dropping in folded and unfolding; a red WARNING banner rolled across the masthead): no paper (2.4); a new edition's stories slide in and a bad week flashes the lead card and shows a Warning pill. No photographs (no new art).
- Paper page signature (an archive drawer of yellowing clippings): no paper (2.4).
- PlayerNewsSection signature (a wire ticker with typewriter ticks): sound is silent for feeds (DESIGN.md 9.1) and no typewriter cue exists; new items enter with `cardIn`.
- RankingRecords signature (a brass plaque engraving the rank title): no engraving art; a changed rank title shows `MBNewDot`; the rank moment itself is stage 5's `Moment(.rank)`.
- CompetitionReviews "pinned comment cards with the customer's flag": no pins (paper); review cards enter with `cardIn` and keep the flag in the text.
- AbroadOptionsView signature (globe, route line, passport stamp): decision 8.5 says no world map, and no paper.

## Needed from DESIGN.md

1. `MBSegmented` item identifiers: stage 2 (2-I) built `init(selection:items:title:style:label:)`. Add `identifier: ((T) -> String)? = nil` as the last parameter; it sets each item's accessibility identifier (existing UI tests and tours rely on `bank-tab-*`, `news-section-*`, `board-kind-*`). Added by the first package of this stage that needs it, in `Design/Components/MBSegmented.swift`.
2. Grow from a second control (7.4): `mbGrowSource(_ route: NavRoute, slot: String = "")` (stage 2's modifier with one added parameter) and `GameStore.zoomSlots: [String: String]`, read by `mbGrowDestination` to pick `route.key` or `route.key + "#" + slot` as the source id. Used by the phone widgets; also fits any card that opens the same route as an icon.
3. Header help: `struct MBHeaderHelp: Equatable { title: String; text: String; key: String }` and `\.mbHeaderHelp`, read by `MBHeader`, which then shows `MBRoundButton(icon: .info, label: "What this app does")` with a first-visit `liveDot` ring and opens an `.fit` sheet. Replaces the first-open help popup.
4. `MBCrestWell(icon: MBIcon, size:)`: a crest well showing an `MBIconView` (size x 0.44, `MB.brassPale`) instead of art, for institutions with no crest (the bank in the loan moment). And for `MBMomentLayout.contract` when `companyID` is nil: the left well shows the player's flattened head (`MBArtKey.avatarHead`) with the role line "You".
5. `MBTermCapsules` for terms over 12 months: draw one capsule per year (`total = ceil(months / 12)`) with the label "3-year term"; the loan moment's bottom well uses it.
6. `MBRow` trailing caption: `trailingCaption: String?`, `micro` in `MB.inkFaint` under the trailing figure (running balance, "Left £X" in schedules).
7. `MBDonut(slices: [MBDonut.Slice], centre: String, centreCaption: String)` in `Design/Charts/`: recipe as in 8a-E step 1 (132 pt, 18 pt arcs, 1.5 degree gaps, series colours of 2.5 plus `MB.inkFaint` for "Other", `drawOn` sweep 0.6 s, accessible values).
8. `MBStarRow(rating: Double, size: CGFloat, animated: Bool)` in `Design/Components/`: recipe as in 8a-L step 1. It needs an exception to 12.1 "filled variants are never used alone": `star.fill` is allowed inside `MBStarRow` only, always over the outline.
9. `MBStepper`: stage 1 built `MBStepper(value:range:label:)`; add `step: Double = 1` and `format: ((Double) -> String)? = nil` so non-money values (a margin in percent) can be stepped.
10. `MBField` lines and placeholder: stage 1 built `MBField(text:prefix:suffix:message:isAmount:)`; add `placeholder: String = ""` and `lines: ClosedRange<Int> = 1...1`; heights grow by the body line height per extra line.
11. Notebook covers: `MB.cover(_ name: String) -> Color` in `MBColor.swift` with sage #86B4A0, clay #C8706A, slate #7F9BC4, ink #9A94C4, sand #D0A86F, moss #86B890, default `MB.brass`. Used only as the notebook icon tint and the cover chip dot (a cosmetic, not a meaning colour).
12. `MBRingGauge` tone names: pin `tone: Tone` with cases `.brass` (fill `MB.brassHi`, the default), `.gain`, `.caution`, `.loss`.
13. `MBGlowChart(points:range:labels:)` types: `points: [Double]` (oldest first), `range: ClosedRange<Double>`, `labels: [String]` (4 x-axis labels, the last "Today").
14. Weather icons for 12.2: `.sun` `sun.max`, `.cloud` `cloud`, `.rain` `cloud.rain`, `.snow` `snowflake`.
15. An ambient loop row for 7.8: `weatherSky`: the condition layer behind the weather now card (rain fall, cloud drift, sun breathing, storm flash every 6 s), 30 fps `Canvas`, paused by the same six rules; Reduce Motion and Low Power draw one still frame.
16. Locked-notice toasts: an `MBToast` for a `Toast` whose `style` is "locked" plays no haptic and no sound, because the locked control (`MBAppIcon`, `MBTabBar` item, `MBLockedCard`) already played `refuse` (one cue per event, 8.4.5).
17. Summary pattern: DESIGN.md 14.2 shows `.task(id: store.revision)`; stage 3-B built `GameStore.summary(_:_:)` with `ScreenSummary`. This stage uses 3-B's form; 14.2 should be updated to it so later stages do not mix the two.
