# Popups and navigation: polish map

Slice: `Design/` popup files, `Design/NavigationRoutes.swift`, `SegmentPager`, `TabPager`, `Core/CustomTab.swift`, `Core/GameStore+Popups.swift`, `Features/Root/*`. Paths are relative to `native/App/Ledger`. Read-only mapping from the source; nothing here was run on a device, so behaviour marked "by code reading" needs one check on a phone.

## Overview

This slice is the frame every other screen sits in: the root state switch, the five-tab shell, the route table for pushes, and one home-made popup system that draws every dialog in the game.

What is on screen today:

- One card shape for everything. `CenterSheetFrame` draws a flat near-black rounded rectangle (radius 28, 0.75 pt edge, a faint tone-coloured glow at the top) over a 60% black dim. A purchase confirm, a foreclosure warning, a trophy, a weekly report and a help text are all that same card with different text and an SF Symbol in a ring.
- Motion is six entrance curves on that one rectangle (scale, offset, fade) and one exit: a 0.2 s opacity fade. Nothing in the slice animates anything about the fiction (money, people, companies).
- There is no toast. Every "notice" is a blocking modal with a button. Success feedback after an action is either a second modal ("Done") or nothing at all.
- Tab changes are a hard cut. Pushes are the stock UIKit slide. A zoom transition is wired up but switched off by a flag nothing sets.
- Sound is seven stock iOS system sound IDs, off by default. There are no audio files in the app. Haptics are `UIFeedbackGenerator` only.
- Several things are dead or likely broken: see "Dead, broken or unfinished" in Cross-cutting.

---

## A. Navigation architecture

### Root state switch
`RootView.body` (`Features/Root/RootView.swift:17-25`) picks one of five screens with a plain `if/else`, no transition between them:

1. `TermsView` until terms are accepted.
2. `ProgressView().tint(Theme.gold)` while the save loads (`:21`).
3. `GameOverView` when `state.isGameOver` (`:23`).
4. `GameShell` (the game).
5. `StartView` when there is no engine.

Layers stacked on top, bottom to top (`:29-43`): game content, `MotionOverlay` (flying money chip), `LinkRewardBanner`, `PopupLayer` (registrations only), `PopupHostLayer` (every popup). While a store popup is open the whole game underneath has hit-testing and scrolling switched off (`:27-28`).

Two global animation kills: Reduce Motion clears every transaction's animation (`:31`); Low Power Mode sets `disablesAnimations` on the whole app (`:46`). In Low Power Mode the game has no animation at all.

### Tabs
- `AppTab` (`Core/GameStore.swift:11-26`), in bar order: Store (`custom`), Group, Home (`company`, launch tab), Startups (`projects`), Phone.
- Phone layout: `PhoneShell` (`RootView.swift:64-96`) = `TabPager` + a floating `PillTabBar` overlay at the bottom.
- `TabPager` (`Design/TabPager.swift:10-25`) draws only the selected tab and gives it `.id(tab)`, so a switch destroys the old tab and builds the new one in the same frame. No cross-fade, no slide, no shared element.
- `store.selectTab` (`GameStore.swift:837-848`) pops the target tab to its root by default and bumps `rootTokens`, so every tab switch lands on the tab's first screen. Tapping the current tab pops to root. A locked tab (Startups) refuses with a warning haptic and a "locked" notice popup.
- iPad / regular width: `SidebarShell` (`RootView.swift:98-130`), a stock `NavigationSplitView` with a `List` sidebar.

### Stacks
Each tab root owns a `NavigationStack` whose path lives in the store (`stacks[tab]`):

| Tab | Root view | Stack declared at |
|---|---|---|
| Home | `CompaniesView` | `Features/Companies/CompaniesView.swift:18` |
| Group | `GroupView` | `Features/Companies/GroupView.swift:13` |
| Startups | `StartupsView` | `Features/Phone/StartupsView.swift:112` |
| Phone | `PhoneHome` | `Features/Phone/PhoneHome.swift:17` |
| Store | `CustomTabView` → `StoreApp` | `Features/Root/CustomTabView.swift:19` |

All five attach `.companyRouteDestinations()` (`CompanyRouteDestinations.swift:63-73, 120-122`): one `navigationDestination(for: NavRoute.self)` that builds `CompanyRouteDestination`, a 15-case switch (`:25-46`).

### How a screen is pushed
- `store.push(route)` (`GameStore.swift:792-798`) always pushes on the current tab ("links never change tab"). A repeat of the same route within 0.4 s is dropped.
- `setPath` → `collapse` (`:767-790`): if a route with the same `NavRoute.key` is already in the stack, the stack is cut back to it instead of growing. `.market` is rewritten to `.app(.market)`. A link to a Manage page becomes two levels (company, then page).
- `openCompany` pushes on the next main-actor turn (`:810-816`). `replaceTop` swaps the top route for the company switcher (`:800-808`).
- About 40 screens also push locally with `navigationDestination(isPresented:/item:)` (for example `Features/Store/BoxView.swift:100-102`, `Features/Companies/CompanySales.swift:44-45`). Those pushes are not in the store path, so `collapse`, `depth` and `onHomeRoot` do not see them.
- Every pushed screen hides the system bar and draws its own header through `.appScreen` (`Design/NewLook.swift:379-425`). The back swipe is re-enabled for all stacks by a `UINavigationController` extension (`Design/Motion.swift:54-92`).

### How the phone apps open
- Phone tab root is the launcher grid (`PhoneHome.swift:23-60`): tap an `AppIcon` → `path.append(.app(app))`. From anywhere else: `store.openApp(app)` (`GameStore.swift:857-862`) pushes `.app(app)` on the current tab. `.store` switches to the Store tab instead.
- `.app(app)` builds `PhoneAppScreen` (`Features/Phone/PhoneAppScreen.swift:43-62`), which wraps the app in `AppLaunchSplash` (`Design/AppLaunchSplash.swift`): a full-screen gradient with a 128 pt icon that scales 0.86 → 1 and the app name, held 0.5 s, then a 0.22 s fade. Tap skips it. Profile has no splash.
- So an app opens as: stock nav slide in from the right, with a splash already covering the destination, then a fade. The icon the player tapped and the splash icon are not connected.

### Transitions between screens: the complete list
| Where | Transition |
|---|---|
| Root state (terms, loading, start, game, game over) | none, hard cut |
| Tab ↔ tab | none, hard cut; `Haptics.tap()` (`RootView.swift:94`) |
| Any push or pop | stock UIKit slide; interactive edge swipe |
| Company row → company, app icon → app | iOS 18 zoom is coded (`CompanyRouteDestinations.swift:79-112`, sources at `CompaniesView.swift:327`, `PhoneAppScreen.swift:25`) but gated on `UserDefaults "ledger.zoomOn"`, which nothing in the repo ever sets. Off for every player. |
| Phone app open | `AppLaunchSplash` fade over the pushed screen |
| Company switcher | `replaceTop`: whatever `NavigationStack` does for a same-depth path swap; `Haptics.choose()` |
| Sub-tabs inside a screen | `SegmentPager`: `TabView` page style, finger-driven swipe (18 call sites) |
| Popup in | one of six scale/offset/fade springs (`Design/PopupEntrance.swift`) |
| Popup out | 0.2 s opacity fade (`Design/PopupHost.swift:116-119`) |
| Popup → popup | 0.2 s cross-fade, dim layer included |
| System modals | `.sheet` ×3 (`Features/Stats/AnnualReportView.swift:193`, `Features/Market/MarketExchangeLive.swift:87, 90`), `confirmationDialog` ×1 (`Features/Online/SignInButtons.swift:79`), 42 `Menu`s, `ShareLink` ×4 |

---

## B. How popups and "toasts" are queued and shown

### Pipeline
1. A view declares a popup with one of three modifiers: `.centerSheet(isPresented:/item:)` (`Design/CenterSheet.swift:324-333`, priority `.panel`), `.confirmAction($pending)` (`Design/Components.swift:577-620`, priority `.confirm`), or `.hostedPopup(key:priority:active:)` (`Design/PopupHost.swift:280-282`).
2. Each becomes a `HostedPopupModifier` (`PopupHost.swift:235-275`), which puts a hidden zero-size `UIView` (`PopupRegistration`, `:141-201`) behind the view. On every SwiftUI update that view hops to the main queue and upserts or removes its entry in the root `PopupHost` (`:192-196`).
3. `PopupHostLayer` (`:98-139`), an overlay on `RootView`, draws all entries in a `ZStack`. `PopupQueue.visible` picks one; the others stay mounted at opacity 0.
4. Popup content is built at the root, so the feature's environment is lost. Six keys plus the palette are carried by hand (`PopupCarriedEnvironment`, `:216-233`); most call sites re-inject the store with `.environmentObject(store)`.

### Order (`Design/PopupQueue.swift:3-48`)
Lowest number shows first: `confirm` 0, `decision` 1, `alert` 2, `notice` 3, `report` 4, `celebration` 5, `panel` 6. Inside `confirm` and `panel` the newest wins (a stack); inside the others the oldest wins (a queue). One popup is visible at a time.

Consequences worth knowing:
- A routine Home decision (1) outranks a red "About to be sold" alert (2).
- Any store popup hides an open feature sheet (6) until it is dismissed, then the sheet fades back.
- Extra gates live in the store, not the queue: Home decisions and alerts wait for the tutorial, the day advance and both reports (`Core/GameStore+Popups.swift:8-23`); unlocks and the quarterly review wait for "nothing else open" (`Design/UnlockKit.swift:79-82`, `Features/Stats/GroupReviewPopup.swift:6-9`).

### After "Next day"
`advanceOneDay` (`GameStore.swift:465-529`): a 350 ms pause, then in one go: red alerts appended (`:597`), celebrations appended (`:488`), unlock notices queued (`:489-490`), weekly report set (`:491`) or the daily briefing set (`:522`). The queue then plays: red alert → briefing or report → Home decision → notices → celebration → unlock → quarterly review. Each is a separate tap-to-dismiss card with a cross-fade between.

### There is no toast
- `Toast` (`GameStore.swift:49-57`) is rendered by `NoticePopup` as a modal compact card with a button.
- `store.tell(...)` (about 70 call sites) appends a modal notice.
- `store.show(text)` (438 call sites): "bad" and "warn" become a modal notice; every other tone is only recorded if a confirmed action is running (`:666-673`). Outside a confirmed action the message is dropped and the player sees nothing.
- After a confirmed action, the recorded lines open a second modal, `OutcomePopup` ("Done … OK") (`:731-740`). So spend money = confirm card, then result card, two taps.
- The only non-blocking feedback in the slice's reach: the flying money chip (`Design/MotionFinance.swift:62-122`, used from two screens), and `LinkRewardBanner` (slides down, 7 s).

### Haptics and sound attached to the popup system
| Call | Site |
|---|---|
| Appear cue: `.success` for `.reward`, `.warning` for `.alert`/`.destructive`, soft tap otherwise | `CenterSheet.swift:118`, `PopupSizing.swift:18-26` |
| Option button tap | `PopupKit.swift:38` |
| Decision answer tap | `DecisionAnswerKit.swift:16` |
| Confirm action tap | `ButtonSystem.swift:208, 211` |
| Hold-to-confirm: tap at press, warning at completion | `PopupSystem.swift:241, 254` |
| Field accessory tap | `PopupKit.swift:87` |
| "Later" on a Home decision | `GameStore+Popups.swift:27` |
| Decision applied: success; refused: warning | `DecisionAnswerKit.swift:82`, `GameStore.swift:718-719` |
| Red alert queued: failure | `GameStore.swift:597` |
| Tab change, tab reselect | `RootView.swift:94, 89, 103` |
| Company switch | `GameStore.swift:806` |
| Game over "Start again" | `GameOverView.swift:58` |
| Sound `paymentOut` after a confirmed action | `GameStore.swift:738` |
| Sound `unlock` | `Design/UnlockKit.swift:151` |

No haptic or sound on popup close. All sounds are stock system IDs and default to off (`Design/SoundCues.swift:9-23`).

---

## C. Catalogue of every popup and toast

### C1. Store-driven popups registered at the root (`Features/Root/GamePopups.swift:13-39`, `Core/GameStore+Popups.swift:48-62`)
| Key | View | Priority | Trigger |
|---|---|---|---|
| `error` | `ErrorPopup` | alert | `store.errorText`: save write failure (`GameStore.swift:260`), career park/open failures (`:374-389`), new game failure (`:412`) |
| `decision-<id>` | `DecisionPopup` | decision | `store.decisionPopup = id`: suggestion links (`GameStore.swift:751-755`), Desk "Plan this week" (`Features/Phone/DeskApp.swift:234`) |
| `alert-<id>` | `RedAlertPopup` | alert | new inbox messages flagged `isAlert` after a day (`GameStore.swift:596-597`; engine `Simulation/FailureWarnings.swift:28`) |
| `notice-<uuid>` | `NoticePopup` plain | notice | `tell()`: refusals, warnings, "Not applied", goal reward text (`GameStore.swift:639, 659, 669, 718`) and about 70 feature call sites |
| same | `NoticePopup` locked | notice | tap on a locked phone app (`PhoneHome.swift:33-35` → `tellLocked`) or locked tab (`GameStore.swift:838`) |
| same | `NoticePopup` recap | notice | back in the app after 15+ minutes away (`GameStore.swift:177-190`) |
| same | `NoticePopup` luxury | notice | luxury purchase (`tellLuxury`, `GameStore.swift:709-715`, 2 call sites) |
| `outcome-<uuid>` | `OutcomePopup` | notice | result of any confirmed action (`GameStore.swift:731-740`), any answered decision (`DecisionAnswerKit.swift:77-84`), quarterly review choice; 26 direct call sites |
| `report-<id>` | `ReportDigestSheet` | report | week, month or year closes (`GameStore.swift:479-491, 533`) |
| `daily` | `DailyReportPopup` | report | every other "Next day" (`GameStore.swift:522`) |
| `celebration-<id>` | `CelebrationPopup` | celebration | engine goal / milestone / trophy (`GameStore.swift:476-488, 534-538`); trophies and the net-worth milestone go full screen |
| `unlock-<id>` | `UnlockPopup` | celebration | company feature unlocked at week close, or a level feature notice (`Design/UnlockKit.swift:20-35`) |
| `review-<label>` | `GroupReviewPopup` | report | quarter closes (`Features/Stats/GroupReviewPopup.swift:6-9`) |
| `home-decision-<id>` | `HomeDecisionPopup` | decision | oldest open owner decision on the "home" channel, only on Home's root (`GameStore+Popups.swift:14-17`; engine `Simulation/DecisionPopups.swift:31-34`) |
| `home-alert-<id>` | `HomeAlertPopup` | alert | inbox message with route `.alert`, unread, not yet shown (`GameStore+Popups.swift:20-23`) |

### C2. Root-hosted panels and overlays (`RootView.swift:32-41`)
| Surface | Trigger |
|---|---|
| `WorkerProfileSheet` (detail card) | `store.workerPopup` set from any staff row |
| `RewardRevealCard` (detail card) | `showReward` / `showRewards`: season claims, goal rewards, gifts, mission finds (`Design/RewardThumb.swift:415-450`) |
| Paywall "Ledger Pro" (detail card) | `ent.paywall`; also automatically once after goal M7 (`Features/Paywall/PaywallView.swift:60-90`) |
| Purchase confirm + `PurchaseNoticeCard` (compact) | `PurchaseManager` (`Features/Store/PurchaseUI.swift:113-126`) |
| Account choice | system `confirmationDialog` (`Features/Online/SignInButtons.swift:68-95`) |
| `LinkRewardBanner` | one-time gold for linking an account; top banner, 7 s |
| `TransferChipView` | `moneyTravel` on `Features/Phone/BankLoanApply.swift:51` and `Features/Companies/CompanyProperties.swift:25` only |
| Coach marks | `CoachTourHost` on `GameShell` (`RootView.swift:59`), blocked while any popup is up |
| App Store rating, notification permission | "calm moment" after a popup closes (`GameStore.swift:572-587`) |

### C3. Confirmations
`ConfirmPopup` through `.confirmAction`: 106 modifier sites in 90 files, 144 `PendingAction` constructions. 19 are destructive (hold to confirm), 27 carry an amount, 39 pass an icon; the other 105 show the tone's default SF Symbol. Actions under the player's "ask below" limit skip the card entirely (`Components.swift:548-575`).

### C4. Other hosted popups
- `DeskChoicePopup`, today's Desk question (`Features/Phone/DeskApp.swift:56, 202-215`).
- `InfoSheetButton` / `InfoLine` help text, about 30 call sites (`Design/InfoSheetButton.swift:20`).
- `AppFirstOpenHelp`, "What this app does", once per phone app (`Features/Phone/PhoneAppHelp.swift:23-52`).

### C5. Feature sheets (`.centerSheet`, priority `.panel`), by area
All are the same card; only the content differs.

- **Home / Group / companies list**: All companies (`CompaniesView.swift:27`), Insights (`Features/Home/HomeView.swift:44`), Group add menu (`GroupView.swift:24`), staff sheet (`GroupHome.swift:204`), boardroom talk (`GroupBoardroom.swift:88`), dividend policy (`GroupEntityMoney.swift:31`, `CompanyOwnership.swift:30`, `CompanyPublic.swift:39`), association consequence (`PlayerGroupPage.swift:44`), player deals (`PlayerDealsViews.swift:173`).
- **Company management**: rename (`CompanyRename.swift:22`), not enough gold (`:23`), management sheet (`CompanyManagement.swift:31`), ops setting (`CompanyOperations.swift:47`), property detail (`CompanyProperties.swift:71`), marketing (`CompanySales.swift:32`), new item (`:33`), item price (`:41`), sign documents (`CompanySetupScreen.swift:48`, `DocumentSignSheet.swift:86`, `FranchiseBrandsView.swift:125`), appoint (`CompanySetupScreen.swift:62`), perks (`CompanyTeam.swift:24`), roster slot (`CompanyTeamRoster.swift:191`), hire flow (`HireFlowKit.swift:238`), research (`GrowthBrandResearch.swift:170`), sale talk and sell (`CompanySaleSection.swift:38, 41`), club offer (`CompanyClub.swift:400`), supplier choose and talk (`SupplierProfileScreen.swift:261, 267`), chain rename and board decision (`ChainView.swift:66, 373`).
- **Car dealer**: car price, order cars, brand contract (`CarDealerSection.swift:100-102`), add-on apply (`DealerAddonsView.swift:26`).
- **Joint ventures**: vote, put to the board (`JointVentureMeetings.swift:54-55`), partner shares (`JointVenturePartnerShares.swift:218`), invite a friend, buyback (`JointVenturePartners.swift:57, 63`).
- **Bank / market**: loan apply flow (`Features/Phone/BankView.swift:22`), loan details (`:80`), pay back (`BankLoanDetail.swift:30`), fund commit (`Features/Market/InvestFunds.swift:36`), fund sale (`MarketInvest.swift:99`), tax breakdown (`Features/Reports/TaxViews.swift:99`).
- **Phone apps**: inbox message (`Features/Inbox/InboxView.swift:122`), luxury item and piece (`LuxuryView.swift:34, 37`), marketplace new listing, message seller, offer, haggle, list for sale (`MarketplaceApp.swift:58`, `MarketplaceListing.swift:86`, `MarketplacePlayers.swift:316, 420, 626`), startups (`StartupMarketView.swift:171`, `StartupsView.swift:131`).
- **Store / cosmetics**: not enough gold (`StoreApp.swift:45`, `StoreShelfView.swift:34`, `BoxView.swift:97`), odds and rules (`StoreApp.swift:48`, `StoreEvents.swift:24`, `BoxView.swift:87`), bundle opening (`StoreApp.swift:49`), redeem code (`:50`), box opened ×1 and ×10 (`BoxView.swift:88, 93`), auction listing and auction (`AuctionsApp.swift:36, 42`, `BoxView.swift:527`), artifact detail (`CabinetView.swift:17`, `Features/Profile/ProfileView.swift:127`), plan pick (`ProPlans.swift:28`), store detail (`StoreFeatured.swift:432`).
- **Online / profile / start**: send a gift (`Features/Online/FriendsScreen.swift:24`), report player (`PlayerProfileView.swift:50`), username and gold (`Features/Profile/UsernameChange.swift:22-23`), settings on the start screen (`Features/Start/StartView.swift:49`).

### C6. System-native surfaces that break the look
`.sheet` ×3, `confirmationDialog` ×1, 42 `Menu`s (including the company switcher), `ShareLink` ×4, StoreKit and permission prompts.

---

## Surfaces

### 1. RootView: root switch and loading
- `Features/Root/RootView.swift:6`. Kind: screen (container).
- **Reach / use**: always present. The player sees it as the moments between terms, loading, start menu, game and game over.
- **Looks**: no chrome of its own. Loading is a gold system spinner centred on the flat page colour (`:21`).
- **Motion / feedback**: none. Every state change is an instant swap. No haptic, no sound.
- **States**: loading = bare spinner; load failure is a `loadProblem` string handled elsewhere; no "entering the game" beat.
- **Why it reads as a web page**: a spinner then content is a page load. The first thing a returning player sees is not the game.
- **Signature moment**: the ledger book. Loading shows the closed, gold-embossed ledger; when the save is read the cover opens and the Home page is the first leaf. Game over closes the same book.
- **Performance**: `allowsHitTesting`/`scrollDisabled` flip on the entire tree for every store popup (`:27-28`). Seventeen popup registrations sit at the root (12 in `PopupLayer`, 5 on `RootView`) and re-sync on every store publish (see surface 14).
- **Effort**: M.

### 2. PhoneShell + PillTabBar: the tab shell
- `RootView.swift:64` (shell), `Design/NewLook.swift:709` (bar). Kind: component (persistent chrome).
- **Reach / use**: always visible in the game on iPhone. Five items; tap to switch, tap again to pop to root.
- **Looks**: a floating glass capsule, 66 pt tall, 16 pt side margins. Each item is a custom line glyph over an 11 pt label. The selected item gets an accent-tinted capsule with a 1 pt stroke. Phone carries a red count bubble. A locked tab swaps its glyph for a padlock.
- **Motion / feedback**: selection highlight appears and disappears with no animation (`NewLook.swift:764-770`); it does not slide between items. Reselect flashes the capsule for 0.22 s (`:772-778`). `Haptics.tap()` on change (`RootView.swift:94`) and on reselect (`:89`). Press state is 0.6 opacity.
- **States**: locked tab = padlock glyph, tap → modal notice. Badge only on Phone.
- **Why it reads as web**: a row of icon+label links whose "current page" marker jumps.
- **Signature moment**: the selection is a brass bead on a rail that slides with a spring to the tapped tab and the glyph inks itself in; the Phone glyph buzzes (short rotate-shake) when its badge count rises.
- **Performance**: `items` recomputes `waitingCount` and five `tabLockReason` gate checks on every store publish (`RootView.swift:68-74`).
- **Dead**: `onLongPress` / `changeable` ("Change destination", `NewLook.swift:741-752`) is never enabled; `PhoneShell` passes `changeable: false` for every tab.
- **Effort**: M.

### 3. TabPager: tab content switch
- `Design/TabPager.swift:10`. Kind: component.
- **Reach / use**: every tab change.
- **Looks / motion**: none of its own. `.id(tab)` (`:21`) replaces the whole tab in one frame. Debug-only signpost timing (`Design/PerfLog.swift`).
- **States**: n/a.
- **Why it reads as web**: a tab change is a page navigation; you always land at the top of the tab's first screen because `selectTab` resets it.
- **Signature moment**: each tab arrives its own way over the shared backdrop photo: Phone lifts up from the bar as a handset, Store rolls up a shop shutter, Group draws its org lines, Home settles as the desk.
- **Performance**: the rebuild-per-switch is deliberate (one live tab per store change). It also means there is no outgoing view to animate; any real transition needs the old tab kept for the length of the animation, or a snapshot.
- **Dead**: `PageSwipeGate` (`:3-6`) is written by `Design/LedgerSlider.swift:127, 133` and read by nothing.
- **Effort**: M.

### 4. SidebarShell: iPad layout
- `RootView.swift:98`, `SidebarLabel` at `Design/NavigationRoutes.swift:126`. Kind: screen (container).
- **Reach / use**: regular width only.
- **Looks**: stock `NavigationSplitView`. Sidebar is a system `List`: player name, flag + date + week, then five rows with SF Symbols (`house`, `bag`, `iphone`…) and system badges; title "Ledger"; walnut background.
- **Motion / feedback**: system list selection; `Haptics.tap()` on change (`:103`). Detail swaps with `.id` (`:127`), hard cut.
- **States**: locked tab = `lock` symbol.
- **Why it reads as web**: it is the Settings app. It also uses a different icon set from the phone bar (SF Symbols here, custom glyphs there), so the iPad build looks like a different product.
- **Signature moment**: the sidebar as the desk blotter: the player's card at the top with a live net-worth ticker, tabs as tabbed ledger dividers.
- **Performance**: same per-publish gate checks as the phone bar.
- **Effort**: M.

### 5. TabContent: locked tab
- `RootView.swift:132`. Kind: tab (state).
- **Reach**: only if the current tab becomes locked (the tap itself is refused earlier).
- **Looks**: `Color.clear.ledgerBackground()` (`:136-137`): the backdrop photo and nothing else.
- **Motion / states**: none. This is the whole locked state.
- **Signature moment**: a shuttered shopfront with the unlock requirement on a hanging sign and a progress bar; the shutter rattles when tapped.
- **Effort**: S.

### 6. CustomTabView: Store tab root
- `Features/Root/CustomTabView.swift:15`. Kind: tab.
- **Reach / use**: Store tab, or `openApp(.store)`. It only wraps `StoreApp` in a stack and hides the root back button.
- **Looks / motion**: nothing of its own. (`StoreApp` belongs to the store slice.)
- **Note**: `Core/CustomTab.swift` is two one-line forwarders (`title(for:)`, `glyph(for:)`); the "custom tab" idea it was named for is gone.
- **Effort**: S.

### 7. CompanyRouteDestination: every pushed screen
- `Features/Root/CompanyRouteDestinations.swift:5`. Kind: screen (router).
- **Reach / use**: any `store.push`. Chooses one of 15 destinations and applies the company's backdrop.
- **Looks**: no chrome of its own; adds `CompanySwitcherBar` above company screens and `.appScreen` headers for Suppliers and Season Pass.
- **Motion / feedback**: stock push slide. The zoom transition (`:79-112`) is off for everyone (see Cross-cutting). No haptic on push or pop from this file.
- **States**: unknown company → falls through to `CompanyDetailView` (`:141-146`), which handles "missing" itself.
- **Why it reads as web**: every destination, whether a bank, a storefront or a luxury showroom, arrives with the same right-to-left slide.
- **Signature moment**: the tapped company row's thumbnail grows into the company header (the code path exists; turn it on and tune it), and a phone app opens from its icon into the splash instead of sliding.
- **Performance**: `backdrop` runs in `body`; for `.entity` it falls back to `GroupEntities.build(e)` when the cache is cold (`:16`). `.id(route)` (`:50`) forces a full rebuild when the top route is replaced.
- **Dead**: `case .market: MarketApp()` (`:32`) cannot be reached by a push; `setPath` rewrites `.market` to `.app(.market)`.
- **Effort**: M.

### 8. CompanySwitcherBar / SwitcherLabel
- `CompanyRouteDestinations.swift:180, 234`. Kind: component.
- **Reach / use**: top of every company screen. Opens a menu to jump to the group entity or another company.
- **Looks**: a 44 pt caption line: group glyph, "Bakery chain · store 2 of 5", an up-down chevron. Tapping opens the stock iOS `Menu` with plain text rows "Name · City".
- **Motion / feedback**: system menu animation; `Haptics.choose()` on switch (`GameStore.swift:806`). The screen swap after choosing is not animated by this code.
- **States**: hidden when the company no longer exists; with one company the menu holds only the group link.
- **Why it reads as web**: a breadcrumb with a dropdown.
- **Signature moment**: a strip of the group's shop signs under the header; flicking it slides the next storefront in and the backdrop cross-fades to that company's look.
- **Performance**: `GroupPeers.make` walks every group entity in `body` on each store publish (`:187`).
- **Effort**: M.

### 9. CompanyPage
- `CompanyRouteDestinations.swift:129`. Kind: screen (router only).
- Picks `CompanyDetailView` on a tab, or `CompanySectionScreen`. No UI, motion or state of its own. Effort: S (nothing to polish here).

### 10. SegmentPager: sub-tabs as pages
- `Design/SegmentPager.swift:5`. Kind: component. 18 call sites (company detail, bank, market, news, goals, reports, world…).
- **Reach / use**: swipe sideways between a screen's sub-tabs; the tab strip above shares the selection.
- **Looks**: nothing of its own; pages fill the area.
- **Motion / feedback**: `TabView` paging follows the finger. A tap on the strip animates with `Motion.quick` (0.22 s ease, `:24, 35`). The strip's underline does not track the finger during a swipe; it jumps when the page settles. No haptic in this file when a swipe settles (the strip's tap has one).
- **States**: n/a.
- **Why it reads as web**: a carousel under a tab strip.
- **Signature moment**: the underline rides the swipe 1:1 and pages turn like ledger leaves (slight rotation on the leading edge).
- **Performance**: `TabView` page style keeps neighbours alive; each page is a full `ScrollScreen`.
- **Dead**: `tapOnly` (`:39-61`) is unreachable; `swipes` is a private constant `true` (`:11`).
- **Effort**: M.

### 11. ReturnBar / ReturnLine
- `Design/NavigationRoutes.swift:67`, `Design/NewLook.swift:427`. Kind: component.
- **Dead**: `store.returnInfo` is hard-coded `nil` (`GameStore.swift:757-759`), so "Back to <tab>" never renders. Still attached at `CompaniesView.swift:56`, `StartupsView.swift:129`, `Features/Phone/BankApp.swift:48`. Remove. Effort: S.

### 12. CenterSheetFrame: the popup card
- `Design/CenterSheet.swift:79`. Kind: component (the frame of every popup and sheet).
- **Reach / use**: every dialog in the game. Tap the dim or drag the header down to close (unless locked); a close button top right on headed cards.
- **Looks**:
  - Dim: black at 60% (`:141`). The game behind is not blurred or scaled.
  - Card: near-black fill, a radial glow in the tone colour from the top edge, 0.75 pt white gradient stroke, radius 28, no shadow (`Design/PopupSystem.swift:89-120`).
  - Three widths: 340 / 440 / 600 pt max; heights 60 / 70 / 92% of the screen (`PopupSystem.swift:50-68`).
  - Compact head: a 72 pt ring with a 28 pt SF Symbol, title centred below (`:186-201`).
  - Other heads: centred title, 44 pt round close button, a grabber capsule when it can be swiped (`:202-206, 219-221`).
  - Body scrolls when taller than the room; an optional pinned footer bar.
- **Motion / feedback**:
  - In: `shown` flips on appear with one of six curves (`:117-120, 131-133`; table in `Design/PopupEntrance.swift:11-38`): compact scale 0.92; medium scale 0.97 + rise 28 pt; detail slides in 90 pt from the right; decision scale 0.88 + rise 12; reward/success scale 0.8 with a bouncy spring; danger/destructive scale 0.99 with a 0.2 s ease (effectively only a fade).
  - Appear haptic (`:118`).
  - Reward variant adds `ConfettiBurst`, 46 rectangles for 1.9 s (`:223-225`, `Design/Celebration.swift:42-97`).
  - Drag: header only, downward only, 0.9× follow, dim lightens with the drag; lets go past 110 pt or a 260 pt fling (`:269-282`, `Design/PopupSizing.swift:4-15`).
  - Out: nothing here. `shown` never goes back to false; the host fades the card in 0.2 s. After a drag dismiss the card fades at its dragged position.
  - No sound.
- **States**: locked (no backdrop or swipe close), keyboard up (first backdrop tap only hides the keyboard, `:149-155`). No loading or error state of its own.
- **Why it reads as web**: it is a modal dialog: a dark box centred on a dimmed page, same box for a warning, a win and a form. The most serious popups get the least motion (the danger entrance is a 1% scale).
- **Signature moment**: popups are paper on the desk. A card is dealt onto the table with a small rotation that settles, casts a soft shadow, and leaves by being slid off in the direction of the choice (right for yes, down for later). The tone ring becomes a wax seal pressed into the top edge.
- **Performance**:
  - Every `.fit` / `.fitBleed` card builds its content twice: once in the `ScrollView`, once hidden for measuring (`:241-254`). By code reading, `onAppear`/`.task` inside that content run twice (for example `UnlockPopup` plays its sound and starts confetti in both copies, `UnlockKit.swift:118, 149-152`).
  - The body is laid out at 1 pt high and opacity 0 until the measurement arrives (`:244-245`).
  - Content is `AnyView` throughout.
- **Effort**: L.

### 13. PopupHeaderRow / PopupCloseButton
- `CenterSheet.swift:41, 64`. Kind: component.
- **Looks**: centred title (figure style, up to 2 lines), a 44 pt circle at 10% ink with a small cross.
- **Motion / feedback**: press = 0.6 opacity. No haptic on close.
- **Why it reads as web**: the "×" in the corner of a modal.
- **Signature moment**: none needed beyond the frame; give close a soft haptic and let the card leave with intent.
- **Effort**: S.

### 14. PopupHostLayer / PopupLayer: the queue on screen
- `Design/PopupHost.swift:98` (drawing), `Features/Root/GamePopups.swift:7` (registrations). Kind: overlay.
- **Reach / use**: invisible plumbing; the player feels it as the order popups come in and how one hands over to the next.
- **Looks**: nothing of its own. No sign that more popups are waiting.
- **Motion / feedback**: the visible entry has opacity 1; the rest are mounted at opacity 0 (dialog kinds also at 0.94 scale). Changes animate with `.easeOut(0.2)` (`:108-119`). Each card owns its own dim, so a handoff cross-fades two dims rather than holding one.
- **States**: none.
- **Why it reads as web**: after a busy day the player closes a chain of four or five same-shaped dialogs.
- **Signature moment**: one steady dim for the whole chain, with the waiting cards visible as a stack of paper edges behind the front one; dismissing the top card lets the next slide up off the stack.
- **Performance / likely bugs (by code reading, check on device)**:
  - Queued popups are mounted while hidden, so their `onAppear` runs early: the entrance spring, the appear haptic and any confetti are spent behind the visible card (`PopupHost.swift:108-117` + `CenterSheet.swift:117-120`). When their turn comes they only get the 0.2 s fade.
  - `FullScreenCelebration` runs its ring → title → Claim sequence and 110-piece confetti from mount (`Design/Celebration.swift:168-175`); a trophy queued behind the weekly report will have finished before it is seen.
  - A goal `CelebrationPopup` dismisses itself 1.85 s after mount (`Features/Reports/ReportPrompt.swift:131-143`). Mounted behind the daily briefing or the report it is removed from the queue unseen, and the report's "Goals reached" block reads the same queue (`Features/Reports/WeekReportShell.swift:70-72`).
  - One hidden `UIView` and one main-queue hop per popup-capable modifier per update (`PopupHost.swift:141-196`); `PopupLayer` alone holds 12 and reads the whole store.
  - An active popup's owner re-upserts on every update, which republishes the host and rebuilds the layer.
- **Dead**: nested hosts (`attach`, `claims`, `parentHost`, `PopupHost.swift:25-58`) are only reachable through `.popupHost()`, used once, by the debug gallery, with no parent.
- **Effort**: L.

### 15. GamePopup
- `Design/GamePopup.swift:4`. Kind: component (thin wrapper).
- Wraps `CenterSheetFrame` at size `.fit` with a block-spaced `VStack`. 16 uses in 9 files. No look or motion of its own. Effort: S (follows surface 12).

### 16. ConfirmPopup
- `Design/ConfirmPopup.swift:4`. Kind: popup.
- **Reach / use**: any action over the player's "ask" limit, and every destructive one. Confirm or cancel.
- **Looks**: compact card. Ring icon, title ("Buy an espresso machine?"), the amount in large tone-coloured digits, one grey effect line, an optional amber or red risk line, a full-width coloured button, a "Cancel" text button. No close button.
- **Motion / feedback**: compact entrance, or the 0.2 s fade when destructive. The amount is static text. Button press scales to 0.97 with a spring and a white flash (`PopupSystem.swift:158-180`). Destructive uses hold-to-confirm (surface 17). Tap haptic on confirm (`ButtonSystem.swift:208-211`), warning haptic on appear when destructive. After confirming, the card fades and (usually) `OutcomePopup` fades in; `paymentOut` system sound if sounds are on.
- **States**: disabled button at 40%. No "can't afford" state here; refusals arrive afterwards as a separate notice.
- **Why it reads as web**: "Are you sure? [OK] [Cancel]". 105 of 144 confirmations show a generic symbol (sparkles, "i", triangle) instead of the thing being bought, hired or sold.
- **Signature moment**: confirming stamps the card. A rubber stamp ("PAID", "SIGNED", "SOLD") thuds onto the card with a heavy haptic, the amount lifts off as a coin chip and flies to the cash figure, and the card is whisked away. One beat replaces the second modal.
- **Performance**: content built twice (surface 12).
- **Effort**: M.

### 17. PopupFooter / HoldToConfirmButton / capsule styles
- `Design/ButtonSystem.swift:176`, `Design/PopupSystem.swift:198, 158, 182`. Kind: component.
- **Looks**: primary = full-width rounded rectangle in the tone colour with dark text; cancel = plain text. Hold button = red-tinted bar reading "Hold to let go" that fills left to right.
- **Motion / feedback**: hold fill is linear over 1.1 s, bar scales to 0.97, red glow grows (shadow radius 10 → 18); release drains in 0.2 s; label becomes "Done". Tap haptic at press, warning at completion (`PopupSystem.swift:237-256`). Nothing between: no ticks during the hold.
- **States**: disabled; done.
- **Why it reads as web**: the hold button is the one control here that already feels like a game. The rest are form buttons.
- **Signature moment**: the hold burns like a fuse: haptic ticks that speed up, the fill glows hotter, and completion snaps with a heavy thud and a short shake of the card.
- **Performance**: an animated `.shadow` on the bar while holding (`:224`).
- **Effort**: S.

### 18. ErrorPopup
- `Features/Root/GamePopups.swift:55`. Kind: popup.
- **Reach**: save or career-slot failure.
- **Looks**: compact, red triangle ring, "Something went wrong", the raw message (may include a Swift error description), a "Close" button.
- **Motion / feedback**: danger entrance (fade). Appear haptic is the soft tap, not a warning, because the variant is standard.
- **States**: no retry, no detail of what was or wasn't saved.
- **Why it reads as web**: an alert box with an error string.
- **Signature moment**: keep it plain but in-world: a returned slip stamped "NOT SAVED" with a Retry action.
- **Effort**: S.

### 19. NoticePopup (four styles)
- `GamePopups.swift:69`. Kind: popup (the game's "toast").
- **Reach / use**: any `tell`; one button to dismiss.
- **Looks**:
  - plain (`:143-150`): tone ring, a heading that defaults to "Problem" / "Done" / "Heads up" / "Notice", one text block, "Done".
  - locked (`:87-96`): padlock ring, "<App> is locked", reason lines, "Got it".
  - recap (`:98-107`): clock ring, "since you left" lines, "Continue".
  - luxury (`:109-123`): purple crown ring, "Acquired", an inner panel with a gold ring around a trophy glyph, the item name, "Now in your vault", the price, "Done". The item's own picture is not shown.
- **Motion / feedback**: plain/locked/recap use the compact, bouncy (good) or fade (bad) entrance. Luxury adds confetti, a 0.22 s panel fade-scale (`MotionFinance.swift:158-177`) and a gold ring that draws in 0.6 s (`:179-199`); success haptic on appear. No sound.
- **States**: notices queue; an identical consecutive notice is dropped (`GameStore.swift:678`).
- **Why it reads as web**: a blocking alert for things that should be a glance. Buying a yacht shows a trophy icon in a ring.
- **Signature moment**: plain notices become a receipt that prints down from the top edge and tears itself off after two seconds, no tap. Luxury gets the real moment: the purchased item's art under a cloth that is pulled away, spotlight sweep, price tag flipping to "SOLD".
- **Performance**: content built twice.
- **Effort**: M (the non-blocking toast changes behaviour for about 70 `tell` and 438 `show` call paths; the views themselves are small).

### 20. OutcomePopup
- `GamePopups.swift:153`. Kind: popup.
- **Reach / use**: after a confirmed action or an answered decision. Read, optionally follow one link, tap OK.
- **Looks**: compact, green check ring, title "Done", "You chose: <label>" in title type, result lines as body text, an optional outlined link button, "OK".
- **Motion / feedback**: bouncy success entrance; soft tap on appear (success haptic was already fired by the store). Lines are static.
- **States**: empty result = no popup, only a haptic (`GameStore.swift:727`).
- **Why it reads as web**: a form's "Your changes were saved" page, as a second modal after the confirm.
- **Signature moment**: the result is posted to the ledger. Each line is inked in as an entry, money lines in red or black with the amount ticking the cash figure, then a ruled double underline closes the entry.
- **Performance**: content built twice.
- **Effort**: M.

### 21. DecisionPopup
- `GamePopups.swift:179`. Kind: popup.
- **Reach / use**: opening an open decision from a suggestion or the Desk. Pick an answer; costly answers ask again through `ConfirmPopup`.
- **Looks**: medium card, amber glow, the message title in the header with a close button, the body as a grey caption, then the answers (surface 25). No sender, no face, no company picture.
- **Motion / feedback**: decision entrance (scale 0.88, rise 12, spring 0.46/0.78). Tap haptic per answer. After answering: card fades, `OutcomePopup` appears.
- **States**: message no longer open → an empty zero-size view that clears the popup on appear (`:188-190`).
- **Why it reads as web**: a question and a column of grey buttons. Nobody is asking.
- **Signature moment**: the person asking leans in. Their portrait (the face sheets already exist) slides in at the card's edge with the request as their line; the chosen answer is signed with a quick pen stroke and the others fall away.
- **Effort**: M.

### 22. HomeDecisionPopup (registered here, view in Home)
- Registration `Core/GameStore+Popups.swift:52-56`; view `Features/Home/HomeDecisionButtons.swift:8`. Kind: popup.
- **Reach / use**: appears by itself on Home's root when a decision is waiting; answer or "Later".
- **Looks**: as surface 21 without the close button, plus the company name as a caption and a small grey "Later".
- **Motion / feedback**: decision entrance; `Haptics.tap()` on "Later" (`:27`).
- **States**: one at a time, oldest first; held back during the tutorial, day advance and reports.
- **Note**: a tap on the dim or a swipe down counts as "Later" and moves the decision to the inbox (`onClose`, `:52-54`), with no visible confirmation.
- **Signature moment**: same as 21; "Later" visibly files the card into the Phone tab's inbox (the card shrinks and flies to the Phone item, whose badge ticks up).
- **Effort**: M (shared with 21).

### 23. HomeAlertPopup
- `Core/GameStore+Popups.swift:65`. Kind: popup.
- **Reach / use**: serious news, once each. "Open the company" or "OK".
- **Looks**: compact, triangle ring in red or amber, title, body text, an outlined button and a filled "OK".
- **Motion / feedback**: red tone → fade-only entrance; amber → compact scale. Soft tap on appear.
- **Why it reads as web**: an alert box.
- **Signature moment**: it arrives as a phone notification: a banner with the company's thumbnail drops from the top with a buzz, and expands into the card only if tapped.
- **Effort**: S.

### 24. RedAlertPopup
- `GamePopups.swift:252`. Kind: popup.
- **Reach / use**: a company is about to be sold off. "Open the company" or "Continue". Cannot be dismissed by the backdrop.
- **Looks**: compact, red octagon ring, fixed title "About to be sold", then a second warning glyph beside the message title (two warning icons stacked), white body text, two buttons.
- **Motion / feedback**: 0.2 s fade (scale 0.99). `Haptics.failure()` when queued, warning haptic on appear. No sound unless the generic `warning` cue fired for tight cash.
- **States**: queue of alerts, one per company.
- **Why it reads as web**: the worst news in the game is the quietest popup: a small box that fades in.
- **Signature moment**: a foreclosure notice is slapped onto the company's storefront picture: the shop thumbnail fills the card top, a red "NOTICE OF SALE" bill is pasted across it at an angle with a heavy double haptic, and the screen edges pulse red once.
- **Note**: "Open the company" has no accessibility identifier (`:267`), unlike its siblings.
- **Effort**: M.

### 25. DecisionChoices / DecisionAnswerButton
- `Features/Root/DecisionAnswerKit.swift:27, 7`. Kind: component. 10 call sites (home, inbox, desk, boards, JV, sale).
- **Looks**: No left and Yes right at equal size; other answers in rows of two; "Later" small and grey underneath. All answers are the same outlined secondary button by design, so none looks preferred.
- **Motion / feedback**: tap haptic. No selected state, no feedback on the pressed answer before the card changes.
- **States**: labels wrap to 2 lines and shrink to 85%.
- **Why it reads as web**: a button grid.
- **Signature moment**: the picked answer fills with ink and holds for 150 ms while the others drop away, so the choice visibly registers before the outcome.
- **Effort**: S.

### 26. PopupStack
- `Design/PopupStack.swift:10`. Kind: component. One call site (`Features/Companies/CarDealerBrand.swift:22`).
- A `NavigationStack` inside a popup card with the bar hidden; close steps back a page first. Motion is the stock push inside the card. Effort: S.

### 27. PopupOptionButton / LedgerField
- `Design/PopupKit.swift:23, 47`. Kind: component.
- **Looks**: option = full-width primary or outlined button; passive wording ("Later", "Skip", "Not now") is detected by string match and drawn quieter (`:30-35`). Field = 44 pt inset rounded box, optional prefix/suffix, an inline action or "Done" button, hint and message lines below.
- **Motion / feedback**: tap haptic on option and field action. The focus border switches with no animation (`:78`). No shake or colour change on an invalid value.
- **States**: disabled action; hint; message in risk colour.
- **Why it reads as web**: it is a form input.
- **Signature moment**: amounts typed into a field write themselves in ledger numerals with the currency mark stamped as prefix; an invalid amount gets a red strike-through and a short shake.
- **Effort**: S.

### 28. PopupRow / PopupSection / PopupBody / popupText
- `Design/PopupStyle.swift:130, 155, 144, 68`. Kind: component.
- Label-left, value-right rows; a caps title over a hairline; twelve text roles. No motion. `PopupRole.code` and `PopupVariant.report` have no users; `.expensive` and `.alert` have one each. This is the "table in a dialog" look that most feature sheets are built from (about 60 `PopupRow` uses). Effort: S per sheet, but it is where a shared "ledger line" style would land.

### 29. PopupIconRing / PopupGlass / tones
- `Design/PopupSystem.swift:122, 91, 10`. Kind: component.
- **Looks**: 72 pt circle, 12% tone fill, 35% tone stroke, a 28 pt semibold SF Symbol, or a picture when the icon string starts with `art:` (`:131-132`). Seven tones; default symbols are `questionmark`, `checkmark`, `exclamationmark.triangle`, `exclamationmark`, `info`, `sparkles`, `crown`.
- **Motion**: none; the ring appears with the card.
- **Why it reads as web**: SF Symbols in circles are the stock iOS alert vocabulary, and they are the only picture most popups have.
- **Signature moment**: the ring is a seal that is pressed in after the card lands: a short squash, a tone-coloured ink spread, a light haptic.
- **Effort**: S for the motion; M to replace the symbols with drawn art per popup family.

### 30. DocumentView
- `Design/DocumentViewer.swift:5`. Kind: component (inside a sheet). Used for inbox documents (`Features/Inbox/InboxView.swift:220`) and research reports (`Features/Companies/GrowthBrandResearch.swift:183`).
- **Looks**: issuer in small caps over a 1 pt gold rule, the title, "Ref … · date", then sections of heading, paragraphs and thin 3 pt bar rows with a value, closing with a hairline and "Ref … · Ledger". All on the dark card. No paper, no letterhead mark, no signature.
- **Motion / feedback**: none.
- **States**: empty sections simply do not draw.
- **Why it reads as web**: a rendered article.
- **Signature moment**: it is a letter. Cream paper slides out of an envelope and unfolds, the issuer's emblem is printed as the letterhead, the bars draw in, and a signature is scrawled at the foot.
- **Performance**: a `GeometryReader` per bar row (`:66`).
- **Dead**: the `close` parameter (`:8`) is never called.
- **Effort**: M.

### 31. PopupGallery
- `Design/PopupGallery.swift:3`. Kind: screen (debug).
- Only reachable with the `-popupGallery` launch argument (`LedgerApp.swift:45-46`). Sample rows and four buttons that open sample popups. Uses raw system fonts rather than the game's text styles. Not player-visible; useful as the test bed for the new popup motion. Effort: S.

### 32. FaceSheet
- `Design/FaceSheet.swift:6`. Kind: component (no view; supplies every staff and sender portrait).
- **What it does**: crops one face out of four sprite sheets and caches the crop.
- **Looks**: square crops from `faces-sheet.jpg` (2576×1438), `faces-suits.jpg` (2048×2048), `workers-sheet.jpg` and `managers-sheet.jpg` (1696×2528 each).
- **Motion**: none; portraits are static.
- **Performance**: each sheet is opened with `CGImageSourceCreateImageAtIndex` and no options (`:43-47`), so the 4 to 5 megapixel JPEG is decoded on first draw, on the main thread, from inside a view body (`Design/ThumbnailView.swift:73`, `Features/Inbox/InboxMailRow.swift:134`). Crops share the parent bitmap, so each sheet stays resident at roughly 15 to 17 MB decoded. No pre-warm, no background decode.
- **Signature moment**: portraits are what make decisions and hires feel like people; give the sender a framed ID-badge treatment and a one-time "looks up" micro-move when their popup opens.
- **Effort**: S (decode off the main thread and pre-warm), M with the portrait treatment.

### 33. GameOverView
- `Features/Root/GameOverView.swift:7`. Kind: screen.
- **Reach / use**: the career is insolvent or out of cash for too long. Read the summary, tap "Start again" (returns to the start menu).
- **Looks**: a left-aligned text page on the normal backdrop: small caps "The ledger is closed", the final net worth in 42 pt, a 2 pt gold rule, "<Name>'s net worth at the end", one reason sentence; then "The run" (three figures), "Companies" (a 4 pt three-colour bar and three figures), "Over the whole run" (five icon rows and up to six round trophy thumbnails); a pinned footer with a caption and the primary button.
- **Motion / feedback**: gold rule grows over 0.9 s; outcome bar grows at 0.5 s; rows step in every 140 ms from about 1.2 s; trophies pop from half scale (`:150-160`). The net-worth figure is given `duration: 1.4` (`:29`) but `CountedFigure` never counts on first appearance (`Design/CountedFigure.swift:59-61`), so it does not roll. `Haptics.failure()` fires when the day ends the game (`GameStore.swift:487`), then nothing. No sound.
- **States**: no companies → one sentence. Two reason texts. No share, no "what went wrong" trail, no best-run comparison.
- **Why it reads as web**: it is a statistics summary page with a submit button. Losing everything has the same weight as opening Settings.
- **Signature moment**: the book closes. The final figure is written in red ink, each company's sign goes dark in turn (standing, sold, bust), a "CLOSED" stamp lands across the page with a heavy haptic, and the ledger cover shuts before "Start again" appears.
- **Performance**: `Trophies.entries` and the stat rows are recomputed in `body` on each of the 12 `rowsShown` steps.
- **Note**: popups are not cleared at game over; a queued report or alert can still appear over this screen (by code reading: `reportSheet` is set before the root switches).
- **Effort**: L.

### 34. InfoPopoverButton
- `Design/PopupKit.swift:4`. Kind: component. A one-line alias for `InfoSheetButton` with 2 users. Fold into `InfoSheetButton`. Effort: S.

---

## Cross-cutting

### Patterns repeated across these files
- **One rectangle, many meanings.** 16 `GamePopup` uses, 87 `.centerSheet` sites and 106 `.confirmAction` sites all end in `CenterSheetFrame`. Category (three sizes) and tone (seven colours) are the only variation. Nothing about a popup says "bank", "staff", "deal" or "trophy" except its words.
- **Modal after modal.** Confirm → outcome; day → briefing → decision → notice → celebration → unlock. Each step is a tap on the same card.
- **Motion is opacity, scale and offset.** App-wide counts: `PhaseAnimator` 0, `KeyframeAnimator` 0, `symbolEffect` 0, `sensoryFeedback` 0, Core Haptics 0, `matchedGeometryEffect` 1, `.transition(` 20, `contentTransition` 2.
- **Hand-timed handoffs.** `asyncAfter(.now() + 0.35)` and friends wait for a popup to fade before the next step (`GroupView.swift:27`, `RewardThumb.swift:693, 445`, `StorePurchase.afterPopup`, `CenterSheet.swift:277`). The constants 0.35, 0.4 and 0.45 all appear for the same idea.
- **Environment carried by hand.** Popups draw at the root, so content sees only six forwarded keys and the palette; everything else must be re-injected per call site.

### Shared components this slice leans on
`Motion` and `PressableStyle` (`Design/Motion.swift`), `Haptics`, `SoundCues`, `ConfettiBurst` / `FullScreenCelebration` (`Design/Celebration.swift`), `CountedFigure`, `GoldReveal` / `GoldRingMark` / `TransferChipView` (`Design/MotionFinance.swift`), `AppLaunchSplash`, `.appScreen` / `AppHeader` / `PillTabBar` (`Design/NewLook.swift`), the button system (`Design/ButtonSystem.swift`), `LedgerGlyph`, `ThumbnailView`.

### Inconsistencies between siblings
- Haptic on appear follows the variant, not the tone: `ErrorPopup` and a red `HomeAlertPopup` get the soft tap, `RedAlertPopup` gets the warning.
- Entrance follows tone before priority: a green `OutcomePopup` bounces like a reward, any red popup only fades.
- Dismiss rules differ with no visible cue: backdrop tap cancels a confirm, defers a Home decision, does nothing on reports, alerts and celebrations.
- Button families differ: `PopupOptionButton` (app primary/secondary), `PopupFooter` (tone capsule + text), `DecisionChoices` (all outlined), `UnlockPopup` (primary + plain text), `ClaimButton`.
- Icons: custom line glyphs on the phone tab bar and headers, SF Symbols in the iPad sidebar and every popup ring.
- Titles: some popups repeat the title in header and body (`RedAlertPopup`), `OutcomePopup` titles itself "Done" and then prints "You chose: …" in title type.
- Phone apps get a branded splash; companies, the Store and Group get none.

### Dead, broken or unfinished
- Zoom transition: fully coded, gated on a `UserDefaults` key that is never written (`CompanyRouteDestinations.swift:75-77`).
- `ReturnBar` / `ReturnLine`: never renders (`GameStore.swift:757-759`).
- `SegmentPager.tapOnly`: unreachable (`SegmentPager.swift:11, 39-61`).
- `PageSwipeGate`: written, never read (`TabPager.swift:3-6`).
- Tab-bar long press "Change destination": never enabled.
- Nested popup hosts: unused outside the debug gallery.
- `DocumentView.close`, `PopupRole.code`, `PopupVariant.report`, `NavRoute.market` destination, `InfoPopoverButton`, `Core/CustomTab.swift`: leftovers.
- `CountedFigure` never counts on first appearance and ignores its `delay`; the game-over figure and the full-screen celebration reward (`Celebration.swift:182-183`) are both written as roll-ups that do not roll. When it does count it steps every 33 ms (30 fps) and caps at 0.35 s.
- Hidden queued popups play their entrance, haptic, confetti and timers before they are visible (surface 14). This most affects the only bespoke event animation that exists, the trophy celebration.
- Fit-size cards build their content twice (surface 12).
- A stray `@available(*, deprecated…)` at `GameStore.swift:833` lands on `clearStack`.

### Frame rate
- `project.yml` does not set `CADisableMinimumFrameDurationOnPhone`. Apple documents that without it iPhone limits app-driven animation to 60 Hz on ProMotion displays; scrolling is unaffected.
- Low Power Mode removes all animation app-wide (`RootView.swift:46`), and `Motion.still` skips more on top.
- Timer-driven motion (`CountedFigure`, `Task.sleep` step loops in `GameOverView`, the daily briefing and celebrations) is not tied to the display.

### What a polish plan for this slice has to decide first
1. Whether the popup frame stays one card or becomes a small family of physical objects (paper slip, letter, stamp, phone notification, book page). Almost every surface above inherits the answer.
2. Whether notices become a real non-blocking toast. That changes about 70 `tell` and 438 `show` call paths in behaviour, not in code count: the store API can stay.
3. Whether tab changes and pushes get authored transitions. The tab pager's one-live-tab design and the stock `NavigationStack` both limit what is possible without structural change.
4. Fixing the host so a popup's entrance starts when it becomes visible. Any bespoke event animation built before that is fixed will be wasted in exactly the busy moments it is meant for.
