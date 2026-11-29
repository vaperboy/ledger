# Motion, haptics and sound: map

Scope: every file under `native/App/Ledger/Design` listed for this slice plus `Features/Store/StoreFx.swift` and `LootReveal.swift`, read in full, and a whole-app grep sweep (433 Swift files) with each hit read in context. Paths below are relative to `native/App/Ledger/` unless they start with `native/`.

Summary in one paragraph: the app has one real piece of bespoke motion (the loot box opening: graded video, procedural gas, sparks, 3D card flip, timed haptic build-up) and one decent full-screen celebration. Everything else is a small set of 0.12 to 0.6 s ease/spring fades and offsets, mostly on popups and report pages. Navigation is stock UIKit push with no custom transitions (the iOS 18 zoom is coded and switched off). Tab switches are hard cuts. Several helpers are dead or no-ops. The counting-number component cannot count on first appearance and is clamped to 0.35 s, so every "count up" in reports, celebrations and game over shows the final number at once. Haptics are frequent (923 calls) but use only five feel levels and routinely stack two or more cues in one frame. Sound is off by default and is seven undocumented iOS system UI sound IDs. No iOS 17+ animation API (PhaseAnimator, KeyframeAnimator, shaders, scrollTransition, visualEffect, symbolEffect, sensoryFeedback) is used anywhere. The app does not opt into 120 Hz.

---

## 1. Motion vocabulary that exists

### 1.1 `Design/Motion.swift` (`enum Motion`)
| Name | Value | Used |
|---|---|---|
| `tapAnimation` | `.easeOut(duration: 0.12)` | press states, splash dismiss under Reduce Motion |
| `quickAnimation` | `.easeInOut(duration: 0.22)` | the default for almost everything (disclosures, tabs scroll, fades) |
| `moveAnimation` | `.spring(response: 0.32, dampingFraction: 0.86)` | celebration ring, unlock popup, report card, inbox scroll |
| `revealAnimation` | `.easeOut(duration: 0.6)` | draw-ins, money roll, check marks |
| `pulseAnimation` | `.easeInOut(0.6).repeatForever(autoreverses: true)` | only `PulseOnce`, which nothing uses |
| `sizeAnimation` | `.spring(response: 0.38, dampingFraction: 0.82)` | only popup drag snap-back (`CenterSheet.swift:279`) |
| `quickSeconds` 0.22, `settleSeconds` 0.3, `sheetLeaveSeconds` 0.45, `hiddenScale` 0.94 | constants | `settleSeconds` unused |
| `celebrateSeconds` 1.5, `revealSeconds` 0.6, `pulseSeconds` 1.2 | constants | |
| `animate(_:_:)` | wrapper for `withAnimation` | 84 call sites |
| `still(rm)` | `rm || PowerMode.isLow` | only 3 call sites |
| `standard/arrive/tap/quick/move/size/reveal(rm)` | the animation above or nil | `standard`, `arrive`, `size` 1 use each |
| `run(rm, body)` | quick or none | 1 use (`ReportPrompt.swift:220`) |

Other types in the file: `PowerMode.isLow` (live read of Low Power Mode), `PressableStyle` (press = opacity 0.6, `tap` ease; 266 uses, no scale), swipe-back plumbing (`SwipeBackDelegate`, `SwipeBackSteps`), `MoneyFlash` (`.contentTransition(.numericText(value:))` + `reveal` 0.6 s; 7 uses), `LiveFigure` (Text + MoneyFlash; 3 uses), `PulseOnce`/`pulseOnce(when:)` (**unused**).

### 1.2 `Design/MotionFinance.swift`
- `DrawInOnce` / `drawsItself()`: leading-edge mask wipe, `revealAnimation` 0.6 s. The `duration` parameter is accepted and ignored (line 17 always uses `revealAnimation`). 4 uses.
- `Motion.fill(rm)` = quick; `Motion.count(rm)` = quick (**unused**).
- `GoldPulse` / `goldPulse(_:)`: **no-op** (line 29 returns content). Still called at `Goals/HomeGoalStrip.swift:64` and `Goals/GoalsFeed.swift:126`, so those "celebrating" states do nothing.
- `StaggerReveal` / `staggerReveal(i)`: fade + 8 pt rise, quick 0.22 s, 0.04 s per index (cap 12). 11 uses (report pages).
- `ChipFlight` + `MotionOverlay` + `TransferChipView`: a capsule "+£X / −£X" that flies from a source point to the top of the screen (ease 0.5 s, hold 0.75 s, rise and fade quick). Without an origin it fades in at top. Mounted at `Root/RootView.swift:29`.
- `MoneyTravel` / `moneyTravel(_:source:)`: captures a view's frame and launches the chip. **Only two sources in the whole app**: loan disbursed (`Phone/BankLoanApply.swift:51,128`) and property sold above a threshold (`Companies/CompanyProperties.swift:25,212`).
- `GoldReveal`: fade + scale 0.97, quick. 1 use (luxury "Acquired" notice, `Root/GamePopups.swift:112`).
- `GoldRingMark`: gold circle trim draws 0 to 1 over 0.6 s. 3 uses.

### 1.3 `Design/OrgMotion.swift`
- `OrgMotion.row` quick, `.hierarchy` move spring, `.fill` quick (**unused**), `.chart` reveal (**unused**), `flashSeconds` 1.6.
- `AnyTransition.orgRow` (insert: move from top + fade; remove: fade). `orgNode` (scale 0.8 + fade) **unused**.
- `orgArrivals`, `orgEdge` (gold border flash 1.2 s), `orgConnector` (trimmed elbow line draws in, hides after 2 s), `orgPin` (map pin drops in, spring). All four used only in `Companies/ChainView.swift:253,314-317` (new chain store). Nice detail, single screen.

### 1.4 `Design/Celebration.swift`
- `ConfettiPiece` / `ConfettiBurst`: Canvas + `TimelineView(.animation)` particles, ballistic with drag and gravity, 1.9 s, palette gold/goldDeep/white/gain or gold only. Skipped in Low Power Mode; does **not** check Reduce Motion itself (callers do).
- `confettiBurst()` modifier: a fixed 340×300 burst offset 126 pt down, Reduce Motion aware. 1 use (`UnlockKit.swift:118`).
- `ClaimButton`: success haptic then action.
- `FullScreenCelebration`: black 0.82 scrim, 110 gold confetti, badge scales 0.6 to 1 (move spring), 0.45 s later success haptic and text fade (0.6 s), 1.5 s later Claim fades in. Reward text is passed to `CountedFigure` with `duration: 0.9, delay: 0.5` (see bug below). Shown only for trophies and the net-worth milestone (`Reports/ReportPrompt.swift:118`).

### 1.5 `Design/CountedFigure.swift` (bugs)
- `CountedFigure` counts with a `Task` loop that sleeps 33 ms per step (about 30 fps, not frame-synced) with a cubic ease-out.
- Line 62: the first value is shown without counting. So any figure that is new on screen (every popup, every report, game over) never counts.
- Line 65: `span = min(duration, 0.35)`. Every requested duration is clamped: Celebration asks 0.9 s, game over 1.4 s, report bars 0.6 s; all get 0.35 s at most.
- `delay` is stored and never read.
Net effect: the "counting" figures in `WeekReportShell`, `ReportPrompt`, `ReportParts`, `OverviewKit`, `FullScreenCelebration`, `GameOverView:29` only animate when the value changes while already on screen. 13 call sites.

### 1.6 `Design/HeldValue.swift`
- `HeldValue`: freezes the Home figures while a day is advancing or a report/celebration/unlock is queued, then releases them so the change plays when the player returns. Good idea; it is the only "staging" of a game event in the app.
- `RollingMoney`: `numericText(countsDown:)` digit roll (ease-out 0.7 s) plus a green/red colour overlay that fades over 1.6 s after 0.3 s. Used for Home net worth and personal account (`Home/HomeView.swift:147-148, 204-205`), company overview, and `ArrowAmount(roll:live:)`.
- `revealOnChange(of:)`: leading mask wipe 0.9 s when a value changes. 1 use (`Reports/ReportOverview.swift:132`).

### 1.7 `Design/NewMarker.swift`
- `NewMarkerShape`: dot or "NEW" capsule that settles from scale 1.18 to 1 (0.6 s) on appear. Seen after 1.2 s on an active page, removed with a quick fade. Budget of 8 markers per scope.

### 1.8 `Design/AnimatedArt.swift`
- `AnimatedClip` + `LoopingPlayer`: plays `<stem>.anim.mp4` loops over item art. **There are zero `.anim.mp4` files in `Resources/Content/art`**, so this draws nothing anywhere (used at `ItemArt.swift:131`, `Store/CabinetView.swift:242`).
- `ArtLibrary.openingClip`: 19 `box.*.open.mp4` clips exist and are used.
- `ClipGrade`: Core Image recolour per frame (smoke grey to rarity tint, backdrop crushed, vignette). `OneShotClip`/`OneShotView`: AVPlayer at two rates (slow build-up, fast burst), screen-blended. This is the most sophisticated motion in the app.

### 1.9 `Design/PopupEntrance.swift`
Six entrance profiles chosen by category, variant, tone and priority:
| Entrance | Scale from | Offset | Animation |
|---|---|---|---|
| compact | 0.92 | 0 | spring 0.34 / 0.82 |
| medium | 0.97 | y +28 | spring 0.36 / 0.88 |
| detail | 1.0 | x +90 | spring 0.38 / 0.90 |
| decision | 0.88 | y +12 | spring 0.46 / 0.78 |
| confirmation (reward or success tone) | 0.80 | 0 | spring 0.40 / 0.58 (bounciest) |
| destructive | 0.99 | 0 | easeOut 0.2 |
Applied in `CenterSheet.swift:119,130-133`. Exit is not mirrored: `PopupHost.swift:116-119` removes every popup with a 0.2 s opacity fade. Note the bounciest spring goes to every plain "Done" outcome popup (`GamePopups.swift:157`, tone `.success`), so the most common popup in the game uses the celebratory entrance.

### 1.10 `Design/AppLaunchSplash.swift`
Phone apps open behind a full-screen splash (icon at 0.86 to 1 scale, quick), held 0.5 s, then faded (quick). Tap skips. The tapped icon and the splash icon are not connected.

### 1.11 `Design/CoachMarks.swift`, `Design/GuideMarks.swift`
- `CoachMarks`: dim with cut-out, accent ring, callout; whole layer fades on `visible`/`step` (quick). The ring jumps from target to target (cross-fade, no travel).
- `GuidePointer`: ring scales 1.0 to 1.06 and hand bobs 22 to 30 pt, `easeInOut(0.7).repeatForever`; stopped on disappear. Waits 5 s idle (`GuideTiming.idleNanos`). Reduce Motion and Low Power aware.

### 1.12 `Design/LiveSparkline.swift`
Animatable `SeriesShape` that grows a new point, slides the window, or moves the tail, with the y-range interpolated, `easeInOut(0.7)`. Good. One use (Home hero, `HomeView.swift:157`), wrapped in `drawsItself()`, which replays the wipe every time the Home tab is shown because `TabPager` rebuilds tabs with `.id(tab)` (`Design/TabPager.swift:21`).

### 1.13 `Features/Store/StoreFx.swift`
- `StoreAppear`: fade + 18 pt rise, spring 0.5 / 0.78, 0.07 s stagger (cap 8). 3 uses (`StoreApp.swift:24-27`).
- `StoreFloat`, `StoreSheen`: **no-ops**, kept "for callers" (comment line 21). Still called at `BoxView.swift:55, 959` and inside `StoreCoin`, `BoxDrawing`.
- `CountingNumber`: Animatable counter, **unused**.
- `StoreRays`: static angular-gradient rays (no rotation).

### 1.14 `Features/Store/LootReveal.swift`
- `LootTiming`: build-up 3.6/3.8/4.1/4.5 s by rarity, burst 1.5 s, hold 0.35 to 1.1 s; shake beats accelerate.
- `LootHaptics.buildUp`: soft taps on each jolt, medium impacts in the last 40%. `flip`: tap / success / 2× success / medium + 3× success.
- `LootPulse`: shake, wobble (`sin(t*42)`), gas thickness, colour turn, white flash.
- `BoxShake`: `TimelineView(.animation(minimumInterval: 1/60))`, chest scale/rotate/offset, `LootGas` (Canvas, 16 back + 8 front wisps, plusLighter), `LootSparks` (14 or 26), radial flash. Calm mode (Reduce Motion or Low Power) at 20 fps with a still box.
- `LootMist` (30 fps), `LootFlash` (0.6 s swell), `FlipFaces` (rotation3D with perspective 0.55 and a mid-turn bump), `LootFlipCard` (0.75 s flip; 0.4 s cross-fade under Reduce Motion).
- No sound at any point of a box opening.

### 1.15 Other motion primitives found by the sweep
| Where | What |
|---|---|
| `Design/ButtonSystem.swift:94-97` | Ledger buttons: scale 0.97 spring 0.28 / 0.6 on press, white lift overlay, 0.6 s gold flash on `successCount` |
| `Design/PopupSystem.swift:176-245` | popup primary and text buttons scale 0.97 spring 0.28/0.6; `HoldToConfirmButton` linear fill over 1.1 s, 0.2 s drain |
| `Design/NewLook.swift:234-241` | `RedBubble` badge pops to 1.1 and back when count rises |
| `Design/NewLook.swift:736,772-777` | tab reselect flashes the pill 0.22 s; selected pill itself does not move between tabs |
| `Design/LedgerSlider.swift:117,137,170` | thumb grows to 1.12 while dragging; toggle `tapAnimation` |
| `Design/SegmentPager.swift:35,59` | sub-tab pager: `TabView` page style (finger-driven) or offset pager with quick ease |
| `Design/SystemKit.swift:235`, `Phone/BankLoanDetail.swift:228`, `Goals/GoalsFeed.swift:118`, `Companies/CompanyProjects.swift:103,362`, `Home/NextDayDock.swift:71` | progress fills with quick ease |
| `Features/Season/SeasonView.swift:30,78,86,92` | the only `matchedGeometryEffect` in the app (Season tab pill), `.smooth(0.3)` |
| `Features/Store/CabinetView.swift:326-370` | `CardMotion` profile-card shimmer and drift at 20 fps, paused off screen |
| `Features/Goals/GoalsApp.swift:55` | focused goal border blinks 5 times (`repeatCount(5)`) |
| `Features/Root/CompanyRouteDestinations.swift:79-112` | iOS 18 zoom transition, gated on `UserDefaults "ledger.zoomOn"` which nothing sets: **off for everyone** |

---

## 2. Inventory of animation call sites by feature

Curve keys: Q = quick easeInOut 0.22, T = tap easeOut 0.12, M = move spring 0.32/0.86, R = reveal easeOut 0.6, S = size spring 0.38/0.82.

### Root and shell
| file:line | What moves | Curve |
|---|---|---|
| `Root/RootView.swift:29` | money chip overlay | see 1.2 |
| `Root/RootView.swift:31,46` | root `.transaction` drops all animation for Reduce Motion; drops and disables all in Low Power | n/a |
| `Root/RootView.swift:81-94` | tab switch: hard cut (`TabPager` `.id(tab)`), haptic tap | none |
| `Root/GameOverView.swift:33,142,152-158` | rule grows (easeOut 0.9), bar (R), 12 rows pop in 0.14 s apart (Q), trophies scale 0.5 to 1 | mixed |
| `Root/GameOverView.swift:29` | final worth `CountedFigure` duration 1.4: shows final value, no count | bug |
| `Root/CompanyRouteDestinations.swift:107` | zoom navigation transition, disabled | off |

### Home and next day
| file:line | What moves | Curve |
|---|---|---|
| `Home/NextDayDock.swift:24` | ring trim on the pill while advancing (requested linear 0.35) | overridden by Q at line 71 |
| `Home/NextDayDock.swift:71` | same trim value animation | Q |
| `Home/HomeView.swift:147,204` | net worth and account digit roll + colour flash | easeOut 0.7 / 1.6 |
| `Home/HomeView.swift:157-159` | sparkline grow/slide + draw-in wipe on every tab return | easeInOut 0.7, R |
| `Home/HomeInsights.swift:30` | insights draw-in | R |
| `Home/CoachTourHost.swift:113-119` | coach and guide layers | Q, repeatForever 0.7 |

### Reports and celebrations
| file:line | What moves | Curve |
|---|---|---|
| `Reports/WeekReportShell.swift:141,324-325` | title fade, profit scales 0.9 to 1 | Q, R |
| `:165,181,331` | three bars grow, 0.08 s stagger | R |
| `:245-246,333` | year month strip bars grow from bottom, 0.04 s stagger | R |
| `:151,334` | story text fades at 0.7 s | Q |
| `:271-272,335` | "One thing to do" card rises 24 pt at 1.0 s | M |
| `:280,287-298,340-345` | record: trophy scales 0.5 to 1; "confetti" is 12 gold dots in a row dropping 86 pt | M, R |
| `Reports/MorningBriefing.swift:92-106,196-200` | lines fade + 6 pt rise over 1.6 s smoothstep; Continue hidden until done | Q, T |
| `Reports/DayCloseView.swift:30-33` | 7-segment day bar fills the last segment | Q |
| `Reports/ReportPrompt.swift:17-21` | digest sections stagger | Q stagger |
| `Reports/ReportPrompt.swift:128-141` | goal check draws, then whole popup flies up 900 pt | R, M |
| `Reports/ReportPrompt.swift:123` | trophy / net-worth milestone full-screen celebration | see 1.4 |
| `Reports/ReportsView.swift:94-98` | report page stagger + chart draw-in (duration 0.7 ignored) | Q, R |
| `Reports/ReportOverview.swift:132,222` | metric wipe, chart draw-in | 0.9, R |
| `Design/UnlockKit.swift:118-162` | unlock ring scales 0.8 to 1 with confetti below, title scales 0.9 | M |
| `Root/GamePopups.swift:112-114` | "Acquired" gold reveal + ring draw | Q, R |

### Popups (shared)
| file:line | What moves | Curve |
|---|---|---|
| `Design/CenterSheet.swift:118-133` | entrance per `PopupEntrance` | 6 springs |
| `Design/CenterSheet.swift:224` | confetti on every `.reward` variant popup | 1.9 s |
| `Design/CenterSheet.swift:265-280` | drag-to-dismiss, snap back | S |
| `Design/PopupHost.swift:112-119` | swap and exit: opacity, background dialog shrinks to 0.94 | easeOut 0.2 |
| `Design/RewardThumb.swift:569,680-683` | "is on your character" pill fades/scales in, out after 1.8 s | 0.2 / 0.25 |

### Store, boxes, cosmetics
| file:line | What moves | Curve |
|---|---|---|
| `Store/StoreApp.swift:24-27` | sections rise in | spring 0.5/0.78 |
| `Store/StoreApp.swift:87` | "more" disclosure | Q (ignores Reduce Motion locally) |
| `Store/BoxView.swift:335-385, 403-430` | single box: shake, gas, burst, flash, card scales in from 0.3, flip, rays, mist, confetti for rare+ | see 1.14; spring 0.55/0.66 |
| `Store/BoxView.swift:683-719` | ten boxes: shake, 5×2 grid of 52 pt flip cards | 0.75 flip |
| `Store/BoxView.swift:277,297,302,710,751,774,788,896` | info / results / haul panels cross-fade | easeInOut 0.2, spring 0.5/0.8 |
| `Store/CabinetView.swift:334` | profile card shimmer/drift | 20 fps |
| `Store/AuctionsApp.swift:223,259,331,418` | 1 s countdown timers; bid list `.animation(.default)` | default |
| `Store/AdGoldBubble.swift:30-33` | countdown + fade | |
| `Store/StoreLook.swift:62`, `StoreFeatured.swift:101` | 60 s periodic timers (no motion) | |

### Companies, group, phone apps, other
| file:line | What moves | Curve |
|---|---|---|
| `Companies/CompaniesView.swift:154-157` | company rows fade on insert/remove | Q |
| `Companies/ChainView.swift:253,314-317` | new chain store: row drop, edge flash, connector draw, pin drop | Q, M, R |
| `Companies/CompanyDetailView.swift:117,128,130,171`, `GroupTabs.swift:47` | segment change and tab-strip scroll | Q |
| `Companies/HireOnePage.swift:56,137` | hire stage swap cross-fade | M |
| `Companies/GroupBoardroom.swift:345`, `CompanyCloseButton.swift:44,59`, `World/CivicHoldButton.swift:40-42` | hold-to-act fills | linear |
| `Companies/GrowthBrandResearch.swift:58` | research bar | R |
| Disclosures: `CompanyOverview:143`, `EntityAbroad:39`, `ProjectsTabs:259`, `CompanyProperties:127`, `ItemPriceSheet:279`, `CompanyManagement:67`, `WorkerProfileSheet:332`, `CompanyContracts:158,234`, `HireWorkersView:225`, `CompanyStaffRoster:94`, `CompanyProjects:167,244`, `Market/MarketCompetitors:69`, `Phone/BankLoanDetail:88`, `Online/AdminScreen:173,194` | expand/collapse, chevrons rotate | Q |
| `Companies/GroupStructureTab.swift:73` | structure change | Q |
| `Phone/PhoneHome.swift:45` | home-screen icon reorder | Q (ignores Reduce Motion locally) |
| `Phone/PhoneAppScreen.swift:28` | app tile lock state | Q |
| `Phone/MarketplaceListing.swift:32,172` | bid count, price count | Q |
| `Phone/BankLoanApply.swift:78` | loan steps | Q |
| `Inbox/InboxView.swift:105,160,171` | scroll to message, row fades | M, Q |
| `Season/SeasonView.swift:30-92` | tab content offset fade, pill matched geometry, scroll to tier | smooth 0.3/0.4 |
| `Goals/GoalsApp.swift:55,120` | focused goal blink, scroll | 0.45×5, smooth 0.4 |
| `Online/LinkRewardBanner.swift:34,41` | banner drops from top | M |
| `Online/AdminApp.swift:77`, `AdminScreen.swift:111` | admin tabs | Q |
| `Profile/CustomiseView.swift:85` | scroll to chips | default |
| `Core/ItemMarks.swift:105` | seen marks | Q |
| `Design/Components.swift:434` | chip strip auto-scroll | Q |

Counts: `Motion.animate` 84, `withAnimation` 31, `.animation(` 38, `.transition(` 20, `TimelineView` 12, `Canvas` 5 (2 are static drawings: `EmblemView.swift:86`, `DocumentSignSheet.swift:12`), `contentTransition` 2, `matchedGeometryEffect` 1, `navigationTransition` 1 (off), `repeatForever` 3.

---

## 3. Transitions between screens
| Where | Transition |
|---|---|
| Terms, loading, start, game, game over (`RootView.swift:17-24`) | hard cut; loading is a bare `ProgressView` |
| Tab to tab | hard cut via `.id(tab)`; tab pill highlight jumps; light haptic |
| iPad sidebar detail (`RootView.swift:125`) | hard cut via `.id(store.tab)` (note: `project.yml` builds iPhone only, `TARGETED_DEVICE_FAMILY: "1"`) |
| Every push and pop (6 `NavigationStack`s, 43 `navigationDestination`s) | stock UIKit slide, custom edge-swipe plumbing |
| Company row to company, app icon to app | iOS 18 zoom coded, off (`ZoomSwitch.on` reads an unset key) |
| Phone app open | stock push, then splash fades out after 0.5 s |
| Sub-tabs | `SegmentPager` page swipe or offset slide (Q) |
| Popup in / out / swap | spring entrance by kind / 0.2 s fade / 0.2 s cross-fade |
| Celebration, goal | full-screen fade-in sequence; goal popup flies up 900 pt |
| System modals | 3 `.sheet`s (share sheet, two market sheets) |

Nothing is a hand-made screen transition. The one game-specific travel effect (money chip) has two sources.

---

## 4. Haptics

### 4.1 Vocabulary (`Design/Haptics.swift`)
| API | Generator | Same as |
|---|---|---|
| `tap()`, `play(.tap)` | soft impact, intensity 0.6 | each other |
| `choose()`, `option()` | selection | each other |
| `success()`, `goalDone()`, `play(.success)` | notification success | each other |
| `warning()`, `cashWarning()`, `play(.warning)` | notification warning | each other |
| `failure()` | notification error | |
| `nextDay()` | light impact | |
| `countDone()` | medium impact | |
Two parallel APIs for the same five feels. Only `fire()` (the newer functions) prepares generators; `nextDay`, `countDone`, `goalDone`, `option`, `cashWarning` and `play` never call `prepare()`, and `medium` is never prepared at all. No heavy or rigid impact, no intensity variation except the fixed 0.6, no Core Haptics (`CHHapticEngine`) patterns anywhere. Toggle in Settings (`Phone/SettingsView.swift:37`), default on.

### 4.2 Counts (923 calls in 221 files)
tap 339, warning 261, success 200, choose 97, play(.tap) 6, failure 6, countDone 4 (plus 2 inside LootHaptics), option 3, goalDone 3, play(.success) 2, play(.warning) 1, nextDay 1, cashWarning 1, LootHaptics.flip 4, LootHaptics.buildUp 2.

### 4.3 Consistency problems found
- **Stacked cues on every popup.** `CenterSheet.swift:118` plays `variant.appearCue` (tap, success or warning) whenever any popup appears. Call sites almost always fire their own cue just before opening one: refusals do `Haptics.warning(); store.show(..., tone: "warn")` (dozens, e.g. `Companies/CompanyEnergy.swift:189`, `Phone/BankView.swift:159`), then the notice popup adds a tap. Successes do `Haptics.success()` then the "Done" outcome popup adds a tap.
- **Next day collides five cues in one frame** (`Core/GameStore.swift:477-487, 595-597`): goalDone, cashWarning, nextDay (light), warning for owner mail, failure for alerts, failure for game over, then each queued popup's appear cue. The core verb of the game gets the weakest generator (light) and is usually masked.
- **Wrong weight.**
  - `Companies/CompanySettings.swift:133`: `Haptics.warning()` fires on success too ("X is closed / sold").
  - `Companies/CompanyCloseButton.swift:50`: completing the hold fires `warning`.
  - Selection ticks for big outcomes: loan approved `Phone/BankLoanApply.swift:124` (`option`), hiring someone `Companies/HireOnePage.swift:585` (`option`), paying a tax bill `Inbox/InboxView.swift:86` (`option`).
  - `Store/CabinetView.swift:139`: `success` before the equip is even attempted.
  - Refusals use `warning` (261) while only 6 hard refusals use `failure`; "not enough cash" and "the bank could not be reached" feel identical to "heads up".
- **No cue where one is expected.** `RewardThumb.swift:672` ("Not yours yet") tells without a haptic while its siblings warn. Box opening has a rich haptic track but no other store purchase moment does beyond `success`. Stock push navigation has no haptic (fine), but tab reselect plays two (`RootView.swift:89` tap + flash).
- **Tab switch:** tap on every change (`RootView.swift:94`), including programmatic `selectTab` calls from notices and deep links.

---

## 5. Sound
`Design/SoundCues.swift`: `AudioServicesPlaySystemSound` with seven iOS system UI sound IDs; ambient session; **off by default** (`soundsEnabled` defaults false, toggle at `SettingsView.swift:38`). These IDs are undocumented, are the phone's own keyboard / Siri / camera UI sounds, follow the silent switch, and have no volume control.
| Cue | ID | Fires at |
|---|---|---|
| dayClose | 1104 | every next day that is not a week end (`GameStore.swift:484`) |
| weekReport | 1057 | week close (`GameStore.swift:484`) |
| goal | 1025 | any celebration earned in the day (`GameStore.swift:477`) |
| paymentOut | 1103 | every confirmed action through `runConfirmed`, payment or not (`GameStore.swift:738`) |
| record | 1111 | week report record line (`WeekReportShell.swift:320,339`) |
| unlock | 1117 | unlock popup appears (`UnlockKit.swift:151`) |
| warning | 1073 | cash becomes tight (`GameStore.swift:478`) |
No sound for box openings, gold purchase, claims, hiring, founding, game over, popups, buttons, or the money chip. No audio assets in the bundle.

---

## 6. Reduce Motion and Low Power Mode
- 48 files read `accessibilityReduceMotion`; 66 reads. Most motion has an explicit still path.
- `RootView.swift:31` sets `t.animation = nil` on every transaction under Reduce Motion. This also removes the cross-fades a Reduce Motion design should keep: popups, coach marks, disclosures and splash all snap. Animations attached with `.animation(_:value:)` inside the tree still win over the root transaction, so a few cross-fades survive (`LootFlipCard` 0.4 s). The result is inconsistent rather than designed.
- `RollingMoney` under Reduce Motion (`HeldValue.swift:58-60`) sets the flash with `withAnimation(.linear(0.8))`, which the root transaction removes, so the gain/loss flash never shows for those players.
- Low Power Mode (`RootView.swift:46`) removes and disables every SwiftUI animation, timers and confetti stop, clips stop. Game feedback disappears entirely, not just decoration.
- `ConfettiBurst` does not read Reduce Motion itself; it relies on callers (all current callers do).
- Box opening calm mode: still box, glow, 20 fps timeline, cross-fade card. Good.
- `StoreApp.swift:87` and `PhoneHome.swift:45` pass `Motion.quick(false)` (ignore the setting locally; the root transaction catches them).

---

## 7. Frame rate
- `CADisableMinimumFrameDurationOnPhone` is not in `native/App/project.yml` or the generated plist, so on ProMotion iPhones custom Core Animation and SwiftUI animations run at up to 60 Hz. "Fluid 120 fps" is not possible today.
- Frame caps chosen in code: `BoxShake` 60, `LootMist` 30, `CardMotion` 20, calm box 20, `CountedFigure` about 30 (Task sleep 33 ms, not display-linked).
- `TabPager` rebuilding each tab on switch (`.id(tab)`) re-runs every `onAppear` animation on the tab each time (sparkline wipe, Insights draw-in, Store rise-in).

---

## 8. iOS 17+ and 18+ tools not used
None of these appear anywhere in the app: `PhaseAnimator` / `.phaseAnimator`, `KeyframeAnimator` / `.keyframeAnimator`, shaders (`colorEffect`, `layerEffect`, `distortionEffect`, no `.metal` files), `scrollTransition`, `visualEffect`, `symbolEffect` (SF Symbols are used, never animated), `sensoryFeedback`, `MeshGradient`, `TextRenderer` (iOS 18), `matchedTransitionSource` / zoom (coded, off), `.contentTransition(.symbolEffect)`, `Animation.bouncy/snappy` (only `.smooth` in Season). `matchedGeometryEffect` appears once (Season tab pill). `numericText` appears twice (MoneyFlash, RollingMoney).

---

## 9. Dead, broken or unfinished
| Item | Where |
|---|---|
| `CountedFigure` never counts on first appearance, clamps all durations to 0.35 s, ignores `delay` | `Design/CountedFigure.swift:62,65,27` |
| `drawsItself(duration:)` ignores duration | `Design/MotionFinance.swift:17` |
| `GoldPulse` no-op, still called twice | `MotionFinance.swift:27-30`, `HomeGoalStrip.swift:64`, `GoalsFeed.swift:126` |
| `StoreFloat`, `StoreSheen` no-ops, still called | `StoreFx.swift:22-38`, `BoxView.swift:55,959` |
| `AnimatedClip` has no clips to play | `Design/AnimatedArt.swift:47`, 0 `.anim.mp4` files |
| Zoom navigation switched off by an unset default | `CompanyRouteDestinations.swift:75-77` |
| Unused: `PulseOnce`, `Motion.count`, `Motion.settleSeconds`, `OrgMotion.fill/.chart`, `AnyTransition.orgNode`, `CountingNumber` | |
| Next-day ring: `withAnimation(.linear(0.35))` overridden by inner `.animation(Motion.quick)` | `NextDayDock.swift:24,71` |
| Week-record "confetti" is a row of 12 dots | `WeekReportShell.swift:287-298` |
| `confettiBurst()` overlay uses a hard-coded 340×300 frame offset 126 pt | `Celebration.swift:109` |

---

## 10. The 20 moments that most deserve motion and have none or only a fade

1. **Next day (the core loop).** `NextDayDock.swift`, `GameStore.swift:448-500`: a 0.35 s ring trim and the label "Running", a light haptic masked by others. No day turning, no calendar page, no "Day 4 of 7" transition (plain text swap), no money flowing into the hero; figures are held and released later with a digit roll.
2. **Week close.** `GameStore.swift:484`: the week boundary is just the report popup appearing (detail entrance: slide 90 pt from the right). No week stamp, no reset of the 7-segment bar, no sense of a chapter ending.
3. **Week report numbers.** `WeekReportShell.swift:139,173,229`: profit and bars' figures appear at their final value (CountedFigure bug); only the bar shapes grow.
4. **Week record.** `WeekReportShell.swift:276-298`: a trophy scales from 0.5 and 12 dots drop in a line.
5. **Tab switches.** `TabPager.swift:21`, `NewLook.swift:764`: hard cut; the selected pill teleports.
6. **Opening a company.** Stock push from `CompaniesView.swift:327`; the coded zoom is off. The company is the player's main object and gets the same slide as a settings row.
7. **Opening a phone app.** `PhoneAppScreen.swift:25,51`: stock push plus a fading splash with an unrelated icon; no icon-to-screen expansion like the real iOS home screen the Phone tab imitates.
8. **Founding a company.** `Phone/StartCompanyConfirm.swift:165`, `NewCompanyOnePage.swift:15`: success haptic, then navigation. No ceremony for the biggest decision in a run.
9. **Hiring a person.** `HireOnePage.swift:585`: selection tick and a "Done" popup; the person never visibly joins the team.
10. **Money moving.** Payments, bills, wages, sales, tax: none fly. The chip system exists (`MotionFinance.swift:55-156`) with only two sources (loan, property sale).
11. **Decision answered in the Inbox.** `GameStore.swift:718-719`, `DecisionAnswerKit.swift:82`: success haptic, a bouncy "Done" popup, and the message row fades out. No resolution on the message itself (stamp, file away).
12. **New message arrival / red alert.** `InboxView.swift:160`: row fades in; alerts are a failure haptic with nothing on screen until the popup; the tab badge only pops to 1.1.
13. **Cash becomes tight.** `GameStore.swift:478`: warning haptic and an off-by-default sound; no visual change to the cash figure, the hero, or the dock.
14. **Player level up.** Level gold is granted silently (`Core/Online/StoreSession.swift:625-632`); I found no level-up moment in app code.
15. **Season pass claim / claim all.** `SeasonView.swift:197-204`: success haptic; no reward flying to the cabinet or gold counter.
16. **Gold balance changes** (purchase, ad reward, level gold): `StorePurchase.swift:71`, `StoreFeatured.swift:398`: success haptic; the balance just changes (the Animatable `CountingNumber` is unused).
17. **Unlock of a feature.** `UnlockKit.swift:109-164`: ring scales from 0.8, title from 0.9, a fixed-frame confetti; the unlocked tab or app is never pointed at or revealed in place.
18. **Game over.** `GameOverView.swift:29,149-158`: rule and rows fade/pop in; the final worth does not count (bug); no weight to the end of a career.
19. **Popup exits and popup-to-popup chains** (`PopupHost.swift:116-119`): every exit is a 0.2 s fade, so the queue after a day (report, goals, unlocks, notices) reads as flicker rather than a sequence.
20. **Goal reached (compact).** `ReportPrompt.swift:128-141`: check draws, then the whole card jumps up 900 pt with a spring; the claimed goal never lands anywhere (Home strip's `goldPulse` is a no-op).

Also worth noting but lower: auction won (`AuctionsApp.swift:549`, haptic only), "Acquired" luxury purchase (0.97 scale fade), app launch and start (hard cut from a spinner), and the item price change in the first tutorial step (no feedback beyond the guide moving on).
