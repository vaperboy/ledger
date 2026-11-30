# Stage 9. Rewards and store

## What the player gets (five lines at most)

- Opening a box is a full-screen ceremony on a black stage: hold to open while the haptic climbs and the lid strains, a sounded burst, a neutral card that turns, and the rarity colour arriving only as its face shows.
- The second box opens in under two seconds, and ten boxes are dealt as a fan of cards that turn in order of rarity, the best one held back for last.
- Gold and cash count: every gold balance is one pill that rolls and bumps; a claimed reward lifts off its card: gold rolls into the pill where it stands, an item travels to the Store tab.
- The Store looks like the rest of the game, only louder: the same cards, type and motion, a lit offer of the day, vivid rarity edges and a faster sheen.
- The profile opens on the living founder card; the wardrobe is a tall avatar that changes outfit as you swipe; the cabinet is a wall of lit niches; goals stamp and fold away; the season pass is a gold track you travel.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 9.1 The Store's look. Chosen: **Louder on purpose**. The same card shapes, lettering and motion as the rest of the game, with gold as the base, but more colour and energy: vivid rarity colours (one set), bolder offer cards, livelier sheen. It must still read as the same game: no separate palette file, no 4 pt corners, no italic capitals.
- 9.2 Box opening and reveals. Chosen: **Today's opening, finished**. Keep the existing opening (video clips, gas, sparks, flip) and complete it: full screen on a black stage instead of inside a dialog; hold to open while the haptic climbs; sound added; the rarity colour held back until the last beat; the reward figure rolls into the balance; a short version from the second box on; ten boxes revealed as a fan of cards in order of rarity.
- 9.3 Profile, avatar, wardrobe, cabinet. Chosen: **Your founder card, alive**. The profile opens on the founder card (6.2), large, with a level ring and trophies as a gold strip. The wardrobe shows the avatar tall with outfits changing as the player swipes. The cabinet is a wall of lit niches, each collectible in its own spotlight, new ones glowing.
- 9.4 Goals, missions, season pass. Chosen: **A track you travel**. The season pass is a gold track of tiers with a marker that moves as XP rolls. Claiming lifts the reward off the track; its figure rolls into the balance or it lands in the cabinet. Goals are cards with a ring that fills; finishing one stamps it and it folds into a tally. Claim all plays as a quick cascade. No Done dialog.

Fixed work of the stage (PLAN.md, stage 9), each carried by the package named:
- Box opening silent, inside a dialog, rarity shown early, full replay every time: 9-B.
- Gold and cash count and travel when earned or spent: 9-A (pill and flight), used by 9-B, 9-C, 9-D, 9-H, 9-I.
- Stock iOS controls (`Menu`, `Toggle`, `PasteButton`, `ProgressView`): 9-C, 9-D, 9-E1, 9-E2. The two `Toggle`s are in `ListingCard` (stage 8, Auctions).
- Legendary item loops with no clips: removed in 9-B (DESIGN.md 11.4 chose removal).

## Depends on, and what depends on it (stage and package ids)

Depends on (all merged before any 9-x package starts):
- Stage 0: `TestHooks` and `TestHookRunner` (`native/App/Ledger/Core/TestHookRunner.swift`, launch arguments `-showcase`, `-showcase-gold`, `-ui-open <route>`, `-ui-event <name>`, `-ui-slow`, `-ui-reduce-motion YES`), `GalleryCatalog` (`native/App/Ledger/Features/Gallery/GalleryCatalog.swift`), `FilmTests` and `film-list.txt` (`native/App/LedgerUITests/`), `native/tools/filmstrip.sh`, the `which=proof` and `which=screens` CI jobs.
- Stage 1: every `MB` token of DESIGN.md section 2 including `MBRarity` with `color`, `vivid`, `ink` and the initialiser from `BoxRarity`; `MBAccent` and `PhoneApp.mbAccent`; the font and `mbText`; `MBIcon`, `MBIconView`, `MBGlyph` (`.coin`, `.ledgerMark`, `.stamp`, `.crest`); the art repairs of DESIGN.md 11.4 including `gold.coin.png`.
- Stage 2: `MBMotion` and every named animation of DESIGN.md 7.2; `MBRollingFigure`, `MBDeltaLabel`, `MBMoney`; all of DESIGN.md section 6 that is not marked as built by a later stage (`mbScreen`, `MBHeader`, `MBScroll`, `MBTabBar`, `MBSegmented`, `MBRow`, the button styles, `MBHoldButton`, `MBChip`, `MBPill`, `MBStatusPill`, `MBSeal`, `MBBadge`, `MBNewDot`, `MBRingGauge`, `MBBarSlots`, `MBTermCapsules`, `mbSheet`, `mbConfirm` with `PendingAction`, `MBReceipt`, `MBEmptyState`, `MBSkeletonCard`, `MBLockedCard`, `MBField`, `MBSwitch`); `MBHaptics` with every `MBFeel`; `MBSound` with every `MBSoundCue`; the grow transition (`mbZoomNamespace`, `matchedTransitionSource` on a `NavRoute.key`); `MBGoldDust`, `MBRays`, `mbFeatureCard`, `mbGlassCard`, `MBPictureBand`.
- Stage 3: `GameStore` is `@Observable` with `revision`; the summary pattern (`ScreenSummary` in `Core/ScreenSummary.swift`, DESIGN.md 14.2); the one image loader (DESIGN.md calls it `MBArt`/`MBArtKey`; stage 3 built it as `ArtLoaded`/`ArtImage` with `ArtSource`: use whichever exists in `native/App/Ledger/Design/`, never `UIImage(named:)`); flattened avatars (`AvatarComposer.swift`, 3-F; `HalfBodyAvatar(look:width:)` and `AvatarHead(look:size:backdrop:)` keep their signatures); the lazy sub-tab pages.
- Stage 4: `MBHeader(home:)` with its trailing gold pill, the Home `MBCardGrid` with a rewards card slot (`.half`) and a goal card slot (`.strip`), `GameStore.applyDay(_:)`.
- Stage 5: `MBEventCenter` with `post(_:)`, `MBToast`, `GameStore.show/tell` routed to toasts, `MBMomentStage` with layouts `.trophy` and `.rank` (level-up and trophy moments are stage 5's, not this stage's).
- Stage 6: `MBFounderCard(summary:stage:)` in `Design/Components/MBFounderCard.swift` fed by `PlayerCardData`; the paywall's membership card.
- Stage 7: `Features/Companies/CompanyCustomise.swift` may still use `LookTile` (9-F keeps it alive if so).
- Stage 8: Auctions (`AuctionsApp`, `AuctionPopup`, `ListingCard` in `Features/Store/AuctionsApp.swift`) and `Features/Online/PlayerProfileView.swift`.

Depended on by:
- Stage 10: the CI consistency guard (10.3) runs over the files this stage rewrote; designed empty, loading and locked states (10.1) for Store, Profile, Wardrobe, Cabinet, Goals and Season are made here, so stage 10 only checks them; the final proof (10.4) replays the clips `testF91` to `testF99` added by 9-J.
- Stage 4 Home cells `HomeRewardsCard` and `HomeGoalCard` (built by 9-H) are placed by stage 4's grid.

Inside this stage: 9-A first; then 9-B, 9-E1, 9-F, 9-G, 9-H, 9-I in parallel; 9-C and 9-D after 9-B's first commit; 9-E2 after 9-B's first commit; 9-J last. Details under "Order and parallel work".

## Work packages

Rules for every package:
- Read DESIGN.md sections 6, 7, 8, 9 before starting. Every component, token, curve, animation, haptic and sound below is spelled as in DESIGN.md. NEW marks a name this stage creates.
- Code comments say what and why in one or two lines. Never name a stage, package, plan or decision in code or in a commit message.
- No engine call, sort, filter, money formatting or image decode in any `body`. Each screen rebuilt here has a summary struct conforming to `ScreenSummary` (stage 3), built in `.task(id: store.revision)` (or `.task(id:)` on the named Store value) and compared before assignment (`if next != summary { summary = next }`).
- Haptics through `MBHaptics.play`, sounds through `MBSound.play`, curves through `MBMotion` names. No `Haptics.*`, no `withAnimation(.` with a literal curve, no `Motion.animate`, no `accessibilityReduceMotion` or `isLowPowerModeEnabled` read in a view: read `@Environment(\.mbMotion)` (`reduceMotion`, `lowPower`).
- Run `swiftc -parse` on every changed app file before committing. Local commits only; the lead integrates.
- Gold is not money: a gold amount is shown as `MBIconView(.coin, size:, color: MB.brassHi)` followed by the number in a figure role with `.monospacedDigit()`, and its accessibility label is `StoreText.gold(n)` ("1,200 gold"). It never goes through `MBMoneyFormat`.

---

### 9-A. Foundations: the gold pill, the reward flight, hold phases

- Goal: every gold balance in the game is the same pill, and it rolls, bumps and shows a rising delta whenever gold arrives or leaves; a claimed reward lifts off its card; gold never travels (the pill rolls), an item travels to the Store tab.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBGoldPill.swift`, `native/App/Ledger/Design/Motion/MBRewardFlight.swift`
  - Change: `native/App/Ledger/Design/Components/MBHoldButton.swift`, `native/App/Ledger/Design/Components/MBScreen.swift` (the gold pill inside `MBHeader(home:)`), `native/App/Ledger/Design/Components/MBTabBar.swift`, `native/App/Ledger/Design/Events/MBEventCenter.swift`, `native/App/Ledger/Design/NavigationRoutes.swift` (or `native/App/Ledger/Design/Navigation/NavigationRoutes.swift` where stage 2 moved it), `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`, `native/App/Ledger/Features/Root/RootView.swift`
  - Delete: none
- Build:
  1. `MBGoldPill.swift` (NEW): `struct MBGoldPill: View` with `init(id: String, showsPlus: Bool = true)`. Reads `StoreSession.shared` (`@Observable`): `gold` and `isAdmin`.
     - Anatomy, from DESIGN.md 5.2 (the gold balance pill): capsule height 40, `mbGlass(Capsule())` (DESIGN.md 1.3), edge `MB.cardEdge` 1 pt, no shadow. Leading coin: `MBCoin(size: 24)` (1-H). Figure: `Text(shown, format: .number)` with `.mbText(.button, color: MB.brassPale)`, `.monospacedDigit()`, `.contentTransition(.numericText(value: Double(shown)))`. Admin: the text "Unlimited" in the same role, no roll. Trailing, when `showsPlus`: `MBRoundButton(icon: .plus, label: "Get gold")` in its `.lit` variant at 30 pt, gap `MB.Space.s`. Padding: leading `MB.Space.s`, trailing 5.
     - The whole pill is one button with `MBPressStyle`: tap opens the Store tab (`store.selectTab(.custom)`), and does nothing when the Store tab is already showing. Accessibility: one element, label `StoreText.gold(gold)` or "Unlimited gold", hint "Opens the Store", identifier `gold-pill-<id>`.
     - State: `@State private var shown: Int` (set from `gold` in `onAppear` without animation), `@State private var bump = false`.
     - Roll rule: `.onChange(of: session.gold) { old, new in ... }` rolls at once: `withAnimation(MBMotion.roll) { shown = new }`; show `MBDeltaLabel(amount: Double(new - old), currency: nil)` at the figure's top-right (DESIGN.md 16.2.4; `accessibilityHidden(true)`). When `new > old`: `bump` scales the capsule 1.0 to 1.08 and back on `MBMotion.reward`. No haptic and no sound inside the pill: the event that changed the gold plays its own (DESIGN.md 8.4 rule 5).
     - No frame is reported for flights: a pill is never a flight target (decision 2.4).
     - Reduce Motion: the digits cross-fade (`MBMotion.fade`), the delta label fades in and out in place, no bump.
  2. Pill ids used in this stage, one per screen that shows gold: `home` (in `MBHeader(home:)`), `store` (Store tab header), `box` (box stage), `season` (Season Pass header), `goals` (Goals header), `boxScreen` (BoxView header). In `MBScreen.swift`, replace the hand-drawn trailing gold pill of `MBHeader(home:)` (DESIGN.md 5.2) by `MBGoldPill(id: "home")`. `HomeGoldChip` is gone with `HomeProfileControls.swift` (4-H deleted it); grep `HomeGoldChip` and replace any call site left by `MBGoldPill(id: "home")`.
  3. `MBRewardFlight.swift` (NEW):
     ```swift
     /// Rewards that lift off a card. An item travels to the Store tab; gold and cash only lift and fade where they are (the pill rolls).
     @MainActor @Observable final class MBRewardFlight {
         static let shared = MBRewardFlight()
         enum Target: Hashable { case storeTab }
         struct Flight: Identifiable { let id = UUID(); let item: Unlockable; let from: CGRect; let target: Target; let delay: Double }
         var storeTabFrame: CGRect?
         private(set) var flights: [Flight] = []
         func send(_ item: Unlockable, from: CGRect, to target: Target, delay: Double = 0, onArrive: @escaping @MainActor () -> Void = {})
         func lift(_ item: Unlockable, from: CGRect, delay: Double = 0, onDone: @escaping @MainActor () -> Void = {})   // lifts and fades in place, no travel
         func land(_ target: Target)
     }
     ```
     - `send` (items only) appends a `Flight` (at most 8 in the air; a ninth calls `onArrive` at once and is not drawn) and keeps `onArrive` in a private dictionary by flight id. When the Store tab frame is unknown, `onArrive` runs at once and nothing is drawn. `lift` draws the same thumbnail: offset y 0 to -24 and scale 1.0 to 1.15 on `MBMotion.reward`, then opacity 1 to 0 over 0.2 s in place, then `onDone`.
     - `MBRewardFlightHost` (NEW, same file): a full-screen overlay view, `allowsHitTesting(false)`, `accessibilityHidden(true)`, that draws each flight as `RewardThumb(item: flight.item, size: 44, opensPreview: false)` (rebuilt by 9-G; until 9-G lands, the current `RewardThumb`). Each flight view: placed at `from` centre; after `delay` seconds: lift (offset y 0 to -24, scale 1.0 to 1.15) on `MBMotion.reward` (0.35 s nominal), then in the completion travel to the target frame's centre with scale to 0.4 (pill) or 0.3 (Store tab) on `MBMotion.zoom`, opacity 1 to 0 over the last 30% (a keyframe at 0.7 of the travel). In the completion: remove the flight, call `land(target)` (which makes the pill roll its pending value and bump), then `onArrive()`. Use `withAnimation(_:completionCriteria:_:completion:)`; never a `Task.sleep` loop.
     - Reduce Motion: no lift and no travel: the thumbnail fades out in place in 0.15 s, then `land` and `onArrive`.
     - Install the host once in `RootView.swift` as the topmost overlay of the game shell, above the tab bar and below sheets: `.overlay { MBRewardFlightHost() }`.
  4. `MBTabBar.swift`: on the item for `AppTab.custom` (Store) add `.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { MBRewardFlight.shared.storeTabFrame = $0 }`. When a flight to `.storeTab` lands, the Store item's icon plays `.symbolEffect(.bounce)` once (stops under Reduce Motion, DESIGN.md 12.1).
  5. `MBHoldButton.swift`: add three parameters with defaults so no existing call site changes:
     - `riseSound: MBSoundCue = .holdRise` (played and stopped where `holdRise` is today),
     - `landSound: MBSoundCue? = .stamp` (played where `stamp` is today; `nil` plays nothing),
     - `onPhase: ((MBHoldPhase) -> Void)? = nil`, where NEW `enum MBHoldPhase { case began(Date, duration: Double), cancelled, landed }` is declared in the same file. Call it on press-down with the start date and the effective duration, on early release, and on completion before `action` runs.
     - The haptic `holdClimb` stays scaled to `duration` as DESIGN.md 8.1 says.
  6. `MBEventCenter.swift`: queue rule 3 of DESIGN.md 10.2 needs to know that the box stage is open. If `MBEventCenter` already has a way for a task to hold the queue (used by `mbSheet` or `mbConfirm`), use it and add nothing. Otherwise add `private(set) var openTasks: Set<String> = []`, `func beginTask(_ id: String)`, `func endTask(_ id: String)`, and make lines 4 to 7 of the queue wait while `openTasks` is not empty (an alarm that is game over still clears everything, as 10.2 says).
  7. Routes: in `NavRoute` add `case box(BoxKind)` (key `"box.\(kind.rawValue)"`) and `case trophies` (key `"trophies"`). In `CompanyRouteDestinations.swift` add `case .box(let kind): BoxView(kind: kind)` and `case .trophies: TrophyShowcase()`. `BoxView` reads `paidBoxesAllowed` itself (9-B step 2), so the route carries only the kind.
- Beats: pill roll and bump.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | gold changes | none (the event plays its own) | none |
  | 0 | digits roll on `MBMotion.roll`; delta label appears at top-right | | |
  | 0 to 450 | capsule 1.0 to 1.08 to 1.0 on `MBMotion.reward` (gain only) | | |
  | 0 to 900 | delta label rises 12 pt and fades (`MBMotion.delta`) | | |

- Reduce Motion: pill digits cross-fade 0.15 s, delta fades in place, no bump; flights fade in place.
- Do not: draw a coin that flies (decision 2.4); add a second gold chip type; play a haptic in the pill; read gold from anywhere but `StoreSession.shared.gold`; send gold or cash anywhere (gold only rolls the pill).
- Bugs to fix in passing: gold drawn three ways (`StoreParts.swift:43` flat dot, `HomeProfileControls.swift:42` flat dot, `StoreFx.swift:75` `StoreCoin`): the pill is the one picture of gold; 9-C and 9-D delete the others. `HomeGoldChip` number swaps with no roll (`HomeProfileControls.swift:43`, deleted by 4-H).
- Proof: 9-J clip `testF95_SeasonClaimAll` shows a thumbnail lifting off a node and the `season` pill rolling with a `+` delta as the gold is claimed; gallery entry `gallery-s9-pill` (9-J) adds 120 gold and then spends 120: strip shows `+120` rising in `MB.gain` and `−120` in `MB.loss`.
- Size: M

---

### 9-B. The box opening: stage, hold, burst, flip, repeat, fan

- Goal: opening a box is a full-screen moment the player starts by holding, that sounds and shakes, keeps the rarity secret until the card's face turns, repeats quickly, and deals ten boxes as a fan with the best card last.
- Files:
  - Create: `native/App/Ledger/Features/Store/BoxStage.swift`, `native/App/Ledger/Features/Store/BoxFan.swift`, `native/App/Ledger/Features/Store/BoxHaul.swift`, `native/App/Ledger/Features/Store/ShortOfGold.swift`
  - Change: `native/App/Ledger/Features/Store/BoxView.swift`, `native/App/Ledger/Features/Store/LootReveal.swift`, `native/App/Ledger/Design/AnimatedArt.swift`, and in the first commit only: `native/App/Ledger/Features/Store/StoreEvents.swift`, `native/App/Ledger/Design/ItemArt.swift`, `native/App/Ledger/Features/Store/CabinetView.swift`
  - Delete: none (types deleted inside files are listed in the steps)
- Split (this package is too long for one agent: two agents, one after the other on the same branch, the second starts when the first has committed; each runs `native/tools/parse-check.sh` on its files): `9-B.1` = Build steps 1 to 4; files: `native/App/Ledger/Features/Store/BoxStage.swift`, `native/App/Ledger/Features/Store/BoxHaul.swift`, `native/App/Ledger/Features/Store/ShortOfGold.swift`, `native/App/Ledger/Features/Store/BoxView.swift`, `native/App/Ledger/Design/AnimatedArt.swift`, `native/App/Ledger/Features/Store/StoreEvents.swift`, `native/App/Ledger/Design/ItemArt.swift`, `native/App/Ledger/Features/Store/CabinetView.swift`; `9-B.2` = Build steps 5 to 11 and every line after Build (Beats, Reduce Motion, Do not, Bugs, Proof); files: `native/App/Ledger/Features/Store/BoxFan.swift`, `native/App/Ledger/Features/Store/BoxHaul.swift`, `native/App/Ledger/Features/Store/BoxView.swift`, `native/App/Ledger/Features/Store/LootReveal.swift`, `native/App/Ledger/Design/AnimatedArt.swift`, `native/App/Ledger/Features/Store/StoreEvents.swift`.
- Build:
  1. First commit, alone, so 9-C, 9-D and 9-E2 can start from it:
     - Move `struct ShortOfGoldCard` (`BoxView.swift:927-975`) unchanged into NEW `ShortOfGold.swift`.
     - Move `HaulEntry`, `PieceFate`, `PieceDesk`, `PieceActions` (`BoxView.swift:476-639`) unchanged into NEW `BoxHaul.swift`.
     - Cut `BundleRun` and `BundleOpenSequence` (`StoreEvents.swift:65-177`) and paste them unchanged at the end of `BoxView.swift` (they are replaced in step 9 of this package).
     - Delete the legendary loop feature (DESIGN.md 11.4, 15.3): in `AnimatedArt.swift` delete `ArtLibrary.animationURL` (lines 17-22), `AnimatedClip` (45-68), `LoopingPlayer` and `PlayerView` (71-115). In `ItemArt.swift:131` delete the `.overlay { if size >= ItemArt.loopMinSize { AnimatedClip(...) } }` modifier and then `ItemArt.loopMinSize` if nothing else reads it. In `CabinetView.swift:241-243` delete the `if g.size.height >= ItemArt.loopMinSize { AnimatedClip(...) }` block.
  2. `BoxView.swift` becomes the counter screen only (delete `BoxResultCard`, `OpenedBox`, `BoxBatchCard`, `BoxRarity.suspense` at lines 5-7, and, after step 9, `BundleRun`/`BundleOpenSequence`). `struct BoxView: View { var kind: BoxKind }`; `paidBoxesAllowed` is read as `StoreGate.paidBoxesAllowed` (the same value `StorePurchase.ask` uses at `StorePurchase.swift:70`).
     - Screen: `.mbScreen(title: kind.title, subtitle: subtitle, accent: PhoneApp.store.mbAccent, trailing: { HStack { MBRoundButton(icon: .info, label: "Odds and rules") { showInfo = true }; MBGoldPill(id: "boxScreen", showsPlus: false) } })`. Subtitle: "X-ray: see it, then buy it", "Paid with gold", or "A gift from the Season Pass" (unchanged words).
     - It is the grow destination of the box tile (`.navigationTransition(.zoom(sourceID: NavRoute.box(kind).key, in: zoomNS))`, DESIGN.md 7.4); the chest picture carries `mbTravelTarget(id: "picture-" + NavRoute.box(kind).key)`.
     - Counter, top to bottom, centred: a spotlight (`RadialGradient` `MB.brassHi` @14% to clear, ellipse 260 x 200 centred 40 pt above the chest) and a floor shadow (black @45% ellipse 150 x 18 under the chest); the chest `BoxPicture(kind: kind, size: 190)` (no `storeFloat`); the blurb `kind.blurb` in `.mbText(.body, color: MB.inkSoft)`, centred, 3 lines; the price row (coin 18 + `kind.price` in `.mbText(.cardFigure)` + "gold" `.mbText(.caption)`) when the box is paid and stock is 0; the status line (`statusLine` as today) in `.mbText(.caption)`.
     - Buttons at the bottom, `MB.Space.page` side margins: one `MBPrimaryButtonStyle(size: .large)` "Open box" (stock) or "Open box · 120 gold" (paid), and one `MBSecondaryButtonStyle(size: .large)` "Open 10 · 1,200 gold" (or "Open 10" from stock). Tap presents the stage (`stageRequest = .open(kind, count: 1)` or `count: 10`). There is no confirm sheet here: the hold inside the stage is the confirmation.
     - When `BoxPlan(...).needsGold` for the tapped count, the button title is "Get gold" and it opens `ShortOfGoldCard` in an `.fit` `mbSheet` (9-D restyles it). Free box with no stock: the primary button is disabled with `blockedReason: "You have no Season boxes right now."`.
     - X-ray (`xray`): "X-ray the box" (`MBPrimaryButtonStyle(.large)`). While `session.scan(kind)` runs, a scan line sweeps the chest: a 2 pt `MB.brassHi` capsule the chest's width with `MB.glowHot`, offset y from the chest top to its bottom in 0.8 s `easeInOut`, repeating until the scan answers. On the result the chest scales 190 to 120 on `MBMotion.enter` (today it snaps, `BoxView.swift:55`), and the scanned item appears face up (`LootFlipCard(entry:faceUp: true, width: 110)`) with `cardIn`, then `RewardFacts`. The buy button becomes `MBHoldButton(title: "Hold to buy · 120 gold", doneTitle: "Bought", tone: .gold, duration: 0.8)` whose action presents `.scanned(kind)`.
     - `.task`: `await session.load()`; for X-ray `await session.loadScans()`; then if `session.pendingOpening` is not nil, present `.resume(opening)`.
     - Odds: `mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full) { LootBoxInfoSheet(kind: kind) }` (content restyled by 9-C).
     - Places after a prize ("Show me" in `RewardUseBar`): `.environment(\.rewardPlaceOpener)` closes the stage first (stage exit 0.25 s), then `store.push(.cabinet)`, `store.push(.customise)` or `store.open(place)`.
     - Summary: NEW `struct BoxCounterSummary: ScreenSummary` with `stock: Int`, `gold: Int`, `one: BoxPlan`, `ten: BoxPlan`, `status: String`, built in `.task(id: session.state.count(kind) &+ session.available)`. `BoxPlan` gains `: Equatable`.
  3. `BoxStage.swift` (NEW). Public surface:
     ```swift
     /// What the box stage is asked to play.
     enum BoxStageRequest: Identifiable, Equatable {
         case open(BoxKind, count: Int)          // 1 or 10; paid or from stock
         case resume(BoxOpening)                 // an opening already paid for, not yet seen
         case scanned(BoxKind)                   // X-ray: the item is known, buy it
         case bundle(BoxKind, total: Int)        // a bought bundle, opened box by box from stock
         var id: String { ... }                  // "open.cabinet.1", "resume", "scanned.cabinet", "bundle.cabinet.5"
     }
     extension View {
         /// Presents the full-screen box stage over everything, with no system slide.
         func boxStage(_ request: Binding<BoxStageRequest?>) -> some View
     }
     ```
     - `boxStage` is `.fullScreenCover(item: request) { r in BoxStage(request: r) }` with the system animation removed: wrap every assignment of the binding in `var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { ... }` (both callers and the stage's own close do this), and `.presentationBackground(MB.groundDeep)`. The stage fades itself: its root opacity goes 0 to 1 in 0.25 s `easeOut` in `onAppear` and 1 to 0 in 0.25 s before it sets the binding to nil (DESIGN.md 7.3, "Box-opening stage").
     - `onAppear`: `MBEventCenter.beginTask("boxStage")` (or the existing equivalent, 9-A step 6); `onDisappear`: `endTask("boxStage")`.
     - Model: NEW `@MainActor @Observable final class BoxStageModel` holding: `request`, `kind`, `count` (1 or 10), `phase: Phase`, `opening: BoxOpening?`, `opened: Int` (openings finished on this stage; 0 at start), `holdStart: Date?`, `holdDuration: Double`, `burstStart: Date?`, `cardStart: Date?`, `flipped: Int`, `pick: String?`, `problem: String?`, `bundleLeft: Int`. NEW `enum Phase { case ready, holding, waiting, burst, cardBack, faceUp, fan, details, failed }`.
     - `var short: Bool { opened >= 1 && count == 1 }`. The first opening on a stage is full; every later single opening on the same stage is short. A ten-box opening is always full. `.resume` plays from the burst. `.scanned` skips hold and burst.
  4. The stage layout (portrait, `MB.groundDeep` ignoring safe areas), bottom to top:
     - `MBGoldDust` far layer (not under Low Power or Reduce Motion).
     - Header row at safe-area top + 6, side margins `MB.Space.page`: leading `MBRoundButton(icon: .close, label: "Close")`, visible only in phases `.ready`, `.details`, `.failed` (closing in other phases is not possible: the opening is paid); centre a `micro` line "Cabinet box" (or "Box 2 of 5" in bundle mode) in `MB.inkFaint`; trailing `MBGoldPill(id: "box", showsPlus: false)`.
     - Centre: the chest area, a square of side `min(screen width - 64, 300)` at 42% of the screen height: `BoxShake` (step 6) during `.ready` to `.burst`; the card (`LootFlipCard`) or the fan (`BoxFan`, step 8) after.
     - Under the chest area: one `caption` line in `MB.inkSoft`: "Hold to open" (`.ready`), nothing while holding, "Opening" (only when `.waiting` has lasted over 1.0 s), the error text (`.failed`).
     - Details block (phase `.details`, single box), `cardIn` with `rowStagger` 35 ms: rarity as `MBPill(text: rarity name, direction: .flat)` whose text is the rarity `ink` on its `vivid` fill (rarity is shown as a small pill, never a fill, DESIGN.md 2.6), the extra fact ("8 of 100", "New", "Doubled") `caption`; the name `screenTitle`; the kind line `caption` `MB.inkSoft`; for gold: the amount as `Text` in `cardFigure` with the coin, rolling from 0 (`.contentTransition(.numericText)`, `.easeOut(duration: 0.7)`); for cash: `MBRollingFigure(value:currency:role: .cardFigure, kind: .change)` from 0 with the `StoreSession.shared.money` currency, and the line "Paid into your personal account." in `caption`; then `prizeActions` (step 10); a guaranteed-rare line "This was your guaranteed rare." `caption` `MB.brass`; one `caption` line per completed collection: "Collection complete: <name>" in `MB.gain` with a trailing `MBQuietButtonStyle` "Claim" that calls 9-E2's collection claim (`season.grantOwned(collection.rewardID)` and the reward flight to `.storeTab`).
     - Footer (phase `.details` and `.failed`), side margins 26, 50 pt above the bottom: `MBHoldButton(title: againTitle, doneTitle: "Opening", tone: .gold, duration: 0.5, riseSound: .boxBuild, landSound: nil, onPhase: model.holdPhase, action: model.startAgain)` and under it `MBQuietButtonStyle` "Done". `againTitle`: "Hold to open another (3 in stock)", "Hold to open another · 120 gold", "Hold to scan the next box" (X-ray), "Hold to open 10 more · 1,200 gold" (ten). When the next one needs gold: replace the hold button by `MBPrimaryButtonStyle(.large)` "Get gold" opening `ShortOfGoldCard` in an `.fit` `mbSheet` over the stage. Every repeat now confirms by holding (today "Open another" spends without asking, `BoxView.swift:462-473`).
     - Footer in `.ready`: `MBHoldButton(title: "Hold to open" + price suffix, doneTitle: "Opening", tone: .gold, duration: 1.4, riseSound: .boxBuild, landSound: nil, onPhase: model.holdPhase, action: model.commit)`. Price suffix: " · 120 gold" for a paid single, " · 1,200 gold" for ten, nothing from stock.
  5. Commit and server: `model.commit()` (the hold landed) sets `.waiting` and runs `Task { let out = await session.openBoxes(kind, count: count, paidBoxesAllowed: StoreGate.paidBoxesAllowed) }`:
     - Success: `opening = out`, `burstStart = Date()`, phase `.burst`. The `box` pill rolls down by the price at this moment (gold changed; no haptic).
     - `nil` and `kind.isPaid && session.available < plan.cost`: stage exits (0.25 s) and `BoxView` opens `ShortOfGoldCard`.
     - `nil` otherwise: phase `.failed`, `problem = session.problem ?? "The box did not open. Nothing was taken."`; the chest settles (shake to 0 in 0.3 s); `MBHaptics.play(.refuse)`, `MBSound.play(.refuse)`; the footer offers `MBSecondaryButtonStyle(.large)` "Try again" (back to `.ready`) and quiet "Close". Today a failed normal open is silent (`BoxView.swift:61`, `:224-232`).
     - Timeout: if no answer 10 s after the hold landed, treat as failed with "No answer from the Store. Nothing was taken." (the task's later answer, if it arrives, is stored in `session.pendingOpening` by `StoreSession` as today and resumes on the next visit).
     - `.resume(o)`: `opening = o`, phase `.burst` 250 ms after the stage appears. `.scanned(k)`: on the stage, call `session.buyScan(k)` at once (the hold already happened on the counter), then phase `.cardBack` with no burst.
     - `session.acknowledgeOpening()` is called when the first card's face shows (today `onRevealed`).
  6. `LootReveal.swift` changes (keep the clips, gas, sparks and flip; remove every rarity tell before the face):
     - `LootTiming`: delete `buildUp(_:)`, `burst`, `hold(_:)`, `beats(_:)`. Add constants: `holdFull = 1.4`, `holdRepeat = 0.5`, `burstFull = 1.0`, `burstShort = 0.4`, `faceDownFull = 0.45`, `faceDownShort = 0.15`, `flipFull = 0.75`, `flipShort = 0.4`, `fanDeal = 0.04`, `fanStep = 0.18`, `fanFlip = 0.45`, `drumTick = 0.08`, `drumTicks = 5`, `waitCaption = 1.0`, `timeout = 10.0`. Keep `shakePhase(_:lead:)`.
     - `LootPulse`: replace `init(t:rarity:)` by `init(hold p: Double, strain s: Double, burst b: Double)` (each 0...1): `shake = smooth((p - 0.15) / 0.85)` while holding, 1.0 while straining (`s > 0`), `1 - 0.75 * b` in the burst; `wobble = sin(now * 42) * envelope` with `envelope` from `shakePhase(p * LootTiming.holdFull, lead: LootTiming.holdFull)` as today; `gas = 0.14 + 0.36 * p * p + 0.5 * smooth(b * 1.4)`; `colour = smooth((b - 0.1) / 0.5)` (smoke grey to brass, the same for every rarity); `flash = smooth((b - 0.76) / 0.24)`. No rarity enters this type.
     - `LootGlow`: delete. NEW `enum LootLight { static let brass = (red: 0.941, green: 0.831, blue: 0.604) }` (`MB.brassHi` #F0D49A as components, for the Core Image grade, which cannot take a SwiftUI `Color`), and `static func shade(_ k: Double) -> Color` mixing `ClipGrade.smokeRed/Green/Blue` to `brass` (this is the one place a computed `Color(red:green:blue:)` is allowed; it lives in a file outside `Design/`, so add it to the guard's allow-list comment: `// Colour mixed per frame from token components for the opening clip.`).
     - `BoxShake`: replace `start: Date` and `rarity` with `pulse: LootPulse`, `t: Double` (seconds since the stage appeared, for gas drift), `clip: OpeningClip?`, `driver: ClipDriver`, `calm: Bool`. Remove its `TimelineView`, its `GeometryReader` (size comes from the stage's frame, passed in as `side: CGFloat`) and its Low Power listener (the stage reads `\.mbMotion`). Sparks: always 20, colour `LootLight.shade(pulse.colour)`, `rise: pulse.burst`. Shake force no longer multiplies by a rarity `power`.
     - `LootCardBack`: neutral for every rarity: fill `LinearGradient(colors: [MB.cardTop, MB.cardBottom])`, edge `MB.brassEdge` 1.5 pt, inner frame `MB.hair` inset 8%, centre `MBIconView(.ledgerMark, size: width * 0.36, color: MB.brass)` (no question mark, no rarity tint). Delete its `tint` parameter.
     - `LootCardFront`: frame and glow in `MBRarity(entry.rarity).vivid` (edge 1.5 pt; glow radius from DESIGN.md 2.6 times 1.5; legendary adds the `sheen` band crossing once on reveal). Common: edge `MBRarity.common.vivid`, no glow. Delete the rarity gradient fill (a rarity never fills a card): the face's background is `MB.cardBottom`.
     - `FlipFaces`: keep. Add `onHalfTurn: (() -> Void)?` fired once when `angle` passes 90 (from `animatableData` set; guard with a `@State` flag in the parent, not here). The rarity edge and glow of the front fade in over 0.25 s starting at the half turn.
     - `LootFlipCard`: add `duration: Double = LootTiming.flipFull` and `onFace: (() -> Void)? = nil`. Reduce Motion branch keeps its cross-fade but with `MBMotion.fade`.
     - `LootMist`: keep, colour from the revealed rarity's `vivid` at 0.5 opacity, 30 fps; static (no timeline) under Low Power and Reduce Motion. Remove its `GeometryReader` (side passed in).
     - `LootFlash`: keep; colour parameter.
     - `LootHaptics`: delete (replaced by the beat table below).
  7. `AnimatedArt.swift`, the clip (keep `OpeningClip`, `ClipLook`, `ClipGrade`, `OneShotClip`, `OneShotView`, `ArtLibrary.openingClip`):
     - `ClipLook` for every opening: `red/green/blue` = `LootLight.brass`, `from = clip.lead + 0.1 * fast`, `to = clip.lead + 0.6 * fast` where `fast = (clip.peak - clip.lead) / LootTiming.burstFull`, `keepsOwnLight = clip.goldGlow`.
     - NEW `@MainActor final class ClipDriver { weak var view: OneShotView?; func play(rate: Float); func pause(); func rewind(over seconds: Double); func setRate(_ rate: Float) }`. `OneShotClip(clip:look:driver:)` sets `driver.view` in `makeUIView`. `OneShotView.start` becomes `prepare(clip:look:)`: builds the item and player, calls `player.preroll(atRate: 1)` and does not play (the clip is ready before the hold starts; today it is created cold, `BoxView.swift:356-357`). `play(rate:)` sets `player.rate`; `pause()` sets rate 0; `rewind(over:)` seeks to `.zero` with tolerance zero after pausing; `setRate` changes the rate. Delete the internal `speedUp` task.
     - The clip stays muted (`p.isMuted = true`, `AnimatedArt.swift:237`): the sound comes from `MBSound` (`boxBuild`, `boxBurst`).
  8. `BoxFan.swift` (NEW): `struct BoxFan: View` with `entries: [HaulEntry]` (one per result, `HaulEntry.group([r]).first` for each result, computed once in the model when the opening arrives, never in `body`), `flipped: Int`, `bestLifted: Bool`, `pick: Binding<String?>`.
     - Order: ascending rarity rank, ties in server order; the best (last) card is index 9.
     - Geometry: card width 64 (56 when the screen is narrower than 375), height width x 1.4. Fan radius 300. Card i angle `θ = (Double(i) - 4.5) * 6` degrees (−27 to +27). Position relative to the fan centre (at 40% of the stage height): `x = 300 * sin(θ)`, `y = 300 * (1 - cos(θ))`; `.rotationEffect(.degrees(θ), anchor: .bottom)`. The best card when lifted: offset y −24, scale 1.12, `zIndex(1)`.
     - Each card is a `LootFlipCard(entry:faceUp: i < flipped, width:, duration: LootTiming.fanFlip)`; the best card flips with `LootTiming.flipFull`.
     - Tap a card (after all are face up): `pick = entry.id`; the picked card rises 12 pt (`MBMotion.enter`) with an extra 1.5 pt `MB.brassHi` edge; haptic `.tick`. The haul panel below shows the picked entry: `RewardThumb(item:size: 52)`, name `name`, kind `caption`, note (`panelNote` as today) in the rarity `color`, `RewardUseBar`, `PieceActions` for artifacts. Under it the summary line (`summary(_:)` as today) in `caption` and "Sell all duplicates (n) for X" as `MBSecondaryButtonStyle(.small)`.
     - Accessibility: the fan is a container; each card one element: "Card 3 of 10, face down" or "Gold, common, 12 gold". After all are face up, focus moves to the best card.
  9. Bundle mode (`.bundle(kind, total)`), replacing `BundleOpenSequence`:
     - Top-left of the chest area: the pallet, up to 5 copies of `BoxPicture(kind:, size: 36)` stacked 4 pt apart with `MBBadge(count: bundleLeft)` on the top one; when a box is taken, the top copy leaves with `cardOut` and the count drops (`MBBadge` scales on change only when it rises, so no bump here).
     - Box 1 plays full (hold `holdFull`), boxes 2 onward play short (hold `holdRepeat`), each opened from stock with `session.openBoxes(kind, count: 1, paidBoxesAllowed: false)`. The header line reads "Box 2 of 5".
     - Under the footer, while `bundleLeft > 0`: `MBQuietButtonStyle` "Skip to the end (4 more)". It runs the existing skip loop (ten per call, `StoreEvents.swift:132-147` as moved) and then shows all results in the fan when 10 or fewer (all face down, flipped in order), or the fan of the best 10 plus the haul panel listing the rest as `MBRow`s when more.
     - Finished bundle: one footer button "Done" (today two buttons do the same thing, `StoreEvents.swift:175`). Remaining stock line `caption`: "2 left in your stock."
     - Delete `BundleRun` and `BundleOpenSequence` from `BoxView.swift`. 9-C replaces `StoreApp`'s `bundleRun` with `stageRequest: BoxStageRequest?` and `.boxStage($stageRequest)`.
  10. `BoxHaul.swift`: `PieceActions` restyle: Sell is `MBSecondaryButtonStyle(.small)` for cards, `MBPrimaryButtonStyle(.small)` for artifacts (as today's split); Auction `MBSecondaryButtonStyle(.small)` (opens stage 8's `ListingCard` in an `.fit` `mbSheet` as today); passive states as disabled buttons with `blockedReason` ("Auctions closed", "Auction at level 12"). After a sale: replace the buttons by one row: `MBPill(text: "Sold", direction: .flat)` and the price as `MBRollingFigure` from 0 (`.cardFigure`, `.change`) with `feedback: true` (plays `moneyIn` and `coinIn` at the sale's size, DESIGN.md 7.6), and the caption "The cash is in your account." `PieceDesk.sell` drops its `Haptics.success()` (`BoxView.swift:498`; the rolling figure plays the money feedback). Listed: `MBPill(text: "At auction", direction: .flat)`. `HaulEntry.group` is never called from a `body` (today `BoxView.swift:419`, `:699`, `:767`): the model computes `singles`, `entries` and `haul` once when the opening arrives.
  11. Sound and haptic plumbing: every cue in the beat tables is played by the model at the beat, from the burst clock (`burstStart`) or the card clock (`cardStart`), using `withAnimation` completions and one `TimelineView(.animation(minimumInterval: 1.0 / 120))` that drives `LootPulse` only in phases `.holding`, `.waiting`, `.burst` (the transform of the chest); the gas and spark `Canvas` layers sit in a separate `TimelineView(.animation(minimumInterval: 1.0 / 30))` (DESIGN.md 7.10 rule 3: at most two particle layers on a stage). Today the whole stage is capped at 60 fps (`LootReveal.swift:144`).
- Beats. Full single box (the first on a stage). Time 0 is the press on the hold button. W is when the server answers (W ≥ 1400; the gap is the strain).

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | −250 to 0 | stage fades in from black (0.25 s); chest still on the first clip frame, faint grey wisps (gas 0.14), far dust drifting | none | none |
  | 0 | hold starts: clip plays at rate `clip.lead / 1.4` (clamped 0.15 to 2.0); fill and ring advance | `holdClimb` (scaled to 1.4 s, from `MBHoldButton`) | `boxBuild` loop starts (as `riseSound`) |
  | 0 to 1400 | shake grows with p (same strength for every rarity); gas thickens to 0.5 | | |
  | release before 1400 | fill drains 0.2 s; shake and gas return to rest on `MBMotion.exit`; clip `rewind(over: 0.2)` | `holdCancel` | `boxBuild` stops (40 ms fade) |
  | 1400 | hold lands; server call starts; clip `pause()` at the lid frame; chest strains: shake held at 1.0, gas breathes 0.45 to 0.55 at 1.2 s per cycle | `holdLand` | `boxBuild` keeps looping |
  | 2400 (if still waiting) | caption "Opening" fades in (`MBMotion.fade`) | | |
  | W | burst: clip `setRate((peak − lead) / 1.0)` (clamped 0.5 to 2.5) and `play`; 20 brass sparks rise | | `boxBuild` stops (40 ms fade) |
  | W + 100 to W + 600 | clip light, gas and sparks turn smoke grey to brass (`LootLight.brass`), the same for every rarity | | |
  | W + 550 | lid peak | `boxBurst(.common)` | `boxBurst` |
  | W + 760 to W + 1000 | whiteout: white to `MB.brassHi`, radius growing (as today's `flash`) | | |
  | W + 1000 | chest removed (opacity 0.15 s); neutral card back scales 0.3 to 1.0 with opacity on `MBMotion.reward`; `LootFlash` in `MB.brassHi`; mist starts in brass | none | none |
  | W + 1450 | flip starts, 750 ms `easeInOut` (`FlipFaces`) | | |
  | W + 1825 | half turn, face shows: rarity `vivid` edge and glow fade in 0.25 s; `LootFlash` in rarity `vivid`; mist turns rarity; rare and up: a 0.5 s spark burst of 20 (rare), 28 (epic) or 36 (legendary) in `vivid`; epic and legendary: `MBRays` fade in 0.4 s behind the card and start turning; legendary: one sheen crossing on the card; `session.acknowledgeOpening()` | common `cardLand`; rare, epic, legendary `boxBurst(rarity)` | common `toast`; rare `reward`; epic `reward` then `figureLand` 150 ms later; legendary `reward` then `momentRise` 150 ms later |
  | W + 2200 | flip lands; details rise (`cardIn`, `rowStagger` 35 ms) | | |
  | W + 2350 | gold or cash figure rolls from 0 to its amount in 0.7 s `easeOut` | none | none |
  | W + 3050 | gold: the `box` pill rolls up by the prize with its delta and bump | none | none |
  | W + 2600 | footer arrives with `cardIn`; the hold button breathes (`breathe`) | | |

  Short single (second opening onward on the same stage). Time 0 is the press on "Hold to open another".

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | the previous card leaves (`cardOut`, 0.2 s); the chest returns (`cardIn`); clip is not used (still `BoxPicture` with gas) | `holdClimb` (scaled to 0.5 s) | `boxBuild` loop |
  | 500 | hold lands; server call; chest strains | `holdLand` | |
  | W | burst: shake 250 ms damping to 0; 20 brass sparks | | `boxBuild` stops |
  | W + 200 | lid | `boxBurst` neutral | `boxBurst` |
  | W + 250 to W + 400 | whiteout 150 ms | | |
  | W + 400 | neutral card back scales 0.3 to 1 (`MBMotion.reward`) | none | none |
  | W + 550 | flip 400 ms `easeInOut` | | |
  | W + 750 | half turn: the same reveal as the full table, row W + 1825 | same as full | same as full |
  | W + 950 | details and footer arrive together (`cardIn`) | | |

  Ten boxes. Time 0 is the press on "Hold to open 10". The hold, strain and burst are the full single's rows 0 to W + 1000 exactly (one chest; ten boxes and one box look the same until the cards come out, so the rarity is not given away).

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | W + 1000 | chest removed; ten neutral backs deal from the chest centre to their fan slots, 40 ms apart, each from scale 0.4 to 1.0 and from the centre to its slot on `MBMotion.enter` | `cardLand` (once, at the first) | none |
  | W + 1600 + i x 180, i = 0 to 8 | card i flips (450 ms); its face shows 225 ms later | common `tick`; rare and up `boxBurst(rarity)` | none |
  | W + 3490 | drum roll before the best card: 5 ticks 80 ms apart | `step` on each tick | none |
  | W + 3490 | the best card lifts (offset y −24, scale 1.12, `MBMotion.enter`) | | |
  | W + 3890 | best card flips (750 ms) | | |
  | W + 4265 | best card's face: the full single reveal (glow, flash, sparks, rays for epic and up) | as the full single's face row | as the full single's face row |
  | W + 4640 | summary line, haul panel (best card picked) and footer arrive (`cardIn`, `rowStagger`) | | |
  | W + 4640 | gold in the haul: the `box` pill rolls up by the total gold won | none | none |

  A tap on the stage during `.cardBack`, during the fan flips or the drum roll skips ahead: every remaining card turns together in 0.3 s, the best card still lifts and plays its own face row; a tap during the hold or the strain does nothing.
- Reduce Motion: stage fades in and out in 0.15 s. The hold still works (it is the confirmation) with its haptic and sound; the chest does not shake, gas is static at 0.3. On the answer: one 0.15 s cross-fade from the chest to the face-up card (no burst animation, no flip); haptics `boxBurst` then `boxBurst(rarity)` 150 ms apart and the same sounds 150 ms apart. Ten boxes: the fan appears face up in one cross-fade, best card already lifted; one `boxReveal` for the best rarity. Figures show their final value. No dust, rays, sparks, flash or mist.
- Low Power: no clip (still `BoxPicture`), no dust, no rays, mist static; shake, gas, sparks, flip and every haptic and sound stay (they are the feedback).
- Do not: tint the card back, the burst, the sparks, the gas or the shake by rarity; vary the hold length, burst length or face-down time by rarity; use `ConfettiBurst` or `StoreRays` (deleted by DESIGN.md 15.3; `MBRays` replaces the rays); present the stage with a sheet or a popup; show "Tap to skip" or a "Done" that means skip; spend gold without a hold; play two haptics in one frame (the face haptic and the gold roll are separate beats); show the gold total as a sentence.
- Bugs to fix in passing: rarity readable early: build-up length and shake power by rarity (`LootReveal.swift:8-15`, `:223-226`), tinted card back (`LootReveal.swift:390-392`), ten tinted backs (`BoxView.swift:706`); "Done" means skip during the build-up (`BoxView.swift:305`, `:678`); "Tap to skip" from the first frame (`BoxView.swift:394`); `storeFloat` stub on the chest (`BoxView.swift:55`); chest size snaps on X-ray (`BoxView.swift:55`); silent failed open (`BoxView.swift:61`, `:224-232`); "Open another" without confirmation (`BoxView.swift:462-473`); clock starts before the first video frame, cold player (`BoxView.swift:356-357`, `AnimatedArt.swift:231-252`); 60 fps cap (`LootReveal.swift:144`); no haptic at the lid peak (`LootReveal.swift:60`); flip haptic fires at the turn's start, not at the face (`BoxView.swift:374`); hue shift between burst colour and pastel card (`StoreParts.swift:4-13` against `LootReveal.swift:223-226`, both replaced by `MBRarity`); confetti fired while the card is edge-on (`BoxView.swift:424-427`); card shrinks while it turns because text takes stage height (`BoxView.swift:405`: the details now sit under a stage of fixed size); `LootMist` 30 fps canvas running for the popup's whole life (`LootReveal.swift:297`: now stops under Low Power and Reduce Motion and is removed with the stage); bundle summary with two buttons doing one thing (`StoreEvents.swift:175`); dead `BoxRarity.suspense` (`BoxView.swift:5-7`); Sell has no press feedback (`BoxView.swift:542-551`: the button styles give it); dead `animationURL` and loops (`AnimatedArt.swift:18-22`, `CabinetView.swift:241-243`).
- Proof: 9-J clips `testF91_BoxFull` (single cabinet box: frames show the black stage, the chest shaking while held, the brass burst, a neutral back with the Ledger mark, the face with a coloured edge only after the half turn, details, the `box` pill rolling), `testF92_BoxRepeat` (the second opening reaches its face in under 1.5 s of film time after the hold lands), `testF93_BoxTen` (ten backs in a fan, all neutral; flips left to right; the right-most card lifted before it turns; its edge is the best rarity), `testF94_BoxReduced` (with `-ui-reduce-motion YES`: no frame shows a shaking chest or a card edge-on). Screenshot `S9-box-counter` (`-ui-open box:cabinet`): the counter with spotlight, chest, price row, two buttons, no "storeFloat" offset.
- Size: L

---

### 9-C. The Store tab: louder, the same game

- Goal: the Store is one page of the game's own cards with a lit offer of the day, vivid rarity edges, a faster sheen, and boxes, packs and shelf items that open from where the player touched them.
- Files:
  - Create: `native/App/Ledger/Features/Store/StoreSummary.swift`
  - Change: `native/App/Ledger/Features/Store/StoreApp.swift`, `native/App/Ledger/Features/Store/StoreLook.swift`, `native/App/Ledger/Features/Store/StoreFx.swift`, `native/App/Ledger/Features/Store/StoreParts.swift`, `native/App/Ledger/Features/Store/StoreShowcase.swift`, `native/App/Ledger/Features/Store/StoreFeatured.swift`, `native/App/Ledger/Features/Store/StoreEvents.swift` (after 9-B's first commit), `native/App/Ledger/Features/Store/StoreShelfView.swift`, `native/App/Ledger/Features/Store/BoxInfo.swift`
  - Delete: none (types deleted inside files are listed)
- Split (this package is too long for one agent: two agents, one after the other on the same branch, the second starts when the first has committed; each runs `native/tools/parse-check.sh` on its files): `9-C.1` = Build steps 1 to 3; files: `native/App/Ledger/Features/Store/StoreSummary.swift`, `native/App/Ledger/Features/Store/StoreLook.swift`, `native/App/Ledger/Features/Store/StoreFx.swift`, `native/App/Ledger/Features/Store/StoreParts.swift`, `native/App/Ledger/Features/Store/StoreShowcase.swift`, `native/App/Ledger/Features/Store/StoreFeatured.swift`, `native/App/Ledger/Features/Store/StoreEvents.swift`; `9-C.2` = Build steps 4 to 10 and every line after Build (Beats, Reduce Motion, Do not, Bugs, Proof); files: `native/App/Ledger/Features/Store/StoreApp.swift`, `native/App/Ledger/Features/Store/StoreLook.swift`, `native/App/Ledger/Features/Store/StoreParts.swift`, `native/App/Ledger/Features/Store/StoreShowcase.swift`, `native/App/Ledger/Features/Store/StoreFeatured.swift`, `native/App/Ledger/Features/Store/StoreEvents.swift`, `native/App/Ledger/Features/Store/StoreShelfView.swift`, `native/App/Ledger/Features/Store/BoxInfo.swift`.
- Build:
  1. Delete the Store's own look (DESIGN.md 2.10, 15.3): `StoreColors`, `BoxRarity.storeTint`, `StorePriceLabel`, `StoreCut`, `StoreTileBack`, `StoreScrim`, `StoreFill`, `StoreTileBar`, `StoreTile`, `StoreHero`, `StoreBand`, `StoreSlant` (`StoreLook.swift`, `StoreFeatured.swift`); `StoreAppear`, `StoreFloat`, `StoreSheen`, `storeAppear`, `storeFloat`, `storeSheen`, `StoreSurface`, `StoreTag`, `StoreCoin`, `StoreCoinHeap`'s drawn heap, `CountingNumber`, `StoreRays` (`StoreFx.swift`); `BoxRarity.tint`, `RarityTag`, `GoldAmount` (`StoreParts.swift`); `StoreLimitPill` (`StoreFeatured.swift:97`, unused); `StoreGoldChip` (`StoreShowcase.swift:4`); `EventTier.tint` and `EventTier.frame` (`StoreEvents.swift:45-63`). Before each deletion grep the name; replace any call site outside this package's files with the new piece named below. `BoxRarity.title` (engine) stays.
  2. NEW Store pieces, all in `StoreLook.swift`:
     - `StoreSectionHeader(title: String, ends: Date? = nil, info: (() -> Void)? = nil)`: height 44; title `.mbText(.cardTitle)` sentence case; trailing `MBStatusPill(text: "Ends in " + StoreTimer.text(seconds), state: .live)` when `ends` is set (updated by a `TimelineView(.periodic(from: .now, by: 60))` around the pill only); trailing `MBRoundButton(icon: .info, label: "Odds and rules")` when `info` is set; `.accessibilityAddTraits(.isHeader)` on the title.
     - `StorePricePill(gold: Int)` and `StorePricePill(text: String)`: a lit-brass capsule, height 30, side padding 12, fill `MB.litBrass`, inner top highlight #FFFFFF @70% 1 pt (as `MBPrimaryButtonStyle`), text `.mbText(.buttonS, color: MB.brassInk)` with `.monospacedDigit()`, the gold variant leads with `MBIconView(.coin, size: 14, color: MB.brassInk)`. It is a label, not a button: the card around it is the button. Accessibility: hidden (the card's label carries the price).
     - `StoreCard<Picture: View>`: the one tile. `mbCard(radius: MB.Radius.card, lift: .card)` (`.flat` inside lazy grids of more than 8, DESIGN.md 4.4). Sizes: `.half` 168 high (a 2-column grid; gutter `MB.Space.gutter`), `.wide` full width 200 high. Top: the picture area 96 high (`.half`) or 112 (`.wide`): a scene picture fills it through `MBPictureBand` (DESIGN.md 5.7); an item picture stands centred at 80 pt over a spotlight (`RadialGradient` `MB.brassHi` @14% to clear, 120 x 80 ellipse at the area's top centre). Below, padding `MB.Space.m`: name `.mbText(.name)`, one fact `.mbText(.caption, color: MB.brass)`, then a bottom row: leading counter `.mbText(.micro)` ("2 of 3 left"), trailing `StorePricePill`. Optional `tag` drawn as `MBStatusPill(text: tag, state: .live)` at the top-left of the picture, 9 pt in. Optional `rarity: MBRarity?`: a 1.5 pt edge in `rarity.vivid` and a glow of `rarity.vivid` at 1.5 x the table opacity (DESIGN.md 2.6), legendary adds the `sheen` loop at the Store's 3 s cadence. The whole card is a `Button` with `MBPressStyle`.
     - Sold out state: the picture at `saturation(0.3)`, `MBStatusPill(text: "Back in 3h 20m", state: .closed)` at the picture's top-right, the price pill hidden; a tap plays `refuse` and posts the toast "Sold out. Back in 3h 20m." (through `store.tell("", text, tone: "warn")`, which stage 5 routes to `MBToast`).
     - `StoreOfferCard`: the offer of the day. `mbFeatureCard()` (DESIGN.md 5.5) full width, min height 238. Picture at the top right through the image loader (offer art, 0.42 x width square, `scaledToFit`, masked to fade at its left edge). Text in `MB.brassInk`: a `caption` weight 800 line in #2A1E0B (the feature card label colour from DESIGN.md 5.5: use the token defined for it by stage 1, never a literal), title `.mbText(.screenTitle, color: MB.brassInk)`, fact `.mbText(.caption, color: MB.brassInkSoft)`, an inside row of `RewardThumb(item:size: 30, opensPreview: false)` with amounts in `smallFigure`. Buttons on it: `MBSecondaryButtonStyle(size: .regular, onGold: true)`. It is the only `mbFeatureCard` on the page.
  3. `StoreSummary.swift` (NEW): `struct StoreSummary: ScreenSummary` built by `static func make(session: StoreSession, season: SeasonModel, purchases: PurchaseManager, ads: AdCoordinator, premium: Bool) -> StoreSummary` in `StoreApp.task(id: session.priceVersion &+ purchases.priceVersion)` and on `onChange(of: session.state.cabinet.count)`. (If `PurchaseManager` has no version counter, add `private(set) var priceVersion = 0` incremented in `loadProducts()`; it is in 9-D's file, so 9-D adds it.) Fields: `offer: OfferSummary` (pass or featured bundle), `stock: [BoxKind]`, `boxes: [BoxKind]`, `eventBoxes: [EventBox]`, `eventEnds: Date?`, `bundles: [BundleSummary]`, `money: [MoneySummary]`, `cardPacks: [BoxKind]`, `shelf: [ShelfPick]`, `shelfOwned: Set<String>`, `firstPurchaseOpen: Bool`, `paidBoxesAllowed: Bool`. Each sub-summary holds the strings already formatted (counter, fact, price, sold-out back time).
  4. `StoreApp.swift` rewrite. `.mbScreen(title: "Store", accent: PhoneApp.store.mbAccent, trailing: { MBGoldPill(id: "store", showsPlus: false) })` around an `MBScroll` (lazy) in a `ScrollViewReader`. Sections, in this order, each with `mbStagger(index)` on its first appearance in the app's life (index capped at 12; replaces `storeAppear`):
     1. Offer of the day: `StoreOfferCard`. Pass not premium: title "Season 4 Pass", fact "One season. Nothing renews.", inside row (Premium, boxes, gold), two buttons: "Pass · <price>" (`.seasonBundle`) and "Pass + 25 tiers · <price>" (`.seasonLevels`), each `StoreAppStoreButton` restyled as `MBSecondaryButtonStyle(.regular, onGold: true)` (9-D), then one `caption` line explaining the second: "The second also unlocks 25 tiers at once." and a quiet "See every reward" pushing `.seasonPass`. Pass premium: title "Season 4 Pass", fact "Tier 12 of 50 · 9 days left", a mini track: a 6 pt rail (`MB.brassInk` @15%) with the travelled part `MB.brassInk` @80% and a 12 pt `MB.brassInk` disc at `pass.tier + pass.tierProgress` over 50, filling on `gaugeSettle`; "Open pass" `MBSecondaryButtonStyle(.regular, onGold: true)` pushing `.seasonPass`; when `claimableCount > 0` a `MBStatusPill(text: "2 rewards ready", state: .live)` (replaces the `GeometryReader` bar at `StoreShowcase.swift:36-42`). When the pass offer does not apply (season ended), the featured bundle takes the card: title "5 Cabinet boxes", fact "20% off", the stack picture (step 5), one `MBSecondaryButtonStyle(.regular, onGold: true)` with the price "480" and the coin; sold out shows "Back in 3h 20m" and no button.
     2. First visit (only while `!session.state.firstPurchaseDone`): one `StoreCard` `.wide` with the scene `offer.firstpurchase` (today unused), title "Your first gold pack", fact "Bonus gold on the first pack you buy", price pill text "See packs"; tap scrolls to the gold packs (`proxy.scrollTo("store-gold", anchor: .top)` with `MBMotion.enter`).
     3. Your boxes (only when `stock` is not empty): `StoreSectionHeader("Your boxes")`, 2-column grid of `StoreCard` per stocked kind: the box picture, `MBBadge(count:)` at the picture's top-right, tag "Ready to open" (`.live` pill: the waiting box pulls, today it has none), price pill text "Open". Tap pushes `.box(kind)` with the grow transition (`matchedTransitionSource(id: NavRoute.box(kind).key, in: zoomNS)`).
     4. Boxes: `StoreSectionHeader("Boxes", info: { showInfo = true })`; where paid boxes are closed, one `caption` line (today's sentence); grid of `StoreCard` for `BoxKind.standard.filter(\.isPaid)` with `rarity` from NEW `extension BoxKind { var storeRarity: MBRarity? }`: `.elite`, `.eventElite` legendary; `.grand`, `.cardElite`, `.eventPremium` epic; `.cardPremium` rare; every other kind nil. Price pill gold. Tap pushes `.box(kind)` (grow).
     5. Event boxes: shown only when `!eventBoxes.isEmpty` (today an empty band draws, `StoreEvents.swift:11-22`). `StoreSectionHeader(setTitle, ends: eventEnds, info:)`; three `StoreCard`s in one row (`.half`-width thirds is too narrow: use a 3-column grid, card height 168, name only, no fact). Tiers told apart by NEW `extension EventTier { var edge: Color? }`: basic nil, premium `MBRarity.common.vivid` (silver), elite `MBRarity.legendary.vivid`; drawn as the card's 1.5 pt edge (today `EventTier.frame` is defined and unused).
     6. Bundles: `StoreSectionHeader("Bundles")`; the dearest odd one `.wide`, the rest `.half`. Picture: the scene `b.offerArt` when it exists; else a stack: three copies of `BoxPicture(kind:, size: 64)` offset x −14, 0, +14 and y +6, 0, +6 (middle in front) with "×5" in `.mbText(.cardFigure)` at the bottom-right of the picture area (today five chests are one picture and "x5"). Fact "20% off"; counter "2 of 3 left"; sold-out state from step 2.
     7. Gold packs (`.id("store-gold")`): rendered by `ProPlansView(part: .packs)` (9-D owns its inside).
     8. Money: `StoreSectionHeader("Money")`; `FreeMoneyTile` and `MoneyPackTile` as `StoreCard`s (`.half`); without an open game the cards show the `caption` "Open a game to buy money" once above the grid and the cards are disabled with that `blockedReason` (today each tile dims and says "Open a game").
     9. Card packs: `StoreSectionHeader("Card packs")`; `StoreCard`s with `storeRarity`.
     10. Today's shelf: always shown (today hidden behind "More in the store", `StoreApp.swift:31-36`). `StoreSectionHeader("Today's shelf", ends: StoreTimer.nextServerDay)`; 3-column `StoreCard`s with `RewardPicture` (9-G) and `rarity: MBRarity(c.rarity)` (one rarity set; today a third palette, `StoreLook.swift:25-35`). Owned: `MBStatusPill(text: "Owned", state: .ok)` in place of the price pill and the card is not a button. Buying: after `StorePurchase.ask` succeeds the card flips (`FlipFaces`, 0.45 s) to its owned face and `store.showRewards("Bought", [Unlockable(c)])` opens the claim view of 9-G with "Use now" (today only the bar says OWNED). Restock at midnight: when the shelf ids change while the section is on screen, the three cards flip in turn, 80 ms apart, to the new items (`FlipFaces`), no haptic, no sound.
     11. More: an `mbCard` holding three `MBRow`s: "Redeem a code" (`MBIcon.gift`; opens 9-D's `RedeemCodeCard` in an `.fit` `mbSheet`), "Save slots" (pushes `StoreShelfView`), "Free gold" (opens `StoreFreeGoldSection`'s detail in an `.fit` `mbSheet`). No disclosure toggle.
     12. Plans: `ProPlansView(part: .offers)` (9-D).
     13. Footer: `MBQuietButtonStyle` "Restore purchases" (existing action), "Terms" and "Privacy" (`openURL` with `LedgerLinks.terms` / `.privacy`; no `Link`), the gold rule `StoreText.goldRule` in `.mbText(.caption)`, bottom padding `MB.Space.tabBarClearance`.
     - `AdGoldBubble` overlay stays at bottom-trailing (restyled by 9-D).
     - Remove every `.id(prices)` (`StoreApp.swift:24-30`): cards read their prices from the summary and do not rebuild.
     - `.task`: `await session.load()`; `if !purchases.catalogLoaded { await purchases.loadProducts() }` (one product request per open; today up to four).
     - Presentations: `.boxStage($stageRequest)` (9-B) replacing `bundleRun`/`BundleOpenSequence`; `mbConfirm($pending)`; `ShortOfGoldCard` in an `.fit` `mbSheet` whose "See all packs" closes the sheet and scrolls to `"store-gold"` (fix of `StoreApp.swift:46`); the odds `mbSheet(.full)`; `RedeemCodeCard` `.fit`; the Apple offer code sheet stays the system's (`offerCodeRedemption`, a StoreKit requirement).
     - NEW `@MainActor @Observable final class StoreFocus { static let shared = StoreFocus(); var target: String? }` in this file: other screens set `StoreFocus.shared.target = "store-gold"` and select the Store tab; `StoreApp` scrolls there in `onChange(of: StoreFocus.shared.target)` and clears it.
  5. `StoreShowcase.swift`: delete `StoreGoldChip`, `StoreSeasonCard` (folded into the offer card), `BoxTile`, `StockBoxTile`, `PackTile`'s old body; keep `PackTile` as a `StoreCard` builder used by 9-D (tag "Best value", "Popular" or "Bonus" as the `.live` pill; picture `goldpack.<name>` at 80 pt; fact "+1,200 gold"; `ring` becomes `rarity: .legendary` for best value and `.epic` for popular, so the louder edge marks them).
  6. `StoreFeatured.swift`: `StoreOffersSection` becomes the builder of section 1; `StoreBundlesSection`, `StoreMoneySection`, `MoneyPackTile`, `FreeMoneyTile`, `StoreShelfSection`, `ShelfTile` become `StoreCard` builders reading their sub-summary; `StoreFreeGoldSection` becomes the content of the "Free gold" sheet: the rules as `.mbText(.body, color: MB.inkSoft)`, `SupporterMark` and "Ads watched 12 of 50" with an `MBRingGauge(value: 0.24, label: "Ads watched", size: 44)`. `StoreAppStoreButton` moves to 9-D's `PurchaseUI.swift` (9-D restyles it); until 9-D lands, leave it in place.
  7. `StoreParts.swift`: keep `StoreText`, `StoreError.isShortOfGold`, `LockNote` (restyled: `MBIconView(.lock, size: 14, color: MB.inkSoft)` + `.mbText(.caption)`), `ArtifactRow` (restyled as an `MBRow`), `BoxOddsTable` (step 8).
  8. Odds (`BoxInfo.swift`, `BoxOddsTable`): `LootBoxInfoSheet` content is an `mbCard(lift: .flat)` with one `MBRow` per rarity: leading 10 pt dot in `MBRarity.vivid` with its glow, title the rarity name, trailing the percentage in `rowFigure` ("12.50%"); then "Every prize" rows in `caption` inside a second card; the value note and the pity line as `.mbText(.body, color: MB.inkSoft)` paragraphs, at most 3 sentences each, under a `cardTitle` "What a box is worth"; the eleven rule paragraphs (`BoxInfo.swift:35-47`) move under a collapsed `MBRow` "All rules" that expands in place (`fold`). `LootInfoButton` becomes `MBRoundButton(icon: .info, label: "Odds and rules")`; the three info buttons (`BoxInfo.swift:9`, `StoreFeatured.swift:25`, `StoreLook.swift:327`) are now this one component.
  9. `StoreShelfView.swift` (save slots): `mbScreen(title: "Save slots", accent: PhoneApp.store.mbAccent)`; one `mbCard` with the slots as `MBRow`s (leading `MBArt` of `saveSlot.slot.extra` 36, title "+1 saved game", trailing `StorePricePill` or `MBStatusPill("Owned", .ok)` or the caption "Buy the one before"); a tapped buyable row runs `StorePurchase.ask` (haptic from `mbConfirm`; today the tiles have none, `StoreShelfView.swift:49`); on success the row's pill cross-fades to "Owned" and the `store` pill rolls down; below, `MBQuietButtonStyle` "Open your saved careers".
  10. `SupporterMark` (`StoreLook.swift:399`) stays in this file, restyled: `MBStatusPill(text: "Supporter", state: .live)` with the heart replaced by the dot; it keeps its accessibility label and identifier.
- Beats: the Store opening and a purchase.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | tab selected (stage 2 tab change) | `select` | `select` |
  | 0 to 420 | first visit in this app launch only: sections arrive with `rowStagger` 35 ms apart (cap 12) | | |
  | after | the offer card's sheen crosses every 3 s; legendary cards' sheen takes turns (one at a time, 7.8) | | |
  | buy tap | `mbConfirm` opens (`sheetIn`) | (from `mbConfirm`) | |
  | confirm | sheet leaves; `store` pill rolls down by the price with `−` delta | none (gold is not money; the confirm button already played its press feel) | none |
  | +300 | result: toast (gold goods) or the claim view (cosmetics) | from the event | from the event |

- Reduce Motion: sections appear together with a 0.15 s fade; no sheen; card flips become 0.15 s cross-fades; the grow into a box becomes a cross-fade (stage 2 rule).
- Do not: keep any `StoreColors` value, 4 pt corner, italic, black-weight or uppercase title; use yellow; put a second `mbFeatureCard` on the page; draw a picture with `UIImage(named:)` or in `body`; rebuild sections with `.id`; show the event section with no event; hide the shelf; use `Link`, `Menu`, `ProgressView` or `PasteButton`.
- Bugs to fix in passing: empty `StoreFloat`/`StoreSheen` stubs still called (`StoreFx.swift:21-38`, callers `StoreFx.swift:84`, `:173`); unused `CountingNumber` (`StoreFx.swift:114`), `StoreLimitPill` (`StoreFeatured.swift:97`), `EventTier.frame` (`StoreEvents.swift:56-62`); event band with no event (`StoreEvents.swift:11-22`); "See all packs" only closes (`StoreApp.swift:46`); four product loads per open (`StoreApp.swift:56` plus `ProPlans.swift:29` three times: 9-D removes the latter); sections torn down on price change (`StoreApp.swift:24-30`); pictures looked up in `body` (`StoreFeatured.swift:240`, `StoreLook.swift:285-286`); progress bar with `GeometryReader` (`StoreShowcase.swift:36-42`); `.white` and `Theme.ivory` text in the Store (every `StoreLook.swift` text): all text now `mbText` roles.
- Proof: screenshots (one `which=screens` run, `-showcase -showcase-gold`): `S9-store-top` (`-ui-open store`): pill in the header, the lit offer card, "Your boxes" with a badge if stock exists, box cards with vivid edges on Grand and Elite; `S9-store-shelf` (`-ui-open store`, scrolled to "Today's shelf" by 9-J's UI test helper): three shelf cards with rarity edges and a live timer pill; `S9-store-odds` (`-ui-open box:cabinet` then the info button): rarity rows with dots and percentages. Clip `testF98_StoreOpen` (9-J): the stagger and the grow from the Cabinet box card into the counter.
- Size: L

---

### 9-D. Paying: confirms, receipts, packs, codes, plans, ads

- Goal: every spend is a clear price the player confirms once, and every purchase ends with the gold or cash visibly arriving instead of a sentence or a receipt number.
- Files:
  - Change: `native/App/Ledger/Features/Store/StorePurchase.swift`, `native/App/Ledger/Features/Store/PurchaseUI.swift`, `native/App/Ledger/Core/Purchases/PurchaseManager.swift`, `native/App/Ledger/Core/GameStore+MoneyPacks.swift`, `native/App/Ledger/Features/Store/StoreRedeem.swift`, `native/App/Ledger/Features/Store/ProPlans.swift`, `native/App/Ledger/Features/Store/AdGoldBubble.swift`, `native/App/Ledger/Features/Store/ShortOfGold.swift` (after 9-B's first commit), `native/App/Ledger/Design/Components/MBConfirm.swift`
  - Delete: none
- Build:
  1. `MBConfirm.swift`: add `var goldPrice: Int? = nil` to `PendingAction`. When set, `mbConfirm` shows, in place of the `MBMoney` amount: `MBIconView(.coin, size: 22, color: MB.brassHi)` + the price in `.mbText(.bigFigure)` + "gold" `.mbText(.caption)`, and under it the effect line `caption`: "You have 2,043 gold, 1,923 after." (from `StoreSession.shared.available`). Accessibility: "Price 120 gold. You have 2,043 gold, 1,923 after."
  2. `StorePurchase.swift`:
     - `ask(offer:pending:onShort:run:)`: `PendingAction(title: offer.title, message: offer.effect, button: "Buy", alwaysAsk: true, goldPrice: offer.price, icon: offer.icon, run:)`. `GoldOffer.effect` strings become one short sentence without the price (the price is now the figure): for example "Opens 5 Cabinet boxes one by one now. 20% less than 5 single boxes." (today "If you buy this, ... You pay 480 gold.", `StorePurchase.swift:63`). The `icon` "art:<name>" is drawn through the image loader at 64 pt by `mbConfirm` (it already accepts an art name per DESIGN.md 6.10 "its picture through MBArt 64 pt"); SF names are replaced by `MBIcon` raw values: cosmetic `.star`, username `.edit`, money pack `.coinIn`, service `.hourglass`.
     - `ask(_:pending:onShort:then:)`: delete `Haptics.success()` (`:71`). On success: cosmetics and box bundles call `then(true)` only (the caller shows the claim view or the stage); money packs: nothing here (step 4 posts the toast).
     - Delete `case avatar(AvatarDef)` of `GoldGood` and its two switch arms (`StorePurchase.swift:8`, `:16`, `:43-44`): no view builds it (map G4). Grep `.avatar(` in `Features/Store` and `Core/Online` first; if `StoreSession.buy` switches on it, delete that arm too.
     - `afterPopup` (`:81-86`) waits `Motion.sheetLeaveSeconds`: replace by the duration of `sheetOut` from `MBMotion` (read the same constant stage 2 defined for the sheet exit) so a confirm never overlaps the next sheet.
  3. `PurchaseManager.swift`:
     - `request(_:)` (`:96-113`): delete the game's own confirmation for App Store items (today two confirmations: ours, then Apple's sheet): after the availability checks call `Task { await buy(item) }` directly. Delete `confirmation`, `confirmTitle`, `confirmMessage`, `icon(_:)` if nothing else reads them (grep), and the `confirmAction(confirmation)` line in `PurchaseHost`.
     - `receipt(_:transactionID:gold:)` (`:290-311`): return a NEW `PurchaseReceipt` value (in this file): `title` ("Gold pack", "Season Pass", plan name), `rows: [(String, String)]` (item and what it gave, "1,200 gold"), `total: String` (`product.displayPrice`), `reference: String` (the transaction id), `gold: Int`. Set `receiptShown = PurchaseReceipt(...)` (NEW `var receiptShown: PurchaseReceipt?`) instead of a success `notice`. Failures and info keep `notice`.
     - Add `private(set) var priceVersion = 0`, incremented at the end of `loadProducts()` (read by 9-C's summary).
  4. `GameStore+MoneyPacks.swift` (`:8`): replace `tell("Money added", ...)` with a toast that carries the amount and the reward feel: post through the same path stage 5 gave `tell` (`MBEventCenter.post`) an `MBEvent` with `level: .toast`, `family: .reward`, `title: "Money pack"`, `text: "Paid into your personal account."`, `amount: paid`, `currencyCode: cur.code`, `feel: .rewardRise`, `sound: .reward` (DESIGN.md 10.4 row "Box prize, money pack, goal cash"). Nothing else changes in `claimMoneyPack`.
  5. `PurchaseUI.swift`:
     - Delete `PurchaseButton` (the third price-button style). Its call sites (`ProPlans.swift:157-183`, `ShortOfGold.swift`) use `StoreAppStoreButton`.
     - `StoreAppStoreButton(item:title:identifier:style:)`: NEW parameter `style: Style = .pill` with `.pill` (the `StorePricePill` look from 9-C, for cards) and `.onGold` (`MBSecondaryButtonStyle(.regular, onGold: true)`, for the offer card) and `.regular` (`MBPrimaryButtonStyle(.regular)`, for sheets). Busy: the button's loading state (three pulsing dots, DESIGN.md 6.3), never `ProgressView` (today `StoreFeatured.swift:139`, `PurchaseUI.swift:29`). Unavailable: disabled with `blockedReason` = `purchases.catalogError ?? "Not available right now."`; loading prices: label "…" with the button disabled and no reason.
     - `PurchaseNoticeCard` becomes an `.fit` `mbSheet` content: title `cardTitle` in the tone colour (`MB.gain`, `MB.info`, `MB.loss`), lines `.mbText(.body, color: MB.inkSoft)`, footer: retry as `MBPrimaryButtonStyle(.regular)` "Retry payment" and `MBQuietButtonStyle` "No thanks", else `MBPrimaryButtonStyle(.regular)` "Done". The sign-in nudge leaves this card (today appended inside it, `PurchaseUI.swift:80-93`): `PurchaseHost` shows it as its own `.fit` `mbSheet` ("Keep your purchases", the sentence, `SignInButtons()`) 0.4 s after the receipt is dismissed, once (`linkNudgeKey`).
     - `PurchaseHost`: present `receiptShown` as `MBReceipt(summary:)` (DESIGN.md 6.10) with `MBAppIcon(app: .store, size: 44)`, `MBSeal("Paid")`, the rows, the total, the `micro` line "<game date> · <reference>"; haptic `sealThud`, sound `till` (from `MBReceipt`). On its appearance the gold arrives: if `receipt.gold > 0`, `StoreSession.shared` already holds the new balance and every visible `MBGoldPill` rolls up with its delta and bump (no extra code: the pill observes `gold`). Present notices with `mbSheet(item:)`.
  6. `ShortOfGold.swift` (`ShortOfGoldCard`): `.fit` sheet content. Top: "You need" `caption`, the shortfall as coin + `.mbText(.bigFigure)` + "more gold"; an `MBRingGauge(value: have / needed, label: "Gold you have", tone: .caution, size: 64)` beside it with "2,043 of 2,083" `micro` under it. Then up to three packs as `MBRow`s inside one `mbCard(lift: .flat)`: leading the pack picture (`goldpack.<name>`) at 36, title pack name, subtitle "+1,200 gold, covers it" (`MB.gain` when it covers), trailing `StoreAppStoreButton(item: .goldPack(id), style: .pill)`; the best-value row carries `MBStatusPill(text: "Best value", state: .live)` as its subtitle (today a sheen stub, `BoxView.swift:959`). Caption "Gold from the Season Pass counts too." Footer: `MBQuietButtonStyle` "Not now", `MBSecondaryButtonStyle(.regular)` "See all packs" which closes the sheet, sets `StoreFocus.shared.target = "store-gold"` and selects the Store tab (fix of `StoreApp.swift:46`).
  7. `StoreRedeem.swift`:
     - Delete both `PasteButton`s (`:39`, `:129`) and the `ProgressView` (`:49`). `RedeemGiftRow` is deleted (9-C's "Redeem a code" `MBRow` opens the sheet).
     - `RedeemCodeCard` content: the sentence `.mbText(.body, color: MB.inkSoft)`; `MBField(text: $code, prefix: nil, suffix: nil, message: fieldMessage)` with `rowFigure`-style monospaced digits off (codes are letters): text role `body`, `.textInputAutocapitalization(.characters)`, `.autocorrectionDisabled()`; the placeholder "LEDGER-XXXX-XXXX-XXXX"; a `micro` hint "Long-press the field to paste." (the system edit menu pastes without the stock button); footer `MBPrimaryButtonStyle(.regular)` "Redeem" with its loading state; quiet "Redeem an App Store offer code" when available.
     - The eleven outcomes (`:69-84`): errors go to the field's `message` in `MB.loss` with the field's invalid shake and haptic `refuse`; "already used" and "expired" are errors; success closes the sheet and the gift arrives through `store.showRewards("Gift received", reward.unlockables)` (the claim view of 9-G). Delete the result text line.
  8. `ProPlans.swift`:
     - Delete the `.task` that runs `session.load()` and `purchases.loadProducts()` (`:29`); `StoreApp` loads once.
     - `part: .packs`: `StoreSectionHeader("Gold")` (9-C), the biggest pack `.wide`, the rest `.half`, each `PackTile` (9-C) with `StoreAppStoreButton(style: .pill)` as its price; the catalogue error (`:260-262`) as `MBEmptyState(kind: .error)` with "Try again" calling `purchases.loadProducts()`.
     - `part: .offers`: `StoreSectionHeader("Ledger plans")`; Founder `.wide`, Plus and Pro `.half` as `StoreCard`s (picture `offer.<plan>`, fact the price line, owned: `MBStatusPill(text: "Active", state: .ok)` in place of the price pill; today only a tag changes). Tap opens the plan sheet.
     - Plan sheet (`sheet(_:)`, `:133-200`): `.full` `mbSheet` titled with the plan name. If stage 6 built the paywall's membership card as a component, it heads the sheet with this plan's data; otherwise the `MBPictureBand` of `offer.<plan>` heads it. Then the perks as `MBRow`s with leading `MBIconView(.check, size: 16, color: MB.gain)`; the options as `MBRow`s each with trailing `StoreAppStoreButton(style: .regular)` ("Try free, then $29.99 a year", "Subscribe · $3.99 a month", "Buy · $59.99"); the renewal paragraph `.mbText(.caption)`; "Terms" and "Privacy" as `MBQuietButtonStyle` via `openURL` (no `Link`, `:197-198`).
  9. `AdGoldBubble.swift`: capsule height 40, fill `MB.chromeTop`, edge `MB.brassEdge`, lift `.chrome`; content: `MBIconView(.play, size: 14, color: MB.brassHi)` + "+1" `.mbText(.buttonS)` + coin 16. States: busy (three pulsing dots), paid (the label "+2" for 2.0 s; the visible gold pill rolls by itself), waiting ("4:32" with `MBIconView(.hourglass)`, `monospacedDigit`), tomorrow (`MBIconView(.calendar)` "Tomorrow"), disabled (opacity 0.4). Appear and disappear: `.transition(.opacity)` driven by `.animation(MBMotion.fade, value: hidden)` (today the transition has no animation, `:33`). The one-second `TimelineView` (`:30`) wraps only the waiting label and exists only while a countdown shows. Haptic on the paid result: none here (the toast or pill carries it); delete `Haptics.tap()`/`Haptics.success()` (`:96`, `:104`); the bubble's own press is `MBPressStyle`.
- Beats: App Store gold pack.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | tap the pack's price pill | `tick` (card press) | none |
  | 0 | Apple's payment sheet (system) | system | system |
  | answer | `MBReceipt` arrives: `cardIn` + `sealLand` on "Paid" | `sealThud` | `till` |
  | answer | every visible gold pill rolls up by the gold with `+` delta and bump | none | none |
  | +3500 or tap | receipt fades to 0 and scales to 0.96 in place (250 ms, `MBMotion.fade`) | none | none |

- Reduce Motion: receipt fades in and out; pill cross-fades.
- Do not: keep a second confirmation before Apple's sheet; show a transaction number as the headline; append sign-in inside the receipt; add a new price button style; read the pasteboard in code.
- Bugs to fix in passing: two confirmations then a receipt (`PurchaseManager.swift:109`, `:290-311`); gold changes silently behind the popup (pill now rolls); "Money added" sentence (`GameStore+MoneyPacks.swift:8`); no haptic on App Store success (`PurchaseManager`, `PurchaseNoticeCard`: the receipt plays `sealThud`); `PasteButton` (`StoreRedeem.swift:39`, `:129`); `ProgressView` (`StoreRedeem.swift:49`, `StoreFeatured.swift:139`, `PurchaseUI.swift:29`, `AdGoldBubble.swift:56`); unreachable `GoldGood.avatar` (`StorePurchase.swift:8`); legal sentence as price (`StorePurchase.swift:63`); ad bubble's dead transition and idle timeline (`AdGoldBubble.swift:30`, `:33`); sheen stub on the best pack (`BoxView.swift:959`, now `ShortOfGold.swift`).
- Proof: screenshots `S9-confirm-gold` (gallery entry `gallery-s9-confirm`, 9-J: a confirm for "Buy 5 Cabinet boxes?" with the box picture, coin, `480` in big figures and "You have 2,043 gold, 1,563 after."), `S9-short-of-gold` (gallery `gallery-s9-short`), `S9-receipt` (gallery `gallery-s9-receipt`: an `MBReceipt` built from a sample `PurchaseReceipt`, no real purchase), `S9-redeem` (`-ui-open store`, the "Redeem a code" row tapped: the field, hint, no paste button).
- Size: M

---

### 9-E1. Profile: the founder card, alive

- Goal: the profile opens on the player's founder card, large and slowly lit, with the level ring, the trophies as a gold strip, and everything else as quiet cards below.
- Files:
  - Create: `native/App/Ledger/Features/Profile/PlayerCardData.swift`, `native/App/Ledger/Features/Profile/ProfileBadge.swift`, `native/App/Ledger/Features/Profile/ProfileSummary.swift`
  - Change: `native/App/Ledger/Features/Profile/ProfileView.swift`, `native/App/Ledger/Features/Profile/OwnPlayerCard.swift`, `native/App/Ledger/Features/Profile/ProfileLocal.swift`, `native/App/Ledger/Features/Profile/UsernameChange.swift`, `native/App/Ledger/Features/Profile/RenameCard.swift`, `native/App/Ledger/Design/Components/MBFounderCard.swift`, `native/App/Ledger/Features/Online/PlayerProfileView.swift` (line 100 only)
  - Delete: `native/App/Ledger/Design/PlayerCard.swift` and `native/App/Ledger/Design/ProfileBadges.swift` (last commit of this package, after 9-F has removed its `PlayerCard` use; grep `PlayerCard(` and `ProfileBadgeRow` first)
- Build:
  1. Move `PlayerCardFigure` and `PlayerCardData` (with `init(profile:)`) unchanged from `Design/PlayerCard.swift:5-58` into NEW `PlayerCardData.swift`; move `ProfileBadge` (the data enum, `Design/ProfileBadges.swift:8-28`) into NEW `ProfileBadge.swift`, and rebuild `ProfileBadgeMark` there as the badge art (`badge.creator`, `badge.beta`) through the image loader at 22 pt inside a 44 pt hit area; a tap opens an `.fit` `mbSheet` with the badge picture at 64, its name `cardTitle` and one `body` line saying how it is earned ("Given to the people who build Ledger.", "Given to players who tested Ledger before release.") (today no explanation, map B7). `CardPart` and `AddChip` are deleted with `PlayerCard.swift` (the wardrobe no longer edits on the card).
  2. `MBFounderCard.swift` (stage 6's file) gains what the profile needs, as optional parameters with defaults so stage 6's call sites do not change:
     - `backdrop: FounderBackdrop?` (NEW enum in the same file: `.picture(SeasonReward)`, `.card(CardDef)`). Drawn as the bottom layer of the card, filling it: `.picture` through the existing `BackdropFill(reward:scrim:)` (`CabinetView.swift:232`, without its removed clip) with scrim 0.12; `.card` through `CardFace(def:radius: 0, live: true)` (animated cards animate here; today `PlayerCard.swift:113` passes `live: false`). Over it a `MB.ground` @55% layer, then the guilloche and the content as DESIGN.md 6.11 describes.
     - `badges: [String]` (exclusive badge ids, drawn as `ProfileBadgeMark` after the name), `badgeTexts: [String]` (up to 2, drawn as `MBPill(text:direction: .flat)` under the name: today carried and never drawn, `PlayerCard.swift:21-23`), `supporter: Bool` (`SupporterMark` after the name), `hallOfFame: Bool` (`HallOfFameMark()` after the name).
     - `strip: [Unlockable]` (up to 6): the gold strip's thumbnails. The strip is a row of 28 pt thumbnails (radius `MB.Radius.slot`) on a 1 pt `MB.brassEdge` capsule well; empty slots are 28 pt `MB.hairFaint` outlines.
     - `levelProgress: Double` for the portrait's level ring (fill `MB.brassHi`, track `MB.brassHi` @16%, `MB.Stroke.rim`), settling on `gaugeSettle` on first appearance and on change.
     - `onName: (() -> Void)?`: when set, the name is a button (rename).
     If stage 6 already has any of these under another name, use that one and add nothing.
  3. `ProfileSummary.swift` (NEW): `struct ProfileSummary: ScreenSummary` built by `static func make(_ e: GameEngine, store: GameStore, online: OnlineSession, local: ProfileLocal, season: SeasonModel, cabinet: Cabinet) -> ProfileSummary` in `.task(id: store.revision)` (and `onChange` of `local.avatar`, `local.name`, `season.pass.equipped`, `cabinet.count`): `card: PlayerCardData` (from `PlayerCardData.mine`, moved out of `body`, today `OwnPlayerCard.swift:18-26` runs in `body`), `backdrop: FounderBackdrop?` (worn backdrop, else worn profile card), `strip: [Unlockable]` (first the showcase pieces `local.showcase` as `.piece(item)` for those still in the cabinet, then the newest trophies from `TrophyList.unlocked(e)` as `.other(trophy name)` with the trophy art key, up to 6 in all: this wires "Show on your profile", which today writes a list nothing reads), `level: PlayerLevel.Info`, `rank: String`, `xpLine: String` ("340 XP to level 8"), `trophyCount: Int`, `trophyTotal: Int` (`Trophies.entries(e.state).count`), `pieceCount: Int`, `newPieces: Int` (from 9-E2's `CabinetSeen.newCount(cabinet)`; until 9-E2 lands, 0), `netWorth: Double`.
  4. `ProfileView.swift` rewrite: `.mbScreen(title: "Profile", accent: PhoneApp.profile.mbAccent, trailing: { MBGoldPill(id: "profile") })` (add `profile` to 9-A's id list) around `MBScroll`:
     1. `MBFounderCard(summary: summary.card, stage: .live, backdrop:, badges:, badgeTexts:, supporter:, hallOfFame:, strip:, levelProgress: summary.level.progress, onName: { renaming = true })`, full width (screen − 32). It is the grow destination of the Home header avatar (`NavRoute.app(.profile).key`, DESIGN.md 7.4). Under it, the taken-name warning (today's sentence) in `MB.loss` `caption` when `local.nameTaken`.
     2. Level card: `mbCard` row: `MBRingGauge(value: level.progress, label: "Level progress", size: 64)` with the level number as its centre text, then `Level 8` `cardTitle`, the rank `caption`, the XP line `caption` `MB.brass`; the whole card opens the level ladder (`levelLadderPopup(isPresented:engine:)` as today) and carries `MBPressStyle` (today a caption over a 3 pt line, `ProfileView.swift:55-67`).
     3. Two `.half` cards side by side: "Wardrobe" (the player's `AvatarHead(look:size: 56, backdrop:)`, caption "Outfit, hair, backdrop") pushing `.customise` with the grow transition; "Cabinet" (three newest pieces as 36 pt thumbnails, caption "14 pieces", an `MBNewDot` and "2 new" `caption` `MB.brassHi` when `newPieces > 0`) pushing `.cabinet` with the grow transition.
     4. "Trophies" `mbCard` row: `MBIcon.trophy` in a well, "Trophies", "12 of 48" `caption`, chevron; pushes `.trophies` (9-A route).
     5. Friends `mbCard`: header row "Friends" `cardTitle` + `MBQuietButtonStyle` "Add friend" (signed in); up to 5 `MBRow`s (`MBPortrait(.s)` with the friend's head, name, subline, chevron) pushing `PlayerProfileView`; loading: two `MBSkeletonCard`-style row blocks while `friends` loads (today the list pops in); empty: `MBEmptyState(drawing: .nothingYet, title: "No friends yet.", action: "Add a friend")` (signed in) or the line "Friends show here once you are online." (signed out).
     6. Player groups: one `MBRow` (`MBIcon.team`, "Player groups", "Find a group or start your own", chevron).
     7. Account card (only when `online.canLink` or not signed in): the guest note `body` `MB.inkSoft`, `SignInButtons()`, the problem line `MB.loss`. It moves below the friends (today between the card and the trophies).
     8. "Who can see my profile": `mbCard` with `cardTitle` and an `MBSegmented(selection: privacy, items: PrivacyLevel.allCases, style: .tabs)` showing "Public", "Friends", "Private"; selection runs `online.update(ProfileUpdate(privacy:))` and on success posts a good toast "Profile is now Private." (replaces the `Menu`, `ProfileView.swift:197-209`).
     - First appearance: the card arrives with `cardIn`, the level ring settles (`gaugeSettle`), the net worth on the card rolls from its previous value (`MBRollingFigure`). When `level.level` is higher than NEW `UserDefaults` key `ledger.profile.lastSeenLevel`, the level badge on the card lands with `MBMotion.reward` (scale 1.3 to 1.0) with haptic `rewardRise` and sound `reward`, then the key is updated (the "level seal pressed in" moment; the level-up itself is stage 5's moment).
  5. `OwnPlayerCard.swift`: `PlayerCardData.mine` stays (called only from `ProfileSummary.make`); `LookSync` stays.
  6. `ProfileLocal.swift`: delete `cardBadges`, `setCardBadges`, `badgesKey`, `badgeSlots` (`:19`, `:48-51`) after grep shows no reader other than the deleted card; keep `showcase` (now read by the summary).
  7. Rename (`UsernameChange.swift`, `RenameCard.swift`): `RenameCard` becomes `.fit` `mbSheet` content: `MBField(text: $draft, message: status)` (focused on appear), a `caption` note (today's), footer `MBPrimaryButtonStyle(.regular)` "Save" or "Change · 50 gold" (gold via `PendingAction.goldPrice` from 9-D). Order fix (`UsernameChange.swift:55-63`, map B4): for a paid change, charge first (`StoreSession.shared.buy(.username(price), ...)`), then claim the name online; if the claim fails after the charge, call `online.claimUsername(local.name)` to keep the old name and post a warn toast "That username was just taken. Your 50 gold is back." only if `StoreSession` has a refund call (grep `refund` in `Core/Online/StoreSession.swift`); if it has none, check `online.claimUsername` availability first with the existing checker (`checker.canUse`), claim, and charge only after a successful claim, reverting the claim (claim the old name again) when the charge fails. Success: the sheet closes and the name on the founder card sets letter by letter (30 ms a letter, through the card's `.filling` name renderer, DESIGN.md 6.11) with haptic `press` and no sound; a good toast "Username changed." (today no confirmation).
  8. `PlayerProfileView.swift:100`: replace `PlayerCard(data:)` by `MBFounderCard(summary: data, stage: .live, backdrop: <from data.worn>, badges: data.exclusiveBadges, badgeTexts: data.badgeTexts, supporter: data.supporter, hallOfFame: data.hallOfFame, strip: [], levelProgress: 0)`. This is the only line changed in that stage-8 file.
- Beats: profile open.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | grow from the Home avatar (stage 2) | `open` at the settle | none |
  | 0 to 420 | founder card `cardIn`; cards below `rowStagger` 35 ms | | |
  | 120 | level ring settles (`gaugeSettle`) | | |
  | 120 | net worth on the card rolls from its previous value | none | none |
  | 600 (only when the level rose since the last visit) | level badge lands (`MBMotion.reward`) | `rewardRise` | `reward` |
  | idle | the card's sheen crosses every 6 s (`sheen`) | | |

- Reduce Motion: all together in a 0.15 s fade; ring at its value; badge fades in; no sheen.
- Do not: keep a settings-style stack of caps labels with "See all" links; use `Menu`; show the level as a caption over a line; compute anything in `body`; tilt the card.
- Bugs to fix in passing: animated profile cards frozen (`PlayerCard.swift:113`); `badgeIcons`/`badgeTexts` never drawn (`PlayerCard.swift:21-23`); `PlayerCardData.mine` and `TrophyList.unlocked` in `body` (`ProfileView.swift:47`, `:73`); `Menu` (`ProfileView.swift:201`); showcase list nothing reads (`ProfileLocal.swift:16`, `:58-61`, now read by the strip); username claimed before the charge (`UsernameChange.swift:55-63`); no confirmation after rename (`UsernameChange.swift:66`); unexplained badges (`ProfileBadges.swift:30`).
- Proof: screenshots `S9-profile` (`-ui-open app:profile`): the founder card large with level ring, gold strip with up to 6 thumbnails, the level card with a ring, Wardrobe and Cabinet half cards, segmented privacy (signed in: `-ui-signed-in`); clip `testF96_ProfileOpen` (9-J): grow from the avatar, card in, ring settles.
- Size: L

---

### 9-E2. Cabinet and trophies: a wall of lit niches

- Goal: every collectible and trophy stands in its own lit niche with its number plate; new ones glow; missing ones are outlines to aim for; completing a collection has a moment.
- Files:
  - Create: `native/App/Ledger/Features/Store/NicheCell.swift`, `native/App/Ledger/Features/Store/CabinetSeen.swift`, `native/App/Ledger/Features/Store/CabinetSummary.swift`
  - Change: `native/App/Ledger/Features/Store/CabinetView.swift` (after 9-B's first commit), `native/App/Ledger/Features/Store/CollectionCards.swift`, `native/App/Ledger/Features/Store/PieceGrid.swift`, `native/App/Ledger/Features/Profile/TrophyShowcase.swift`
  - Delete: none
- Build:
  1. `NicheCell.swift` (NEW): `struct NicheCell: View` with `picture: NicheCell.Picture` (`.piece(ArtifactItem)`, `.card(CardDef)`, `.trophy(key: String)`, `.outline(ArtifactDef?)`), `name: String`, `plate: String` (`ArtifactCatalog.label(item)` such as "8 of 100", or the trophy date), `rarity: MBRarity?`, `isNew: Bool`, `locked: Bool`.
     - Anatomy: width = (container − 2 x `MB.Space.gutter`) / 3, height = width x 1.3. Recess: `mbWell(radius: MB.Radius.well)` filling the cell. Spotlight: `RadialGradient` from the top centre, `MB.brassHi` @16% (or the rarity `color` @22% when `rarity` is rare or better) to clear at 70% of the cell height, drawn inside the recess. The picture through the image loader at 0.62 x width, bottom-aligned at 62% of the height, with a floor ellipse (black @40%, 0.5 x width by 8) under it; a card shows `CardThumb(def:width: 0.62 x width)`. Rarity: a 1.5 pt edge in `rarity.color` around the recess (not a fill), glow `rarity.color` at the DESIGN.md 2.6 opacity and radius; legendary adds the `sheen` loop. Plate: a capsule 18 high under the picture, `MB.brassEdge` 1 pt edge on `MB.well`, text `.mbText(.micro, color: MB.brass)` `.monospacedDigit()`. Name under the recess: `.mbText(.caption, color: MB.ink)`, 2 lines, centred.
     - States: new: `MBNewDot` at the top-right and the spotlight at 1.6 x opacity, plus one `sheen` crossing the first time it is on screen (`onScrollVisibilityChange(threshold: 0.2)`); locked or outline: the picture at `saturation(0)` and opacity 0.25 (a trophy not yet won: its art; a missing collection piece: its art), plate "Not yet", no spotlight, `MBIconView(.lock, size: 14, color: MB.inkFaint)` at the top-right; pressed: `MBPressStyle`.
     - Accessibility: one element "Gold pocket watch, legendary, 8 of 100, new. Button." / "Locked: First million. Not won yet."
  2. `CabinetSeen.swift` (NEW): `@MainActor enum CabinetSeen` storing a `Set<String>` of seen item ids in `UserDefaults` key `ledger.cabinet.seen`. `static func isNew(_ id: String) -> Bool`, `static func newCount(_ cabinet: Cabinet) -> Int`, `static func markSeen(_ ids: [String])`. First use with no stored key: store every id currently in the cabinet (so pieces owned before this update are not all "new").
  3. `CabinetSummary.swift` (NEW): `struct CabinetSummary: ScreenSummary`: `pieces: [PieceNiche]` (sorted by `cabinet.sorted`, each with name, plate, rarity, isNew, item), `collections: [CollectionSummary]` (name, blurb, picture name `collection.<id>`, members as `[MemberNiche]` with owned flag, have, total, reward `Unlockable?`, claimed, done). Built in `.task(id: cabinet.count)` off `body` (today `cabinet.sorted` and the row chunking run in `body`, `CabinetView.swift:30-31`).
  4. `CabinetView.swift`:
     - `CabinetView`: `.mbScreen(title: "Cabinet", subtitle: "14 pieces", accent: PhoneApp.profile.mbAccent)` around `MBScroll`. "Your pieces" `cardTitle` then a `LazyVGrid` of 3 flexible columns (spacing `MB.Space.gutter`) of `NicheCell`s (lazy; today a non-lazy `VStack` over every piece, `:38-40`). Empty: `MBEmptyState(drawing: .nothingYet, title: "Pieces from boxes, the Season Pass and auctions stand here.", action: "Open the Store")` (the action selects the Store tab; today the same sentence appears three times as text, `ProfileView.swift:117`, `CabinetView.swift:35`). Then "Collections" `cardTitle` and one `CollectionCard` per collection in a `LazyVStack`. On disappear: `CabinetSeen.markSeen(all piece ids shown)`.
     - Tap a niche: `ArtifactDetailCard` in an `.fit` `mbSheet` (today `centerSheet`).
     - `ArtifactDetailCard`: top a 120 pt `NicheCell`-style recess with the piece (card: `CardFace(def:radius: MB.Radius.control, live: true)` 140 wide), the rarity `MBPill`, the plate, "First owner" `MBStatusPill(text: "First owner", state: .live)` when `item.isFirstOwner`; the note `body` `MB.inkSoft`; then actions in an `mbSheetFooter`: profile card: `MBPrimaryButtonStyle(.regular)` "Use on your card" or `MBStatusPill("On your card", .ok)`; company card: "Use for a company" (opens the company list in the same sheet with a horizontal cross-slide, `MBMotion.enter`, as `MBRow`s); other pieces: "Show on your card" / "Take off your card" (now visible in the profile strip, 9-E1). The haptic after "Use on your card" plays only when `equipProfileCardAsking` reports success (today `Haptics.success()` fires on tap, `:139`): call `MBHaptics.play(.press)` in the success branch. Showcase full: `refuse` haptic and the line "Your card shows 3 pieces. Take one off first." in `MB.caution`. Gift: `MBSecondaryButtonStyle(.regular)` "Gift to a friend" opens the friend list (cross-slide) as `MBRow`s with `MBPortrait(.s)`; gift failure: `MB.loss` line. `PieceActions` (9-B) under them.
     - `CardMotion` (`:326-380`): the aurora layer's `.blur(radius: 22)` (`:375`) is replaced by two pre-softened ellipses: `RadialGradient(colors: [tone @45%, clear], ...)` filling each ellipse (no blur, no additive blend over 64 pt), animated by offset only. The 20 fps timeline stays, paused off screen (as today) and under `\.mbMotion.lowPower` / `reduceMotion`.
     - Delete `LookBackdrop` (`:285-298`, unused).
  5. `CollectionCards.swift`: `CollectionCard` on `mbCard` (no `\.outsidePalette`): `MBPictureBand` with `collection.<id>` (84 high); name `name`, "2 of 5" `caption` (`MB.gain` when complete); blurb `caption`; members as a row of small niches (`NicheCell` at 52 pt width, outline for missing pieces); progress as `MBRingGauge(value: have/total, label: "Collection", size: 28)` beside the count (replaces the stock `ProgressView`, `:31`); the reward row (`RewardThumb` 44, "Reward", title). Complete and unclaimed: the card's edge flashes brass once when first shown complete (`edgeFlash` with `MB.brassHi`), and the footer is `MBPrimaryButtonStyle(.regular)` "Claim reward". Claim: `season.grantOwned(collection.rewardID)`; the reward thumbnail lifts and travels to the Store tab (`MBRewardFlight.shared.send(Unlockable(reward), from: thumbFrame, to: .storeTab)`); haptic `rewardRise`, sound `reward`; the row then shows `MBStatusPill(text: "Claimed", state: .ok)` and a quiet "Use now" opening 9-G's claim view for the reward. No reward popup on claim (today `store.showRewards("Reward claimed", ...)`, `:54`).
  6. `PieceGrid.swift`: `PieceGrid` becomes a 3-column grid of `NicheCell`s (keeps its signature `items:idPrefix:onPick:` so stage 8's auction "Put something up" keeps working; identifiers `idPrefix + item.id` unchanged).
  7. `TrophyShowcase.swift`: `.mbScreen(title: "Trophies", subtitle: "12 of 48 won", accent: PhoneApp.profile.mbAccent)`; NEW `TrophySummary: ScreenSummary` built in `.task(id: store.revision)` (today `TrophyList.unlocked` and `awards` run in `body`, `:7-9`, `:25-26`): per group of `Trophies.groups`, every entry of `Trophies.entries(e.state)` in that group, won or not. Each group: `cardTitle` header with "3 of 8" `caption`, then a lazy 3-column grid of `NicheCell`s: won ones with their art (`ArtLibrary.trophyKey(id:group:)` through the image loader), plate = the date (`GameCalendar.dateString(week:)` or "Before the showroom"); not won ones locked outlines with plate "Not yet" (today locked trophies are not shown at all). The newest won trophy (highest `reachedWeek`) is `isNew` with its one sheen crossing (the spotlight sweep). Business awards as a last group with plates "2027". Empty (nothing won): the grid of locked outlines still shows, under one `body` line "Firsts and milestones are won here."; `MBEmptyState` is not needed.
- Beats: claiming a collection reward.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | tap "Claim reward" | `pressMain` (button) | `tapMain` (button) |
  | 0 | reward thumbnail lifts (offset −24, scale 1.15, `MBMotion.reward`) | `rewardRise` | `reward` |
  | 350 to 770 | it travels to the Store tab and shrinks (`MBMotion.zoom`) | | |
  | 770 | Store tab icon bounces; the claim row cross-fades to "Claimed" | none | none |

- Reduce Motion: niches appear together; no sheen; the claim fades in place.
- Do not: draw wood planks or hex colours; fill a niche with a rarity colour; use `ProgressView`; show the same empty sentence three times; keep a `GeometryReader` in a cell.
- Bugs to fix in passing: wood shelves of three hex colours (`CabinetView.swift:42-43`, `:55`); numbered pieces show no numbers (plates); non-lazy stacks (`:22-24`, `:38-40`); haptic before the equip is confirmed (`:139`); showcase toggle with nothing reading it (`:147-161`, read by 9-E1); aurora blur 22 (`:375`); stock `ProgressView` (`CollectionCards.swift:31`); completing a collection has no moment; trophies list in `body` (`TrophyShowcase.swift:7-9`); unused `LookBackdrop` (`:285`).
- Proof: screenshots `S9-cabinet` (`-ui-open cabinet` with a showcase cabinet holding pieces; `-showcase-gold` then a 9-J setup that opens 10 boxes first): lit niches with number plates, rarity edges, one new dot; `S9-trophies` (`-ui-open trophies`): won niches with dates and locked outlines; `S9-collection-claim` (gallery `gallery-s9-collection`, a sample complete collection).
- Size: L

---

### 9-F. The wardrobe: a tall avatar you dress by swiping

- Goal: the wardrobe keeps the player's avatar tall and pinned at the top; swiping through outfits, hair, faces, backdrops and flairs changes what it wears at once, and locked items say where to get them.
- Files:
  - Create: `native/App/Ledger/Features/Profile/WardrobeSummary.swift`, `native/App/Ledger/Features/Profile/WardrobeStage.swift`
  - Change: `native/App/Ledger/Features/Profile/CustomiseView.swift`, `native/App/Ledger/Features/Cosmetics/AvatarPickers.swift`, `native/App/Ledger/Features/Cosmetics/AvatarLook.swift`, `native/App/Ledger/Features/Cosmetics/AvatarCatalog.swift`, `native/App/Ledger/Features/Cosmetics/CosmeticsUI.swift`
  - Delete: none (delete `CosmeticsUI.swift` only if step 7 leaves it empty)
- Build:
  1. `WardrobeSummary.swift` (NEW): `struct WardrobeSummary: ScreenSummary` built by `static func make(local: ProfileLocal, season: SeasonModel, avatars: AvatarModel, cabinet: Cabinet, look: AvatarLook) -> WardrobeSummary`, run in `.task(id:)` keyed on `season.pass.owned.count`, `season.pass.equipped`, `local.avatar`, `cabinet.count`. One `AvatarOwnership()` per build (today built in every picker `body`, `AvatarPickers.swift:78-79`, `:134`, `:180`, and per tile in `AvatarLook.swift:233-235`). Fields: `outfits`, `hairStyles`, `hairColours`, `faces`, `skins`, `backdrops`, `cards`, `flairs`, each `[WardrobeItem]` with NEW `struct WardrobeItem: Equatable, Identifiable { id; title; owned: Bool; worn: Bool; how: String; source: WardrobeSource; rarity: MBRarity?; art: WardrobeArt }`, `enum WardrobeSource { case store, pass, boxes, other }` (from `CustomiseView.how`'s switch: `.store` for `.store`; `.pass` for season items; `.boxes` for `.box` and `.event`; `.other` for the rest), `enum WardrobeArt { case outfit(String), head(AvatarLook), backdrop(SeasonReward), card(CardDef), flair(SeasonReward), swatch(Int) }`. `how` is computed once per item here with a dictionary built once from `SeasonRewards.all` and `GoldCosmetics.all` (today `CustomiseView.how` scans per tile, `:314-329`, and `rewards(kind)` concatenates and filters the catalogue in `body`, `:237-242`). Order: owned first, then locked, each by title.
  2. `WardrobeStage.swift` (NEW): `struct WardrobeStage: View` with `look: AvatarLook`, `backdrop: SeasonReward?`, `card: CardDef?`, `flair: SeasonReward?`, `trying: Bool`, `changeKey: Int`.
     - A card (`mbCard(radius: MB.Radius.card)`) full width, height = 0.46 x screen height (min 300, max 420), pinned at the top under the header (it does not scroll). Inside: the backdrop filling it (`BackdropFill(reward:scrim: 0.12)` or `CardFace(def:radius: 0, live: true)`), else the ground glow (`MB.cardGlow` radial); the avatar `HalfBodyAvatar(look: look, width: height x 0.62)` bottom-aligned and centred; the flair at the top-right at 36 pt; `MBStatusPill(text: "Trying on", state: .live)` at the top-left while `trying`.
     - The quick change: the avatar view carries `.id(changeKey)` with a transition: removal = offset y 0 to 8 and opacity 1 to 0 in 0.15 s (`MBMotion.fade`), insertion = offset y 12 to 0 and opacity 0 to 1 on `MBMotion.enter`. The backdrop cross-fades by opacity on `MBMotion.enter`.
     - Accessibility: one element "Your character, wearing Navy blazer, on Harbour backdrop" (`trying` adds "trying on").
  3. `CustomiseView.swift` rewrite (title "Wardrobe"; the type keeps its name because `NavRoute.customise` and 9-B's "Show me" push it):
     - `.mbScreen(title: "Wardrobe", subtitle: "Swipe to try on", accent: PhoneApp.profile.mbAccent)`; content is a `VStack(spacing: MB.Space.m)`: `WardrobeStage` (pinned), `MBSegmented(selection: $tab, items: WardrobeTab.allCases, style: .tabs)` with NEW `enum WardrobeTab: String, CaseIterable { case outfit = "Outfit", hair = "Hair", face = "Face", backdrop = "Backdrop", flair = "Flair" }`, then the tab's carousel, then the action row. The page does not scroll vertically except at Dynamic Type `.accessibility1` and larger (then it is an `MBScroll` and the stage is 280 high).
     - Carousel (one per tab): `ScrollView(.horizontal)` with `.scrollTargetBehavior(.viewAligned)`, `.scrollPosition(id: $centred)`, `.contentMargins(.horizontal, (width − 96) / 2)` so one item sits centred; items 96 x 120: `mbCard(lift: .flat)` with the item art (outfit: the outfit's own catalogue picture through `RewardPicture(item: Unlockable(reward), size: 72)` from 9-G, not a whole layered avatar per tile; head styles and faces: `AvatarHead(look: variant, size: 64)` from stage 3's flattened cache; backdrops: the backdrop picture filled; cards: `CardThumb`; flairs: the flair art); name `.mbText(.caption)` under it; worn: 1.5 pt `MB.brassHi` edge and `MBStatusPill(text: "Wearing", state: .ok)` above it; locked: art at `saturation(0)` 0.45 opacity with `MBIconView(.lock, size: 14, color: MB.inkSoft)`; rarity edge (`MBRarity.color`) on items with a rarity. The centred item scales to 1.06 (`MBMotion.enter`), the others 0.94.
     - Swipe to try on: `onChange(of: centred)` after the scroll settles (`onScrollPhaseChange` to `.idle`): apply the centred item to a trial look (`trialLook` for outfit, hair, face; `trial[kind]` for backdrop, card and flair), increase `changeKey`, haptic `select`, no sound. Owned items are only tried until "Wear" is tapped; landing on the worn item clears the trial for that tab.
     - Hair and Face tabs: above the carousel a row of colour swatches (hair colours, skin tones): 36 pt circles `MB.well` with an inner 24 pt disc of the colour from the existing palette values (`AvatarParts` colours; those are content data, not UI tokens), selected edge `MB.selectedEdge` 1.5 pt; tap: `select` haptic and the trial changes the same way.
     - Action row (under the carousel, side margins `MB.Space.page`): owned and not worn: `MBPrimaryButtonStyle(.regular)` "Wear" (calls today's paths: outfit, hair, face, skin: `local.setAvatar(look)`; backdrop and flair: `season.equipAsking(id, pending:)`; card: `season.unequip(.backdrop)` then `season.equipProfileCardAsking(id, pending:)`); after wearing, the stage's "Trying on" pill leaves and a good toast is not shown (the stage is the confirmation); `LookSync.push(online)` as today. Worn: `MBStatusPill(text: "Wearing", state: .ok)` and a quiet "Take off" for backdrop, card and flair. Locked: `caption` with `how` ("Season Pass tier 12, premium track") and, by `source`: `.store` → `MBSecondaryButtonStyle(.regular)` "See in the Store" (selects the Store tab, `StoreFocus.shared.target = "store-shelf"`); `.pass` → "See the Season Pass" (`store.push(.seasonPass)`); `.boxes` → "See boxes" (Store tab, target `"store-boxes"`); `.other` → no button.
     - "Stop trying" is a quiet button at the stage's bottom-right while trying (today `CustomiseView.swift:183-187`).
     - Empty states: a tab with no items (flairs before any are owned and none sold): `MBEmptyState(drawing: .nothingYet, title: "Flairs come from the rich list and the Season Pass.", action: nil)`.
  4. `AvatarPickers.swift`: grep `AvatarFacePicker`, `AvatarHairPicker`, `AvatarOutfitPicker`, `AvatarPickTile`, `AvatarPick`, `PickRow`. Today `Features/Start/AvatarSetupStep.swift:80-82` (stage 6) uses the three pickers. If it still does, keep them, but make each read a passed-in `[WardrobeItem]` list instead of building `AvatarOwnership()` and `AvatarParts.shown()` in `body`, and restyle `AvatarPickTile` on `mbCard(lift: .flat)` with the worn edge above; if nothing outside this package uses them, delete the three pickers and `AvatarPickTile`, keeping `AvatarPick` only if `AvatarSetupStep` uses it.
  5. `LookTile` (`CustomiseView.swift:338-370`): `Features/Companies/CompanyCustomise.swift:175`, `:193` (stage 7) use it. If they still do, move `LookTile` unchanged into NEW `native/App/Ledger/Features/Cosmetics/LookTile.swift` (add to this package's Create list) and restyle it on `mbCard(lift: .flat)` with `NicheCell`-like states; otherwise delete it.
  6. `AvatarLook.swift`: `AvatarOwnership.how` (`:233-235`) gains a cached dictionary built once per `AvatarOwnership` instance, so lookups are constant time.
  7. `AvatarCatalog.swift`: in `PlayerAvatar` delete the `initials` and `icon` parameters that are never drawn (`:185-198`), updating its call sites (grep `PlayerAvatar(`); delete `AvatarModel.equip` (`:138-141`) if grep shows no caller. `CosmeticsUI.swift`: delete `CosmeticBadgeView`, `AccentRing`, `CountUpPercent` (`:14-59`, unreferenced); keep `CosmeticKeys` only if anything still reads it (DESIGN.md 2.11 has stage 1 delete the one `CosmeticKeys.theme` read); delete the file when empty.
- Beats: one swipe to a new outfit.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | the carousel settles on an item | `select` | none |
  | 0 to 150 | old avatar slides down 8 pt and fades | | |
  | 0 to 400 | new avatar rises 12 pt into place and fades in (`MBMotion.enter`) | | |
  | 0 | the centred card scales to 1.06 | | |
  | tap "Wear" | button press; "Trying on" pill leaves (`toastOut`-like exit on `MBMotion.exit`) | `pressMain` | `tapMain` |

- Reduce Motion: the avatar cross-fades 0.15 s with no slide; the centred card does not scale.
- Do not: let the preview scroll away; draw a full layered avatar in every tile; scan the catalogue in `body`; show a swinging price tag; add blink or breathing (not chosen).
- Bugs to fix in passing: preview scrolls off while choosing (`CustomiseView.swift:85`); catalogue filtered in `body` (`:237-242`) and linear `how` per tile (`:314-329`); `AvatarOwnership` and `AvatarParts.shown()` rebuilt in every picker `body` (`AvatarPickers.swift:78-80`); `AvatarOwnership.how` scan (`AvatarLook.swift:233-235`); legacy `initials`/`icon` (`AvatarCatalog.swift:185-198`); uncalled `AvatarModel.equip` (`:138-141`); dead `CosmeticsUI` views (`CosmeticsUI.swift:14-59`); look swaps in one frame with no transition (`CustomiseView.swift:217-232`).
- Proof: clip `testF97_Wardrobe` (9-J): `-ui-open customise`, swipe the outfit carousel left twice; strips show the stage fixed at the top while the avatar changes outfit on each settle, the "Trying on" pill on a locked one; screenshot `S9-wardrobe` (`-ui-open customise`).
- Size: L

---

### 9-G. The reward kit: thumbnails, preview and claim

- Goal: a reward looks the same everywhere (picture, rarity edge, name), a preview stays plain, and a claim arrives with a lift and its sound instead of looking like a preview.
- Files:
  - Change: `native/App/Ledger/Design/RewardThumb.swift`
  - Delete: none
- Build:
  1. Keep the data and logic types (`Unlockable`, `Wearing`, `RewardPlace`, `RewardReveal`, `RewardUse`, the `GameStore` extension) as DESIGN.md 15.3 says. Rebuild the views.
  2. `RewardPicture`: draws through the image loader (no `ArtLibrary.catalogueImage`/`ArtAsset.uiImage` in `body`, `:252-264`); symbol fallbacks become `MBIconView` (`.gift`, `.coin`, `.star`); gold is the `reward.gold.<tier>` picture as today. It reads `ProfileLocal.shared.avatar` once per appearance into a `@State` look (no store-wide observation for a thumbnail).
  3. `RewardThumb(item:size:opensPreview:dimmed:lock:)`: a rounded square, radius size x 0.22, fill `MB.well`, edge 1 pt `MB.hairStrong`, or 1.5 pt `MBRarity(item.rarity).color` when the item has a rarity (rare and up add its glow at half the DESIGN.md 2.6 opacity); dimmed: `saturation(0)` and opacity 0.5. Inside the Store (`@Environment(\.mbAccent) == PhoneApp.store.mbAccent`) the edge uses `vivid`. Tap (when `opensPreview`): `MBPressStyle`, haptic `tick`, opens the preview.
  4. `RewardChip`: `RewardThumb` + `.mbText(.smallFigure)` text, gap `MB.Space.xs`.
  5. `RewardFacts(item:extra:rarity:)`: rarity `MBPill(text:direction: .flat)` with the rarity `ink` text on its `color`, extra `caption`, name `screenTitle`, kind `caption` `MB.inkSoft`.
  6. `RewardUseBar`: "Use now" `MBPrimaryButtonStyle(.small)`; "In use" `MBStatusPill(text: "In use", state: .ok)`; the company list as `MBChip`s in a horizontal row with a quiet "Cancel"; the kept line `caption` `MB.gain` with a quiet "Show me"; the confirmation note (`finish`, `:677-685`) becomes a good `MBToast` ("Navy blazer is on your character.") through `store.tell("", text, tone: "good")`, and `Haptics.success()` becomes nothing (the toast plays `toast`). `RewardUse.of` is computed in a `@State` on appear and on `onChange(of: item.title)` (today `AvatarOwnership()` is built in `body`, `:477`).
  7. `RewardRevealCard`: content of an `.fit` `mbSheet` (`rewardRevealPopup` keeps its name and binding, built on `mbSheet(item:)`).
     - Preview (`reveal.title.isEmpty`): plain: `RewardStage` 236 x 200 over a `MB.cardGlow` radial, `RewardFacts`, note, `RewardUseBar` (with `lock`). No haptic, no sound, `sheetIn` only.
     - Claim (`!reveal.title.isEmpty`, for example "Gift received", "Bought"): the sheet title is the claim title; the reward stage scales 0.6 to 1.0 with opacity on `MBMotion.reward` 120 ms after the sheet settles, a rarity glow fades in behind it, haptic `rewardRise`, sound `reward` (DESIGN.md 10.4 reward family), once per sheet.
     - Several items: the strip of 48 pt `RewardThumb`s; stepping slides the stage 12 pt in the direction of travel with a cross-fade on `MBMotion.enter` (today `.id(at)` swaps with no animation, `:749`), haptic `select`.
  8. `RewardStage`: frames from `MBRarity.color`; `onPlayer` uses `BackdropFill` and `HalfBodyAvatar` as today; radius `MB.Radius.card`.
- Beats: a claim view.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | sheet rises (`sheetIn`) | `open` at settle | none |
  | 120 | reward scales 0.6 to 1.0 (`MBMotion.reward`); glow fades in 0.25 s | `rewardRise` | `reward` |

- Reduce Motion: the reward fades in with the sheet; feedback kept.
- Do not: make a preview look like a claim (no lift, no sound on previews); fill a thumbnail with a rarity colour; decode in `body`.
- Bugs to fix in passing: claim and preview identical (map E9); step swap with no animation (`RewardThumb.swift:749`); `AvatarOwnership` in `body` (`:477`); catalogue images looked up in `body` (`:252-264`); success haptic plus note capsule (`:677-685`).
- Proof: gallery entries `gallery-s9-preview` and `gallery-s9-claim` (9-J): strips show the preview sheet with no motion of the reward and the claim sheet with the reward growing in; screenshot `S9-claim` of the claim view.
- Size: M

---

### 9-H. Goals and missions: rings that fill, stamps that fold

- Goal: each mission and goal is a card with a ring that fills; claiming stamps it "Paid", lifts its rewards into the gold pill and the pass, and folds it into a tally; Claim all is a quick cascade with no dialog.
- Files:
  - Create: `native/App/Ledger/Features/Goals/GoalsSummary.swift`
  - Change: `native/App/Ledger/Features/Goals/GoalsApp.swift`, `native/App/Ledger/Features/Goals/GoalsFeed.swift`, `native/App/Ledger/Features/Goals/HomeGoalStrip.swift` (renamed by `git mv` to `native/App/Ledger/Features/Goals/HomeGoalCards.swift`), `native/App/Ledger/Core/GameStore+Missions.swift`, `native/App/Ledger/Core/GameStore.swift` (only: move `claimGoal` out, lines 625-640; add one `syncMissions()` call in `applyDay(_:)`)
  - Delete: none
- Build:
  1. Claims return what they paid (no `tell`, no `Haptics`, no `showRewards`):
     - In `GameStore+Missions.swift` NEW `struct RewardClaim: Equatable { let id: String; let title: String; let xp: Int; let cash: Double; let gold: Int; let item: Unlockable? }` (`Unlockable` is not `Equatable`: compare `item?.title`; write `==` by hand).
     - `claimMission(_:) -> RewardClaim?` (today returns `Bool` and raises "Mission done", `:43-48`).
     - Move `claimGoal(_:id:)` from `GameStore.swift:625-640` into this file as `claimGoal(_:id:) -> RewardClaim?`: `item` is `Unlockable.goalReward(reward)` when it is `.reward`, else nil; cash from the engine result. No `showRewards`, no `tell`.
     - `claimAllRewards() -> [RewardClaim]`: missions then goals, each paid as today, returned in order (today one modal for missions and one per goal reward, `:51-63`).
     - `syncMissions()` stays; remove its calls from `GoalsContent.onChange(of: tick)` (`GoalsApp.swift:101`) and `HomeGoalStrip` (`:21-22`), and call it once at the end of `GameStore.applyDay(_:)` (stage 3's function; if it is named differently, the function that swaps in the day's result) and in `GoalsContent.onAppear`. Today the engine is copied to probe missions on every day tick on two screens (`GameStore+Missions.swift:8-15`).
  2. NEW `struct ClaimCascade` (in `GoalsSummary.swift`): `@MainActor static func play(_ claims: [RewardClaim], from frames: [String: CGRect], pill: String)`. For claim i (at most 8 animated; the rest instantly): after `i x 0.08` s, if `gold > 0` call `MBRewardFlight.shared.lift(.gold(gold), from: frames[...], delay: i x 0.08)` (it only lifts and fades; the `pill` pill rolls by itself when the gold arrives); if `item` is not nil send it `to: .storeTab`; XP and cash do not fly (they roll where they are shown: the pass strip's XP, the card's cash line). One `MBHaptics.play(.rewardRise)` and one `MBSound.play(.reward)` for the whole cascade at its start (DESIGN.md 6.11 "one for the whole cascade").
  3. `GoalsSummary.swift` (NEW): `struct GoalsSummary: ScreenSummary` built in `.task(id: store.revision &+ season.pass.xp)`: `badges: [GoalsTab: Int]` (today `missionsReady` three times and `openGoalClaims` per render, `GoalsApp.swift:68`, `:124-133`), `daily`, `weekly`, `season: [MissionCardSummary]`, `ladder: [GoalCardSummary]`, `career: [GoalCardSummary]`, `careerDone: [String]` (titles of finished career goals; today only a count, `:467-469`), `rank: RankSummary`, `level: PlayerLevel.Info`, `streaks: StreakSummary` (mission, login, play counts; `atRisk: Bool` = mission streak > 0 and fewer than 2 daily missions done today), `weekDays: [Double?]` (seven slots: 1 for each day of this game week already played, nil after), `pass: PassStripSummary`. `MissionCardSummary`: id, title (`tidyMoney`), fraction, done, ready, claimed, xp, cashText, gold. `GoalCardSummary`: id, title, detail, progress, done, current, link, claim, reward item, cash text.
  4. `GoalsApp.swift` rewrite:
     - `GoalsApp`: `.mbScreen(title: "Goals", accent: PhoneApp.season.mbAccent, trailing: { MBGoldPill(id: "goals") })`.
     - `GoalsContent`: `GoalsPassStrip` pinned under the header; `MBSegmented(selection: $tab, items: GoalsTab.allCases, style: .tabs)` with an `MBBadge` per tab (from `badges`); the tab pages are stage 3's lazy pages. Focus from Home (`takeGoalsRequest`): scroll to the row (`proxy.scrollTo(id, anchor: .center)` with `MBMotion.enter`, after the page is visible) and play `edgeFlash` in `MB.brassHi` once on that card (today five pulses then a snap off at 2.8 s, `:51-56`, `:110-113`).
     - `GoalsPassStrip`: an `mbCard` (not a gold surface: the pass's own gold is on the Season screen): "Season Pass" `cardTitle` (one name everywhere; today "Battle pass", `:165`), "Season 4" `caption`, trailing `MBStatusPill(text: "2 rewards ready", state: .live)` or "9 days left" `caption`; "Tier 7 of 50" in `.mbText(.cardFigure)` with `.monospacedDigit()` (one word, "Tier", everywhere; today "Level" here and "Tier" in cells, `:172` against `SeasonView.swift:162`, `:187`), XP as `Text` "120 / 180 XP" with `.contentTransition(.numericText(value:))` rolling on `MBMotion.roll`; a mini rail: 6 pt capsule `MB.well` with `MB.hair` edge, travelled part `MB.litBrass` with `MB.glowHot`, and a 12 pt lit-brass marker disc at `tierProgress` that slides on `MBMotion.enter` when XP changes (today no reaction to a claim below); the next reward `RewardThumb` 30 + "Next: Navy blazer at tier 8" `caption`. On a tier crossing: the tier figure rolls, the next-reward thumbnail swaps with a cross-fade and `MBMotion.reward` scale 0.8 to 1.0. The card pushes `.seasonPass` (grow transition from the card).
     - `MissionCard` (NEW, replaces `MissionRowView` and the look of `GoalsCard`): `mbCard`, min height 84. Leading `MBRingGauge(value: fraction, label: "Progress", tone: done ? .gain : nil, size: 44)` with the percentage as its centre text (`smallFigure`) instead of words like "About halfway" (`GoalsFeed.progressWords` is deleted if nothing else reads it). Title `name`; the rewards row of `RewardChip`s (XP, cash, gold) at size 26. Ready: the ring is full in `MB.brassHi`, the card's edge becomes `MB.brassEdge`, the ring breathes (`breathe` on brightness), and a trailing `MBPrimaryButtonStyle(.small)` "Claim". Claimed: not shown as a card (it is in the tally).
     - Claim one (tap "Claim"): `store.claimMission(entry)`, then: the reward chips lift (`ClaimCascade.play([claim], from: chip frames, pill: "goals")`), `MBSeal(text: "Paid")` lands on the card's top-right with `sealLand`, the card folds (`fold`, DESIGN.md 7.2) to a 56 pt line ("Paid · +40 XP · +£500 · +2 gold" in `caption` `MB.gain`), holds 600 ms, then leaves with `cardOut` and the tally card's count rolls up by one.
     - Tally card (NEW, at the end of each mission list): `mbCard` `.strip`-height 64: `MBTermCapsules(total: all missions in the period, done: claimed)` and "3 of 5 done today" `caption` (or "this week", "this season"); tap expands it in place (`fold` reversed) to list the claimed missions as `MBRow`s with a `MBIconView(.check, size: 16, color: MB.gain)`.
     - `GoalRowView` becomes `GoalCard` with the same anatomy as `MissionCard`: ring (or a 44 pt `MB.hair` outline ring for a goal with no progress), title, detail `caption`, reward thumbs and cash; "Claim" when `claim` is set; a goal with a link has `MBPressStyle` and a chevron and opens `store.openLadderLink(link)`. Claim: `store.claimGoal(kind, id:)`, same stamp and fold; an item reward flies to the Store tab and the folded line keeps a quiet "Use now" for 4 s that opens the 9-G claim view for that item (today the outfit popup).
     - Daily tab: mission cards; the tally; Streaks card: three `MBRow`s (leading `MBIconView(.flame)` / `.calendar` / `.play` in a well, tinted `MB.caution` when the streak is active, else `MB.inkFaint`; title; subtitle as today; trailing "6 days" `rowFigure`); when `streaks.atRisk`, the mission streak row's trailing is `MBStatusPill(text: "At risk today", state: .tight)` (today no warning).
     - Weekly tab: above the list, a "This week" `mbCard` with `MBBarSlots(values: weekDays, labels: ["M","T","W","T","F","S","S"], currentIndex: e.state.day)`: each played day fills (the week planner); then the weekly missions and tally.
     - Season tab: the list title "This season's missions" (today "This month's missions", `:441`); the pass text card is deleted (it repeated the pinned strip, map 24); the ending and missed notes become one `MBStatusPill(text: ending, state: .tight)` line under the tab when present.
     - Long-term tab: "Your level" card (`MBRingGauge` 64 with the level, XP line, `HomeNextUnlock(engine:)`, opens the ladder); "First steps" (the tutorial ladder, renamed from "Missions" to stop the clash, map "Names") as `GoalCard`s; "Career": rank card (`MBRingGauge` 64 with the percentage, rank `cardTitle`, next rank line `caption`), open career goals as `GoalCard`s, then a tally card "8 career goals finished" that expands to the list of their titles (today one caption line). All from `GoalsSummary` (today recomputed in `body`, `:456-457`).
     - `GoalRing` (`GoalsFeed.swift:103-129`): delete; every call site uses `MBRingGauge`. The `goldPulse` calls (`GoalsFeed.swift:126`, `HomeGoalStrip.swift:64`) go with it.
  5. `HomeGoalCards.swift` (renamed file): two views for stage 4's Home grid. If stage 4 built Home cells for these two roles under other names, delete those types and point stage 4's grid cell switch at these two (one edit in the Home grid file; name it in the commit).
     - `HomeRewardsCard(count: Int, onClaim: () -> Void)`: `.half` `mbFeatureCard()` as in `board/world-brass.html`: "Rewards ready" `caption` 12/800 in the feature label colour, the count in `.mbText(.heroFigure, color: MB.brassInk)`, the reward-coins picture (`reward.gold.55` through the image loader) at the right, a `MBSecondaryButtonStyle(.regular, onGold: true)` "Claim" with the arrow. Claim: `let claims = store.claimAllRewards()`; `ClaimCascade.play(claims, from: [card frame for each], pill: "home")`; the count rolls down to 0 over 0.6 s (`.easeOut`), then the card leaves the grid with `cardOut` (stage 4 removes it when the count is 0). No modal at all (today one per goal reward, and "Rewards claimed" plays hidden underneath).
     - `HomeGoalCard(next: GoalsFeed.Next)`: `.strip` `mbCard`: `MBRingGauge(value: fraction, label: "Goal", size: 28)`, the label `caption` and the title `name` (one line), chevron; tap opens Goals on the tab and row (`store.openGoals(tab:focus:)`). When the next goal changes after a claim, the strip flips: old content offset y 0 to −12 and fades, new from +12 (`MBMotion.enter`).
     - `GoalsFeed.next` and the mission reads come from the Home summary (stage 4) or from `GoalsSummary` built there; nothing is read in `body` (today every Home redraw reads three periods and runs `GoalsFeed.next`, `HomeGoalStrip.swift:13-17`).
- Beats: one mission claim.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | tap "Claim" | `pressMain` (button) | `tapMain` (button) |
  | 0 | reward chips lift (gold fades in place while the `goals` pill rolls; an item travels to the Store tab) | `rewardRise` | `reward` |
  | 0 | the pass strip's XP rolls and its marker slides | | |
  | 120 | `MBSeal("Paid")` lands (`sealLand` visuals) | `stamp` (the seal is created with `feel: .stamp`, DESIGN.md 16.3.7) | `stamp` |
  | 420 | gold arrives: `goals` pill rolls and bumps | none | none |
  | 300 to 700 | the card folds to its paid line (`fold`) | | |
  | 1300 | the line leaves (`cardOut`); the tally rolls +1 and its next capsule fills | none | none |

  Claim all (Home rewards card or the Goals strip): claim i's lift at `i x 80` ms (8 at most, the rest at once); one `rewardRise` and one `reward` at 0; the home pill rolls once per gold claim; the count rolls to 0 by 600 ms; the card leaves at 900 ms.
- Reduce Motion: no lift or travel (fade in place), the seal fades in (haptic and sound kept), the card cross-fades to its line, the tally count cross-fades.
- Do not: show a "Mission done" or "Reward claimed" dialog; show progress as words; fly coins or gold anywhere (only an item thumbnail travels, to the Store tab); call `syncMissions` on every tick in two places; keep `goldPulse`.
- Bugs to fix in passing: `goldPulse` empty modifier on rings and the claimed check (`MotionFinance.swift:27-30`, callers `GoalsFeed.swift:126`, `HomeGoalStrip.swift:64`); badges computed per render (`GoalsApp.swift:68`, `:124-133`); probe copy per tick (`GameStore+Missions.swift:8-15`); "Mission done" modal (`GameStore+Missions.swift:46`); one modal per goal in Claim all (`:51-63`); claimed state hidden under modals (`HomeGoalStrip.swift:25-32`); naming "Battle pass"/"Season Pass", "Level"/"Tier" (`GoalsApp.swift:165`, `:172`; `SeasonView.swift:162`, `:187`); "This month's missions" (`GoalsApp.swift:441`); career goals recomputed in `body` (`:456-457`); five-pulse focus outline (`:55`).
- Proof: clip `testF99_MissionClaim` (9-J): `-ui-open app:season` with a ready daily mission (showcase); tap `claim-mission-<id>`; strips show the chips lifting, the "Paid" seal, the fold and the tally filling, with no dialog in any frame. Clip `testF90_HomeClaimAll`: Home with the rewards card, tap Claim; strips show the count rolling to 0 and the card leaving, no dialog.
- Size: L

---

### 9-I. The Season Pass: a gold track you travel

- Goal: the pass is a horizontal gold rail of 50 tiers with the player's marker on it; XP rolls and moves the marker; claiming lifts each reward off the track into the gold pill or the Store tab.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBSeasonTrack.swift`, `native/App/Ledger/Features/Season/SeasonSummary.swift`
  - Change: `native/App/Ledger/Features/Season/SeasonView.swift`, `native/App/Ledger/Features/Season/SeasonModel.swift`
  - Delete: none
- Build:
  1. `SeasonSummary.swift` (NEW): `struct SeasonSummary: ScreenSummary` built in `.task(id: model.pass.xp &+ model.pass.claimed.count &+ (premium ? 1 : 0))`: `season: Int`, `daysLeft: Int`, `tier: Int`, `xpIntoTier: Int`, `xpPerTier: Int` (`SeasonPass.xpPerTier`, 180), `tierCount: Int` (`SeasonPass.tierCount`, 50), `markerPosition: Double` (`tier + tierProgress`, or 50 when complete), `premium: Bool`, `ready: Int` (`claimableCount`), `ending: String?`, `missed: String?`, `nodes: [TierNode]` with NEW `struct TierNode: Equatable, Identifiable { id: Int (tier); free: NodeReward?; premium: NodeReward? }` and `struct NodeReward: Equatable { title: String; item: Unlockable (compare by title); state: NodeState }`, `enum NodeState { case claimed, ready, reached, locked, premiumLocked }`; `collection: [SeasonReward]` (today filtered in `body`, `SeasonView.swift:208`).
  2. `MBSeasonTrack.swift` (NEW, DESIGN.md 6.11 with two lanes; DESIGN.md 16.4.20): `struct MBSeasonTrack: View` with `summary: SeasonSummary`, `onClaim: (_ tier: Int, _ track: SeasonPass.Track, _ from: CGRect) -> Void`, `onPreview: (Unlockable, String?) -> Void`.
     - A horizontal `ScrollView` with a `LazyHStack(spacing: 0)` of tier columns, each 96 pt wide, height 260. Each column, top to bottom: the premium node (44 pt well in the `MBCrestWell` recipe with the reward thumbnail inset 13%, `micro` "Premium" under it only on the first column), 16 pt gap, the rail segment, the tier number (`micro` `MB.inkFaint`, `MB.brassHi` when reached), 16 pt gap, the free node.
     - Rail: a 6 pt capsule `MB.well` with `MB.hair` edge running through all columns (drawn per column as a segment, joined); the travelled part `MB.litBrass` with `MB.glowHot` up to `markerPosition x 96 + 48`; the marker: a 20 pt lit-brass disc (`MBRoundButton` `.lit` recipe without its button) on the rail at that x.
     - Node states: claimed: thumbnail at full colour with a 16 pt `MB.gain` disc holding `MBIconView(.check, size: 10, color: MB.gainInk)` at its top-right; ready: rim pulses `MB.brassHi` (`liveDot` loop) and an `MBChip(title: "Claim", isSelected: true)` under the node; reached (not claimable, no reward due): plain; locked (tier not reached): `saturation(0)` opacity 0.5; premium locked: the same plus `MBIconView(.lock, size: 12)`. Node tap: preview through `onPreview` (9-G preview, with `lock` text as today's `lockNote`, `SeasonView.swift:185-189`); "Claim" chip tap: `onClaim` with the node's global frame.
     - Accessibility: each node "Tier 12, premium, 500 gold, ready to claim. Button."; the rail one element "Tier 11 of 50, 120 of 180 XP".
     - Reduce Motion: marker jumps with a 0.15 s fade; claims fade in place.
  3. `SeasonView.swift` rewrite (the type keeps its name; `NavRoute.seasonPass` destination drops its `.appScreen(...)` wrapper in `CompanyRouteDestinations.swift:45`, `StoreShowcase.swift:45`, `StoreFeatured.swift:186`, `GoalsApp.swift:161`: those lines are owned by 9-A, 9-C, 9-H; each of those packages removes the wrapper in its own file, and `SeasonView` applies its own `mbScreen`):
     - `.mbScreen(title: "Season Pass", subtitle: "Season 4 · 9 days left", accent: PhoneApp.season.mbAccent, trailing: { MBGoldPill(id: "season") })`.
     - Header card (`mbCard`): "Tier 11" `.mbText(.bigFigure)`, "of 50" `caption`; XP "120 / 180 XP" rolling (`numericText`, `MBMotion.roll`); the ending or missed note as `MBStatusPill(text:, state: .tight)`; trailing `MBSecondaryButtonStyle(.small)` "Claim all (3)" when `ready > 0`.
     - `MBSegmented(selection: $tab, items: ["Track", "Collection"], style: .tabs)` (replaces the hand-built capsule bar, `SeasonView.swift:81-102`).
     - Track tab: `MBSeasonTrack`. On appear, scroll so the first ready tier, else the current tier, is centred (`proxy.scrollTo(tier, anchor: .center)` inside the `.task` after the summary is built; no `asyncAfter`, today `:37-43`).
     - Collection tab: `mbCard` with `MBRow`s (`RewardThumb` 36, title, kind line, trailing "Use" `MBChip` or `MBStatusPill("In use", .ok)`); empty: `MBEmptyState(drawing: .nothingYet, title: "Rewards you claim from the pass stand here.", action: nil)`.
     - Premium closed: a pinned bottom bar inside `safeAreaInset(edge: .bottom)`: `MBPrimaryButtonStyle(.large)` "Unlock the premium track" over a `MB.ground` gradient fade (no `.ultraThinMaterial`, today `:123`); tap selects the Store tab with `StoreFocus.shared.target = "store-offer"` (9-C gives the offer card that id).
     - Claim one: `model.claim(track, tier:, isPlus:)`; on `.claimed(r)`: `r.kind == .gold ? MBRewardFlight.shared.lift(Unlockable(r), from: nodeFrame) : MBRewardFlight.shared.send(Unlockable(r), from: nodeFrame, to: .storeTab)`; haptic `rewardRise`, sound `reward`; the node's state cross-fades to claimed when the flight lands. No `showRewards` popup (today `:203-206`). An item that can be worn gets a good toast with a link: "Navy blazer is in your wardrobe." with `link: .customise` (through `MBEventCenter.post`, level `.toast`, no extra haptic; DESIGN.md 10.4 row "Season tier ... claimed" says no toast for the claim itself, so this toast is only for wearables and carries `feel: nil`, `sound: nil`).
     - Claim all: `model.claimAll(isPlus:)`; the claimed nodes lift in tier order 80 ms apart (8 at most animated, the rest switch to claimed at once); one `rewardRise` and one `reward`; the track scrolls to keep the first claimed node visible.
     - Offline claim: `SeasonModel.claim` returns `.noReward` and sets `StoreSession.shared.problem` (`SeasonModel.swift:63`); the view now answers: haptic `refuse`, sound `refuse`, a warn toast "Claims need a connection. Try again when you are online." (today nothing).
  4. `SeasonModel.swift`: no logic change; mark the class for observation the way stage 3 did for `SeasonModel` (if still `ObservableObject`, leave it: the summary reads it in `.task`).
- Beats: claiming one gold tier.

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | tap "Claim" under the node | `tick` (chip) | `tap` (chip) |
  | 0 | the reward lifts off the node (`MBMotion.reward`, offset −24, scale 1.15) | `rewardRise` | `reward` |
  | 350 to 770 | an item travels to the Store tab (`MBMotion.zoom`); gold fades in place while the `season` pill rolls | | |
  | 770 | pill rolls up with `+500` and bumps; node turns claimed (check badge `MBMotion.reward` scale 0.6 to 1) | none | none |

  XP gain while on screen (a claim of XP or a mission claimed elsewhere): XP rolls (`MBMotion.roll`), the marker slides on `MBMotion.enter`, a crossed tier's node rim lights (`liveDot` starts) and its "Claim" chip arrives with `cardIn`.
- Reduce Motion: fade in place; marker jumps with a fade.
- Do not: build a 50-row table; build 100 thumbnails eagerly; use `.ultraThinMaterial`; say "Level" for a tier; show a Done or reward dialog after a claim.
- Bugs to fix in passing: eager `VStack` of 50 rows and 100 thumbnails (`SeasonView.swift:134`); collection filtered in `body` (`:208`); silent offline claim (`SeasonModel.swift:63`, `SeasonView.swift:191-195`); material bar (`:123`); "Level"/"Tier" mix (`:162`, `:187`); hand-built tab bar (`:81-102`); scroll by `asyncAfter` (`:42`).
- Proof: clip `testF95_SeasonClaimAll` (9-J): `-ui-open seasonPass` in a showcase with ready tiers; tap "Claim all"; strips show nodes lifting in order, item flights reaching the Store tab, the pill rolling, no dialog; screenshot `S9-season` (`-ui-open seasonPass`): rail, marker, two lanes, ready chips.
- Size: L

---

### 9-K. Card skins and screen backgrounds: equip, preview and show

- Goal: in Profile, Wardrobe the player can put any owned bank card skin on the card and any owned background behind every screen, sees a locked one with the exact condition that unlocks it, and the equipped skin shows on Home, on the founder card and on the profile card.
- Files:
  - Create: `native/App/Ledger/Features/Profile/SkinEquipSummary.swift`, `native/App/Ledger/Features/Profile/SkinEquipView.swift`, `native/App/LedgerTests/SkinEquipSummaryTests.swift`
  - Change: `native/App/Ledger/Features/Profile/CustomiseView.swift` (9-F's file: two more tabs), `native/App/Ledger/Features/Root/RootView.swift` (one line: `\.mbScreenBackground`), `native/App/Ledger/Features/Home/HomeCards.swift` (4-H's file: the skin on `NetWorthBankCard`), `native/App/Ledger/Features/Home/HomeSummary.swift` (4-H's file: `cardSkinID`), `native/App/Ledger/Design/Components/MBFounderCard.swift` (the `skin` parameter), `native/App/Ledger/Features/Profile/ProfileView.swift` (passes the skin), `native/App/Ledger/Features/Gallery/GalleryCatalog.swift` (append only)
  - Delete: none (nothing is replaced: the equip state is the existing `season.pass.equipped`)
- Build:
  1. `SkinEquipSummary.swift`: `struct SkinEquipSummary: Equatable, Sendable` with `cards: [SkinTile]`, `backgrounds: [SkinTile]`, `equippedCard: String`, `equippedBackground: String`; `struct SkinTile: Equatable, Sendable, Identifiable { id; title; rarity: MBRarity; owned: Bool; equipped: Bool; unlockLine: String; art: MBArtKey? }` built by `static func make(_ e: GameEngine, level: Int, ownsPass: Bool) -> SkinEquipSummary` from `MBSkinCatalog` (1-T) and `e.state.season.pass.owned` / `equipped` (owned items first, then locked in order of rarity; the unlock line from `MBSkinCatalog.unlockLine`). Free items (`card.gold`, `screen.default`) are always owned.
  2. `SkinEquipView.swift`: the two Wardrobe tabs "Cards" and "Backgrounds" (added to `CustomiseView`'s existing tab list through `MBSegmented`, with the same swipe between tabs as the other tabs). Top of the page, pinned like the avatar stage: the live preview: on "Cards" an `MBBankCard` (300 by 189) wearing the tile under the finger or the equipped one, with the player's real net worth; on "Backgrounds" a 300 by 189 `MBGround` sample card with the picture and the glow over it. Below: a `LazyVGrid` of two columns (`MB.Space.gutter`) of tiles: each an `mbCard(lift: .flat)` with the skin's picture at the card ratio (a card tile) or 16:10 (a background tile), the title `name`, a rarity `MBStatusPill` in `MBRarity.color`, and for a locked tile `MBIconView(.lock)` over a 50% darkening and the unlock line in `caption` (for example "Reach level 20", "Battle Pass season 1, tier 5 (premium)", "15 gold in the Store", "Drops from the Alpine event chest"); an unowned tile is previewable: tapping it shows it in the pinned preview with the label "Preview" and the unlock line; an owned tile shows it with "Equip" (`MBPrimaryButtonStyle(.regular)`, identifier `skin-equip`) or, when equipped, the `MBSeal` "Equipped" (no button). Locked tiles that the Store sells carry `MBSecondaryButtonStyle(.small)` "Buy · 35 gold" (identifier `skin-buy-<id>`) that runs the Store purchase of 9-D (`StoreSession.buy`, with the gold confirm `mbConfirm` of 9-D) and equips nothing until the player taps Equip. Equip runs `store.act { $0.state.season.pass.equip(id, replacing: true) }`, then the preview and the tile settle; haptic `select`, sound `tap`, and the equipped card or ground changes everywhere at once (below).
  3. Show the equipped skin everywhere:
     - `RootView.swift`: `.environment(\.mbScreenBackground, MBSkinCatalog.background(store.equippedScreenBackground))` once at the root (NEW `var equippedScreenBackground: String?` on `GameStore`, read from `season.pass.equipped["screenBackground"]` in `GameStore`'s existing season accessor; no stored property). `MBGround` (1-T) reads it.
     - Home: `HomeSummary.cardSkinID: String?` (set in `make` from the equipped card) and `NetWorthBankCard` passes `skin: MBSkinCatalog.skin(summary.cardSkinID)` to `MBBankCard`; the Group tab's card and the Bank's card use the same skin (their summaries carry the same field).
     - `MBFounderCard` gets `skin: MBBankCardSkin = .standard` and draws its surface with `mbBankSurface` + the skin; `ProfileView` and `OwnPlayerCard` pass the equipped skin.
     - The friends' profile card (`PlayerProfileView`) shows the friend's skin and background only when the server gives the friend's equipped ids (`Needed from stage 11`, see the end of this file); until then it shows `.standard`.
  4. `SkinEquipSummaryTests.swift`: `testFreeItemsAlwaysOwned`, `testLockedLineForLevel` (level 12 player: `card.silver` locked with "Reach level 20"), `testEquipChangesEquippedOnly` (equip `card.navy` after owning it: `equippedCard == "card.navy"`, the background untouched), `testOrderOwnedFirst`.
  5. `GalleryCatalog.swift`: append `gallery-skins-cards` and `gallery-skins-backgrounds` (the two tabs with a showcase save that owns half of each list).
- Beats:

  | ms | what happens | haptic | sound |
  |---|---|---|---|
  | tap a tile | the preview card cross-fades to the tile (0.15 s); a locked tile shows its unlock line | `tick` | none |
  | Equip released | the tile gets the "Equipped" seal (`sealLand`); the pinned preview card gives one `edgeFlash` in `MB.brass` | `select`, `sealThud` | `tap`, `stamp` |
  | back to Home | the bank card wears the skin; no extra animation | none | none |

- Reduce Motion: the preview cross-fades; the seal fades in; no `sealLand` scale.
- Do not: let a locked item be equipped; read the engine in a tile's `body`; draw the background picture without the ground glow over it; add a new engine rule for skins.
- Bugs to fix in passing: none.
- Proof: `SkinEquipSummaryTests` green; clip `testF9K_EquipSkin` [8] with `-ui-open customise -showcase-rich`: tap the "Cards" tab, tap `card.navy`, tap `skin-equip`, then `-ui-open home`: the strip shows the preview change, the seal, and the Home card in navy. Shots `S9-skin-cards`, `S9-skin-backgrounds`, `S9-skin-locked` (a locked tile with its unlock line).
- Size: M

---

### 9-L. Card skin and background sources: Store shelf, chests, Battle Pass and levels

- Goal: every source in the catalogue actually gives its items: the Store sells the 15 and 35 gold ones, normal chests and the themed event chests drop skins and backgrounds with their reveal, the Battle Pass tiers carry them, and levels unlock theirs.
- Files:
  - Create: `native/App/Ledger/Features/Store/SkinShelf.swift`, `native/App/LedgerTests/SkinSourcesTests.swift`
  - Change: `native/App/Ledger/Features/Store/StoreShelfView.swift` (9-C's file: the shelf entry), `native/App/Ledger/Features/Store/LootReveal.swift` (9-B's file: the skin face), `native/App/Ledger/Features/Season/SeasonView.swift` and `native/App/Ledger/Features/Season/SeasonModel.swift` (9-I's files: tier previews), `native/Engine/Sources/Simulation/Resources/Content/season/season_1.json`, `season_2.json`, `season_3.json` (the six season rows of 1-T), `native/App/Ledger/Features/Gallery/GalleryCatalog.swift` (append only)
  - Delete: none
- Build:
  1. Store shelf: `SkinShelf.swift`: `struct SkinShelfSection: View` shows, in the Store's existing shelf style (9-C's `StoreCard`, `StorePricePill`), one row "Card skins" and one "Backgrounds" with the items whose source is `.store` (the 15 and 35 gold ones of 1-T: `card.forest`, `card.burgundy`, `card.copper`, `screen.fog`, `screen.citynight`), each tile showing the skin on a small `MBBankCard` (or the background picture), the rarity edge of `MBRarity`, and the price pill; owned items show "Owned"; tapping opens the preview of 9-K's `SkinEquipView` for that tile with the buy button. The purchase is 9-D's `StoreSession.buy(.cosmetic(id), price:)` with `mbConfirm` and the gold receipt; success adds the id to `season.pass.owned` through the existing cosmetic grant path (`StoreVault`/`StoreLocal`, the same path the Store's outfits use) and the pill rolls the gold down.
  2. Chests: normal chests (the season, cabinet and grand boxes) already draw cosmetics of a rarity from "every `Boxes` and `Store` item"; the 1-T rows with `source: box` or `chest` are in that pool by their rarity and need no engine change. Themed event chests (`box.event.<theme>`, 12 themes) drop the rows with `source: event` and that `theme` (alpine and heist today) in addition to the theme's flair and backdrops; the themed chest's Store card (9-C's `StoreEvents`) lists "Alpine frost card, Aurora peaks background" in its odds sheet (`BoxInfo`). `LootReveal`: a revealed `bankCard` shows the real `MBBankCard` (300 by 189, the player's net worth) wearing the skin on the card face of the reveal, and a revealed `screenBackground` shows the picture with the ground glow; the reveal's rarity edge, haptic and sound are 9-B's table for that rarity; a duplicate turns into gold as for other cosmetics. After the reveal "Equip it" (`MBSecondaryButtonStyle(.regular)`) equips through 9-K's action.
  3. Battle Pass: `SeasonView` tiers whose reward is a `bankCard` or `screenBackground` show the real preview on the tier node (a 40 pt badge version of the picture) and open 9-K's preview on a tap when owned or the unlock line when not; `SeasonModel.claim` grants the id (`season.pass.owned`) as for other kinds and the claim cascade of 9-A flies a skin reward into the Profile pill (id `profile`). The six season rows (`card.gilt` season 1 tier 30 premium, `card.aurora` season 2 tier 12 free, `screen.dawn` season 1 tier 5 premium, `screen.sand` season 1 tier 23 free, `screen.harbour` season 1 tier 21 premium, `screen.yachtsunset` season 3 tier 50 premium) are added to those season files at those tiers.
  4. Levels: the rows with `source: level` (`card.charcoal` 5, `card.navy` 10, `card.silver` 20, `screen.brickloft` 8, `screen.tradingfloor` 40) are granted by the engine's existing level-reward path (`level` sources of outfits, which `gold_cosmetics.json` already uses) and shown by the existing level-up moment of stage 5 as a card ("New card skin: Navy") with the link "Equip" to 9-K.
  5. `SkinSourcesTests.swift`: `testEveryStoreSkinHasAPrice` (the five store rows have 15 or 35 gold), `testSeasonRowsAtTheirTiers`, `testThemedChestPoolsHaveSkins` (alpine and heist pools contain a `bankCard`/`screenBackground` row), `testDuplicateBecomesGold`.
  6. `GalleryCatalog.swift`: append `gallery-skins-shelf`, `gallery-skins-reveal-card` (a themed chest reveal with `card.alpine`) and `gallery-skins-reveal-bg` (`screen.aurorapeaks`).
- Beats: the Store purchase, the box reveal and the claim cascade use the beats of 9-D, 9-B and 9-I; the only beat this package adds: after a reveal of a skin, "Equip it" released: the card face gives one `edgeFlash` in `MB.brass` and the preview card of the Wardrobe is the same card (no animation of its own); haptic `select`, sound `tap`.
- Reduce Motion: as the packages named above.
- Do not: add a painting; sell legendary skins for gold (legendary is chest and Battle Pass only, as for other cosmetics); grant a skin from the client without the existing grant path.
- Bugs to fix in passing: none.
- Proof: `SkinSourcesTests` green; `cd native/Engine && swift test --filter SeasonCatalogTests` still passes with the six new rows; clip `testF9L_SkinChest` [10] with `-ui-open gallery:skins` then `gallery-skins-reveal-card`: the strip shows the chest, the reveal with the real bank card in the skin and the Equip button. Shots `S9-skin-shelf`, `S9-skin-reveal`, `S9-skin-season-tier`.
- Size: M

---

### 9-J. Proof: routes, gallery entries, clips

- Goal: every moment of this stage can be played on demand in the hidden gallery and is filmed on CI.
- Files:
  - Change: `native/App/Ledger/Core/TestHookRunner.swift`, `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`, `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`, `native/App/LedgerUITests/ScreenShotsMore.swift` (stage 0's file for extra shots)
  - Create: `native/design/polish/proof/stage-9/runs.txt`
- Build:
  1. `TestHookRunner.open` grammar additions: `box:<BoxKind raw value>` → `store.selectTab(.custom)`, `store.push(.box(kind))`; `trophies` → `store.push(.trophies)`.
  2. `TestHookRunner.TestEvent` additions (each with `changesGame` true): `boxOne = "box.one"` (selects the Store tab, pushes `.box(.cabinet)`, then sets the counter's stage request to `.open(.cabinet, count: 1)`; expose a NEW `BoxView.testOpen: BoxStageRequest?` static that the counter reads in `.task`), `boxTen = "box.ten"` (the same with `count: 10`), `seasonReady = "season.ready"` (adds `SeasonPass.xpPerTier x 3` XP through the existing debug path of `SeasonModel` if it has one; if not, skip this case), `missionReady = "mission.ready"` (marks the first daily mission done through the engine's existing debug hook if it has one; if not, skip this case).
  3. `GalleryCatalog`: NEW section `id: "s9"`, title "Rewards and store", entries: `gallery-s9-pill` (StoreSession grant 120 gold via the existing showcase grant path, then after 1.5 s spend 120 through `session.buy(.service("Test", 120), ...)`), `gallery-s9-confirm` (sets a `PendingAction` with `goldPrice: 480` on the gallery screen's own `mbConfirm`), `gallery-s9-short` (opens `ShortOfGoldCard(needed: StoreSession.shared.available + 40)`), `gallery-s9-receipt` (shows `MBReceipt` from a sample `PurchaseReceipt`: "Pouch", "1,200 gold", "$4.99", reference "TEST-0001"), `gallery-s9-preview` (`store.showReward(.gold(55))`), `gallery-s9-claim` (`store.showRewards("Gift received", [.gold(55)])`), `gallery-s9-collection` (pushes `.cabinet`), `gallery-s9-box-one`, `gallery-s9-box-ten` (fire `boxOne`, `boxTen`). Every entry that changes the game sets `changesGame: true`.
  4. `FilmTests.swift` clip methods (window seconds in brackets; launched with `-ui-slow 1`, because the hold and the burst run on wall-clock time; a hold is `element.press(forDuration:)`):
     - `testF90_HomeClaimAll` [5]: `launch(["-ui-event", "mission.ready"])`, tap the Home rewards card's Claim (`home-claim`).
     - `testF91_BoxFull` [9]: `url("open?route=box:cabinet")`, `hold(1.5)`, tap `box-open`, `hold(0.6)`, press `box-hold` for 1.6 s.
     - `testF92_BoxRepeat` [6]: as F91, then after the details show (`hold(5)`), press `box-hold` for 0.7 s; the window covers the second opening.
     - `testF93_BoxTen` [10]: `url("open?route=box:cabinet")`, tap `box-open-ten`, `hold(0.6)`, press `box-hold` for 1.6 s.
     - `testF94_BoxReduced` [5]: launch with `-ui-reduce-motion YES`, then as F91.
     - `testF95_SeasonClaimAll` [4]: `launch(["-ui-event", "season.ready"])`, `url("open?route=seasonPass")`, tap `season-claim-all`.
     - `testF96_ProfileOpen` [3]: tap `home-profile` (the header avatar).
     - `testF97_Wardrobe` [5]: `url("open?route=customise")`, swipe left on `wardrobe-carousel` twice with `hold(1.2)` between.
     - `testF98_StoreOpen` [4]: tap `tab-Store`, `hold(1.5)`, tap `store-box-cabinet`.
     - `testF99_MissionClaim` [4]: `launch(["-ui-event", "mission.ready"])`, `url("open?route=app:season")`, tap the first `claim-mission-` button.
     Identifiers needed (each package sets its own): `box-open`, `box-open-ten` (9-B counter buttons), `box-hold` (the stage's hold button, 9-B), `season-claim-all` (9-I), `wardrobe-carousel` (9-F), `store-box-<kind>` (9-C, kept from today), `home-claim` (9-H), `claim-mission-<id>` (9-H, kept), `home-profile` (stage 4's header avatar).
  5. `film-list.txt`: append one line per clip: `testF90_HomeClaimAll 5 1`, `testF91_BoxFull 9 1`, `testF92_BoxRepeat 6 1`, `testF93_BoxTen 10 1`, `testF94_BoxReduced 5 1`, `testF95_SeasonClaimAll 4 1`, `testF96_ProfileOpen 3 1`, `testF97_Wardrobe 5 1`, `testF98_StoreOpen 4 1`, `testF99_MissionClaim 4 1`.
  6. `ScreenShotsMore.swift`: shots `S9-store-top`, `S9-store-shelf`, `S9-store-odds`, `S9-box-counter`, `S9-confirm-gold`, `S9-short-of-gold`, `S9-receipt`, `S9-redeem`, `S9-profile`, `S9-cabinet`, `S9-trophies`, `S9-collection-claim`, `S9-wardrobe`, `S9-claim`, `S9-season`, each via the route or gallery entry named in its package's Proof.
  7. `runs.txt`: one line per CI run used (run id, job, date, result).
- Beats: none of its own.
- Reduce Motion: `testF94_BoxReduced` is the check.
- Do not: run more than one `which=proof` and one `which=screens` batch for the stage unless one fails (Mac minutes are billed tenfold); film at `-ui-slow 4` (the hold timing is wall-clock).
- Bugs to fix in passing: none.
- Proof: `native/tools/filmstrip.sh <run> native/design/polish/proof/stage-9` produces strips for F90 to F99; each package's Proof line is checked against them and the shots; the owner's TestFlight checklist for the stage lists: hold to open (haptic climbs, lid thud), rarity only at the face, repeat under two seconds, ten-box fan with the best last, pill roll on every gold change, claim cascade on Home, wardrobe swipe, cabinet niches, season claim. Every sound cue used here (`boxBuild`, `boxBurst`, `reward`, `till`, `stamp`, `figureLand`, `momentRise`, `toast`, `refuse`) is marked in the gallery's Sounds page by the owner.
- Size: M

## Order and parallel work (which packages can run at the same time, which files collide)

1. 9-A alone first. Everything else uses `MBGoldPill`, `MBRewardFlight`, `MBHoldPhase` or the new routes.
2. 9-B's first commit (moves and cuts in `BoxView.swift`, `StoreEvents.swift`, `ItemArt.swift`, `CabinetView.swift`, `AnimatedArt.swift`) lands next, alone, so the files it touches are handed over clean.
3. Then in parallel, each on its own files:
   - 9-B (rest): `BoxView.swift`, `BoxStage.swift`, `BoxFan.swift`, `BoxHaul.swift`, `LootReveal.swift`, `AnimatedArt.swift`.
   - 9-C: `StoreApp.swift`, `StoreLook.swift`, `StoreFx.swift`, `StoreParts.swift`, `StoreShowcase.swift`, `StoreFeatured.swift`, `StoreEvents.swift`, `StoreShelfView.swift`, `BoxInfo.swift`, `StoreSummary.swift`. It codes against 9-B's `BoxStageRequest` and `.boxStage(_:)` exactly as declared in 9-B step 3, and against 9-D's `StoreAppStoreButton(style:)` (until 9-D lands, keep the old button at the two call sites and switch in the integration commit).
   - 9-D: `StorePurchase.swift`, `PurchaseUI.swift`, `PurchaseManager.swift`, `GameStore+MoneyPacks.swift`, `StoreRedeem.swift`, `ProPlans.swift`, `AdGoldBubble.swift`, `ShortOfGold.swift`, `MBConfirm.swift`. It uses 9-C's `StoreSectionHeader`, `StoreCard`, `StorePricePill`, `PackTile`, `StoreFocus`: start 9-D's `ProPlans.swift` and `ShortOfGold.swift` steps after 9-C has committed `StoreLook.swift` and `StoreApp.swift`; its other steps do not wait.
   - 9-E1: Profile files, `MBFounderCard.swift`, `PlayerProfileView.swift:100`. Its last commit (delete `Design/PlayerCard.swift`, `Design/ProfileBadges.swift`) waits for 9-F.
   - 9-E2: `CabinetView.swift`, `CollectionCards.swift`, `PieceGrid.swift`, `TrophyShowcase.swift`, `NicheCell.swift`, `CabinetSeen.swift`, `CabinetSummary.swift`.
   - 9-F: `CustomiseView.swift`, `AvatarPickers.swift`, `AvatarLook.swift`, `AvatarCatalog.swift`, `CosmeticsUI.swift`, `WardrobeSummary.swift`, `WardrobeStage.swift`, possibly `LookTile.swift`.
   - 9-G: `RewardThumb.swift` only.
   - 9-H: `GoalsApp.swift`, `GoalsFeed.swift`, `HomeGoalCards.swift`, `GameStore+Missions.swift`, `GameStore.swift` (two edits), `GoalsSummary.swift`, and one line in stage 4's Home grid cell switch.
   - 9-I: `SeasonView.swift`, `SeasonModel.swift`, `MBSeasonTrack.swift`, `SeasonSummary.swift`.
4. Shared-file rules: `SeasonView().appScreen(...)` wrappers are removed by the package that owns each file (9-A `CompanyRouteDestinations.swift`, 9-C `StoreShowcase.swift` and `StoreFeatured.swift`, 9-H `GoalsApp.swift`); `MBRewardFlight` pill ids: add `profile` to 9-A's list in 9-A itself. No two packages edit the same file at the same time; the only cross-package edits are the integration switches named above, done by the lead.
5. 9-K after 9-F (it adds two tabs to `CustomiseView.swift`) and after stage 1's 1-T, stage 4's 4-H and stage 6's `MBFounderCard`; 9-L after 9-B, 9-C, 9-D, 9-I and 9-K (it edits their files for the skin sources).
6. 9-J last, after all others are merged on the work branch; one `which=proof` run and one `which=screens` run for the whole stage.

## Needed from stage 11

Stated only in stage 11's terms, no change to stage 11's file from here: the player's equipped card skin and screen background (`equipped["bankCard"]`, `equipped["screenBackground"]`, ids from `MBSkinCatalog`) are saved per player on the server and returned with the player's public profile, so a friend's profile card (`PlayerProfileView`) and the friends list can show them; and the away feed of 4-Q (`AwaySource`) returns what happened to the player online since a given time. Until stage 11 provides them, 9-K shows `.standard` on other players' cards and 4-Q shows only what the save holds.

## Surface coverage

| surface | file | package id |
|---|---|---|
| ProfileView | Features/Profile/ProfileView.swift:8 | 9-E1 |
| PlayerCard | Design/PlayerCard.swift:74 | 9-E1 (replaced by `MBFounderCard`) |
| CustomiseView | Features/Profile/CustomiseView.swift:7 | 9-F |
| AvatarFacePicker / AvatarHairPicker / AvatarOutfitPicker | Features/Cosmetics/AvatarPickers.swift:71 | 9-F |
| HalfBodyAvatar / AvatarHead / PlayerAvatar | Features/Cosmetics/AvatarView.swift:61 | 9-F (legacy params, `AvatarCatalog.swift`); flattening is stage 3 (3-F); avatar life deliberately not done |
| UsernameChange + RenameCard | Features/Profile/UsernameChange.swift:4 | 9-E1 |
| TrophyShowcase | Features/Profile/TrophyShowcase.swift:18 | 9-E2 |
| HomeProfileButton / HomeGoldChip / HomeRoundButton | Features/Profile/HomeProfileControls.swift:5 | 9-A (`HomeGoldChip` becomes `MBGoldPill`); `HomeProfileButton` and `HomeRoundButton`: stage 4 (`MBHeader(home:)`) |
| ProfileBadgeMark / SupporterMark | Design/ProfileBadges.swift:30 | 9-E1 (`ProfileBadgeMark`), 9-C (`SupporterMark` in `StoreLook.swift`) |
| StoreApp | Features/Store/StoreApp.swift:5 | 9-C |
| StoreTile / StoreHero / StoreBand | Features/Store/StoreLook.swift:204 | 9-C |
| StoreOffersSection / StoreSeasonCard | Features/Store/StoreFeatured.swift:157 | 9-C |
| StoreBundlesSection | Features/Store/StoreFeatured.swift:213 | 9-C |
| EventBoxesSection / EventBoxTile | Features/Store/StoreEvents.swift:5 | 9-C |
| BoxTile / StockBoxTile | Features/Store/StoreShowcase.swift:55 | 9-C |
| ProPlansView packs / PackTile | Features/Store/ProPlans.swift:239 | 9-D (with 9-C's `PackTile`) |
| ProPlansView offers + plan sheet | Features/Store/ProPlans.swift:33 | 9-D (membership card itself: stage 6) |
| StoreMoneySection / MoneyPackTile / FreeMoneyTile | Features/Store/StoreFeatured.swift:321 | 9-C (tiles), 9-D (money pack toast) |
| More rows: StoreShelfSection / RedeemGiftRow / StoreFreeGoldSection | Features/Store/StoreFeatured.swift:258 | 9-C (shelf, More card, free gold), 9-D (`RedeemGiftRow` deleted) |
| RedeemCodeCard | Features/Store/StoreRedeem.swift:6 | 9-D |
| StoreShelfView | Features/Store/StoreShelfView.swift:5 | 9-C |
| StoreGoldChip | Features/Store/StoreShowcase.swift:4 | 9-A (`MBGoldPill`), 9-C (deletion) |
| AdGoldBubble | Features/Store/AdGoldBubble.swift:6 | 9-D |
| Gold purchase confirm (StorePurchase.ask) | Features/Store/StorePurchase.swift:60 | 9-D |
| ShortOfGoldCard | Features/Store/BoxView.swift:927 | 9-B (move), 9-D (rebuild) |
| PurchaseNoticeCard / PurchaseButton / PurchaseManager | Features/Store/PurchaseUI.swift:49 | 9-D |
| BoxView | Features/Store/BoxView.swift:28 | 9-B |
| BoxShake | Features/Store/LootReveal.swift:133 | 9-B |
| BoxResultCard | Features/Store/BoxView.swift:240 | 9-B (replaced by `BoxStage`) |
| LootFlipCard | Features/Store/LootReveal.swift:420 | 9-B |
| BoxBatchCard | Features/Store/BoxView.swift:641 | 9-B (replaced by `BoxFan`) |
| BundleOpenSequence | Features/Store/StoreEvents.swift:76 | 9-B (bundle mode of `BoxStage`) |
| LootBoxInfoSheet / BoxOddsTable | Features/Store/BoxInfo.swift:18 | 9-C |
| PieceActions | Features/Store/BoxView.swift:506 | 9-B (moved to `BoxHaul.swift`) |
| RewardRevealCard + RewardStage / RewardUseBar / RewardThumb | Design/RewardThumb.swift:720 | 9-G |
| CabinetView | Features/Store/CabinetView.swift:5 | 9-E2 |
| ArtifactDetailCard | Features/Store/CabinetView.swift:85 | 9-E2 |
| CollectionCard | Features/Store/CollectionCards.swift:6 | 9-E2 |
| CardFace / CardMotion / BackdropFill | Features/Store/CabinetView.swift:382 | 9-E2 (aurora, `LookBackdrop`), 9-B (backdrop clip removal) |
| AuctionsApp (LiveAuctionsList / MyAuctionsList) | Features/Store/AuctionsApp.swift:6 | stage 8 (decision 8.3, Auctions bid ladder) |
| AuctionPopup | Features/Store/AuctionsApp.swift:319 | stage 8 |
| ListingCard | Features/Store/AuctionsApp.swift:498 | stage 8 (its two `Toggle`s are replaced there) |
| NextDayDock | Features/Home/NextDayDock.swift:4 | stage 4 |
| DailyReportPopup | Features/Reports/MorningBriefing.swift:21 | stage 4 |
| DayCloseView | Features/Reports/DayCloseView.swift:3 | stage 4 |
| WeekReportShell | Features/Reports/WeekReportShell.swift:6 | stage 4 |
| ReportDigestSheet | Features/Reports/ReportPrompt.swift:7 | stage 4 |
| CelebrationPopup | Features/Reports/ReportPrompt.swift:109 | stage 4 |
| GroupReviewPopup | Features/Stats/GroupReviewPopup.swift:57 | stage 4 |
| ReportsContent / ReportsPage | Features/Reports/ReportsView.swift:6 | stage 4 |
| ReportChartCard | Features/Reports/ReportOverview.swift:118 | stage 4 |
| ReportStoryRows | Features/Reports/ReportOverview.swift:138 | stage 4 |
| ReportLineDetail | Features/Reports/ReportOverview.swift:168 | stage 4 |
| Report detail tables (worth, cash, people, tax, companies) | Features/Reports/ReportsView.swift:212 | stage 4 |
| ReportMovements | Features/Reports/ReportLedger.swift:17 | stage 4 |
| ReportBills | Features/Reports/ReportLedger.swift:101 | stage 4 |
| TaxTable / YearTaxBlock | Features/Reports/TaxViews.swift:42 | stage 4 |
| TaxEstimateCard | Features/Reports/TaxViews.swift:88 | stage 4 |
| StatsApp / StatsOverview | Features/Stats/StatsApp.swift:19 | stage 4 |
| AnnualReportsScreen | Features/Stats/AnnualReportView.swift:169 | stage 4 |
| AnnualReportPage | Features/Stats/AnnualReportView.swift:15 | stage 4 |
| GoalsApp / GoalsContent | Features/Goals/GoalsApp.swift:59 | 9-H |
| GoalsPassStrip | Features/Goals/GoalsApp.swift:142 | 9-H |
| MissionRowView / GoalRowView | Features/Goals/GoalsApp.swift:311 | 9-H |
| Mission and goal claim | Core/GameStore+Missions.swift:43 | 9-H |
| GoalsDailyTab | Features/Goals/GoalsApp.swift:378 | 9-H |
| GoalsWeeklyTab / GoalsSeasonTab | Features/Goals/GoalsApp.swift:412 | 9-H |
| GoalsLongTab | Features/Goals/GoalsApp.swift:447 | 9-H |
| HomeGoalStrip | Features/Goals/HomeGoalStrip.swift:6 | 9-H (becomes `HomeRewardsCard` and `HomeGoalCard`; placed by stage 4) |
| SeasonView | Features/Season/SeasonView.swift:5 | 9-I |

## Risks and how each is contained

- The full-screen cover's system slide shows through, or `disablesAnimations` is ignored on presentation. Contained: the stage fades its own content from black over a `MB.groundDeep` presentation background, so even a system slide shows only black for 0.25 s; `testF91` frames show whether any slide remains; if it does, the fallback is a root overlay host (`BoxStageHost` at the same level as `MBRewardFlightHost` in `RootView.swift`) reading `BoxStageRequest` from a shared `@Observable`, which 9-B builds only on that evidence.
- The opening clip is held paused at the lid frame while the server answers and resumes at a new rate; `AVPlayer` may stutter on `setRate` after `pause`. Contained: `prepare` prerolls before the hold; `ClipDriver` changes only `rate`, never recreates the item; if the strip shows a stall over 100 ms after `W`, the burst plays the still picture path (the short-opening path already exists) and the clip is used only during the hold.
- Removing our own confirmation for App Store purchases could be read as an unclear spend. Contained: Apple's payment sheet is the system's confirmation for every App Store purchase and shows the price; the gold-spend confirm (`mbConfirm` with `goldPrice`) and the hold-to-open remain for every gold spend.
- Stage 4 or stage 6 built pieces under different names (`HomeRewardsCard`, `MBFounderCard` parameters, the gold pill inside `MBHeader`), so this stage's edits land on the wrong type. Contained: every such step says "if it already exists under another name, use it and add nothing" and names the one place to switch; grep before each edit.
- A seal that must land with the `stamp` feel needs `MBSeal(feel:)`. Contained: DESIGN.md 16.3.7 defines it and 8b-A (`cue`) and 9-A (`feel`) add the parameters before any use.

## Deliberately not done

- Flying coins, cash chips, motes or coins arcing into a chip (map: HomeGoldChip, StoreGoldChip, AdGoldBubble, gold packs, PurchaseNoticeCard, Mission and goal claim, HomeGoalStrip, GoalsPassStrip, Store kit price bar): decision 2.4 forbids flying coins anywhere; the gold pill rolls and bumps, and only the reward's own thumbnail travels (DESIGN.md 6.11).
- Paper, wax, stamps on paper, perforations, receipts tearing, vouchers, ledgers, velvet, wood, pallets as objects, deposit drawers, pawnbroker, appraiser's tag, courier parcel, shop shutter, split-flap boards, hangers on a rail, turntable, brass plate riveted on a chest (map signatures of StoreApp, offers, money, redeem, save slots, ShortOfGoldCard, gold confirm, PieceActions, BoxResultCard, RewardRevealCard, avatar pickers, ArtifactDetailCard, odds, CollectionCard, event boxes, GoalsApp clipboard, GoalsLongTab nameplate, badges pressed like wax): decision 1.1 chose Midnight Brass cards, not The Counting House's paper and props; the same moments are carried in card language (seal pill, fold, niches, rail).
- Tilt and foil catching light as the phone tilts (map: PlayerCard, CardFace): decision 2.5 says no tilt effects; the `sheen` loop replaces it.
- Avatar blink, breathing, glancing at a new item, a swinging price tag (map: avatar, CustomiseView): no new avatar animation art (decision 1.3 limits new art to 30 paintings for events); avatars are flattened still images (stage 3).
- Lid blown off past the edge of the screen in the prize's colour, and light the colour of the prize leaking from the seam (map: BoxShake): decision 9.2 holds the rarity colour back until the last beat and keeps the existing clips.
- A drag-to-shake chest on the counter (map: BoxView): decision 9.2 chose hold to open.
- Event sets in their own weather on a lit stage (map: EventBoxesSection): no new paintings outside the 30 (decision 1.3).
- A stocked chest that rattles now and then (map: BoxTile): DESIGN.md 7.8 lists the only ambient loops; the stocked card pulls with a live pill and a count badge instead.
- One flame that grows and gutters (map: GoalsDailyTab): decision 9.4 chose cards and rings; the streak shows an "At risk today" pill.
- Promotion nameplate sliding (map: GoalsLongTab): a new rank is stage 5's rank moment (`MBMomentLayout.rank`).
- The old name struck through when renaming (map: UsernameChange): the new name sets letter by letter on the founder card; a struck-through old name is a paper metaphor.
- Avatar half-body crops in every outfit tile: replaced by the outfit's own picture for speed (map gap), the tall avatar shows the result.
- Dead art in the bundle (`box.<kind>.f1` to `f5.png`, the seven `store.band.*` image sets, map G4): asset deletion belongs to the art pass (DESIGN.md 11.4, stage 1 and stage 3's re-encode); `offer.firstpurchase.png` is now used by 9-C.
- Auctions room, lot numbers, gavel, outbid and win moments, the listing form's `Toggle`s (map: AuctionsApp, AuctionPopup, ListingCard): stage 8 (decision 8.3).
- Level-up ring closing and badge flipping in the Home header (map: Home header controls): stage 4 (`MBHeader(home:)`) and stage 5 (level moment); the profile plays the badge landing on first visit after a level rise (9-E1).

