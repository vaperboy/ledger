# Stage 10. Finish

## What the player gets (five lines at most)

- A main screen with nothing in it yet draws its own small gold line picture, says in one line what will appear there, and offers the one action that fills it.
- Waiting looks like the card it becomes (outlines that shimmer), and a locked feature is a frosted card that says what opens it and how close the player is.
- The game reads well at the largest text sizes, speaks every figure and control under VoiceOver, and plays a designed cross-fade of every moment with Reduce Motion on.
- No stray font, colour, corner or spacing is left anywhere, and a CI check keeps it that way.
- The finished game reaches players only after a full proof run and the owner's sign-off, stage by stage, on his own phone.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 10.1 Empty, loading and locked states. Chosen: **Designed for the main screens, shared elsewhere**. About 40 main screens each get their own empty state (a gold line drawing, one line of text, one action), card outlines that shimmer while loading, and locked features as frosted cards saying what unlocks them and how close the player is. Smaller screens use one shared set of three components.
- 10.2 Accessibility: Reduce Motion, text size, VoiceOver. Chosen: **Full parity**. Reduce Motion gets a designed cross-fade version of every moment. Layouts hold at the largest text sizes (cards reflow to one column). Every figure and control has a spoken label. Gold-on-black text meets contrast. No extra in-game accessibility settings.
- 10.3 Consistency sweep. Chosen: **Sweep, then a guard in CI**. Replace every one-off font, colour, corner and spacing value with tokens, delete the dead code named in the reports, then add a CI check (a script over `native/App/Ledger`) that fails the build when a new one-off appears.
- 10.4 Final proof and release. Chosen: **Full check, then the owner's sign-off**. Every screen screenshotted on Xcode 27 and compared with the mock-ups; feature tours and engine tests passing; a scripted 30-day play recorded as filmstrips; then the owner plays a TestFlight build against a short checklist per stage. Only after sign-off are release notes written and the build submitted.

Fixed work of the stage (PLAN.md, stage 10), each carried by the package named:
- Every screen has designed empty, loading, error, locked and first-time states: 10-A (the kit, first-time rule), 10-B (locked), 10-C1 to 10-C5 (the 40 screens), 10-D1 to 10-D5 (every other screen moves to the shared set).
- Delete dead code named in the reports: the deletion list R5, carried by 10-B, 10-D1 to 10-D5, 10-E1, 10-E2, 10-H.
- Sweep the bypasses (193 direct fonts, 105 hex colours, 101 raw corner radii, plus spacing): 10-D1 to 10-D5 with the rules in R3; the guard 10-F1 and 10-F2.

## Depends on, and what depends on it (stage and package ids)

Depends on: every package of stages 0 to 9 merged into the integration branch `claude/sleepy-albattani-bibb6n`. Before any 10-x package starts, the lead runs this check and stops the stage, reporting the missing names, when any line prints `MISSING`:

```sh
cd native/App/Ledger
for n in MBEmptyState MBSkeletonCard MBLockedCard MBIconView MBGlyph SVGPathData mbScreen MBScroll mbCard MBSecondaryButtonStyle MBQuietButtonStyle MBRingGauge MBSegmented MBField mbConfirm MBMotion MBMotionContext MBHaptics MBSound MBEventCenter MBMoneyFormat ScreenSummary GalleryCatalog TestHookRunner TestHooks; do
  grep -rq "$n" --include=*.swift . || echo "MISSING $n"; done
grep -q "case gallery" Design/Navigation/NavigationRoutes.swift Design/NavigationRoutes.swift 2>/dev/null || echo "MISSING NavRoute.gallery"
```

What each earlier stage supplies:
- Stage 0: the jobs `which=build|launch|proof|popup|screens` of `native-ios.yml` (0-B), `native/tools/ci/pick-sim.py`, `native/tools/parse-check.sh` (0-A), the hooks `-ui-open`, `-ui-event`, `-ui-slow`, `-ui-reduce-motion`, `-ui-calm` and the URLs `ledger://test/open?route=` (0-C2, `Core/TestHooks.swift`, `Core/TestHookRunner.swift`), the gallery (`Features/Gallery/GalleryScreen.swift`, `GalleryCatalog.swift`, 0-D), `FilmTests`, `film-list.txt` and `native/tools/filmstrip.sh` (0-E), `ScreenShotsTests.extraArguments(for:)` and sets A to L (0-F).
- Stage 1: `MBIcon`, `MBGlyph`, `MBIconTests` (1-D), `mbScreen(loading:error:)` and the first `MBStates.swift` (1-J), the old-name forwards and the migration table (1-L, 1-M step 12).
- Stage 2: `MBMotion`, `MBMotionContext` (`\.mbMotion`), every named animation (2-A); `mbConfirm` and `mbSheet` at every former popup site (2-F to 2-H); `AppTab.mbIcon` (2-I).
- Stage 3: `GameStore` is `@Observable` with `revision` and the summary pattern `ScreenSummary` (3-B); the forbidden lists of 3-E3 step 4 and 3-I.
- Stage 4: `MBStates.swift` as DESIGN 6.12 (`MBEmptyState`, `MBSkeletonCard(kind: MBGridItem.Kind)`, `MBLockedCard`, 4-B); the removals of 4-O.
- Stage 5: `MBEventCenter`, the event rows and their gallery rows `ev.*`, `MBMomentStage`, `MBAlarmCard`.
- Stages 6 to 9: the screens of R1 rebuilt with an `MBEmptyState` call at each empty branch (the "Find the empty branch" column names the text each stage wrote); 7b-A added the drawings `emptyTeam`, `emptyApplicants`, `emptyContracts`, `emptyProjects`, `emptyLicences`; 8c-N and 8b-H left the types listed in R5 for this stage.

Files named here that do not exist on 30 November are made by earlier stages: `Core/TestHookRunner.swift` (0-C2), `Features/Gallery/GalleryCatalog.swift` (0-D), `LedgerUITests/film-list.txt` and `native/tools/filmstrip.sh` (0-E), `native/tools/parse-check.sh` and `native/tools/ci/pick-sim.py` (0-A, 0-B), `Design/Tokens/`, `Design/Icons/`, `Design/Surfaces/`, `Design/Motion/`, `Design/Components/` files and `LedgerTests/MBIconTests.swift` (stages 1 and 2), `Design/Events/MBAlarm.swift` and `MBMoment.swift` (stage 5), `Features/Home/HomeCards.swift` (4-H), `Features/Market/MarketLegacy.swift` (8c-B). Every other missing path is marked Create in its package.

What depends on it: nothing in the polish pass. After 10-H's sign-off the lead merges the integration branch into `native-swiftui` and the owner submits the build (10-H step 12).

## Work packages

Rules for every package:
- Read DESIGN.md sections 6.12, 13 and 15 before starting. Every component, token, curve, haptic and sound below is spelled as in DESIGN.md; NEW marks a name this stage creates.
- Before deleting any type, function, case or file run `grep -rn "<name>" native/App/Ledger native/App/LedgerTests native/App/LedgerUITests`; delete only when nothing outside its own definition is left. A row of R5 that says "verify gone" means: run the grep; when the name is gone, do nothing; when it is present, delete it under the same rule.
- No engine call, sort, filter, money formatting or image decode in any `body`; values come from the screen's summary struct (`ScreenSummary`, stage 3) built in `.task(id: store.revision)`.
- Haptics through `MBHaptics.play`, sounds through `MBSound.play`, curves through `MBMotion` names; views read `@Environment(\.mbMotion)` for Reduce Motion and Low Power Mode.
- Comments say what and why in one or two lines and never name a stage, package, plan or decision. Commit messages likewise.
- Run `native/tools/parse-check.sh` on every changed app file before each commit. Local commits on `polish/s10-<package id>` only; the lead merges and pushes.
- The guard (10-F1) is the measure of done for the sweep: each D package, 10-E1 and every later package ends with `python3 native/tools/ci/design-guard.py --path <each folder it owns>` printing `0 findings` (the D packages may leave the two `Motion.` names for 10-E1). The B and C packages run it on their files for information only, since their files are swept in phase 3.

### Reference R1. The 40 main screens and their empty states

Each row: where the screen is, how to find its empty branch today, the drawing (an `MBIcon` case drawn from R2), when the state shows, its one line, its one action, and its other states. Text is set with `mbText(.body, color: MB.inkSoft)` by `MBEmptyState`; the action is `MBSecondaryButtonStyle(size: .regular)`. "Placement: screen" means the state is centred in the space under the header (`frame(maxWidth: .infinity, maxHeight: .infinity)` inside the screen's `MBScroll`, top padding `MB.Space.xxl`); "card" means it sits inside `mbCard()` in the place of the list it stands for, with the rest of the screen (hero, tabs) still shown. Every state carries `.accessibilityIdentifier("empty-<key>")` where `<key>` is the drawing name without `empty` and with a lower-case first letter (`.emptyHome` gives `empty-home`).

| # | Screen | File | Find the empty branch | Drawing | Empty when | Text (one line) | Action | Loading, error, other states | Placement | Package |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Home: no company yet | `native/App/Ledger/Features/Home/HomeCards.swift` | `StartCompanyCard` (grep `drawing: .factory`) | `.emptyHome` | the player owns no live company (`summary.companies.isEmpty` in `HomeSummary`) | Pick a trade, see the full start-up cost, then decide. | "Choose a trade": `store.push(.newCompany, on: .company)` | none (local data) | card in the grid slot of the company cards | 10-C1 |
| 2 | Inbox | `native/App/Ledger/Features/Inbox/InboxView.swift` | grep `MBEmptyState(drawing: .inbox` | `.emptyInbox` | no message and no open decision (today `list.isEmpty && alerts.isEmpty`, `InboxView.swift:152`) | No messages yet. Staff, customers and the bank write to you here. | none | a search with no match keeps `.nothingFound` with "No message matches “<query>”." | screen | 10-C1 |
| 3 | Reports | `native/App/Ledger/Features/Reports/ReportsView.swift` | grep `drawing: .document` | `.emptyReports` | no stored week report yet | The first report arrives at the end of your first full week. | none | none | screen | 10-C1 |
| 4 | Season Pass: collection tab | `native/App/Ledger/Features/Season/SeasonView.swift` | grep `Rewards you claim from the pass stand here.` | `.emptySeason` | `collection.isEmpty` (`SeasonView.swift:211`) | Rewards you claim from the pass stand here. | none | none | card under the collection tab | 10-C1 |
| 5 | Cabinet | `native/App/Ledger/Features/Store/CabinetView.swift` | grep `Pieces from boxes, the Season Pass and auctions stand here.` | `.emptyCabinet` | the player owns no piece | Pieces from boxes, the Season Pass and auctions stand here. | "Open the Store": `store.selectTab(.custom)` | none | screen | 10-C1 |
| 6 | Company: Team | `native/App/Ledger/Features/Companies/CompanyTeam.swift` | grep `drawing: .emptyTeam` (placed by 7b-B) | `.emptyTeam` | the company has no staff | Hire the people the business needs to open and serve customers. | "Hire": the `hiring = true` closure 7b-B wrote | none | card in the wall's place | 10-C2 |
| 7 | Company: hiring, applicants | `native/App/Ledger/Features/Companies/HireWorkersView.swift` | grep `drawing: .emptyApplicants` | `.emptyApplicants` | the search is out and no applicant has replied | Your search is out. Replies arrive over the next days. | none | none | card | 10-C2 |
| 8 | Company: volume contracts | `native/App/Ledger/Features/Companies/CompanyContracts.swift` | grep `drawing: .emptyContracts` | `.emptyContracts` | the company has no volume contract | None yet. Offers from business customers arrive in the Inbox. | none | none | card | 10-C2 |
| 9 | Company: projects | `native/App/Ledger/Features/Companies/CompanyProjects.swift` | grep `drawing: .emptyProjects` | `.emptyProjects` | no project (and the other 7b-H cases) | No project yet. Buy land, wait for zoning, build, then sell. | "Start a project": `showStart = true` (7b-H) | none | card | 10-C2 |
| 10 | Company: licences | `native/App/Ledger/Features/Companies/PaperSignSheet.swift` | grep -rn `drawing: .emptyLicences` in `Features/Companies` | `.emptyLicences` | the business has no licence it can add | This business has no licences to add. | none | none | sheet content | 10-C2 |
| 11 | Company: equipment | `native/App/Ledger/Features/Companies/CompanyEquipment.swift` | grep `No equipment yet` | `.emptyEquipment` | the company owns no machine or vehicle | No equipment yet. Machines you buy in TechPro work here. | "Open TechPro": the action 7a-H wrote (`store.openApp(.techPro)`) | none | screen | 10-C2 |
| 12 | Company: new-car showroom | `native/App/Ledger/Features/Companies/CarDealerSection.swift` | grep `The showroom is empty` | `.emptyShowroom` | no car on the lot | The showroom is empty. Order cars and they arrive on the lot. | "Order cars": the action 7a-J1 wrote | none | card | 10-C2 |
| 13 | Company: used-car yard | `native/App/Ledger/Features/Companies/UsedCarYardView.swift` | grep `The yard is empty` | `.emptyYard` | no car in the yard | The yard is empty. Buy cars in Marketplace to sell them here. | "Buy cars in Marketplace": the action 7a-J2 wrote | none | card | 10-C2 |
| 14 | Company: fish farm pens | `native/App/Ledger/Features/Companies/CompanyEnergy.swift` | grep `No fish in the pens` | `.emptyPens` | `CompanySalmon` has no cohort | No fish in the pens. Stock a pen and the fish grow week by week. | none | none | card | 10-C2 |
| 15 | Company page: company no longer exists | `native/App/Ledger/Features/Companies/CompanyDetailView.swift` | every `This company no longer exists` call in `Features/Companies` (grep) | `.emptyCompanyGone` | the route's company id is not in `engine.state.companies` (sold, closed and removed, or merged) | This company no longer exists. | "Back": `dismiss()` (as 7a-C wrote) | none | screen | 10-C2 |
| 16 | Company: Sales, no product | `native/App/Ledger/Features/Companies/CompanySales.swift` | the branch where `items.isEmpty` (`CompanySales.swift:23` reads `items`) | `.emptyProducts` | the company sells no product or service | Nothing on sale yet. Add a product or service to start taking money. | "Add a product": the same closure the Sales tab's own add button runs (grep `NewItemSheet(` in the file and use the `@State` that presents it) | none | card in the product list's place | 10-C2 |
| 17 | Company: business customers | `native/App/Ledger/Features/Companies/CompanyCustomers.swift` | the branch where `info.accounts.isEmpty` (`CompanyCustomers.swift:110`) | `.emptyCustomers` | no business account | No business customers yet. Accounts open as your reputation grows. | none | none | card | 10-C2 |
| 18 | Group tab: one company | `native/App/Ledger/Features/Companies/GroupHome.swift` | grep `One company so far` | `.emptyGroup` | the player's group holds one company | One company so far. Found or buy another and it joins your group here. | "Add to group": `onAdd` (7c-E) | none | card | 10-C3 |
| 19 | Boardroom | `native/App/Ledger/Features/Companies/GroupBoardroom.swift` | grep `Nobody runs it but you.` and `This board no longer meets.` | `.emptyBoardroom` | the entity has no board members other than the player, or the board was dissolved | Nobody runs it but you. A board forms when you sell shares. | none | none | card in the table's place | 10-C3 |
| 20 | Chain: chain no longer exists | `native/App/Ledger/Features/Companies/ChainView.swift` | grep `This chain no longer exists.` | `.emptyNetwork` | the chain id is not found | This chain no longer exists. | "Back to Group": `dismiss()` (7c-G) | none | screen | 10-C3 |
| 21 | Franchises: no brand takes franchisees | `native/App/Ledger/Features/Companies/FranchiseBrandsView.swift` | grep `No brand takes franchisees right now.` | `.emptyFranchise` | `FranchisesView` has no brand open to franchisees | No brand takes franchisees right now. New brands open their doors each season. | none | none | screen | 10-C3 |
| 22 | Supply: nothing to supply | `native/App/Ledger/Features/Companies/CompanySupply.swift` | grep `Nothing to supply yet.` | `.emptySupply` | the company has no product or service that needs a supplier | Nothing to supply yet. Add a product or service and its suppliers show here. | none | none | card | 10-C3 |
| 23 | Startups tab: you run no startup | `native/App/Ledger/Features/Phone/StartupsYours.swift` | grep `You run no startup.` | `.emptyStartups` | the player runs no live startup (today `live.isEmpty`, `StartupsYours.swift:26`) | You run no startup. Put in seed money and other players can back it. | "Open a startup": `found` (7c-J) | loading: three `MBSkeletonCard(kind: .half)` while the market service loads; error: `MBEmptyState.error(retry:)` calling the same load | card | 10-C3 |
| 24 | Startups: your startup shares | `native/App/Ledger/Features/Phone/StartupsShares.swift` | grep `You hold no startup shares.` | `.emptyShares` | the player holds no startup share | You hold no startup shares. Back one under Browse. | "Browse": `part = .browse` (7c-K) | loading and error as row 23 | card | 10-C3 |
| 25 | Joint venture: partners | `native/App/Ledger/Features/Companies/JointVenturePartners.swift` | grep `You own it alone.` | `.emptyPartners` | the company has no partner | You own it alone. Invite a friend to take a share. | "Invite a friend": `invite` (7c-F) | when the player has no friend the 7c-F text "Add a friend first." keeps `emptyPartners` with its "Find friends" action | card | 10-C3 |
| 26 | Bank: statements | `native/App/Ledger/Features/Phone/BankStatementsTab.swift` | grep `No movements kept for this period.` | `.emptyStatements` | no movement in the chosen period | No movements kept for this period. | none | a search with no match: `.nothingFound` (8a-E) | card | 10-C4 |
| 27 | Bank: loans | `native/App/Ledger/Features/Phone/BankView.swift` | grep `You owe nothing.` | `.emptyLoans` | no open loan | You owe nothing. Loans you take show here with what is left to pay. | none | none | card | 10-C4 |
| 28 | Activity | `native/App/Ledger/Features/Phone/ActivityView.swift` | grep `Nothing has moved yet.` | `.emptyActivity` | no movement recorded | Nothing has moved yet. Sales, wages and tax are listed as they happen. | none | no match: `.nothingFound` (8a-G) | screen | 10-C4 |
| 29 | Desk | `native/App/Ledger/Features/Phone/DeskApp.swift` | grep `Nothing on the desk today.` and `The Desk opens after a few weeks of trading.` | `.emptyDesk` | no question today, or the Desk is not open yet | Nothing on the desk today. Come back tomorrow. | none | the not-yet-open case keeps its 8a-H text with `emptyDesk` | screen | 10-C4 |
| 30 | News | `native/App/Ledger/Features/Phone/NewsView.swift` | grep `No news yet.` and `No front page yet.` | `.emptyNews` | no headline yet, or no front page yet | No news yet. Headlines appear as the weeks go by. | none | player news loading: `MBSkeletonCard(kind: .wide)` x3; player news error: `MBEmptyState.error(retry:)` (8a-I) | screen | 10-C4 |
| 31 | Reviews | `native/App/Ledger/Features/Phone/CompetitionReviews.swift` | grep `No reviews yet.` and `Reviews arrive once a business is open` | `.emptyReviews` | no review for the chosen business | No reviews yet. Customers write once they have bought. | none | none | card | 10-C4 |
| 32 | AirStay: your rentals | `native/App/Ledger/Features/Phone/AirStayApp.swift` | grep `None of your companies rents a place.` | `.emptyRentals` | no company rents premises | None of your companies rents a place. | "Explore places": `tab = .explore` (8b-B) | none | screen | 10-C5 |
| 33 | TechPro: basket | `native/App/Ledger/Features/Phone/TechProApp.swift` | grep `Your basket is empty.` | `.emptyBasket` | the basket holds nothing | Your basket is empty. | "Go to the store": `step = .browse; tab = .store` (8b-C) | none | screen | 10-C5 |
| 34 | Atlas: policies | `native/App/Ledger/Features/Phone/AtlasApp.swift` | grep `Start a company to insure it.` | `.emptyPolicies` | no company to insure | Start a company to insure it. | none | none | screen | 10-C5 |
| 35 | Luxury: vault | `native/App/Ledger/Features/Phone/LuxuryVault.swift` | grep `What you buy in the showroom is kept here.` | `.emptyVault` | the vault holds no piece | What you buy in the showroom is kept here. | "Open the showroom": `tab = .showroom` (8b-E) | none | screen | 10-C5 |
| 36 | Marketplace: your listings | `native/App/Ledger/Features/Phone/MarketplaceApp.swift` | grep `Buy something here, or move a vehicle or machine in from a company.` (also in `MarketplacePlayers.swift`) | `.emptyMarketplace` | the player has nothing listed or stored | Buy something here, or move a vehicle or machine in from a company. | none | players tab loading: `MBSkeletonCard(kind: .half)` x4; error: `MBEmptyState.error(retry:)` | screen | 10-C5 |
| 37 | Auctions | `native/App/Ledger/Features/Store/AuctionsApp.swift` | grep `No auctions are running right now.` | `.emptyAuctions` | no lot is running | No auctions are running right now. Check back soon. | none | loading: `MBSkeletonCard(kind: .half)` x4 while lots load; error: `MBEmptyState.error(retry:)` | screen | 10-C5 |
| 38 | Market: Invest | `native/App/Ledger/Features/Market/MarketInvest.swift` | the branch where `p.positions.isEmpty` (today `MarketInvest.swift:45-46`; 8c-F replaced it, grep `MBEmptyState(` in the file) | `.emptyPortfolio` | the player holds no share, fund or saving | You hold no shares or funds yet. Pick one under Overview to invest. | none | none | card | 10-C5 |
| 39 | Market: Exchange orders | `native/App/Ledger/Features/Market/MarketExchange.swift` | the branch where `orders.isEmpty` (today `MarketExchange.swift:160-161`) | `.emptyExchange` | no open order | No open orders. Leave one on a share; it settles at the day's close. | none | loading: `MBSkeletonCard(kind: .fit)` x5 (52 pt rows) while the live book loads; error: `MBEmptyState.error(retry:)` (8c-D) | card | 10-C5 |
| 40 | Friends | `native/App/Ledger/Features/Online/FriendsScreen.swift` | the branch where the friends `list.isEmpty` (today `FriendsScreen.swift:147`; 8c-K replaced it, grep `MBEmptyState(` in the file) | `.emptyFriends` | the player has no friend | No friends yet. Add a friend by name to race and trade. | "Add a friend": focuses the name field the screen already has (`@FocusState` 8c-K uses) | loading: `MBSkeletonCard(kind: .fit)` x5 while `OnlineSession` loads; signed out: the 8c-K sign-in card; error: `MBEmptyState.error(retry:)` | card | 10-C5 |

The shared set for every other screen (decision 10.1, "smaller screens use one shared set of three components") is DESIGN 6.12 exactly: `MBEmptyState` with one of the three shared drawings (`MBEmptyState.nothingYet` with `MBIcon.emptyTray`, `MBEmptyState.nothingFound` with `MBIcon.emptySearch`, `MBEmptyState.error` with `MBIcon.brokenLink`), `MBSkeletonCard` while loading, and `MBLockedCard` for a locked feature.

### Reference R2. The 35 new empty-state drawings

The five drawings of 7b-A (`emptyTeam`, `emptyApplicants`, `emptyContracts`, `emptyProjects`, `emptyLicences`) are kept as written there. The 35 below are NEW `MBIcon` cases whose `glyph` is the path given, as a `static let` of the same name on `enum MBGlyph`. Every path is in a 120 x 80 unit box (checked: every point lies inside it), uses only absolute M, L, H, V, C, A and Z, and is stroked at `MB.Stroke.icon` with round caps and joins. A full circle is written as two half arcs (`M cx-r cy A r r 0 1 0 cx+r cy A r r 0 1 0 cx-r cy`).

| Case | Picture | Path (120 x 80 units, absolute M, L, H, V, C, A, Z) |
|---|---|---|
| `.emptyHome` | a shopfront with an awning and an open door | `M20 70 H100 M28 70 V34 H92 V70 M24 34 L30 20 H90 L96 34 Z M36 20 V34 M48 20 V34 M60 20 V34 M72 20 V34 M84 20 V34 M52 70 V48 H68 V70 M36 44 H46 V56 H36 Z M74 44 H84 V56 H74 Z` |
| `.emptyInbox` | an envelope with a check mark | `M18 20 H102 V66 H18 Z M18 20 L60 46 L102 20 M48 58 L55 64 L70 50` |
| `.emptyReports` | a closed ledger with a ribbon | `M30 12 H86 A4 4 0 0 1 90 16 V64 H34 A4 4 0 0 1 30 60 Z M30 60 A4 4 0 0 1 34 56 H90 M42 24 H78 M42 32 H70 M76 64 V76 L80 72 L84 76 V64` |
| `.emptySeason` | a rail with three empty nodes and a flag at the end | `M12 50 H92 M19 50 A5 5 0 1 0 29 50 A5 5 0 1 0 19 50 M43 50 A5 5 0 1 0 53 50 A5 5 0 1 0 43 50 M67 50 A5 5 0 1 0 77 50 A5 5 0 1 0 67 50 M104 50 V22 M104 22 H116 L112 28 L116 34 H104` |
| `.emptyCabinet` | three empty arched niches on a shelf | `M14 70 V30 A12 12 0 0 1 38 30 V70 Z M48 70 V30 A12 12 0 0 1 72 30 V70 Z M82 70 V30 A12 12 0 0 1 106 30 V70 Z M10 74 H110` |
| `.emptyEquipment` | a spanner beside a closed box | `M18 68 L40 46 M35 41 A10 10 0 1 1 45 51 M62 38 H102 V70 H62 Z M62 38 L70 30 H110 L102 38 M102 70 L110 62 V30` |
| `.emptyShowroom` | a car outline on a floor line | `M16 58 V48 L30 46 L40 34 H78 L92 46 L104 48 V58 Z M28 58 A7 7 0 1 0 42 58 M78 58 A7 7 0 1 0 92 58 M58 34 V46 M10 72 H110` |
| `.emptyYard` | four empty parking bays | `M10 70 H110 M20 70 V30 M46 70 V30 M72 70 V30 M98 70 V30 M10 30 H110 M30 50 H36 M56 50 H62 M82 50 H88` |
| `.emptyPens` | a round pen seen from above, a wave above it | `M20 46 A40 14 0 1 0 100 46 A40 14 0 1 0 20 46 M34 46 A26 8 0 1 0 86 46 A26 8 0 1 0 34 46 M46 20 C50 16 54 16 58 20 C62 24 66 24 70 20 C74 16 78 16 82 20` |
| `.emptyCompanyGone` | a shopfront with the shutter down | `M22 70 V26 H98 V70 M18 26 H102 M28 34 H92 M28 42 H92 M28 50 H92 M28 58 H92 M28 66 H92 M10 70 H110` |
| `.emptyProducts` | a price tag with a blank line | `M28 18 H64 L92 46 L64 74 H28 Z M40 32 A4 4 0 1 0 48 32 A4 4 0 1 0 40 32 M40 54 H70` |
| `.emptyCustomers` | a counter with a service bell | `M14 62 H106 M20 62 V72 M100 62 V72 M46 62 A14 14 0 0 1 74 62 M60 48 V42 M55 42 H65` |
| `.emptyGroup` | one tall building between two empty plots | `M50 70 V26 H70 V70 M56 34 H64 M56 44 H64 M56 54 H64 M18 70 V40 H38 V70 M82 70 V40 H102 V70 M10 70 H110` |
| `.emptyBoardroom` | a table from above with two empty chairs | `M30 30 H90 A10 10 0 0 1 100 40 V44 A10 10 0 0 1 90 54 H30 A10 10 0 0 1 20 44 V40 A10 10 0 0 1 30 30 Z M54 12 H66 V22 H54 Z M54 62 H66 V72 H54 Z` |
| `.emptyNetwork` | one node with three dashed lines going nowhere | `M54 40 A6 6 0 1 0 66 40 A6 6 0 1 0 54 40 M66 40 H82 M88 40 H94 M100 40 H106 M56 35 L46 23 M42 18 L38 13 M56 45 L46 57 M42 62 L38 67` |
| `.emptyFranchise` | two identical shopfronts joined by an arrow | `M14 70 V40 H48 V70 M10 40 L18 30 H44 L52 40 M72 70 V40 H106 V70 M68 40 L76 30 H102 L110 40 M55 54 H65 M61 50 L65 54 L61 58` |
| `.emptySupply` | a crate on a pallet with an arrow leaving | `M30 34 H70 V64 H30 Z M30 44 H70 M24 70 H76 M28 64 V70 M50 64 V70 M72 64 V70 M80 49 H104 M98 43 L104 49 L98 55` |
| `.emptyStartups` | a drawing compass over a blank sheet | `M24 26 H96 V72 H24 Z M60 14 L44 58 M60 14 L76 58 M52 38 H68 M57 11 A3 3 0 1 0 63 11 A3 3 0 1 0 57 11` |
| `.emptyShares` | a share certificate with a seal | `M26 16 H84 L94 26 V66 H26 Z M84 16 V26 H94 M38 32 H82 M38 40 H74 M60 56 A6 6 0 1 0 72 56 A6 6 0 1 0 60 56` |
| `.emptyPartners` | two people side by side | `M26 32 A10 10 0 1 0 46 32 A10 10 0 1 0 26 32 M18 62 C18 50 54 50 54 62 M74 32 A10 10 0 1 0 94 32 A10 10 0 1 0 74 32 M66 62 C66 50 102 50 102 62` |
| `.emptyStatements` | a ruled ledger page with an empty total box | `M28 10 H92 V70 H28 Z M28 22 H92 M40 10 V70 M46 32 H84 M46 40 H84 M46 48 H84 M62 58 H84 V66 H62 Z` |
| `.emptyLoans` | a closed ring with a check (nothing owed) | `M40 40 A20 20 0 1 0 80 40 A20 20 0 1 0 40 40 M50 40 L57 47 L71 33` |
| `.emptyActivity` | a flat dashed line on an axis | `M14 62 H106 M14 18 V62 M24 50 H38 M44 50 H58 M64 50 H78 M84 50 H98` |
| `.emptyDesk` | a desk with a lamp and a closed notebook | `M12 46 H108 M20 46 V72 M100 46 V72 M70 46 V40 H90 V46 M80 40 L74 22 L88 14 M86 14 L96 22 M40 40 H60 V46 H40 Z` |
| `.emptyNews` | a folded newspaper | `M24 16 H96 V68 H24 Z M24 16 L20 20 V64 L24 68 M34 26 H86 M34 34 H58 M34 42 H58 M34 50 H58 M66 34 H86 V54 H66 Z` |
| `.emptyReviews` | a speech bubble with three dots | `M22 18 H98 V54 H52 L38 66 V54 H22 Z M44 36 A3 3 0 1 0 50 36 A3 3 0 1 0 44 36 M57 36 A3 3 0 1 0 63 36 A3 3 0 1 0 57 36 M70 36 A3 3 0 1 0 76 36 A3 3 0 1 0 70 36` |
| `.emptyRentals` | a key | `M24 40 A12 12 0 1 0 48 40 A12 12 0 1 0 24 40 M48 40 H96 M86 40 V50 M76 40 V48` |
| `.emptyBasket` | an empty basket | `M18 36 H102 L94 68 H26 Z M36 36 L50 14 M84 36 L70 14 M40 46 V58 M60 46 V58 M80 46 V58` |
| `.emptyPolicies` | a shield with a plus | `M60 10 L86 18 V38 C86 54 76 66 60 72 C44 66 34 54 34 38 V18 Z M60 28 V52 M48 40 H72` |
| `.emptyVault` | a vault door with its wheel | `M24 14 H96 V70 H24 Z M44 42 A16 16 0 1 0 76 42 A16 16 0 1 0 44 42 M60 26 V32 M60 52 V58 M44 42 H50 M70 42 H76` |
| `.emptyMarketplace` | a market stall with an awning | `M16 30 H104 L98 18 H22 Z M22 30 V70 M98 30 V70 M22 50 H98 M40 50 V70 M80 50 V70` |
| `.emptyAuctions` | a gavel and its block | `M30 70 H70 M38 70 V62 H62 V70 M46 46 L72 20 L84 32 L58 58 Z M78 26 L98 46` |
| `.emptyPortfolio` | a pie with one slice lifted out | `M56 16 A24 24 0 1 0 80 40 H56 Z M64 10 A24 24 0 0 1 88 34 H64 Z` |
| `.emptyExchange` | two empty order columns | `M20 16 H56 V68 H20 Z M64 16 H100 V68 H64 Z M28 28 H48 M28 38 H44 M72 28 H92 M72 38 H88` |
| `.emptyFriends` | one person and a plus | `M30 30 A10 10 0 1 0 50 30 A10 10 0 1 0 30 30 M22 62 C22 48 58 48 58 62 M78 36 V52 M70 44 H86` |

### Reference R3. Sweep rules: what each one-off becomes

Apply these to every finding of the guard (R4) in the files a package owns. Where a rule names a size band, the band is closed on both ends and ties round up (more space, per decision 1.1b).

R3.1 Text. Every `Text` gets exactly one `mbText(_:color:)`. Read the old size and decide whether the text shows a figure (digits, money, a percentage, a count) or words.

| Old size (pt) | Words: role | Figure: role |
|---|---|---|
| 9 to 11.5 | `micro` (11). Uppercase and tracked: `caption` in sentence case (rule 1.2.4), except inside `MBTag`, `MBSeal` and the picture-band kind line, which use `overline` | `smallFigure` |
| 12 to 12.5 | `caption` | `smallFigure` |
| 13 to 13.5 | `buttonS` inside a button or chip, else `caption` | `smallFigure` |
| 14 to 14.5 | weight 600 and above: `name`; else `body` | `rowFigure` |
| 15 to 16.5 | weight 600 and above: `bodyStrong`; else `body`; inside a button `button` | `rowFigure` |
| 17 to 19 | `cardTitle` | `rowFigure` |
| 20 to 24 | `screenTitle` | `cardFigure` |
| 25 to 33 | `momentTitle` only on a moment, alarm or recap stage; elsewhere `screenTitle` | `bigFigure` |
| 34 to 44 | `momentTitle` | `heroFigure` (money through `MBMoney` or `MBRollingFigure`) |
| 45 and above | `momentTitle` | `displayFigure` on a stage; `heroFigure` elsewhere |

- `.font(.title)`, `.font(.headline)` and the other text styles map by their default sizes (largeTitle 34, title 28, title2 22, title3 20, headline 17 semibold, subheadline 15, body 17, callout 16, footnote 13, caption 12, caption2 11) through the same table.
- `design: .serif`, `.rounded`, `.monospaced`: delete; a figure keeps tabular digits through its figure role (DESIGN 3.4).
- Colour: keep the old colour's meaning through R3.2; when the old text used the role's default colour, pass no `color:`.
- Money text built by hand (`store.money(...)`, `cur.tidy...` inside `Text`) becomes `MBMoney(amount:currency:role:kind:)` with the role above.
- An `Image(systemName:)` sized with `.font(.system(size:))` becomes `MBIconView(<MBIcon case>, size:, color:)`: size up to 18 is `MB.Icon.s`, 19 to 24 `MB.Icon.m`, 25 and above `MB.Icon.l`. The case is the one whose `symbol` equals the old symbol name (10-A step 6 adds every case the sweep needs).

R3.2 Colour.

1. A hex value that appears in a token table of DESIGN.md section 2 becomes that token (for example `0xD6B889` is `MB.brass`, `0xF3F0E9` is `MB.ink`).
2. A rarity hue becomes `MBRarity.<case>.color` (`.vivid` under `Features/Store` and in the box opening).
3. A phone app's own tint becomes `PhoneApp.<case>.mbAccent.color`, read as `@Environment(\.mbAccent).color` inside that app; a World room's tint becomes `MBAccent.civic`, `.pledge`, `.ballot`, `.oval`, `.shadow` or `.docket`.
4. Any other hex: convert to HSL and pick by meaning. Text or an icon: lightness at least 85% gives `MB.ink`, 60% to 84% gives `MB.inkSoft`, below 60% gives `MB.inkFaint`. A fill behind content: `mbCard()` (a card), `mbWell()` (an inset), `MB.well` (a flat chip or track). A coloured accent: hue 25 to 55 degrees with saturation at least 30% gives `MB.brass` (text) or `MB.litBrass` (a filled main action); hue 90 to 170 gives `MB.gain`; hue 0 to 15 or 340 to 360 gives `MB.loss`; hue 16 to 24 or 40 to 50 with saturation at least 70% gives `MB.caution`; hue 190 to 250 gives `MB.info`; saturation below 15% gives `MB.inkFaint` (text) or `MB.hair` (a line). A green or red that is decoration and not a gain or loss becomes `MB.brass` (rule 2.5: meaning colours carry meaning only).
5. `Color.white` and `.white`: text or icon `MB.ink`; a highlight line or a glare with opacity up to 0.10 `MB.cardTopLight`; a sheen band `MB.sheen`; a fill `MB.well`.
6. `Color.black` and `.black`: a dim behind a sheet or stage `MB.scrim`; a shadow colour: delete the shadow and use `mbLift` (R3.5); text or an icon on lit brass `MB.brassInk`; a fill `MB.ground` (screens get it from `mbScreen`, so usually delete it).
7. `Color.red`, `.green`, `.orange`, `.blue`, `.gray`, `.secondary`, `.primary`: `MB.loss`, `MB.gain`, `MB.caution`, `MB.info`, `MB.inkFaint`, `MB.inkSoft`, `MB.ink`.
8. `Color(red:green:blue:)` and `UIColor(red:...)`: as rule 4.

R3.3 Corner radii (DESIGN 4.2; roles, not values). A card of any kind: `MB.Radius.card`. A stage card, a sheet, a receipt: `MB.Radius.stage`. An inset well inside a card: `MB.Radius.well`. A field, a segmented track, a stepper, an app icon at 60 pt, a zoom source: `MB.Radius.control`. A thumb inside a segmented control, a pill of fixed height 22: `MB.Radius.thumb`. A bar slot, a picture thumbnail up to 64 pt: `MB.Radius.slot`. A term capsule or a progress track: `MB.Radius.tick`. A shape whose radius is half its height: `Capsule()`. Radius 0: delete the clip (use `Rectangle()` where a shape is required). When the role is not obvious from the view, pick by the old value: 22 and above `card`, 16 to 21 `well`, 12 to 15 `control`, 9 to 11 `thumb`, 5 to 8 `slot`, 1 to 4 `tick`. Every corner is `style: .continuous`. A Store corner of 4 is a card: `MB.Radius.card` (decision 9.1).

R3.4 Spacing and padding (DESIGN 4.1). `spacing: 0` stays. Any other number, in `spacing:`, `.padding(_:)`, `.padding(_:_:)` or `EdgeInsets`, becomes the nearest `MB.Space` token, ties rounding up: 1 to 3 `xxs`, 4 to 5 `xs`, 6 to 9 `s`, 10 to 11 `gutter`, 12 to 14 `m`, 15 to 20 `l`, 21 to 28 `xl`, 29 and above `xxl`. Exceptions decided here: horizontal page margins of any value become `MB.Space.page`; the gap between cards in a grid or a card stack becomes `MB.Space.gutter`; the gap between sections on a scrolling page becomes `MB.Space.xl`; a bottom inset for the tab bar becomes `MB.Space.tabBarClearance`. A measured size of a part (a 52 pt dial, a 7 pt dot) moves into a `private static let` of its component with a name (`dialSize`), never a number at a call site.

R3.5 Depth. `.shadow(...)` on a card or panel: delete and use `mbLift(.card)` on its background (one lift per surface, DESIGN 4.4); on floating chrome `mbLift(.chrome)`; on text or an icon: delete (a glow exists only for the one thing DESIGN names per screen). `.blur(radius:)` on anything larger than 64 x 64: delete; a soft glow becomes a `RadialGradient` of the same colour to clear. Every `Material`: delete and use the chrome gradient (`MB.chromeTop` to `MB.chromeBottom`) or `mbCard()`. `glassEffect` and `GlassEffectContainer` exist only inside `Design/Surfaces/` and `Design/Components/` (decision 1.1b); a feature file that uses them directly calls the surface recipe instead.

R3.6 Stock controls (DESIGN 1.2 rule 2, 6.13).

| Found | Becomes |
|---|---|
| `Toggle(` | `MBSwitch(isOn:)` with its label as a `Text` beside it, `mbText(.body)` |
| `Picker(` with 2 to 5 choices | `MBSegmented(selection:items:style: .tabs)` |
| `Picker(` with 6 or more choices, `Menu {` / `Menu(` | a row of `MBChip(title:icon:isSelected:)` in a horizontal `ScrollView` when the choices are short labels; otherwise an `MBRow` that opens `mbSheet(detent: .fit)` listing the choices as `MBRow`s with a check on the chosen one |
| `Stepper(` | `MBStepper(value:range:)` |
| `Slider(` | `MBSlider(value:range:step:marks:)` |
| `ProgressView(value:)` | `MBRingGauge(value:label:tone:size:)` size 28, or a 4 pt capsule track (`MB.well`) with a `MB.litBrass` fill inside a row |
| `ProgressView()` (spinning) | in a button: the button style's `loading` state (three dots); a screen or list that waits: `MBSkeletonCard(kind:)` in the shape of what is coming |
| `List(` / `List {` | `MBScroll` with `MBRow`s inside `mbCard(lift: .flat)` |
| `.sheet(` | `mbSheet(...)` exactly as 2-G converted the other sites |
| `confirmationDialog(` | `mbConfirm($pending)` with a `PendingAction` |
| `PasteButton` | `Button("Paste") { text = UIPasteboard.general.string ?? text }.buttonStyle(MBQuietButtonStyle())` |
| `DisclosureGroup` | an `MBRow` with a trailing `MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)` rotated 90 degrees when open; the content shows under it with `cardIn`/`cardOut` |
| `.swipeActions(` | a trailing `MBRoundButton(icon:label:)` in the row |

R3.7 Old names. Each old name's replacement is the component whose "Replaces" line in DESIGN.md section 6 names it, or the token in DESIGN 2.10 and 2.11. The ones the sweep meets most:

| Old | New |
|---|---|
| `.textStyle(...)`, `.capsLabel(...)`, `.popupText(...)`, `TextStep` | `mbText(_:color:)` by R3.1 |
| `Theme.<token>` | DESIGN 2.10 |
| `OutsidePalette` fields (`P.ink`, `P.accent` and so on) | DESIGN 2.11 |
| `EmptyState(glyph:title:message:)` | `MBEmptyState.nothingYet(title:)` (or `.nothingFound` after a search or filter); `message` joins `title` as one sentence when both are short, else `message` is dropped |
| `LoadingState`, `.redacted(reason: .placeholder)` | `MBSkeletonCard(kind:)` |
| `NoteCard(text:glyph:)` used where a list is empty | `MBEmptyState.nothingYet(title: text)`; used as an information line inside a card: `Text(text).mbText(.caption, color: MB.inkSoft)` |
| `AcctNotice` | as `NoteCard` |
| `LockedBlock`, `LevelLockRow` | `MBLockedCard` (10-B) |
| `LedgerField`, `AmountField`, `popupField()`, `TypedPriceField`, `AcctSearchField` | `MBField(text:prefix:suffix:message:)` |
| `Glyph.<name>`, `LedgerGlyph`, `GlyphView`, `IconCircle` | `MBIconView(.<case>, size:, color:)`; the case comes from 10-A step 6 |
| `.confirmAction($x)` | `.mbConfirm($x)` |
| `.centerSheet(...)`, `.centerSheetTitle(...)`, `.centerSheetLocked(...)` | `mbSheet`, `mbSheetTitle`, `mbSheetLocked` as 2-G and 7b wrote them |
| `.glassSurface()`, `Card`, `LedgerSection`, `CardSection`, `MoreBlock`, `EntityCard` | `mbCard()` (`mbCard(lift: .flat)` inside a sheet or a list of more than 8) |
| `PressableStyle`, `AcctPressStyle` | `MBPressStyle` |
| `PrimaryButtonStyle`, `SecondaryButtonStyle`, `TertiaryButtonStyle` and aliases | `MBPrimaryButtonStyle`, `MBSecondaryButtonStyle`, `MBQuietButtonStyle` |
| `Haptics.<x>()`, `SoundCues` | the mapping table of 2-C (H1 to H9) and `MBSound.play` |
| `CountedFigure`, `RollingMoney`, `LiveFigure`, `moneyFlash` | `MBRollingFigure(value:currency:role:kind:)` |
| `Motion.sleep(_:)`, `Motion.elapsed(_:since:)` | `MBMotion.sleep(_:)`, `MBMotion.elapsed(_:since:)` (10-E1 step 2 does this rename everywhere at once; D packages leave these two alone) |

### Reference R4. The guard: `native/tools/ci/design-guard.py`

The rules. In this table `\|` stands for `|` (a table cell cannot hold a bare pipe); the exact strings are in the script of 10-F1 step 2. Paths are relative to `native/App/Ledger`. "Allowed in" lists the only places the pattern may appear; a path ending in `/` is a folder. A line whose code part (the text before `//`) is empty is skipped.

| Rule id | Pattern (Python `re`) | Allowed in |
|---|---|---|
| `font-system` | `\bFont\.system\(\|\.font\(\s*\.system\(\|\.system\(size:` | `Design/Icons/MBIcon.swift` |
| `font-custom` | `\bFont\.custom\(\|UIFont\(name:\|UIFont\.systemFont\(` | `Design/Type/` |
| `font-design` | `design:\s*\.(serif\|rounded\|monospaced)` | nowhere |
| `font-textstyle` | `\.font\(\s*\.(largeTitle\|title\|title2\|title3\|headline\|subheadline\|body\|callout\|footnote\|caption\|caption2)\b` | nowhere |
| `color-hex` | `\bColor\(hex:` | `Design/` |
| `color-rgb` | `\bColor\(red:\|UIColor\(red:\|Color\(\.sRGB` | `Design/Tokens/` |
| `color-bw` | `\bColor\.(white\|black)\b\|\.(foregroundStyle\|foregroundColor\|fill\|background\|tint\|stroke)\(\s*\.(white\|black)\b` | `Design/` |
| `color-system` | `\bColor\.(red\|green\|blue\|orange\|yellow\|purple\|pink\|gray\|mint\|teal\|cyan\|indigo\|brown\|primary\|secondary)\b\|\.(foregroundStyle\|foregroundColor\|tint)\(\s*\.(red\|green\|blue\|orange\|yellow\|purple\|pink\|gray\|primary\|secondary)\b` | nowhere |
| `radius-number` | `cornerRadius:\s*[0-9]` | `Design/` |
| `padding-number` | `\.padding\(\s*[0-9]\|\.padding\(\s*\.[A-Za-z]+\s*,\s*[0-9]\|\.padding\(\s*\[[^\]]*\]\s*,\s*[0-9]\|EdgeInsets\(top:\s*[0-9]` | `Design/` |
| `spacing-number` | `spacing:\s*([1-9]\|0\.[0-9]*[1-9])` | `Design/` |
| `shadow` | `\.shadow\(` | `Design/` |
| `blur` | `\.blur\(` | `Design/` |
| `material` | `\.(ultraThin\|thin\|regular\|thick\|ultraThick\|bar)Material\b\|\bMaterial\.` | nowhere |
| `glass-effect` | `\.glassEffect\(\|GlassEffectContainer` | `Design/Surfaces/`, `Design/Components/` |
| `sf-symbol` | `\bImage\(systemName:\|UIImage\(systemName:\|systemImage:` | `Design/Icons/MBIcon.swift` |
| `image-load` | `UIImage\(named:\|UIImage\(contentsOfFile:\|preparingForDisplay\(\)` | `Design/Art/` |
| `animation-literal` | `withAnimation\(\s*\.\|\.animation\(\s*\.(easeIn\|easeOut\|easeInOut\|linear\|spring\|bouncy\|smooth\|snappy\|interactiveSpring\|interpolatingSpring\|default)\b\|\bAnimation\.(easeIn\|easeOut\|easeInOut\|linear\|spring\|bouncy\|smooth\|snappy)\(` | `Design/Motion/` |
| `haptic-api` | `UI(Impact\|Notification\|Selection)FeedbackGenerator\|\.sensoryFeedback\(\|CHHapticEngine` | `Design/Feel/` |
| `sound-api` | `AudioServicesPlaySystemSound\|AVAudioPlayer\(\|AVAudioEngine\(` | `Design/Sound/` |
| `stock-control` | `\bToggle\(\|\bPicker\(\|\bMenu\s*[({]\|\bStepper\(\|\bSlider\(\|\bProgressView\b\|\bList\s*[({]\|\.sheet\(\|confirmationDialog\(\|\bPasteButton\b\|\bDisclosureGroup\b\|\.swipeActions\(` | nowhere |
| `motion-read` | `accessibilityReduceMotion\|isReduceMotionEnabled\|isLowPowerModeEnabled` | `Design/Motion/MBMotion.swift`, `Design/ReduceMotionSource.swift` |
| `store-object` | `@EnvironmentObject\s+(private\s+)?var\s+store\b\|\.environmentObject\(\s*store\s*\)` | nowhere |
| `store-heading` | `\.(tell\|show)\(\s*"(Done\|Problem)"` | nowhere |
| `legacy-name` | `\bTheme\.\|\bTextStep\b\|\.textStyle\(\|\.capsLabel\(\|\.popupText\(\|\bHaptics\.\|\bSoundCues?\b\|\bOutsidePalette\b\|\.outsideScreen\(\|\.appScreen\(\|\.ledgerBackground\(\|\.centerSheet\(\|\.confirmAction\(\|\bPressableStyle\b\|\bCountedFigure\b\|\bLedgerGlyph\b\|\bGlyphView\b\|\bGlyph\.\|\bEmptyState\(\|\bLoadingState\(\|\bNoteCard\(\|\bAcctNotice\(\|\bLockedBlock\b\|\bLedgerField\(\|\.glassSurface\(\|\.elevation\(\|\bMotion\.` | nowhere |

The `legacy-name` alternative `\bMotion\.` does not match `MBMotion.` (no word boundary between `B` and `M`), and `\bGlyph\.` does not match `MBGlyph.`.

Files that must not exist (rule id `gone-file`), relative to `native/App/Ledger`: every file of the first table of DESIGN 15.3 (`Design/Theme.swift`, `Design/OutsidePalettes.swift`, `Design/AccountPalettes.swift`, `Design/NewLook.swift`, `Design/ButtonSystem.swift`, `Design/Glass.swift`, `Design/Components.swift`, `Design/Motion.swift`, `Design/MotionFinance.swift`, `Design/OrgMotion.swift`, `Design/Haptics.swift`, `Design/SoundCues.swift`, `Design/PopupStyle.swift`, `Design/PopupSystem.swift`, `Design/CenterSheet.swift`, `Design/PopupHost.swift`, `Design/PopupQueue.swift`, `Design/PopupEntrance.swift`, `Design/PopupSizing.swift`, `Design/PopupStack.swift`, `Design/PopupKit.swift`, `Design/GamePopup.swift`, `Design/ConfirmPopup.swift`, `Design/PopupGallery.swift`, `Design/Celebration.swift`, `Design/ScreenKit.swift`, `Design/ScreenBackdrop.swift`, `Design/AppLaunchSplash.swift`, `Design/CountedFigure.swift`, `Design/HeldValue.swift`, `Design/ArrowAmount.swift`, `Design/LiveSparkline.swift`, `Design/LedgerCharts.swift`, `Design/LedgerSlider.swift`, `Design/StepperPill.swift`, `Design/ShopControls.swift`, `Design/BudgetControls.swift`, `Design/TypedPriceField.swift`, `Design/InfoSheetButton.swift`, `Design/FinanceKit.swift`, `Design/PhoneKit.swift`, `Design/MoreKit.swift`, `Design/OverviewKit.swift`, `Design/SystemKit.swift`, `Design/SettingsTable.swift`, `Design/GroupComponents.swift`, `Design/StructureKit.swift`, `Design/ListingKit.swift`, `Design/TeamComponents.swift`, `Design/SegmentPager.swift`, `Design/TabPager.swift`, `Design/CoachMarks.swift`, `Design/GuideMarks.swift`, `Design/NewMarker.swift`, `Design/PlayerCard.swift`, `Design/ProfileBadges.swift`, `Design/UnlockKit.swift`, `Design/DocumentViewer.swift`, `Design/PerfLog.swift`, `Design/BrandWords.swift`), plus `Design/ThumbnailView.swift`, `Features/Phone/OutsideChrome.swift`, `Features/Cosmetics/CosmeticsUI.swift`, `Features/Reports/MorningBriefing.swift`, `Features/Reports/DayCloseView.swift`, `Features/Home/HomeDecisionButtons.swift`, `Features/Market/MarketTrade.swift`, `Features/Market/MarketLegacy.swift`, `Features/World/CivicHoldButton.swift`, `Core/CustomTab.swift`, `Core/CloudBackup.swift`, `Assets.xcassets/HomeBackdrop.imageset`, `Assets.xcassets/Store`, `Assets.xcassets/Art`.

The allow file `native/tools/ci/design-guard-allow.txt`: one exception per line as `<rule id> | <path> | <the source line with runs of whitespace collapsed to one space and trimmed>`, each preceded by a `#` comment line giving the reason. Line numbers are not used, so an edit elsewhere in the file does not break an entry. An entry that no longer matches any finding is stale and fails the run (so the list only shrinks). The list is empty at the end of 10-F2 unless 10-F2 step 3 adds an entry with the reason stated there.

### Reference R5. The deletion list

Every piece of dead code named in a map report (`map/*.md`), every type DESIGN.md 15.3 retires, and every leftover an earlier stage handed to this stage. "Verify gone" is defined under "Rules for every package". Line numbers are those of 30 November; earlier stages move code, so find each item by name.

| Id | What | Where today (30 Nov) | Named in | Action | Package |
|---|---|---|---|---|---|
| DL-01 | `SupplyCost`, `SupplyWords` (no call site) | `native/App/Ledger/Features/Companies/SupplyLineViews.swift:8, :27` | chain-franchise-supply | delete both structs | 10-D1 |
| DL-02 | `let active = all` (pointless alias) | `native/App/Ledger/Features/Companies/ChainSuppliers.swift:47` | chain-franchise-supply | delete the line, use `all` | 10-D1 |
| DL-03 | `.confirmAction($pending)` attached inside `if !all.isEmpty` (duplicate confirm host) | `native/App/Ledger/Features/Companies/ChainSuppliers.swift:75` | chain-franchise-supply | verify one `mbConfirm` per screen, attached outside the `if` | 10-D1 |
| DL-04 | `CompanyClub.Part.season` (never navigated) | `native/App/Ledger/Features/Companies/CompanyClub.swift:11, :56` | company-assets-items | verify gone; if present, delete the case and its branch | 10-D1 |
| DL-05 | `rule: n >= 0` (always true, stray rule) | `native/App/Ledger/Features/Companies/CompanyClub.swift:110` | company-assets-items | verify gone; if present, delete | 10-D1 |
| DL-06 | empty `MoreHeader` blurb | `native/App/Ledger/Features/Companies/CompanyClub.swift:23` | company-assets-items | verify gone; if present, delete | 10-D1 |
| DL-07 | `ForEach([p])` over one element | `native/App/Ledger/Features/Companies/CompanyProperties.swift:106` | company-assets-items | replace with the row itself | 10-D1 |
| DL-08 | `opens: .sheet` on rows that open a confirm | `native/App/Ledger/Features/Companies/CompanyProperties.swift:194` | company-assets-items | verify gone; if present, delete (the `opens:` argument goes with `SettingsTableRow`) | 10-D1 |
| DL-09 | `TeamCardGroup` (no caller) | `native/App/Ledger/Features/Companies/CompanyTeamRoster.swift:133` | company-people-contracts | delete | 10-D1 |
| DL-10 | `PersonCard`, `TeamInitials` (kept by 7b for other callers) | `native/App/Ledger/Features/Companies/CompanyTeamRoster.swift:9-51` | company-people-contracts, stage 7b | move remaining callers (`CompanyManagement`, `ThumbnailView`, `CompanyOtherSections`) to `MBPortrait`, then delete | 10-D1 |
| DL-11 | `counterValue` no-op | `native/App/Ledger/Features/Companies/ContractDiscussionView.swift:354` | company-people-contracts | verify gone; if present, delete | 10-D1 |
| DL-12 | `OpsSheet` enum with one case | `native/App/Ledger/Features/Companies/CompanyOperations.swift:28` | company-shell | replace with `@State private var showsStock = false` and one `if` | 10-D1 |
| DL-13 | `closing(cur)` called twice under complementary conditions | `native/App/Ledger/Features/Companies/CompanySettings.swift:21-22` | company-shell | one unconditional `closing(cur)` | 10-D1 |
| DL-14 | `CompanyCoverageScreen` unreachable (route `.ops(id, "Insurance and law firm")` produced nowhere) | `native/App/Ledger/Features/Companies/CompanyCoverage.swift:7; CompanyOperationsSheets.swift:25` | company-shell | grep `OpsPart.insurance` and `Insurance and law firm`: if no producer exists after 7a-I4, delete the file and the `.insurance` case | 10-D1 |
| DL-15 | `EmptyView()` fallbacks that would show a blank page | `native/App/Ledger/Features/Companies/CompanySectionScreen.swift:41; CompanyOperationsSheets.swift:22` | company-shell | replace with `MBEmptyState.nothingFound(title: "Nothing here", actionTitle: "Back", action: { dismiss() })` | 10-D1 |
| DL-16 | `zoomSource` on each company row (dead behind the flag) | `native/App/Ledger/Features/Companies/CompaniesView.swift:327` | company-shell, stage 2 | verify gone; if present, delete | 10-D1 |
| DL-17 | `BoardVoteLines`, `PopupChoiceRow` (no reference) | `native/App/Ledger/Features/Companies/GroupBoardroom.swift:364, :411` | group-ownership | verify gone; if present, delete | 10-D1 |
| DL-18 | `PlayerCompanyOffers`, `PlayerCompanyOfferSheet` (no reference) | `native/App/Ledger/Features/Companies/PlayerDealsViews.swift:149-383` | group-ownership | delete both | 10-D1 |
| DL-19 | `GroupAddDestination.club` (no menu row) | `native/App/Ledger/Features/Companies/GroupAddMenu.swift:8; GroupView.swift:50` | group-ownership | delete the case and the `case .club: ClubMarketView()` route (the club market is reached from the company page) | 10-D1 |
| DL-20 | `visibleSections` always returns every case (dead guard) | `native/App/Ledger/Features/Companies/GroupEntityPage.swift:18, :36` | group-ownership | inline `GroupSection.allCases`, delete the function and the dead `onChange` guard | 10-D1 |
| DL-21 | `countryName` declared and unused | `native/App/Ledger/Features/Companies/EntityAbroad.swift:65` | group-ownership | delete the binding | 10-D1 |
| DL-22 | stray `}            } else {` layout | `native/App/Ledger/Features/Companies/GroupView.swift:70` | group-ownership | put `} else {` on its own line | 10-D1 |
| DL-23 | `OrgMotion` pieces on chain rows (`OrgArrivals`, `OrgEdge`, `OrgConnector`, `OrgPin`) | `native/App/Ledger/Features/Companies/ChainView.swift:253, :314-317` | motion-feedback, chain-franchise-supply | verify gone; if present, delete (7c-G replaced them with `MBNetworkMap`) | 10-D1 |
| DL-24 | `BankPay.early` (no caller) | `native/App/Ledger/Features/Phone/BankMoveSheets.swift:9` | phone-core-bank | delete the function (keep `enum BankPay` if other members remain) | 10-D2 |
| DL-25 | `BankLoansTab.loans` unused parameter; `.investments` branch returns `EmptyView()` | `native/App/Ledger/Features/Phone/BankView.swift:11, :38` | phone-core-bank | verify gone; if present, delete | 10-D2 |
| DL-26 | duplicated refusal and approval banner code | `native/App/Ledger/Features/Phone/BankLoanApply.swift:177-188, :513-524` | phone-core-bank | verify gone; if present, delete (8a-D); keep one copy | 10-D2 |
| DL-27 | `Glyph.reviewStar` | `native/App/Ledger/Features/Phone/CompetitionReviews.swift:7` | phone-core-bank | verify gone; if present, delete (8a-L); the legacy-name guard rule fails on any `Glyph.` | 10-D2 |
| DL-28 | News and PlayerNews chip code duplicated | `native/App/Ledger/Features/Phone/NewsView.swift; PlayerNewsSection.swift` | phone-core-bank | verify gone; if present, delete (8a-I); one `MBChip` row | 10-D2 |
| DL-29 | `ReturnLine` in Bank | `native/App/Ledger/Features/Phone/BankApp.swift:48` | phone-core-bank, popups-navigation | verify gone; if present, delete (2-L step 2 deleted `ReturnLine`) | 10-D2 |
| DL-30 | `AnyButtonStyle` (no user) | `native/App/Ledger/Features/Phone/TechProProduct.swift:379` | phone-outside-apps | delete | 10-D2 |
| DL-31 | `Mode.used` (never offered) | `native/App/Ledger/Features/Phone/TechProProduct.swift:30` | phone-outside-apps | verify gone; if present, delete (8b-C) | 10-D2 |
| DL-32 | `LuxuryFacts.item` (no caller) | `native/App/Ledger/Features/Phone/LuxuryView.swift:125` | phone-outside-apps | verify gone; if present, delete (8b-E) | 10-D2 |
| DL-33 | `costCard` never called | `native/App/Ledger/Features/Phone/NewCompanySetupView.swift:206` | new-company-startups | verify gone; if present, delete (6-F) | 10-D2 |
| DL-34 | `costLines` never called; `premises()` pass-through | `native/App/Ledger/Features/Phone/NewCompanyStart.swift:124` | new-company-startups | verify gone; if present, delete (6-F) | 10-D2 |
| DL-35 | `fund` unused; `t` parameter of `draft` unused; file name `NewCompanyOnePage.swift` no longer matches | `native/App/Ledger/Features/Phone/NewCompanyOnePage.swift:10` | new-company-startups | verify gone; if present, delete; if the file survives 6-F, `git mv` it to the name of its main type | 10-D2 |
| DL-36 | `SettingsView.askStep` has no control | `native/App/Ledger/Features/Phone/SettingsView.swift:14, :36` | shell-start-home | verify gone; if present, delete (6-I) | 10-D2 |
| DL-37 | `cloudLine` "Needs iCloud set-up" branch unreachable; `CloudBackup` dead (`CloudConfig.iCloudReady = false`) | `native/App/Ledger/Features/Phone/SaveSlotsView.swift; Core/CloudBackup.swift:3-4` | shell-start-home, performance | delete every `CloudBackup`/`CloudConfig` caller in `Features/Phone`, then `Core/CloudBackup.swift` | 10-D2 |
| DL-38 | `PhoneSection` grouping on the launcher | `native/App/Ledger/Features/Phone/PhoneApps.swift:95` | phone-core-bank | none: not dead, it orders `PhoneApp.launcher` (8a-A step 7) | none: still used |
| DL-39 | `MarketData` dead builders and types: `whatWins`, `marketKey`, `groups`, `rivals`, `isWatched`, `toggleWatch`, `compareRows`, `investedHistory`, `RivalItem`, `GroupItem`, `CompareRow` | `native/App/Ledger/Features/Market/MarketData.swift:156-421` | market | verify gone; if present, delete each (8c-N step 2; `whatWins` and `compareRows` too) | 10-D3 |
| DL-40 | owner step and owner pills (who pays) of the old ticket | `native/App/Ledger/Features/Market/MarketTrade.swift:143` | market | verify gone; if present, delete (8c-N deletes the file) | 10-D3 |
| DL-41 | `MarketBoardSource.swift` in the wrong folder | `native/App/Ledger/Features/Market/MarketBoardSource.swift` | market | verify gone; if present, delete (8c-N moved it to `Features/Phone/RankingsBoardSource.swift`) | 10-D3 |
| DL-42 | `MarketHero`, `MarketLabel`, `MarketFormat`, `MarketLegacy.swift` | `native/App/Ledger/Features/Market/MarketApp.swift:233-; MarketLegacy.swift` | stage 8c | delete the file when `Features/Phone/RankingsApp.swift` no longer calls them | 10-D3 |
| DL-43 | `ProfileAvatar` initials circle (maybe dead) | `native/App/Ledger/Features/Online/OnlineKit.swift:8` | world-online | grep `ProfileAvatar(`: delete when no caller | 10-D3 |
| DL-44 | offline and online election and president duplicates (`OnlineElectionScreen`, `OnlineDraft`, `OnlineStandForm`, `OnlinePresidentScreen`, `ServerWorldWords.initials`) | `native/App/Ledger/Features/World/OnlineWorldScreens.swift` | world-online | verify gone; if present, delete (8c-H) | 10-D3 |
| DL-45 | `CivicHoldButton.swift`, `extension Glyph` and six palettes in `WorldKit.swift` | `native/App/Ledger/Features/World/CivicHoldButton.swift; WorldKit.swift` | stage 8c, DESIGN 15.3 | verify gone; if present, delete | 10-D3 |
| DL-46 | `StoreFloat`, `StoreSheen` stubs (callers `BoxView.swift:55, :959`, `StoreFx.swift:84, :173`), `CountingNumber`, `StoreAppear`, `StoreRays` | `native/App/Ledger/Features/Store/StoreFx.swift:22-38, :114` | motion-feedback, profile-cosmetics-store | verify gone; if present, delete (9-C) | 10-D4 |
| DL-47 | `StoreLimitPill` (no reference) | `native/App/Ledger/Features/Store/StoreFeatured.swift:97` | profile-cosmetics-store | verify gone; if present, delete | 10-D4 |
| DL-48 | `EventTier.frame` (never used) | `native/App/Ledger/Features/Store/StoreEvents.swift:56-62` | profile-cosmetics-store | verify gone; if present, delete | 10-D4 |
| DL-49 | `BoxRarity.suspense` (no reference) | `native/App/Ledger/Features/Store/BoxView.swift:5-7` | profile-cosmetics-store | verify gone; if present, delete | 10-D4 |
| DL-50 | `LookBackdrop` (no reference) | `native/App/Ledger/Features/Store/CabinetView.swift:285` | profile-cosmetics-store | verify gone; if present, delete | 10-D4 |
| DL-51 | `StoreColors`, `BoxRarity.storeTint`, `StorePriceLabel` | `native/App/Ledger/Features/Store/StoreLook.swift:27` | DESIGN 15.3 | verify gone; if present, delete | 10-D4 |
| DL-52 | "Show on your profile" list nothing reads (`ProfileLocal.showcase`, `setShowcase`, the Cabinet toggle) | `native/App/Ledger/Features/Store/CabinetView.swift:147-161; Features/Profile/ProfileLocal.swift:16, :58-61` | profile-cosmetics-store | grep `.showcase` readers outside `ProfileLocal.swift` and `CabinetView.swift`: when none (9-E1 reads trophies, not this list), delete the toggle, `showcase`, `setShowcase`, `showcaseKey`, `showcaseSlots` | 10-D4 |
| DL-53 | card badges carried, never set or drawn (`cardBadges`, `badgeIcons`, `badgeTexts`) | `native/App/Ledger/Features/Profile/ProfileLocal.swift:19, :48-51; Design/PlayerCard.swift:21-23` | profile-cosmetics-store | delete `cardBadges` and its encode argument when `MBFounderCard` does not read it; `PlayerCard.swift` goes in 10-E1 | 10-D4 |
| DL-54 | legacy icon avatars: `PlayerAvatar.initials` and `.icon` never drawn; `AvatarModel.equip` uncalled; `GoldGood.avatar` never built | `native/App/Ledger/Features/Cosmetics/AvatarCatalog.swift:138-141, :145-198; Features/Store/StorePurchase.swift:7` | profile-cosmetics-store, art-audio-assets | delete the two properties, `equip(_:)` (grep `.equip(` with an `AvatarModel` receiver first), and `case avatar(AvatarDef)` with its switch branches | 10-D4 |
| DL-55 | `CosmeticBadgeView`, `AccentRing`, `CountUpPercent`, `CosmeticKeys.badge` (no reference); `CosmeticKeys.theme` read | `native/App/Ledger/Features/Cosmetics/CosmeticsUI.swift:5-59; Features/Home/HomeInsights.swift:10` | profile-cosmetics-store, DESIGN 2.11 | delete `CosmeticsUI.swift` when `grep -rn CosmeticKeys native/App/Ledger` lists only that file | 10-D4 |
| DL-56 | `TaxEstimateCard` (no call site) | `native/App/Ledger/Features/Reports/TaxViews.swift:88` | day-loop-reports | delete (no wiring: the recap and the Bank carry tax) | 10-D4 |
| DL-57 | `ReportPage.summary`; `CelebrationPopup.shown` | `native/App/Ledger/Features/Reports/ReportPrompt.swift:113` | day-loop-reports | verify gone; if present, delete (`CelebrationPopup` goes in stage 5) | 10-D4 |
| DL-58 | all `companyID` branches of Reports (always nil; "Your share", `companyPeople`, per-company `ReportFormat`) | `native/App/Ledger/Features/Reports/ReportsView.swift; ReportLedger.swift` | day-loop-reports | delete the `companyID` parameter and every branch that reads it | 10-D4 |
| DL-59 | `MorningBriefing.swift`, `DayCloseView.swift` (`priorityLine`, `newInboxTitle`, `bestDay`, `briefing`) | `native/App/Ledger/Features/Reports/MorningBriefing.swift; DayCloseView.swift` | day-loop-reports, stage 4-O | verify gone; if present, delete | 10-D4 |
| DL-60 | `GoldPulse` callers | `native/App/Ledger/Features/Goals/HomeGoalStrip.swift:64; GoalsFeed.swift:126` | motion-feedback | verify gone; if present, delete (9-H) | 10-D4 |
| DL-61 | `LevelLockRow` (unused) | `native/App/Ledger/Features/Home/LevelLock.swift:62` | shell-start-home | delete | 10-B |
| DL-62 | `HomeDecisionButtons.swift` (`HomeDecisionPopup`) | `native/App/Ledger/Features/Home/HomeDecisionButtons.swift` | stage 4-O, DESIGN 15.3 | verify gone; if present, delete | 10-D4 |
| DL-63 | `DayChip` unread fields | `native/App/Ledger/Features/Home/NextDayDock.swift:85-91` | day-loop-reports, shell-start-home | verify gone; if present, delete (4-O) | 10-D4 |
| DL-64 | `MessageCard` compact and bubble variants, `bubble(open:)` | `native/App/Ledger/Features/Inbox/InboxView.swift:367-393, :424-445` | shell-start-home | verify gone; if present, delete (4-N) | 10-D4 |
| DL-65 | `SidebarShell` (iPhone-only target) | `native/App/Ledger/Features/Root/RootView.swift:98-130` | stage 2, stage 3 | delete `SidebarShell` and its branch in `RootView` | 10-D4 |
| DL-66 | `NoticePopup`, `OutcomePopup`, `DecisionPopup`, `RedAlertPopup` (hard-coded title), `ErrorPopup` | `native/App/Ledger/Features/Root/GamePopups.swift` | game-events, popups-navigation, DESIGN 15.3 | verify gone; if present, delete; delete the file when empty | 10-D4 |
| DL-67 | `DecisionChoices`, `DecisionAnswerButton` | `native/App/Ledger/Features/Root/DecisionAnswerKit.swift` | DESIGN 15.3 | verify gone; if present, delete | 10-D4 |
| DL-68 | `ZoomSwitch`, `ZoomSource`, `ZoomDestination` gate on `ledger.zoomOn` | `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift:72-112` | company-shell, phone-core-bank, popups-navigation, performance | verify gone; if present, delete (2-J) | 10-D4 |
| DL-69 | `NavRoute.market` destination case (unreachable: rewritten to `.app(.market)`) | `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift:32` | popups-navigation | delete the `case .market: MarketApp()` branch; keep `NavRoute.market` only if `setPath` still maps it | 10-D4 |
| DL-70 | `ProMark.swift` empty extension | `native/App/Ledger/Features/Paywall/ProMark.swift:25-26` | shell-start-home | delete the empty extension | 10-D4 |
| DL-71 | `FirstRunFlags.tour` written never read; `FirstRunFlags.customTabTip`; `CoachStop.happened` with no mark | `native/App/Ledger/Design/CoachMarks.swift:5-6, :15 (moved to `Features/Home/` by 6-H)` | shell-start-home | delete the two flags and the case wherever 6-H moved them | 10-D4 |
| DL-72 | `homeEvents`, `HomeEvent`, `paymentNotice`, `lastDayChanges`, `homeCliffhanger` (published, never drawn) | `native/App/Ledger/Core/GameStore.swift:143, :193-209, :509-521, :552` | game-events, day-loop-reports, shell-start-home | verify gone; if present, delete (4-O) | 10-D5 |
| DL-73 | `phoneAlerts` and `PhoneAlerts.all` (nothing reads them) | `native/App/Ledger/Core/GameStore.swift:969; Core/PhoneAlerts.swift:17-35` | game-events, phone-core-bank | delete `phoneAlerts` and `enum PhoneAlerts`; keep `Reminders` in that file (live) or move it to `Core/Reminders.swift` when it is the only type left | 10-D5 |
| DL-74 | `returnInfo`, `returnTab`, `returnToOrigin` stubs | `native/App/Ledger/Core/GameStore.swift:757-759` | performance, popups-navigation, stage 2 | delete (2-B removed the readers) | 10-D5 |
| DL-75 | stray `@available(*, deprecated…)` on `clearStack`; deprecated `open(_:on:)` | `native/App/Ledger/Core/GameStore.swift:833-835` | performance, ci-verification | delete the attribute; delete `open(_:on:)` when no caller | 10-D5 |
| DL-76 | `GameStore.rewardsReadyCount` | `native/App/Ledger/Core/GameStore+Missions.swift:24` | day-loop-reports | delete when grep finds no reader | 10-D5 |
| DL-77 | `GameStore.dailyGoal()` | `native/App/Ledger/Core/GameStore.swift:612` | day-loop-reports | delete when grep finds no caller | 10-D5 |
| DL-78 | `GameStore.tellLuxury` | `native/App/Ledger/Core/GameStore.swift:709` | stage 8b | delete when grep finds no caller | 10-D5 |
| DL-79 | `AppTab.accent`, `AppTab.glyph`, `AppTab.symbol` | `native/App/Ledger/Core/GameStore.swift:11-` | DESIGN 15.3, stage 2 | delete (`AppTab.mbIcon` replaces them) | 10-D5 |
| DL-80 | `Core/CustomTab.swift` | `native/App/Ledger/Core/CustomTab.swift` | popups-navigation, stage 2 | verify gone; if present, delete | 10-D5 |
| DL-81 | `Core/RememberedDetails.swift` | `native/App/Ledger/Core/RememberedDetails.swift` | stage 8b | delete when grep finds no caller of its types | 10-D5 |
| DL-82 | `UITabBarAppearance` and `UITableViewCell.appearance()` set up for a UI that no longer uses them | `native/App/Ledger/LedgerApp.swift:22-31, :40` | shell-start-home | delete both blocks | 10-D5 |
| DL-83 | `DailyBeat` `filler` flag never read | `native/Engine/Sources/Events/DailyBeat.swift:11, :73` | game-events | none: engine data read by the stage 5 classifier (5-A2); not app code | none: engine data |
| DL-84 | `GoldPulse`, `DrawInOnce` (ignores duration), `StaggerReveal`, `ChipFlight`, `MotionOverlay`, `TransferChipView`, `MoneyBurst`, `MoneyTravel`, `GoldReveal`, `GoldRingMark` | `native/App/Ledger/Design/MotionFinance.swift` | motion-feedback, day-loop-reports | delete the file | 10-E1 |
| DL-85 | `PulseOnce`, `Motion.count`, `Motion.settleSeconds`, `PowerMode`, `PressableStyle`, `MoneyFlash`, `LiveFigure` (move `Motion.sleep`/`Motion.elapsed` first) | `native/App/Ledger/Design/Motion.swift:12, :184` | motion-feedback | delete the file after the moves in 10-E1 step 2 | 10-E1 |
| DL-86 | `OrgMotion.fill`, `OrgMotion.chart`, `AnyTransition.orgNode` and the rest of `OrgMotion.swift` | `native/App/Ledger/Design/OrgMotion.swift:15` | motion-feedback | delete the file | 10-E1 |
| DL-87 | `CountedFigure` (`delay` never read, first appearance never counts) | `native/App/Ledger/Design/CountedFigure.swift:27, :62, :65` | motion-feedback, day-loop-reports, popups-navigation | delete the file | 10-E1 |
| DL-88 | `AnimatedClip`, `LoopingPlayer`, `PlayerView`, `ArtLibrary.animationURL` (no `.anim.mp4` in the bundle) | `native/App/Ledger/Design/AnimatedArt.swift:18-22, :47` | motion-feedback, profile-cosmetics-store | delete those four; keep the box-opening types | 10-E1 |
| DL-89 | `ActionTile`, `ThinProgress`, `LockedBlock`, `GlassGroup`, `Theme.Radius.appIcon`, `elevation()` no-op, `Theme.Shadow`, `Theme.scrim` (0 uses), empty `extension View {}`; near-dead with one or two uses: `IvoryPanel`, `StructureCrumbs`, `LedgerSeal`, `OverviewFigureCard`, `FixedScreen`, `OutsidePalette.passport` | `native/App/Ledger/Design/NewLook.swift:503; UnlockKit.swift:167-194; Glass.swift:33; Theme.swift:62, :263; ButtonSystem.swift:24-25; FinanceKit.swift; StructureKit.swift; AccountPalettes.swift; OverviewKit.swift; ScreenKit.swift` | design-foundation | deleted with their files | 10-E1 |
| DL-90 | `AppIconTile` painted-art branch unreachable; `ReturnLine`; tab-bar long press `changeable`/`onLongPress` | `native/App/Ledger/Design/NewLook.swift:265-307, :427-450, :705-752` | design-foundation, phone-core-bank, popups-navigation | deleted with `NewLook.swift` | 10-E1 |
| DL-91 | `PageSwipeGate` (written, never read) | `native/App/Ledger/Design/TabPager.swift:3-6; LedgerSlider.swift:127, :133` | popups-navigation | deleted with `TabPager.swift` and `LedgerSlider.swift` | 10-E1 |
| DL-92 | `SegmentPager.tapOnly` (unreachable) | `native/App/Ledger/Design/SegmentPager.swift:11, :39-61` | popups-navigation | deleted with `SegmentPager.swift` | 10-E1 |
| DL-93 | nested popup hosts (`attach`, `claims`, `parentHost`) | `native/App/Ledger/Design/PopupHost.swift:25-58` | popups-navigation | deleted with `PopupHost.swift` | 10-E1 |
| DL-94 | `DocumentView.close` (never called) | `native/App/Ledger/Design/DocumentViewer.swift:8` | popups-navigation | deleted with `DocumentViewer.swift` | 10-E1 |
| DL-95 | `PopupRole.code`, `PopupVariant.report` | `native/App/Ledger/Design/PopupStyle.swift:15, :23` | popups-navigation | deleted with `PopupStyle.swift` | 10-E1 |
| DL-96 | `InfoPopoverButton` | `native/App/Ledger/Design/PopupKit.swift:4` | popups-navigation | deleted with `PopupKit.swift` (after `LedgerField` callers move to `MBField`) | 10-E1 |
| DL-97 | `ReturnBar`, `SidebarLabel` | `native/App/Ledger/Design/NavigationRoutes.swift:67-78` | popups-navigation, DESIGN 15.3 | verify gone; if present, delete | 10-E1 |
| DL-98 | `CardSection.rule` unused parameter | `native/App/Ledger/Design/PhoneKit.swift:51` | phone-core-bank | deleted with `PhoneKit.swift` | 10-E1 |
| DL-99 | `ItemArt.catalogueImage` lookup of `art.<cat>.<id>` in empty folders; `ItemArt(avatar:)` (no caller) | `native/App/Ledger/Design/ItemArt.swift:12-17, :92` | art-audio-assets | delete both (DESIGN 15.3 trim) | 10-E1 |
| DL-100 | AVAudioSession `.ambient` set-up that governs no system sound | `native/App/Ledger/Design/SoundCues.swift:33` | art-audio-assets | deleted with `SoundCues.swift` | 10-E1 |
| DL-101 | `AppLaunchSplash` (named for a splash it does not draw) | `native/App/Ledger/Design/AppLaunchSplash.swift` | shell-start-home, phone-core-bank | verify gone; if present, delete (2-J, 8a-A) | 10-E1 |
| DL-102 | every other whole file and trim of DESIGN.md 15.3 (the list in 10-E1 step 1) | `native/App/Ledger/Design/*` | DESIGN 15.3, stage 1 shims (1-L, 1-M) | delete | 10-E1 |
| DL-103 | unit tests of the deleted popup system: `PopupHostTests`, `PopupQueueTests`, `PopupSizingTests` | `native/App/LedgerTests/` | DESIGN 15.3, ci-verification | delete the three files | 10-E1 |
| DL-104 | seven `store.band.*` image sets (no Swift or JSON reference, about 440 KB) | `native/App/Ledger/Assets.xcassets/Store/` | art-audio-assets, profile-cosmetics-store | delete the `Store` folder | 10-E2 |
| DL-105 | nine empty `Art/` folders (Contents.json only) | `native/App/Ledger/Assets.xcassets/Art/` | art-audio-assets, DESIGN 15.3 | delete the `Art` folder | 10-E2 |
| DL-106 | `HomeBackdrop` image set | `native/App/Ledger/Assets.xcassets/HomeBackdrop.imageset` | shell-start-home, DESIGN 15.3 | verify gone; if present, delete (1-M step 11) | 10-E2 |
| DL-107 | 18 `avatar.av.*` icons (848 KB) never drawn | `native/App/Ledger/Resources/Content/art/avatar.av.*.png` | art-audio-assets | delete after the grep in 10-E2 step 1 | 10-E2 |
| DL-108 | 8 `event.*` banners, 8 `city.*` banners | `native/App/Ledger/Resources/Content/art/event.*.png, city.*.png` | art-audio-assets | delete after the grep | 10-E2 |
| DL-109 | 14 of 16 `icon.*` (all but `icon.gift`, `icon.xpstar`) | `native/App/Ledger/Resources/Content/art/icon.*.png` | art-audio-assets, DESIGN 12.1 | delete after the grep | 10-E2 |
| DL-110 | 30 box frames `box.<kind>.f1` to `f5` and `offer.firstpurchase.png` | `native/App/Ledger/Resources/Content/art/box.*.f[1-5].png, offer.firstpurchase.png` | profile-cosmetics-store | delete after the grep | 10-E2 |
| DL-111 | `which=tours` option and unread `only` input | `.github/workflows/native-ios.yml:7-11` | ci-verification | verify gone; if present, delete (0-B) | 10-H |
| DL-112 | `testT99_Summary` in no shard; `tour-only.txt` read but missing | `native/App/LedgerUITests/FeatureToursTests.swift; .github/workflows/native-tours.yml:60` | ci-verification | delete the `testT99_Summary` method (the class `tearDown` writes the summary); make the workflow read `tour-only.txt` only when it exists (`[ -f ... ]`) | 10-H |

### Reference R6. Accessibility checks, screen by screen (decision 10.2)

Rules that hold on every screen (DESIGN 13), checked by 10-G1's tests and the owner's checklist R7:
- Text size: every text has an `MBTextRole`; at `.accessibility1` and larger `MBCardGrid` is one column with `.fit` heights, sheets are `.full`, `MBTabBar` hides its labels (icons 26), `MBSegmented(.tabs)` scrolls, chips stack full width; a figure scales to 60% (`heroFigure`, `displayFigure`) or 70%, then wraps its unit, then abbreviates through `MBMoneyFormat`; no figure is cut. `MBEmptyState` text allows 2 lines below `.accessibility1` and 5 lines from `.accessibility1` (10-A step 2).
- VoiceOver: one spoken label per amount (`MBMoneyFormat.spoken`), one composed element per card unless it holds more than one action, decorative layers hidden, changes announced (DESIGN 13.3 rule 4), moments, alarms, sheets and the morning card modal with focus on their title.
- Reduce Motion: every movement is the 0.15 s `MBMotion.fade` version named in DESIGN 7.2 to 7.7; haptics, sounds, colour flashes and press scale stay.
- Contrast: text 4.5 : 1, large text and icons 3 : 1, measured by 10-G1's `ContrastTests` on the token pairs of DESIGN 13.4 rule 1.

Per screen, what the check must find (sample values are from the showcase game):

| # | Screen | At AX1 and AX5 | VoiceOver must read | Reduce Motion shows |
|---|---|---|---|---|
| 1 | Home: no company yet | grid is one column; the card is `.fit` | "Pick a trade, see the full start-up cost, then decide. Choose a trade, button" | day turn: the card keeps its place; RM cross-fade of the grid tint (DESIGN 7.7 RM) |
| 2 | Inbox | rows wrap; sender line above the title | each row: "<sender>, <title>, <age>"; unread rows add ", unread" | a row folding after an answer: `fold` RM cross-fade |
| 3 | Reports | report cards one column | each report card: "Week 12 report, profit 4,483 pounds" | recap cards: `cardIn` RM fade 0.15 s |
| 4 | Season Pass: collection tab | the track scrolls; nodes keep 44 pt; tier labels under nodes wrap | rail: "Tier 11 of 40, 320 of 500 XP"; node: "Tier 12, 500 gold, ready to claim. Button." | claim: the reward fades in place 0.15 s (DESIGN 6.11 `MBSeasonTrack` RM) |
| 5 | Cabinet | niche grid 2 columns at AX1, 1 at AX3 and above | each niche: "<piece>, <rarity>, new" (rarity named, not only coloured) | new niche glow: static at full; no pulse |
| 6 | Company: Team | portrait wall 2 columns (7b-B) | portrait: "<name>, <role>, mood <word>, <wage> pounds a week" | a portrait joining the wall: fade 0.15 s |
| 7 | Company: hiring, applicants | candidate cards one column, gauges under the name | candidate: "<name>, asks <pay> pounds a week, skill 62 percent" | candidate stack: cross-fade |
| 8 | Company: volume contracts | term capsules wrap to two rows | contract: "<customer>, <value> pounds a year, 3 of 12 months" | seal on signing: fade, `sealThud` and `stamp` kept |
| 9 | Company: projects | stage rings stack under the title | project: "<name>, stage 2 of 4, zoning" | ring segments: jump with 0.15 s fade |
| 10 | Company: licences | sheet `.full` | licence: "<name>, costs <fee> pounds, signed" | signature: appears drawn, `signature` sound kept |
| 11 | Company: equipment | object cards one column; gauge under the name | object: "<machine>, wear 34 percent, working" | gauge settles with a jump and 0.15 s fade |
| 12 | Company: new-car showroom | car cards one column | car: "<model>, priced <price> pounds, 12 days on the lot" | price slider: thumb jumps, figures cross-fade |
| 13 | Company: used-car yard | car cards one column | car: "<model>, bought for <cost>, asking <price> pounds" | none beyond shared rules |
| 14 | Company: fish farm pens | pen cards one column | pen: "Pen 2, 4,000 fish, ready 60 percent" | gauge jump with fade |
| 15 | Company page: company no longer exists | unchanged | "This company no longer exists. Back, button" | none |
| 16 | Company: Sales, no product | price slider full width; marks labels wrap | product: "<name>, price <price> pounds, 120 sold this week" | demand curve: no redraw animation; figures cross-fade |
| 17 | Company: business customers | account rows stack figures under the name | account: "<customer>, owes <amount> pounds" | none beyond shared rules |
| 18 | Group tab: one company | entity cards one column | entity: "<name>, worth <value> pounds, you own 100 percent" | grid reorder: cross-fade |
| 19 | Boardroom | seats keep 44 pt; tally under the table full width | table: "Board vote: 62 percent yes, carried"; seat: "<name>, 18 percent, voted yes" | votes: seats change colour with no travel; tally jumps with fade; `sealThud` kept |
| 20 | Chain: chain no longer exists | map card full width; the row list under it is the readable copy | map: "Chain map, 6 locations, 3 suppliers" | shipments stop; new node fades in |
| 21 | Franchises: no brand takes franchisees | brand rows one column | brand: "<brand>, fee <fee> pounds, 4 locations" | none beyond shared rules |
| 22 | Supply: nothing to supply | supplier rows stack | supplier: "<supplier>, <price> pounds a unit, delivers in 3 days" | shipment dots stop |
| 23 | Startups tab: you run no startup | startup cards one column; escrow ring 64 pt | startup: "<name>, stage 2 of 3, 41 percent backed" | escrow ring jumps with fade |
| 24 | Startups: your startup shares | share rows stack | share: "<startup>, 4 percent, worth <value> pounds" | none beyond shared rules |
| 25 | Joint venture: partners | ownership bar full width; partner rows stack | partner: "<name>, 30 percent" | ownership bar jumps with fade |
| 26 | Bank: statements | ledger rows: amount and running balance move under the label | row: "<label>, <date>, minus 717 pounds, balance 12,300 pounds" | none beyond shared rules |
| 27 | Bank: loans | loan cards one column; repaid ring 64 pt | loan: "<lender>, 8,000 of 20,000 pounds repaid, 40 percent" | repaid ring jumps with fade |
| 28 | Activity | filter chips wrap; rows stack | row: "<label>, <company>, plus 1,200 pounds" | none beyond shared rules |
| 29 | Desk | answer chips stack full width | question card: "<question>. Answers: <a>, <b>" | chip fold: cross-fade |
| 30 | News | front page one column; lead story first | story: "<headline>. <first line>" | stories slide in: fade 0.15 s |
| 31 | Reviews | star row keeps 5 stars, text wraps under | review: "4 of 5 stars. <text>" | stars fill at once with fade |
| 32 | AirStay: your rentals | listing cards one column | listing: "<place>, <rent> pounds a week, 80 square metres" | photo opening into listing: cross-fade |
| 33 | TechPro: basket | basket rows stack; total full width | basket: "3 items, 1,299 pounds" | basket fill: badge count cross-fades |
| 34 | Atlas: policies | shield segments 2 rows | policy: "<company>, 3 of 5 risks covered, <premium> pounds a month" | segments lock with fade |
| 35 | Luxury: vault | piece cards one column | piece: "<piece>, <category>, worth <value> pounds" | sheen stops |
| 36 | Marketplace: your listings | listing cards one column; haggle figures stack | listing: "<item>, asking <price> pounds" | haggle: figures jump with fade; shake kept as opacity pulse |
| 37 | Auctions | lot cards one column; bid ladder full width | lot: "<item>, top bid <bid> pounds, ends in 3 hours" | bid ladder: new bid fades in |
| 38 | Market: Invest | position rows stack figures | position: "<name>, 120 shares, worth <value> pounds, up 4 percent" | price flash kept, digits jump |
| 39 | Market: Exchange orders | order rows stack; ticker band scrolls | order: "Buy 40 <share> at <price> pounds, open" | ticker band stops; prices flash in place |
| 40 | Friends | friend rows stack | friend: "<name>, level 25, online" | gift travel: fade at the avatar |

The moments and shared motion (each film in 10-H step 4 shows the full version, `testF102_ReducedMoments` the reduced one):

| Moment (owner) | At AX5 | VoiceOver | Reduce Motion version (DESIGN) |
|---|---|---|---|
| The day turning on Home (4-I) | Next day bar keeps one line "Next day" and drops "Day 2 of 7" to its accessibility label | announcement "Day 3 of 7. Profit today 1,240 pounds." | tint cross-fades 0.15 s, figures show final values, `dayTurn` haptic and its sound kept (7.7 RM) |
| Morning card (4-G) | tiles stack in one column | modal, focus on its title, custom action "Dismiss" | fades in 0.15 s, no rise |
| Week recap (4-J) | cards one column | each card one element: "Best seller, croissants, 1,320 pounds" | cards fade together 0.15 s; headline shows final value |
| Toast (5-C) | grows in height, never truncates | announced; stays twice as long while VoiceOver runs | `toastIn`/`toastOut` fade 0.15 s |
| Event and decision cards (5-D, 4-F) | chips stack full width | card summary first, then each chip | `cardIn` fade; `fold` cross-fade |
| Gold card moment (5-E) | figure scales to 60%, then wraps its unit | modal; "Contract signed. 48,000 pounds a year. Hughes Ltd and Thomas Services." | `momentRise` RM: one cross-fade to the final frame; `momentRise` and `sealThud` haptics, `momentRise` and `stamp` sounds 0.15 s apart |
| Alarm (5-F) | choices stack full width | modal, no escape gesture | `alarmStrike` RM: stage and card fade in 0.15 s; figure final; `alarm` haptic and sound kept |
| Game over (5-14) | career summary one column | "Final net worth, 16,307,103 pounds" | `powerDown` RM: cards dim together 0.3 s; figure final |
| Launch line (6-B) | not affected | "Ledger" mark hidden; Home announced as loaded | mark fades in 0.15 s; Home fades in 0.15 s |
| Founding (6-D) | founder card fields wrap | hold button: "Hold to sign. Double tap to confirm" | name appears whole; crest fades; cost final |
| Box opening (9-B) | reveal card text wraps | "Opened: <item>, <rarity>" | burst and flip replaced by a 0.15 s cross-fade to the face; `boxBurst` haptic and sound kept |
| Hold to confirm (2-D) | label wraps to two lines inside the capsule height 60 | button with hint "Double tap to confirm" | fill grows with no scale; `holdClimb`/`holdLand` kept |
| Grow transition (2-J) | n/a | focus moves to the new screen's title | 0.15 s cross-fade, no flood (13.1 rule 4) |
| Tab change (2-I) | labels hidden, icons 26 | tab bar trait, "Home, selected" | content cross-fades 0.15 s; pill jumps |
| Rolling figure (2-E) | scales to 70% | change announced after a player action | final value cross-fades; colour flash kept; delta label fades in place |
| Empty-state draw-on (10-A) | text up to 5 lines | drawing hidden; text and action read | drawing fades in 0.15 s; text and action fade together |
| Locked card tap (10-B) | requirement text wraps | "Startups, locked. Unlocks at level 12. You are level 9." | `shake` RM: opacity 1, 0.5, 1 over 0.3 s; `refuse` haptic and sound kept |

### Reference R7. The release checklist the owner signs (decision 10.4)

10-H step 8 copies this table into `native/design/polish/proof/stage-10/signoff.md` with the TestFlight build number filled in. The owner plays that build on his own phone, ringer on, Sounds on, and marks each line Pass or Redo with a note. A Redo line is fixed and that stage's lines are played again on the next build. Release notes are written only when every line reads Pass.

| Stage | On the phone, the owner checks | Pass / Redo | Note |
|---|---|---|---|
| 0 Groundwork | Five taps on the version line in Settings open the gallery; the slow-motion switch slows a moment four times; the Reduce Motion switch forces the reduced version | | |
| 1 Identity | Every screen is black and gold with Plus Jakarta Sans; no photo behind any screen; money is the largest thing on Home; every one of the 34 sounds in the gallery's Sounds page is marked Approved | | |
| 1 Identity | Cards look like lit glass on black (decision 1.1b); gold is flat and used only for the main action, the selection and the player's own money | | |
| 2 Motion | A press sinks and settles; a primary button lights under the finger; selling is held with a ring that fills; no bounce except real rewards | | |
| 2 Motion | Opening a company card, an app icon and a World room grows from what was touched; Back shrinks home; tabs glide | | |
| 2 Motion | Every money figure rolls to its new value with a small rising delta; nothing flies across the screen | | |
| 3 Fluidity | Scrolling Home, a company page and the Store feels smooth at 120 Hz; the gallery's Meter page shows no dropped frames while scrolling Home | | |
| 4 Day loop | Next day plays on Home in about 1.4 s with one haptic and one sound; the morning card swipes away; the week recap scrolls and swipes away | | |
| 4 Day loop | A decision is a card on Home; answering it folds it into its real result | | |
| 5 Events | A routine result is a toast; a big deal is the gold card moment; a crisis is the red and gold alarm with a heavy double thud; game over powers the dashboard down | | |
| 6 First impression | A cold start draws the gold line and assembles Home; a new career issues the founder card; founding signs and strikes the company card; the light moves card to card | | |
| 6 First impression | Settings demonstrate themselves (Sounds plays one, Haptics fires one) | | |
| 7 Companies | Each trade opens on its own header with its gauge; the Team tab is a wall of portraits; hiring and signing are held | | |
| 7 Companies | The boardroom table votes seat by seat; selling runs the bid ladder then the Sold moment; chains open on the gold network | | |
| 8 Phone and apps | The phone home screen is gold glass icons with live badges; each brand app has its own accent and signature; every purchase ends hold to pay, amount rolls, receipt | | |
| 8 Phone and apps | The Market ticks live; the closing bell plays; World rooms have their own light | | |
| 9 Rewards | A box opens full screen on black, held, sounded, rarity last; the second box is short; ten boxes deal as a fan | | |
| 9 Rewards | The profile opens on the living founder card; the wardrobe changes outfits by swipe; the season track moves as XP rolls | | |
| 10 Finish | Five empty screens chosen by the owner from R1 show their own drawing, one line and one action | | |
| 10 Finish | With iPhone text size at the largest Accessibility size, Home, a company page, Bank and the Store read in one column with nothing cut | | |
| 10 Finish | With VoiceOver on, Home's net worth, the Next day bar and a decision card read correctly and can be used | | |
| 10 Finish | With Reduce Motion on, a day turn, a gold card moment and a box opening cross-fade and still play their haptic and sound | | |
| Release | The owner decides: this build goes out as an update after 1.0.0 (build 3), or replaces the build in review | | |


---

### 10-A. The shared states kit: one empty state, the 40 drawings, first time

- Goal: an empty screen draws its own gold picture the first time the player sees it, and every empty, loading and locked state in the game is built from the same three components.
- Files:
  - Create: `native/App/Ledger/Features/Gallery/StatesGallery.swift`, `native/App/Ledger/Features/Gallery/GalleryStage10.swift`, `native/App/LedgerTests/MBStatesTests.swift`, `native/App/LedgerUITests/ScreenShotsStates.swift`
  - Change: `native/App/Ledger/Design/Icons/MBIcon.swift`, `native/App/Ledger/Design/Icons/MBGlyph.swift`, `native/App/Ledger/Design/Components/MBStates.swift`, `native/App/Ledger/Design/Navigation/NavigationRoutes.swift` (or `native/App/Ledger/Design/NavigationRoutes.swift` when stage 2 did not move it), `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`, `native/App/Ledger/Core/TestHookRunner.swift`, `native/App/Ledger/Features/Gallery/GalleryCatalog.swift` (one line), `native/App/LedgerTests/MBIconTests.swift`, and every app file that contains `MBEmptyState(`, `MBSkeletonCard(` or `MBLockedCard(` in a form other than the one fixed in steps 3 to 5 (step 7 lists them by grep)
  - Delete: none
- Build:
  1. `MBIcon.swift`: add the 35 cases of R2, raw value = the case name. Add `static let emptyDrawings: Set<MBIcon>` holding exactly the 40 drawings of R1 (the 35 of R2 and `emptyTeam`, `emptyApplicants`, `emptyContracts`, `emptyProjects`, `emptyLicences`). Add `var viewBox: CGSize { Self.emptyDrawings.contains(self) ? CGSize(width: 120, height: 80) : CGSize(width: 24, height: 24) }`. `var glyph: String?` returns `MBGlyph.<name>` for each new case.
  2. `MBGlyph.swift`: add the 35 `static let` paths of R2 exactly as printed. Add NEW `struct MBGlyphShape: Shape { let icon: MBIcon }` whose `path(in rect: CGRect) -> Path` reads `SVGPathData.cached(icon.glyph ?? "")`, scales it by `s = min(rect.width / icon.viewBox.width, rect.height / icon.viewBox.height)`, and centres it in `rect` (translate by `rect.minX + (rect.width - icon.viewBox.width * s) / 2` and the same for y). In `MBIconView` (in `MBIcon.swift`), draw a drawn case with `MBGlyphShape(icon: icon).stroke(color, style: StrokeStyle(lineWidth: MB.Stroke.icon * size / icon.viewBox.height, lineCap: .round, lineJoin: .round)).frame(width: size * icon.viewBox.width / icon.viewBox.height, height: size)` instead of `LedgerIcon`, so the 120 x 80 drawings are never squeezed into a square.
  3. `MBStates.swift`, `MBEmptyState`: keep exactly one initialiser, `init(drawing: MBIcon, title: String, actionTitle: String? = nil, action: (() -> Void)? = nil, kind: Kind = .normal)` with `enum Kind { case normal, error }`, and three static constructors: `nothingYet(title: String, actionTitle: String? = nil, action: (() -> Void)? = nil)` (drawing `.emptyTray`), `nothingFound(title:actionTitle:action:)` (drawing `.emptySearch`) and `error(title: String = "Something went wrong.", retry: (() -> Void)?)` (drawing `.brokenLink`, `kind: .error`, action title "Try again" when `retry` is not nil). Delete every other initialiser and any drawing enum (for example a `text:` label, an `action: (String, () -> Void)` tuple or a `.glyph(MBIcon)` wrapper). Body, top to bottom in a `VStack(spacing: MB.Space.m)`:
     - Drawing: `MBGlyphShape(icon: drawing).trim(from: 0, to: drawn).stroke(tint, style: StrokeStyle(lineWidth: MB.Stroke.icon, lineCap: .round, lineJoin: .round)).frame(width: 120, height: 80).accessibilityHidden(true)` with `tint` `MB.brass.opacity(0.7)` (normal) or `MB.loss.opacity(0.7)` (error). A 24-unit shared drawing scales to 80 x 80 inside the frame; the line stays 1.6 pt on screen.
     - Title: `Text(title).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).lineLimit(dynamicTypeSize >= .accessibility1 ? 5 : 2).fixedSize(horizontal: false, vertical: true)`, read from `@Environment(\.dynamicTypeSize)`.
     - Action, when `actionTitle` and `action` are both set: `Button(actionTitle, action: action).buttonStyle(MBSecondaryButtonStyle(size: .regular))`.
     - The stack: `.padding(.vertical, MB.Space.xl).frame(maxWidth: .infinity).accessibilityElement(children: .contain)`.
  4. First time (PLAN fixed work: designed first-time states). NEW `@MainActor enum MBEmptySeen` in `MBStates.swift`: `static let key = "mb.emptySeen"`; `static func isFirst(_ icon: MBIcon) -> Bool` (true when `icon` is in `MBIcon.emptyDrawings` and its raw value is not in the comma-joined string stored under `key` in `UserDefaults.standard`); `static func mark(_ icon: MBIcon)` (appends it); `static func reset()` (removes the key; used by the gallery). In `MBEmptyState`: `@State private var drawn: CGFloat = 1`, `@State private var textShown = true`; `.onAppear`: when `MBEmptySeen.isFirst(drawing)`: set `drawn = 0`, `textShown = false` without animation, then run the beats below and call `MBEmptySeen.mark(drawing)`. Later visits and the shared drawings show the finished state with no animation of their own. The title and action take `opacity(textShown ? 1 : 0)` and `offset(y: textShown ? 0 : 8)`.
  5. `MBSkeletonCard`: one initialiser `init(kind: MBGridItem.Kind, height: CGFloat? = nil)`; `.fit` draws `height ?? 52` points high (a row). When a separate skeleton kind enum exists (stage 1 named it `MBSkeletonKind`), delete it and map its call sites `.hero`, `.half`, `.wide`, `.strip` to the same `MBGridItem.Kind` case and `.row` to `.fit`. `MBLockedCard`: one generic initialiser `init(title: String, requirement: String, progress: Double?, progressText: String?, onTap: @escaping () -> Void = {}, @ViewBuilder preview: () -> Preview)` plus `extension MBLockedCard where Preview == EmptyView` with the same parameters without `preview`. The preview (the real card's content) is drawn under the frost at opacity 0.3 and `saturation(0)` as DESIGN 6.12 says; with no preview the card is at least 140 points high. Accessibility label: "<title>, locked. <requirement>. <progressText>".
  6. Icon coverage for the sweep (so the D packages never edit `MBIcon.swift`): run `grep -rhoE 'systemName: *"[^"]+"' native/App/Ledger/Features native/App/Ledger/Core native/App/Ledger/LedgerApp.swift | sort -u` and `grep -rhoE '\bGlyph\.[a-zA-Z]+' native/App/Ledger/Features native/App/Ledger/Core | sort -u`. For each SF symbol name that no `MBIcon` case has as its `symbol`, add a case named in lower camel case from the symbol name with the dots removed (`"chart.pie"` gives `.chartPie`, `"person.crop.circle"` gives `.personCropCircle`) and that `symbol`; a filled variant name (`.fill` suffix) maps to the outline case (DESIGN 12.1: filled variants are never used alone). For each `Glyph.<name>` constant still referenced, when DESIGN 12.2 maps it, use that case; otherwise add a case `.<name>` whose `glyph` is the constant's existing path string, moved into `MBGlyph` as `static let <name>` unchanged. Record each added case in the commit message, one line each.
  7. Run `grep -rn "MBEmptyState(\|MBSkeletonCard(\|MBLockedCard(" native/App/Ledger` and rewrite every call that does not compile against steps 3 and 5: `text:` becomes `title:`; `action: ("X", { ... })` becomes `actionTitle: "X", action: { ... }`; `drawing: .glyph(.x)` becomes `drawing: .x`; `drawing: .nothingYet` becomes `MBEmptyState.nothingYet(title: ...)` and likewise for `.nothingFound`; `drawing: .error` and `MBEmptyState(kind: .error)` become `MBEmptyState.error(title: <the call's title or the default>, retry: <the call's action or nil>)`. Change nothing else in those files.
  8. `StatesGallery.swift` (NEW): `struct StatesGallery: View` under `.mbScreen(title: "States", subtitle: "Empty, loading, locked")`, content `MBScroll`: first an `MBSegmented(selection: $firstTime, items: ["Seen", "First time"], style: .range)` whose change to "First time" calls `MBEmptySeen.reset()` and bumps a `@State var seed` used as `.id(seed)` on the list so every drawing draws on again; then, for each row of R1 in order, a `Text("\(n). \(screen)").mbText(.micro)` above `MBEmptyState(drawing:title:actionTitle:action:)` with the row's drawing, text and action title (actions do nothing here) inside `mbCard(lift: .flat)`, identifier `states-empty-<key>`; then `MBEmptyState.nothingYet(title: "Nothing here yet.")`, `.nothingFound(title: "No match.")`, `.error(retry: {})`; then one `MBSkeletonCard` of each kind `.hero`, `.half`, `.wide`, `.strip`, `.fit`; then `MBLockedCard(title: "Startups", requirement: "Unlocks at level 12.", progress: 0.75, progressText: "Level 9 of 12")`. The rows are data in a `private static let rows: [(n: Int, screen: String, drawing: MBIcon, title: String, action: String?)]` written out from R1. Identifier on the scroll: `states-gallery`.
  9. Route: add `case galleryStates` to `NavRoute` with key `"gallery.states"`; in `CompanyRouteDestinations.swift` add `case .galleryStates: StatesGallery()`; in `TestHookRunner.open` add the route word `galleryStates` giving `store.push(.galleryStates)` on the current tab. `GalleryStage10.swift` (NEW): `extension GalleryCatalog { static var stage10: GallerySection }`, id `stage10`, title "States", one entry `gallery-10-states` "Empty, loading and locked states" whose `run` pushes `.galleryStates` (`changesGame: false`). Append `GalleryCatalog.stage10` to `GalleryCatalog.sections`.
  10. `MBIconTests.swift`: `testGlyphsParse` checks each drawn case's bounding box against `CGRect(origin: .zero, size: icon.viewBox).insetBy(dx: -0.5, dy: -0.5)` instead of the fixed 24 box. `MBStatesTests.swift` (NEW, `@MainActor final class MBStatesTests: XCTestCase`): `testFortyDrawings` (`MBIcon.emptyDrawings.count == 40`, each has a `glyph` and `viewBox == CGSize(width: 120, height: 80)`); `testSharedDrawingsAreIcons` (`.emptyTray`, `.emptySearch`, `.brokenLink` have `viewBox` 24 x 24); `testFirstSeen` (`MBEmptySeen.reset()`, `isFirst(.emptyHome)` true, `mark(.emptyHome)`, `isFirst(.emptyHome)` false, `isFirst(.emptyTray)` false).
  11. `ScreenShotsStates.swift` (NEW): `extension ScreenShotsTests { func testZ_States() }` using only the helpers 0-F lists: `screen("states-gallery") { app.open(URL(string: "ledger://test/open?route=galleryStates")!); return ok(has("states-gallery", wait: 6), "the states gallery did not open") }`, then seven `page("states-gallery-\(i)")` shots, each after one `app.swipeUp()` (i = 2 to 8).
- Beats (first time a main screen is seen empty):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | drawing draws on, `trim` 0 to 1 on `MBMotion.draw` (600 ms) | none | none |
  | 150 | title rises 8 pt and fades in on `MBMotion.enter` | none | none |
  | 300 | action arrives with `cardIn` | none | none |
  | 600 | finished; `MBEmptySeen.mark` | none | none |

- Reduce Motion: no draw-on and no rise: the drawing (fully drawn), title and action fade in together over `MBMotion.fade` (0.15 s), then `mark`.
- Do not: draw an empty drawing through `LedgerIcon` or any 24-unit square frame (it squeezes 120 x 80 paths); give an empty state a haptic or a sound (the action's button style has its own); animate the stroke width or colour; keep a second `MBEmptyState` initialiser "for compatibility"; add an `MBIcon` case that duplicates an existing symbol.
- Bugs to fix in passing: `MBEmptyState` was specified with `text:` (stage 1-J) and with `title:` (DESIGN 6.12, stage 4-B), and later stages wrote tuple and `.glyph` forms: one form now. `MBIconTests.testGlyphsParse` (1-D) fails for the 120 x 80 drawings 7b-A added (their points lie outside 24 x 24).
- Proof: unit tests `MBStatesTests` and `MBIconTests` pass in the stage's first `which=proof` run; shots `Z01-states-gallery` to `Z08-states-gallery-8` (the `which=screens` run of 10-H, or the first run of the stage) show all 40 drawings with their lines, the three shared states, five skeleton kinds and the locked card at "Level 9 of 12"; filmstrip `testF104_StatesFirstTime` (10-H) shows the "First time" switch making every visible drawing draw on.
- Size: M

---

### 10-B. Locked features: frosted cards that say what opens them

- Goal: a feature the player has not reached yet shows as a frosted card that names it, says what opens it and shows how close the player is; tapping it refuses with a small shake instead of showing a blank page.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Home/LevelLock.swift` (rewrite whole file), `native/App/Ledger/Features/Root/RootView.swift` (`TabContent` only), `native/App/Ledger/Features/World/WorldApp.swift` (one line), `native/App/Ledger/Features/Goals/GoalsApp.swift` (one call)
  - Delete: none
- Build:
  1. `LevelLock.swift`, NEW `struct LockedFeatureSummary: ScreenSummary` with `title: String`, `requirement: String`, `progress: Double`, `progressText: String`, and:
     - `static func make(_ f: LevelFeature, _ s: GameState) -> LockedFeatureSummary`: `title = LevelGates.title(f)`; `requirement = "Unlocks at level \(LevelGates.level(f)). Lets you \(LevelGates.gives(f))."`; `let p = LevelGates.progress(f, s)`; `progress = p.fraction`; `progressText = "Level \(PlayerLevel.info(s).level) of \(LevelGates.level(f)) · \(p.xpToGo) XP to go"`.
     - `static func gate(_ item: UnlockRoadmapItem) -> LockedFeatureSummary`: `title = item.title`, `requirement = item.condition`, `progress = item.progress`, `progressText = "\(Int((item.progress * 100).rounded()))% of the way"`.
  2. `LevelLockCard(feature:)`: `@State private var summary: LockedFeatureSummary?` built in `.task(id: store.revision)` from `store.engine?.state` (compare before assigning); body `MBLockedCard(title: s.title, requirement: s.requirement, progress: s.progress, progressText: s.progressText)`; keep `.accessibilityIdentifier("level-lock-\(feature.rawValue)")`. While `summary` is nil: `MBSkeletonCard(kind: .half)`.
  3. `LevelLockScreen(feature:)`: delete the `back` parameter and the extra "Back" button (the header's back button is the only one); body `LevelLockCard(feature: feature)` centred in `MBScroll` under `.mbScreen(title: LevelGates.title(feature), subtitle: "Not open yet", showsBack: true)`. `LevelGuard` keeps its signature and shows `LevelLockScreen(feature:)`.
  4. Delete `LevelLockRow` (R5 DL-61; check the grep first).
  5. `HomeNextUnlock`: change to `struct HomeNextUnlock: View { var summary: LockedFeatureSummary? }`; body when `summary` is set: an `HStack(spacing: MB.Space.s)` of `MBIconView(.lock, size: MB.Icon.s, color: MB.inkFaint)`, `Text("Next: \(summary.title)").mbText(.caption, color: MB.inkSoft)`, `Spacer(minLength: MB.Space.xs)`, `MBRingGauge(value: summary.progress, label: "Progress to \(summary.title)", tone: .brass, size: 28)` (use the tone case that draws `MB.brassHi`); `.accessibilityElement(children: .combine)`, identifier `home-next-unlock`. In `GoalsApp.swift`, the call `HomeNextUnlock(engine: e)` becomes `HomeNextUnlock(summary: nextUnlock)` where `nextUnlock` is a field the Goals summary builds as `LevelGates.nextLocked(s).map { LockedFeatureSummary.make($0, s) }` (add the field to the Goals summary struct 9-H created; it is built in `.task`, not in `body`).
  6. NEW `struct LockedTabScreen: View { let tab: AppTab }` in `LevelLock.swift`: `.mbScreen(title: tab.title)` over an `MBScroll` holding one `MBLockedCard` built from a summary in `.task(id: store.revision)`: when `!LevelGates.isOpen(.ventures, s)` use `.make(.ventures, s)`; else when `store.engine?.unlockRoadmap().first(where: { $0.id == "gate." + Gate.ventures.rawValue })` exists use `.gate(item)`; else `LockedFeatureSummary(title: tab.title, requirement: store.tabLockReason(tab) ?? "Not open yet", progress: 0, progressText: "")`. Identifier `tab-locked`. In `RootView.swift`, `TabContent.body`: replace `Color.clear.ledgerBackground()` (the blank page, `RootView.swift:136-137`) with `LockedTabScreen(tab: tab)`.
  7. `WorldApp.swift` line `if store.levelOpen(.politics) { content() } else { LevelLockScreen(feature: .politics, back: home) }` (today line 106): the else branch becomes `LevelLockCard(feature: .politics)` inside the World page's own `MBScroll` (the World header and its back stay).
- Beats (tap on a locked card):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `shake`: offset x 0, 6, -6, 4, 0 over 300 ms (keyframes, linear) | `refuse` | `refuse` |
  | 300 | rest | none | none |

- Reduce Motion: `shake` RM, opacity 1, 0.5, 1 over 0.3 s; haptic and sound kept.
- Do not: show a toast as well as the shake (DESIGN 6.12: no toast); compute the progress in `body`; keep a second back button; show the locked card for a feature that is open (always check `LevelGates.isOpen` in the summary builder); invent a requirement text (use `LevelGates` and `UnlockRoadmapItem` text).
- Bugs to fix in passing: `Features/Root/RootView.swift:136-137` the locked Startups tab is an empty page; `Features/Home/LevelLock.swift:42-45` a second Back button under the header's; `LevelLock.swift:62` `LevelLockRow` unused; `LevelLock.swift:84-109` `HomeNextUnlock` reads the engine in `body`.
- Proof: shot `Z01-states-gallery` (10-A) shows the locked card; the owner checks "Startups locked" on a new career in R7 (10 Finish line 1 covers a locked tab when the owner picks it); `which=build` after phase 2 green.
- Size: S

---

### Common steps for the empty-state packages 10-C1 to 10-C5

For each row of R1 that the package owns:
1. Open the file named. Find the empty branch with the locator; when the locator finds nothing (the stage that rebuilt the screen wrote other text), find the `if` or `switch` that tests the "Empty when" condition.
2. The condition must be a field of the screen's summary struct (`ScreenSummary`, stage 3), for example `isEmpty: Bool` or the count it tests. When it is computed in `body` today, move the computation into the summary's `make` and read the field in `body`.
3. Write `MBEmptyState(drawing: .<drawing>, title: "<text>", actionTitle: <title or nil>, action: <closure or nil>)` with the row's values exactly, and `.accessibilityIdentifier("empty-<key>")`.
4. Placement as R1 says: "screen" centres the state under the header inside the existing `MBScroll` (`.frame(maxWidth: .infinity, minHeight: 360)` and top padding `MB.Space.xxl`); "card" wraps it in `mbCard()` where the list would be; "sheet content" puts it inside the sheet's content area.
5. Loading and error as the row's "Loading, error" column says. Loading uses `MBSkeletonCard(kind:)` in the shape of the content that is coming, never a spinner; error uses `MBEmptyState.error(retry:)` calling the same function that loaded.
6. Check the row's line of R6 on this screen in the simulator preview or the gallery: text wraps instead of truncating at `.accessibility5`, the VoiceOver label is what R6 says (adjust `accessibilityLabel` on the element when not), and the Reduce Motion version is the one named. Fix what fails in the same file.
7. Run `native/tools/parse-check.sh <files>`. The guard's findings in these files are left for the D package of the folder (phase 3), except in the lines this package writes, which must already use only tokens and components.

Every C package adds one test file `native/App/LedgerUITests/ScreenShotsEmpty<package letter and number>.swift` (for example `ScreenShotsEmptyC1.swift`) with `extension ScreenShotsTests { func testZ<n>_Empty() }` (n = 1 to 5) that opens each route listed under its Proof with `app.open(URL(string: "ledger://test/open?route=<route>")!)` after `clearPopups()` and shoots `screen("empty-<key>")`: `ok(has("empty-<key>", wait: 4), "populated in the showcase")`. A screen the showcase game fills writes `SKIPPED-...` with that reason; the gallery shots of 10-A are then the proof of its state.

Beats, Reduce Motion: as 10-A (the empty state carries them). Do not, for all five: change a screen's layout beyond its empty, loading and error branches (the stage that rebuilt it owns the rest); write a second line of text under the drawing; add a second action; show the shared `.emptyTray` on any of the 40 screens; leave a `ProgressView` or a blank `Color.clear` as a loading state.

### 10-C1. Empty states: Home, Inbox, Reports, Season Pass, Cabinet

- Goal: the player's first Home, Inbox, Reports, Season Pass collection and Cabinet each say, with their own gold drawing, what will appear there and how to get it.
- Files:
  - Create: `native/App/LedgerUITests/ScreenShotsEmptyC1.swift`
  - Change: `native/App/Ledger/Features/Home/HomeCards.swift`, `native/App/Ledger/Features/Inbox/InboxView.swift`, `native/App/Ledger/Features/Reports/ReportsView.swift`, `native/App/Ledger/Features/Season/SeasonView.swift`, `native/App/Ledger/Features/Store/CabinetView.swift`; the summary files beside them only when step 2 of the common steps applies
  - Delete: none
- Build: the common steps for R1 rows 1 to 5.
- Bugs to fix in passing: `Features/Inbox/InboxView.swift:241` "Nothing needs you" header shown above an empty list (keep one empty message: R1 row 2); `Features/Season/SeasonView.swift:211` collection empty state is a bare line.
- Proof: shots `Z1-empty-inbox`, `Z1-empty-season`, `Z1-empty-cabinet` from routes `app:inbox`, `seasonPass`, `cabinet`; gallery rows 1 to 5 in `Z01`.
- Size: M

### 10-C2. Empty states: the company page

- Goal: every part of a company page that starts empty (team, hiring, contracts, projects, licences, equipment, showroom, yard, pens, products, customers, and a company that no longer exists) shows its own drawing and the step that fills it.
- Files:
  - Create: `native/App/LedgerUITests/ScreenShotsEmptyC2.swift`
  - Change: `native/App/Ledger/Features/Companies/CompanyTeam.swift`, `HireWorkersView.swift`, `CompanyContracts.swift`, `CompanyProjects.swift`, `PaperSignSheet.swift`, `CompanyEquipment.swift`, `CarDealerSection.swift`, `UsedCarYardView.swift`, `CompanyEnergy.swift` (`CompanySalmon` only; `FlatRow` stays), `CompanyDetailView.swift`, `CompanySales.swift`, `CompanyCustomers.swift`, and every other file in `native/App/Ledger/Features/Companies/` that contains the text `This company no longer exists` (all under `native/App/Ledger/Features/Companies/`)
  - Delete: none
- Build: the common steps for R1 rows 6 to 17. Rows 6 to 10 already use their drawings (7b): only check text, identifier, placement and R6.
- Bugs to fix in passing: `Features/Companies/CompanyCustomers.swift:110` empty accounts branch shows a bare line; `Features/Companies/CompanySales.swift:23` a company with no item shows an empty list.
- Proof: shot `Z2-empty-companyGone` is not reachable by route (gallery row 15 is its proof); routes `company:cafe:customers` and `company:cardealer:salesMarket` shoot `Z2-empty-customers` and `Z2-empty-showroom` when empty; gallery rows 6 to 17.
- Size: M

### 10-C3. Empty states: group, boardroom, chains, franchises, supply, startups, partners

- Goal: the empire screens that start empty say what builds them, each with its own drawing.
- Files:
  - Create: `native/App/LedgerUITests/ScreenShotsEmptyC3.swift`
  - Change: `native/App/Ledger/Features/Companies/GroupHome.swift`, `GroupBoardroom.swift`, `ChainView.swift`, `FranchiseBrandsView.swift`, `CompanySupply.swift`, `JointVenturePartners.swift` (all under `native/App/Ledger/Features/Companies/`), `native/App/Ledger/Features/Phone/StartupsYours.swift`, `native/App/Ledger/Features/Phone/StartupsShares.swift`
  - Delete: none
- Build: the common steps for R1 rows 18 to 25.
- Bugs to fix in passing: `Features/Companies/GroupView.swift:71` "no longer in your group" uses the old `EmptyState` (10-D1 sweeps the file; here only the drawing rule: it uses `MBEmptyState.nothingFound`, not a main-screen drawing).
- Proof: route `startups` shoots `Z3-empty-startups`; gallery rows 18 to 25.
- Size: M

### 10-C4. Empty states: Bank, Activity, Desk, News, Reviews

- Goal: the money and news apps of the phone show their own drawing when there is nothing yet, and say when there will be.
- Files:
  - Create: `native/App/LedgerUITests/ScreenShotsEmptyC4.swift`
  - Change: `native/App/Ledger/Features/Phone/BankStatementsTab.swift`, `BankView.swift`, `ActivityView.swift`, `DeskApp.swift`, `NewsView.swift`, `PlayerNewsSection.swift` (player news loading and error), `CompetitionReviews.swift` (all under `native/App/Ledger/Features/Phone/`)
  - Delete: none
- Build: the common steps for R1 rows 26 to 31.
- Bugs to fix in passing: `Features/Phone/CompetitionReviews.swift:57` `EmptyState(glyph: Glyph.reviewStar, ...)` (row 31 replaces it).
- Proof: routes `app:bank`, `app:desk`, `app:news`, `app:competition` shoot their rows when empty; gallery rows 26 to 31.
- Size: M

### 10-C5. Empty states: brand apps, Market, Friends

- Goal: the brand apps, the Market and the friends list each show their own drawing and the step that fills them, with shimmering outlines while the network answers.
- Files:
  - Create: `native/App/LedgerUITests/ScreenShotsEmptyC5.swift`
  - Change: `native/App/Ledger/Features/Phone/AirStayApp.swift`, `TechProApp.swift`, `AtlasApp.swift`, `LuxuryVault.swift`, `MarketplaceApp.swift`, `MarketplacePlayers.swift` (all under `native/App/Ledger/Features/Phone/`), `native/App/Ledger/Features/Store/AuctionsApp.swift`, `native/App/Ledger/Features/Market/MarketInvest.swift`, `native/App/Ledger/Features/Market/MarketExchange.swift`, `native/App/Ledger/Features/Online/FriendsScreen.swift`
  - Delete: none
- Build: the common steps for R1 rows 32 to 40.
- Bugs to fix in passing: `Features/Market/MarketInvest.swift:45-46` and `:103` `EmptyState(glyph: Glyph.invest, ...)`; `Features/Market/MarketExchange.swift:148-149`, `:160-161` old `EmptyState`s (row 39 for orders; the share list with no prices uses `MBEmptyState.nothingYet(title: "No shares to show yet. Prices appear after the market's first close.")`); `Features/Online/FriendsScreen.swift:147` empty friends list in a settings group.
- Proof: routes `app:airStay`, `app:techPro`, `app:atlas`, `app:luxury`, `app:marketplace`, `app:auctions`, `app:market` shoot their rows when empty; gallery rows 32 to 40.
- Size: M

---

### 10-F1. The guard script (written first, wired into CI last)

- Goal: one command lists every one-off font, colour, corner, spacing and retired API left in the app, so the sweep can be measured and, later, can never come back.
- Files:
  - Create: `native/tools/ci/design-guard.py`, `native/tools/ci/test_design_guard.py`, `native/tools/ci/design-guard-allow.txt`
  - Change: none
  - Delete: none
- Build:
  1. `design-guard-allow.txt`: two comment lines only: `# Exceptions to design-guard.py: one per line as "<rule id> | <path under native/App/Ledger> | <source line, whitespace collapsed>".` and `# Each entry has a comment line above it saying why. Stale entries fail the run.`
  2. `design-guard.py` (python 3, standard library only, executable), exactly this structure:

     ```python
     #!/usr/bin/env python3
     """Fails when the app source uses a one-off font, colour, corner, spacing or a retired API instead of the design tokens."""
     import argparse, pathlib, re, sys

     HERE = pathlib.Path(__file__).resolve().parent
     DEFAULT_ROOT = HERE.parents[1] / "App" / "Ledger"
     DEFAULT_ALLOW = HERE / "design-guard-allow.txt"

     # (rule id, pattern, paths where the pattern is allowed; a path ending in "/" is a folder)
     RULES = [
         ("font-system", r"\bFont\.system\(|\.font\(\s*\.system\(|\.system\(size:", ["Design/Icons/MBIcon.swift"]),
         ("font-custom", r"\bFont\.custom\(|UIFont\(name:|UIFont\.systemFont\(", ["Design/Type/"]),
         ("font-design", r"design:\s*\.(serif|rounded|monospaced)", []),
         ("font-textstyle", r"\.font\(\s*\.(largeTitle|title|title2|title3|headline|subheadline|body|callout|footnote|caption|caption2)\b", []),
         ("color-hex", r"\bColor\(hex:", ["Design/"]),
         ("color-rgb", r"\bColor\(red:|UIColor\(red:|Color\(\.sRGB", ["Design/Tokens/"]),
         ("color-bw", r"\bColor\.(white|black)\b|\.(foregroundStyle|foregroundColor|fill|background|tint|stroke)\(\s*\.(white|black)\b", ["Design/"]),
         ("color-system", r"\bColor\.(red|green|blue|orange|yellow|purple|pink|gray|mint|teal|cyan|indigo|brown|primary|secondary)\b|\.(foregroundStyle|foregroundColor|tint)\(\s*\.(red|green|blue|orange|yellow|purple|pink|gray|primary|secondary)\b", []),
         ("radius-number", r"cornerRadius:\s*[0-9]", ["Design/"]),
         ("padding-number", r"\.padding\(\s*[0-9]|\.padding\(\s*\.[A-Za-z]+\s*,\s*[0-9]|\.padding\(\s*\[[^\]]*\]\s*,\s*[0-9]|EdgeInsets\(top:\s*[0-9]", ["Design/"]),
         ("spacing-number", r"spacing:\s*([1-9]|0\.[0-9]*[1-9])", ["Design/"]),
         ("shadow", r"\.shadow\(", ["Design/"]),
         ("blur", r"\.blur\(", ["Design/"]),
         ("material", r"\.(ultraThin|thin|regular|thick|ultraThick|bar)Material\b|\bMaterial\.", []),
         ("glass-effect", r"\.glassEffect\(|GlassEffectContainer", ["Design/Surfaces/", "Design/Components/"]),
         ("sf-symbol", r"\bImage\(systemName:|UIImage\(systemName:|systemImage:", ["Design/Icons/MBIcon.swift"]),
         ("image-load", r"UIImage\(named:|UIImage\(contentsOfFile:|preparingForDisplay\(\)", ["Design/Art/"]),
         ("animation-literal", r"withAnimation\(\s*\.|\.animation\(\s*\.(easeIn|easeOut|easeInOut|linear|spring|bouncy|smooth|snappy|interactiveSpring|interpolatingSpring|default)\b|\bAnimation\.(easeIn|easeOut|easeInOut|linear|spring|bouncy|smooth|snappy)\(", ["Design/Motion/"]),
         ("haptic-api", r"UI(Impact|Notification|Selection)FeedbackGenerator|\.sensoryFeedback\(|CHHapticEngine", ["Design/Feel/"]),
         ("sound-api", r"AudioServicesPlaySystemSound|AVAudioPlayer\(|AVAudioEngine\(", ["Design/Sound/"]),
         ("stock-control", r"\bToggle\(|\bPicker\(|\bMenu\s*[({]|\bStepper\(|\bSlider\(|\bProgressView\b|\bList\s*[({]|\.sheet\(|confirmationDialog\(|\bPasteButton\b|\bDisclosureGroup\b|\.swipeActions\(", []),
         ("motion-read", r"accessibilityReduceMotion|isReduceMotionEnabled|isLowPowerModeEnabled", ["Design/Motion/MBMotion.swift", "Design/ReduceMotionSource.swift"]),
         ("store-object", r"@EnvironmentObject\s+(private\s+)?var\s+store\b|\.environmentObject\(\s*store\s*\)", []),
         ("store-heading", r"\.(tell|show)\(\s*\"(Done|Problem)\"", []),
         ("legacy-name", r"\bTheme\.|\bTextStep\b|\.textStyle\(|\.capsLabel\(|\.popupText\(|\bHaptics\.|\bSoundCues?\b|\bOutsidePalette\b|\.outsideScreen\(|\.appScreen\(|\.ledgerBackground\(|\.centerSheet\(|\.confirmAction\(|\bPressableStyle\b|\bCountedFigure\b|\bLedgerGlyph\b|\bGlyphView\b|\bGlyph\.|\bEmptyState\(|\bLoadingState\(|\bNoteCard\(|\bAcctNotice\(|\bLockedBlock\b|\bLedgerField\(|\.glassSurface\(|\.elevation\(|\bMotion\.", []),
     ]
     GONE = [ ... ]  # the list of R4 "Files that must not exist", as strings relative to native/App/Ledger

     def load_allow(path):
         entries = set()
         if path.exists():
             for raw in path.read_text(encoding="utf-8").splitlines():
                 line = raw.strip()
                 if not line or line.startswith("#"):
                     continue
                 rule, rel, text = (part.strip() for part in line.split("|", 2))
                 entries.add((rule, rel, text))
         return entries

     def scan(root, only):
         compiled = [(rid, re.compile(rx), allowed) for rid, rx, allowed in RULES]
         hits = []
         for path in sorted(root.rglob("*.swift")):
             rel = path.relative_to(root).as_posix()
             if only and not any(rel == o or rel.startswith(o.rstrip("/") + "/") for o in only):
                 continue
             for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                 code = line.split("//", 1)[0]
                 if not code.strip():
                     continue
                 text = " ".join(line.split())
                 for rid, rx, allowed in compiled:
                     if rx.search(code) and not any(rel == a or (a.endswith("/") and rel.startswith(a)) for a in allowed):
                         hits.append((rid, rel, n, text))
         if not only:
             for rel in GONE:
                 if (root / rel).exists():
                     hits.append(("gone-file", rel, 0, "this file must not exist"))
         return hits

     def main():
         ap = argparse.ArgumentParser(description=__doc__)
         ap.add_argument("--root", type=pathlib.Path, default=DEFAULT_ROOT)
         ap.add_argument("--allow", type=pathlib.Path, default=DEFAULT_ALLOW)
         ap.add_argument("--path", action="append", default=[], help="limit to a file or folder under the root (repeatable)")
         ap.add_argument("--count", action="store_true", help="print counts per rule and folder instead of each finding")
         args = ap.parse_args()
         only = [p.removeprefix("native/App/Ledger/") for p in args.path]
         allow = load_allow(args.allow)
         hits = scan(args.root, only)
         used = {(r, p, t) for r, p, _, t in hits if (r, p, t) in allow}
         findings = [h for h in hits if (h[0], h[1], h[3]) not in allow]
         stale = [] if only else sorted(allow - used)
         if args.count:
             counts = {}
             for rid, rel, _, _ in findings:
                 key = (rid, "/".join(rel.split("/")[:2]))
                 counts[key] = counts.get(key, 0) + 1
             for (rid, folder), c in sorted(counts.items()):
                 print(f"{c:5d}  {rid:18s} {folder}")
         else:
             for rid, rel, n, text in findings:
                 print(f"{rel}:{n}: [{rid}] {text}")
         for rid, rel, text in stale:
             print(f"stale allow entry: {rid} | {rel} | {text}")
         print(f"{len(findings)} findings, {len(stale)} stale allow entries")
         return 1 if findings or stale else 0

     if __name__ == "__main__":
         sys.exit(main())
     ```

     Fill `GONE` with the 74 paths of R4 written out one per line. `chmod +x`.
  3. `test_design_guard.py` (`unittest`, standard library): builds a temporary root with `tempfile.TemporaryDirectory()`, writes `Features/Bad.swift` with one line per rule that must fire (for example `Text("a").font(.system(size: 12))`, `Color(hex: 0xFFFFFF)`, `.cornerRadius: 12` written as `RoundedRectangle(cornerRadius: 12)`, `VStack(spacing: 6)`, `.padding(.horizontal, 20)`, `Toggle("x", isOn: $b)`, `withAnimation(.easeOut) {}`, `Theme.ink`, `Motion.sleep(1)`), `Design/Icons/MBIcon.swift` with `Image(systemName: "x")`, `Features/Good.swift` with `MBMotion.sleep(1)`, `MBGlyph.coin`, `VStack(spacing: 0)` and a comment line `// Color(hex: 1)`, and runs `design-guard.py --root <tmp> --allow <tmp>/allow.txt` through `subprocess`. Tests: `testEveryRuleFires` (each rule id of the bad file appears in the output), `testAllowedPlaceIsQuiet` (no `sf-symbol` line for `Design/Icons/MBIcon.swift`), `testGoodFileIsQuiet` (no line names `Features/Good.swift`), `testAllowEntrySuppresses` (an allow line for the `Toggle` line removes that finding), `testStaleEntryFails` (an allow line for a text that does not occur prints `stale allow entry` and exits 1).
- Beats: none. Reduce Motion: not applicable.
- Do not: add a rule DESIGN 15.2 rule 8 and R4 do not list; scan `LedgerTests` or `LedgerUITests` (tests may use system types); match inside comments; make the script depend on a package outside the standard library; wire it into CI here (10-F2 does, once the tree is clean).
- Bugs to fix in passing: none (new files).
- Proof: `python3 native/tools/ci/test_design_guard.py` passes here (Linux); `python3 native/tools/ci/design-guard.py --count` prints the starting counts, pasted into the commit message.
- Size: M

---

### Common steps for the sweep packages 10-D1 to 10-D5

1. Run `python3 native/tools/ci/design-guard.py --path <each owned folder> --count`; paste the counts into the first commit message.
2. Carry out the R5 rows whose Package column names this package, top to bottom, each with the grep rule.
3. Run the guard without `--count` and fix every finding with the R3 rule for its rule id: `font-*` R3.1; `color-*` R3.2; `radius-number` R3.3; `padding-number`, `spacing-number` R3.4; `shadow`, `blur`, `material`, `glass-effect` R3.5; `stock-control` R3.6; `legacy-name`, `store-object`, `store-heading`, `sf-symbol`, `image-load` (use `MBArt`), `animation-literal` (use the `MBMotion` name with the same character: an ease-out of up to 0.2 s is `MBMotion.fade`, a spring is `MBMotion.enter`, a press is `MBMotion.pressDown`/`release`), `haptic-api`, `sound-api`, `motion-read` (read `\.mbMotion`) R3.7.
4. Any remaining empty, loading or locked branch that is not one of the 40 rows of R1 uses the shared set: `MBEmptyState.nothingYet`, `.nothingFound` or `.error(retry:)`; `MBSkeletonCard`; `LevelLockCard(feature:)` or `MBLockedCard`. A list that can be empty and shows nothing today gets `MBEmptyState.nothingYet(title:)` with a one-line sentence that says what will appear there (written by the package, sentence case, at most 70 characters).
5. Rerun the guard on the owned folders: `0 findings`, except `legacy-name` findings whose only match is `Motion.sleep(` or `Motion.elapsed(` (10-E1 renames those everywhere at once). A finding that cannot be removed without changing a decision goes into `design-guard-allow.txt` with a `#` reason line and is listed in the commit message; the lead accepts or rejects each.
6. `native/tools/parse-check.sh` on every changed file.

Beats: none. Reduce Motion: unchanged by the sweep (the components carry it). Do not, for all five: change what a screen shows or how it moves beyond the token swap (a sweep is not a redesign: stages 4 to 9 own the designs); round a value down to make a screen tighter (ties round up); introduce a token, colour or role that DESIGN.md does not define; edit a file outside the package's folders (shared design files belong to 10-A and 10-E1; `MBIcon.swift` is closed after 10-A, so an icon case still missing goes to the lead, who adds it); delete a type another folder still uses.

### 10-D1. Sweep and dead code: `Features/Companies`

- Goal: every company, group, chain and supply screen uses only the game's tokens and components, and the dead pieces named in the reports are gone.
- Files:
  - Create: none
  - Change: every file in `native/App/Ledger/Features/Companies/` that the guard lists or R5 names
  - Delete: `native/App/Ledger/Features/Companies/CompanyCoverage.swift` only under R5 DL-14's condition; files left empty by R5 rows
- Build: the common steps; R5 rows DL-01 to DL-23.
- Bugs to fix in passing: R5 rows DL-03, DL-07, DL-13, DL-15, DL-22; `Features/Companies/GroupView.swift:71` old `EmptyState` becomes `MBEmptyState.nothingFound(title: "This company is no longer in your group.", actionTitle: "Back", action: { dismiss() })`; the sibling-screen padding and width drift of `map/chain-franchise-supply.md` cross-cutting item 8 (padding `page`, `margin`, `l` and max widths 1100, 760, 560): every screen uses `MBScroll`'s page margin and max width 560.
- Proof: guard on `Features/Companies` prints `0 findings` (except the two `Motion.` names); `which=build` after phase 3 green.
- Size: L

### 10-D2. Sweep and dead code: `Features/Phone`

- Goal: the phone, its apps and the founding flow use only the game's tokens and components; dead flows and the dead iCloud backup are gone.
- Files:
  - Create: none
  - Change: every file in `native/App/Ledger/Features/Phone/` that the guard lists or R5 names
  - Delete: `native/App/Ledger/Core/CloudBackup.swift` (R5 DL-37, after its callers in `Features/Phone` are gone); files left empty by R5 rows
- Build: the common steps; R5 rows DL-24 to DL-37.
- Bugs to fix in passing: R5 rows DL-26, DL-28, DL-35; `map/phone-outside-apps.md` item 6 (six money formatters): any money text left outside `MBMoneyFormat` in `Features/Phone` goes through `MBMoney` or `MBMoneyFormat`.
- Proof: guard on `Features/Phone` prints `0 findings` (except the two `Motion.` names); `which=build` after phase 3 green.
- Size: L

### 10-D3. Sweep and dead code: `Features/Market`, `Features/World`, `Features/Online`

- Goal: Market, World, friends, profiles and the admin screens use only tokens and components; the World area's private type scale (the worst bypasses: `World/OnlineWorldScreens.swift` 20, `ElectionScreen.swift` 16, `WorldKit.swift` 11, `WorldApp.swift` 10, `ShadowScreen.swift` 9 direct fonts) is gone.
- Files:
  - Create: none
  - Change: every file in `native/App/Ledger/Features/Market/`, `native/App/Ledger/Features/World/`, `native/App/Ledger/Features/Online/` that the guard lists or R5 names
  - Delete: `native/App/Ledger/Features/Market/MarketLegacy.swift` (R5 DL-42, when no caller is left); files left empty by R5 rows
- Build: the common steps; R5 rows DL-39 to DL-45. The admin screens (`Features/Online/Admin*.swift`) are swept like every other screen (8c-M made them tokens only; this package removes any stock control left with R3.6).
- Bugs to fix in passing: `map/market.md` cross-cutting item 5 (`DataAnalystCard` and `BigMeetingOfferBlock` on `Theme` constants, `Features/Market/DataAnalystCard.swift`, `Features/Market/InvestGroupStakes.swift:10`): R3.7.
- Proof: guard on the three folders prints `0 findings` (except the two `Motion.` names); `which=build` after phase 3 green.
- Size: L

### 10-D4. Sweep and dead code: Store, Profile, Cosmetics, Season, Goals, Reports, Home, Inbox, Root, Start, Stats, Paywall, Gallery

- Goal: rewards, profile, the day loop screens, the shell and the gallery use only tokens and components; the dead Store stubs, the unread profile list, the dead popups and the iPad sidebar are gone.
- Files:
  - Create: none
  - Change: every file in `native/App/Ledger/Features/` under `Store/`, `Profile/`, `Cosmetics/`, `Season/`, `Goals/`, `Reports/`, `Home/`, `Inbox/`, `Root/`, `Start/`, `Stats/`, `Paywall/`, `Gallery/` that the guard lists or R5 names
  - Delete: `native/App/Ledger/Features/Cosmetics/CosmeticsUI.swift` (DL-55), `native/App/Ledger/Features/Root/GamePopups.swift` and `native/App/Ledger/Features/Root/DecisionAnswerKit.swift` when R5 DL-66 and DL-67 leave them empty; files left empty by R5 rows
- Build: the common steps; R5 rows DL-46 to DL-60 and DL-62 to DL-71. `Store` keeps its louder look through `MBRarity.vivid` and the 3 s sheen (decision 9.1): the sweep changes values, not that character.
- Bugs to fix in passing: R5 rows DL-52, DL-58, DL-69; `Features/Store/AdGoldBubble.swift` (7 direct fonts in `map/design-foundation.md`, and the ad bubble transition with no animation behind it at `:33`: the bubble enters with `cardIn` and leaves with `cardOut`).
- Proof: guard on the listed folders prints `0 findings` (except the two `Motion.` names); `which=build` after phase 3 green.
- Size: L

### 10-D5. Sweep and dead code: `Core` and `LedgerApp.swift`

- Goal: the store and app entry carry no dead published values, stubs or leftover UIKit appearance set-up.
- Files:
  - Create: none
  - Change: every file in `native/App/Ledger/Core/` (except `Core/CloudBackup.swift`, which is 10-D2's) and `native/App/Ledger/LedgerApp.swift` that the guard lists or R5 names
  - Delete: `native/App/Ledger/Core/CustomTab.swift` (DL-80), `native/App/Ledger/Core/RememberedDetails.swift` (DL-81), `native/App/Ledger/Core/PhoneAlerts.swift` when DL-73 leaves it empty
- Build: the common steps; R5 rows DL-72 to DL-82. `Core/GameStore+Popups.swift`: `HomeAlertPopup` (DESIGN 15.3) is verified gone (stage 5).
- Bugs to fix in passing: `LedgerApp.swift:40` `UITableViewCell.appearance().backgroundColor = UIColor(red: ...)` (a raw colour as well as dead code); `Core/GameStore.swift:833-835` stray deprecation attribute.
- Proof: guard on `Core` and `LedgerApp.swift` prints `0 findings` (except the two `Motion.` names); `which=build` after phase 3 green.
- Size: M

---

### 10-E1. Retire the old design kit

- Goal: one design system is left in the code; nothing the player sees can fall back to the old look.
- Files:
  - Create: `native/App/Ledger/Design/Components/WrapRow.swift`, `native/App/Ledger/Features/Companies/HireFeedback.swift`, `native/App/Ledger/Features/Companies/StructureWords.swift`, `native/App/Ledger/Features/Companies/BrandWords.swift`, `native/App/Ledger/Features/Profile/PlayerCardData.swift`, `native/App/Ledger/Core/UnlockPrompt.swift`, and `native/App/Ledger/Features/Home/CoachTours.swift` only when stage 6 did not already move the tour data
  - Change: `native/App/Ledger/Design/Motion/MBMotion.swift`, `native/App/Ledger/Design/Icons/MBGlyph.swift`, `native/App/Ledger/Design/Components/MBConfirm.swift`, `native/App/Ledger/Design/Components/MBControls.swift`, `native/App/Ledger/Design/Components/MBChips.swift`, `native/App/Ledger/Design/Surfaces/MBGround.swift`, `native/App/Ledger/Design/Tokens/MBColor.swift`, `native/App/Ledger/Design/Tokens/MBMetrics.swift`, `native/App/Ledger/Design/AnimatedArt.swift`, `native/App/Ledger/Design/ItemArt.swift`, `native/App/Ledger/Design/ArtLibrary.swift`, `native/App/Ledger/Design/FaceSheet.swift`, and every app file that calls `Motion.sleep(` or `Motion.elapsed(` (step 2 renames them all at once; this package runs alone)
  - Delete: the whole files of R4 "Files that must not exist" that are under `Design/`, `native/App/Ledger/Design/ThumbnailView.swift`, `native/App/Ledger/Features/Phone/OutsideChrome.swift`, `native/App/LedgerTests/PopupHostTests.swift`, `native/App/LedgerTests/PopupQueueTests.swift`, `native/App/LedgerTests/PopupSizingTests.swift`
- Build:
  1. Moves first (DESIGN 15.3), each only when the target does not already hold the type (stages 1 to 9 moved some): `Color(hex:opacity:)` into `Design/Tokens/MBColor.swift`; `Theme.windowInsets` into `Design/Tokens/MBMetrics.swift` as `MB.windowInsets` (rename the callers); `SVGPathData` into `Design/Icons/MBGlyph.swift`; `WrapRow` into the NEW `Design/Components/WrapRow.swift`; `PendingAction` and `ConfirmThreshold` into `Design/Components/MBConfirm.swift`; `KeyboardDismiss` and `keyboardDismissable` into `Design/Components/MBControls.swift`; `SwipeBackDelegate`, `SwipeBackSteps`, `swipeBackEnabled`, `noSidewaysDrag` into `Design/Navigation/SwipeBack.swift`; `ScreenBackdropKey` into `Design/Surfaces/MBGround.swift`; `MarkerBudget`, `MarkerBudgetKey`, `MarkerPageActiveKey`, `MarkerBudgetScope` into `Design/Components/MBChips.swift`; `HireFeedback` with its `extension HireFeedback` from `PopupStyle.swift` into the NEW `Features/Companies/HireFeedback.swift`; `StructureWords` into the NEW `Features/Companies/StructureWords.swift`; `BrandWords` (text only; `BrandBar` is deleted) into the NEW `Features/Companies/BrandWords.swift`; `PlayerCardData` and `ProfileBadge` into the NEW `Features/Profile/PlayerCardData.swift`; `UnlockPrompt` into the NEW `Core/UnlockPrompt.swift`; `FirstRunFlags`, `CoachStop`, `CoachTrigger`, `CoachRoute`, `CoachTour`, `CoachTours` into the NEW `Features/Home/CoachTours.swift` (without `FirstRunFlags.tour`, `FirstRunFlags.customTabTip`, `CoachStop.happened`: R5 DL-71); `ArtLibrary.swift`, `ItemArt.swift`, `FaceSheet.swift` into `Design/Art/` with `git mv` (`ArtLibrary`'s `NSCache` goes: every read is through `MBArtLoader`, or `ArtLoaded`/`ArtImage` where stage 3 used those names); `NavigationRoutes.swift` into `Design/Navigation/` when it is not there yet.
  2. `Motion.sleep` and `Motion.elapsed`: copy both functions unchanged into `enum MBMotion` (`Design/Motion/MBMotion.swift`) as `static func sleep(_ seconds: Double) async` and `static func elapsed(_ now: Date, since start: Date) -> Double`, both `@MainActor`, with their one-line comments; then `grep -rl -E '\bMotion\.(sleep|elapsed)\(' native/App/Ledger native/App/LedgerUITests | xargs sed -i -E 's/\bMotion\.(sleep|elapsed)\(/MBMotion.\1(/g'`. Afterwards `grep -rn -E '\bMotion\.' native/App/Ledger` prints nothing outside `Design/Motion.swift`.
  3. Trims (DESIGN 15.3 second table): `AnimatedArt.swift` deletes `AnimatedClip`, `LoopingPlayer`, `PlayerView`, `ArtLibrary.animationURL` (R5 DL-88) and keeps `OpeningClip`, `ClipLook`, `ClipGrade`, `OneShotClip`, `OneShotView`, `ArtLibrary.openingClip`; `ItemArt.swift` keeps `ArtAsset` and `EquipmentTradeKey` and deletes `ItemArt`, `SlotImage`, `LogoBadge`, `catalogueImage` and `init(avatar:)` (R5 DL-99); `ThumbnailView.swift` is deleted (move `ThumbKind` to the one feature file that still uses it when grep finds one); `NavigationRoutes.swift` loses `ReturnBar` and `SidebarLabel` (R5 DL-97).
  4. Delete every whole file of the first table of DESIGN 15.3 that still exists (R4's list under `Design/`), each after grepping every type the table names for it: when a type still has a caller, the caller is a leftover of a D package: replace the call by R3.7 in this package (this package runs alone, so it may edit any file for this purpose) and record it in the commit message. This covers R5 rows DL-84 to DL-98, DL-100, DL-101, DL-102 and the stage-1 shims of 1-M step 12 (`Theme`, `LiquidGlass`, `glassSurface`, `glassCapsule`, `Card`, `LedgerBackdrop`, `LedgerBackground`, `GlyphView`, `LedgerGlyph`, `IconCircle`, `RedBubble`, `RoundBackButton`, `AppScreen`, `PrimaryButtonStyle`, `SecondaryButtonStyle`, `TertiaryButtonStyle` and the aliases, `Haptics`, `SoundCues`).
  5. Delete `Features/Phone/OutsideChrome.swift` (`outsideScreen`) and the three popup unit tests (R5 DL-103). `PopupGallery.swift` was deleted by 0-D: verify.
  6. Run `python3 native/tools/ci/design-guard.py` with no `--path`: it prints `0 findings, 0 stale allow entries`. If it does not, fix each finding with R3 (any file) and run it again.
- Beats: none. Reduce Motion: not applicable.
- Do not: delete a file while a type in it has a caller; move a type and change its body in the same commit (move first, unchanged, then change); keep a forwarding alias (`typealias Card = ...`) to save a call site; delete `EmblemCatalog.swift`, `EmblemView.swift`, `RewardThumb.swift` or `Words.swift` (DESIGN 15.3 keeps them).
- Bugs to fix in passing: R5 rows DL-84 to DL-103 (all named there with file and line).
- Proof: the full guard run prints `0 findings, 0 stale allow entries`; `which=build` green (the second compile of the stage); `which=proof` unit tests pass without the three popup tests.
- Size: L

---

### 10-E2. Remove the art nothing shows

- Goal: the download is smaller by the dead art sets (about 4 MB), and no picture is shipped that the game never shows.
- Files:
  - Create: none
  - Change: none (only when step 1 finds a reference: the file holding it, to remove the reference)
  - Delete: `native/App/Ledger/Assets.xcassets/Store/` (seven `store.band.*` sets), `native/App/Ledger/Assets.xcassets/Art/` (nine empty folders), `native/App/Ledger/Assets.xcassets/HomeBackdrop.imageset` (verify gone after 1-M), and in `native/App/Ledger/Resources/Content/art/`: the 18 `avatar.av.*.png`, 8 `event.*.png`, 8 `city.*.png`, the 14 `icon.*.png` other than `icon.gift.png` and `icon.xpstar.png`, the 30 `box.<kind>.f1.png` to `box.<kind>.f5.png`, and `offer.firstpurchase.png`
- Build:
  1. Before deleting a set, prove nothing names it: `grep -rnE '"(store\.band|avatar\.av|event\.|city\.|offer\.firstpurchase)' native/App native/Engine/Sources --include=*.swift --include=*.json`, `grep -rnE '"icon\.(bell|calendar|coinplus|cooldown|goldboost|lock|news|reputation|shield|speedup|streak|trophy|unlock|xpboost)' native/App native/Engine/Sources --include=*.swift --include=*.json`, `grep -rnE '\.f[1-5]"|"\.f" *\+|f\\\(' native/App/Ledger/Features/Store native/App/Ledger/Design --include=*.swift`, and the same three greps over `native/App/Ledger/Resources/Content/art/*/manifest.json` when such files exist. A built name (`"icon." + name`, `"box.\(kind).f\(n)"`) counts as a reference to every file it can form. A set with a reference is kept and listed in the commit message with the line that names it.
  2. `box.box.f4.png`, `box.box.f10.png`, `box.box.f16.png`, `box.box.f26.png` are not in the `f1` to `f5` range: keep them unless the grep of step 1 proves them unused too.
  3. Delete with `git rm -r`. Run `du -sh native/App/Ledger/Resources/Content/art` before and after and put both numbers in the commit message.
- Beats: none. Reduce Motion: not applicable.
- Do not: delete `icon.gift.png` or `icon.xpstar.png` (DESIGN 12.1 keeps them as reward pictures); delete any `moment.*` painting (decision 1.3); re-encode art (stage 3 owns that).
- Bugs to fix in passing: `Design/ItemArt.swift:17` tries `UIImage(named: "art.<cat>.<id>")` in the empty `Art` folders (deleted with them; the lookup itself goes in 10-E1).
- Proof: the greps of step 1 print nothing for every deleted name; `which=build` green; the launch check (`which=launch`) shows `RUNNING`.
- Size: S

---

### 10-F2. The guard in CI

- Goal: a new one-off font, colour, corner, spacing or retired API can no longer reach the app: the build turns red before a Mac minute is spent.
- Files:
  - Create: none
  - Change: `.github/workflows/native-ios.yml`, `native/tools/ci/design-guard-allow.txt`, `CLAUDE.md`, `native/README.md`
  - Delete: none
- Build:
  1. `native-ios.yml`: NEW job `design-guard` placed first under `jobs:`: `runs-on: ubuntu-latest`, `timeout-minutes: 5`, no `if:` (it runs on every push and every dispatch), steps `actions/checkout@v4`, then `python3 native/tools/ci/test_design_guard.py` and `python3 native/tools/ci/design-guard.py` (step name `Design guard: no one-off fonts, colours, corners, spacing or retired APIs`).
  2. Add `needs: design-guard` to the jobs `app-build`, `launch-smoke`, `popup-shots`, `screen-shots` and `proof` (when a job already has `needs`, add `design-guard` to its list). `engine-tests` and `release` are left unchanged.
  3. `design-guard-allow.txt`: keep only entries the lead accepted during the D packages, each with its `#` reason line. The one exception decided here: none. Any entry without a reason line is deleted.
  4. `CLAUDE.md`, section "Build and test": add one line after the line about `swiftc -parse`: `- Before every push touching native/App: python3 native/tools/ci/design-guard.py (the CI job design-guard runs it first; every Mac job waits for it).` `native/README.md`: one sentence in its CI paragraph: "The design guard (`native/tools/ci/design-guard.py`) runs first on every push and dispatch; it fails on a one-off font, colour, radius, spacing or a retired API."
- Beats: none. Reduce Motion: not applicable.
- Do not: run the guard only on push (dispatches build Mac jobs too); add `continue-on-error`; give the Mac jobs an `if: always()` that bypasses the `needs`; touch `native-testflight.yml` or `native-ipa.yml` (release paths stay as stage 0 left them).
- Bugs to fix in passing: none.
- Proof: one `which=build` dispatch: the run shows `design-guard` green before `app-build` starts. Then on a scratch branch (never merged, deleted after), add `Text("x").font(.system(size: 13))` to one feature file and dispatch `which=build`: `design-guard` fails with one `[font-system]` line and `app-build` is skipped. Record both run ids in `native/design/polish/proof/stage-10/runs.txt`.
- Size: S

---

### 10-G1. Accessibility checks that run on CI

- Goal: text size, VoiceOver labels, hit areas and contrast are checked by tests on every proof run, screen by screen, instead of by eye.
- Files:
  - Create: `native/App/LedgerUITests/AccessibilityAuditTests.swift`, `native/App/LedgerTests/ContrastTests.swift`, `native/App/LedgerUITests/ScreenShotsStage10.swift`
  - Change: `native/App/Ledger/Design/Components/MBChips.swift` (`MBSeal` alarm tone only), `native/App/LedgerUITests/ScreenShotsTests.swift` (`extraArguments(for:)` only), `.github/workflows/native-ios.yml` (one line of job `proof`)
  - Delete: none
- Build:
  1. `ContrastTests.swift` (`@MainActor final class ContrastTests: XCTestCase`): a private `func ratio(_ fg: Color, _ bg: Color, over ground: Color = MB.ground) -> Double` that resolves each colour with `UIColor(color).getRed(_:green:blue:alpha:)`, composites a translucent colour over `ground` (and the background over `ground` when it is translucent), and returns the WCAG 2 contrast ratio from relative luminance. Tests, each asserting `>= 4.5` unless stated: `testInksOnCards` (`MB.ink`, `MB.inkSoft`, `MB.inkFaint`, `MB.brass`, `MB.brassHi`, `MB.gain`, `MB.loss`, `MB.caution`, `MB.info` on `MB.cardTop` and on `MB.cardBottom`; measured from the token values: lowest is `MB.inkFaint` on `MB.cardTop` at 4.76); `testInkFaintOnWell` (`MB.inkFaint` on `MB.well` over `MB.cardTop`: 4.58); `testInkOnLitBrass` (`MB.brassInk` on `MB.lit1` to `MB.lit4`, lowest 6.46; `MB.brassInkSoft` on the same, lowest 4.72); `testInkOnFeatureGold` (`MB.brassInk` on `MB.feat1`, `feat2`, `feat3`, lowest 7.9; `feat4` is excluded by DESIGN 13.4 rule 2); `testAccents` (for every `PhoneApp` case and the six World statics: `ink` on `color` and `color` on `MB.cardTop`, lowest 5.79 for AirStay); `testRarity` (each `MBRarity` `ink` on `color` and on `vivid`, lowest 4.90 for epic `vivid`); `testMeaningInks` (`MB.gainInk` on `MB.gain` 8.77, `MB.lossInk` on `MB.loss` 7.70); `testAlarmSeal` (the `MBSeal` alarm text on its fill, see step 2).
  2. `MBSeal` alarm tone (bug found here: `MB.alarmInk` on `MB.alarm` is 3.42 : 1, below 4.5 for its 11 pt `overline` text): the alarm seal's fill becomes a flat `MB.alarmLo` with a 1.5 pt `MB.alarm` edge; text stays `MB.alarmInk` (9.17 : 1). Nothing else of `MBSeal` changes. See "Needed from DESIGN.md" item 4.
  3. `AccessibilityAuditTests.swift` (`final class AccessibilityAuditTests: XCTestCase`, iOS 17 API `XCUIApplication.performAccessibilityAudit(for:_:)`): launch with `ScreenShotsTests.showcaseArguments`, wait for Home as `FilmTests.launch` does, then for each route of this list open `ledger://test/open?route=<route>` (after `clearPopups()`-equivalent: tap `daily-continue` when it exists) and call `try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait]) { issue in ... }`: routes `home`, `group`, `startups`, `phone`, `store`, `app:bank`, `app:stats`, `app:market`, `app:inbox`, `app:news`, `app:desk`, `app:competition`, `app:rankings`, `app:world`, `app:airStay`, `app:techPro`, `app:atlas`, `app:luxury`, `app:marketplace`, `app:auctions`, `app:profile`, `cabinet`, `seasonPass`, `company:cafe`, `company:cafe:customers`, `company:cardealer:salesMarket`, `hire:cafe`, `entity:0:boardroom`, `suppliers`, `newCompany`, `paywall`, `galleryStates`. The issue handler returns `true` (ignore) only for: an issue whose `element` is nil or has an empty identifier and frame smaller than 2 x 2 (decorative layers that SwiftUI still exposes); `.contrast` issues on an element whose identifier starts with `states-` (the gallery's sample drawings at 70% opacity are decoration). Every other issue fails the test, and the test writes all issues of a route (type, element label, identifier, frame) into an `XCTAttachment` named `ax-<route>.txt` before failing, so one run lists them all. Then repeat the whole list with the launch arguments plus `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL` and the audit types `[.dynamicType, .textClipped]` (method `testAuditLargestText`).
  4. `ScreenShotsTests.extraArguments(for:)`: add `"X"` giving `["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]` (`.accessibility1`) and `"Y"` giving `["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]` (`.accessibility5`). `ScreenShotsStage10.swift`: `extension ScreenShotsTests { func testX_TextAX1(); func testY_TextAX5() }`, each shooting with the existing helpers the same twelve screens: Home (`home`), Home lower (`lower`), a company page (`company:cafe`), Bank (`app:bank`), Market (`app:market`), Store (`store`), Profile (`app:profile`), Inbox (`app:inbox`), Group (`group`), Startups (`startups`), Phone (`phone`), the states gallery (`galleryStates`). File names `X01-home-ax1` to `X12-states-ax1` and `Y01-home-ax5` to `Y12-states-ax5`.
- Beats: none. Reduce Motion: not applicable (the Reduce Motion film is 10-H's `testF102_ReducedMoments`).
- Do not: ignore an audit issue type wholesale; mark a decorative layer accessible to silence `.elementDetection` (hide it, DESIGN 13.3 rule 3); lower a test threshold below 4.5 for text; add an in-game accessibility setting (decision 10.2).
- Bugs to fix in passing: `MBSeal` alarm tone contrast (step 2).
- Proof: in `native-ios.yml` job `proof`, step `Unit tests`, add `-only-testing:LedgerUITests/AccessibilityAuditTests` after `-only-testing:LedgerTests` (this one YAML line belongs to this package), so the audit runs with the unit tests on every proof run. The first proof run after this package: `ContrastTests` pass; the `unit.xcresult` attachments `ax-*.txt` list every audit issue (the input of 10-G2). The `which=screens` run holds `X01` to `X12` and `Y01` to `Y12`.
- Size: M

### 10-G2. Accessibility fixes

- Goal: every issue the audit and the text-size shots found is fixed in the screen that has it.
- Files:
  - Create: none
  - Change: the files named by the `ax-*.txt` attachments and the X and Y shots of 10-G1's first proof and screens runs (decided at run time; the package runs alone so it may edit any app file)
  - Delete: none
- Build:
  1. Fetch the run's `unit.xcresult` attachments (`native/tools/filmstrip.sh` does not; use `gh api repos/vaperboy/ledger/actions/runs/<id>/artifacts` and the artifact zip) and list every issue as `<route> | <type> | <identifier or label> | <fix>` in the commit message.
  2. Fix by type: `.sufficientElementDescription` and `.trait`: add the label or trait DESIGN 13.3 and R6 give for that element (money: `MBMoneyFormat.spoken`; icon buttons: the label `MBRoundButton(icon:label:)` already requires; a card: one combined label); `.hitRegion`: grow the hit area to `MB.Space.touch` with `.contentShape` and padding, never the visible size; `.textClipped` and `.dynamicType`: remove the fixed `frame(height:)` or `lineLimit(1)` that clips, let the card grow (`.fit`), and for figures rely on the role's scale factor (R6 rules); `.contrast`: move the text to a token pair that `ContrastTests` covers (never lower an ink below `MB.inkFaint`); `.elementDetection`: hide decorative layers with `accessibilityHidden(true)`.
  3. Run the audit again (one more `which=proof`): no issue.
- Beats: none. Reduce Motion: not applicable.
- Do not: add `accessibilityHidden(true)` to anything that carries words or a value; shrink a figure below its role's scale factor; fix an issue by changing a test.
- Bugs to fix in passing: each issue of step 1.
- Proof: the second `which=proof` run: `AccessibilityAuditTests` pass with no attachment issue; the X and Y shots of the final `which=screens` run show no cut text.
- Size: M

---

### 10-H. Final proof, the owner's sign-off, release

- Goal: the owner plays a build that has been shown, on CI and on his phone, to be whole; only then does the game reach players.
- Files:
  - Create: `native/App/LedgerUITests/FilmTests+10.swift`, `native/design/polish/proof/stage-10/runs.txt`, `native/design/polish/proof/stage-10/review.md`, `native/design/polish/proof/stage-10/signoff.md`
  - Change: `native/App/LedgerUITests/film-list.txt`, `native/tools/filmstrip.sh`, `native/App/Ledger/Design/Events/MBAlarm.swift` and `native/App/Ledger/Design/Events/MBMoment.swift` (test identifiers only), `native/App/LedgerUITests/FeatureToursTests.swift` (R5 DL-112), `.github/workflows/native-tours.yml` (R5 DL-112), root `RELEASE_NOTES.md` (step 11 only)
  - Delete: none
- Build:
  1. Identifiers for the scripted play: in `MBAlarm.swift` each choice button gets `.accessibilityIdentifier("alarm-choice-\(index)")`; in `MBMoment.swift` the Continue button gets `.accessibilityIdentifier("moment-continue")`. No other change.
  2. `filmstrip.sh`: read an optional fourth column `fps` from `film-list.txt` (default 12) and use it in the ffmpeg `fps=` filter and in the label formula (`n*1000/(<fps>*$S)`). Existing lines keep 12.
  3. `FilmTests+10.swift`: `extension FilmTests` with:
     - NEW helper `func settleAfterDay()`: up to 8 times, 1 s apart: tap the first existing of `daily-continue`, `report-continue`, `moment-continue`, `alarm-choice-0`; stop when `next-day` is hittable.
     - `testF100_ThirtyDays` [190 s window], launched with `-ui-slow 1`: 30 times: tap `next-day`, wait up to 6 s for `daily-report` or `report-continue` or `moment-continue` or `alarm-choice-0`, `settleAfterDay()`, `XCTAssertTrue(app.otherElements["home-networth"].exists)`. Write `day <i> ok` with `print` each time.
     - `testF101_AllMoments` [180 s], launched with `-ui-slow 1 -ui-open gallery:events`: tap every button whose identifier begins with `ev.` (query `app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ev.'"))`, in order), `hold(2.5)` after each, then `settleAfterDay()`.
     - `testF102_ReducedMoments` [180 s]: the same with `-ui-reduce-motion YES`.
     - `testF103_ReducedDayTurn` [12 s], `-ui-reduce-motion YES -ui-slow 4`: `url("event?name=day")`.
     - `testF104_StatesFirstTime` [8 s], `-ui-slow 4 -ui-open galleryStates`: tap `First time` in the segmented control.
  4. `film-list.txt`: append `testF100_ThirtyDays 190 1 2`, `testF101_AllMoments 180 1 4`, `testF102_ReducedMoments 180 1 4`, `testF103_ReducedDayTurn 12 4`, `testF104_StatesFirstTime 8 4`. Remove duplicate lines; keep every earlier stage's clip.
  5. R5 DL-111 (verify) and DL-112: delete `testT99_Summary` from `FeatureToursTests.swift`; in `native-tours.yml` change the step that reads `LedgerUITests/tour-only.txt` (line 60 today) to read it only when it exists: `[ -f native/App/LedgerUITests/tour-only.txt ] && ...`.
  6. The CI runs of the stage, in this order, each recorded in `runs.txt` as `<run id> <workflow> <which or only> <result> <one line>`; stop at a failure, fix it in the package that owns the file, and rerun only that run. Budget (stage 0): 2 build, 1 launch, 3 proof, 2 screens, 1 popup, all tours once, cap 800 wall minutes.
     - After phase 3 (D packages): `which=build` (build 1).
     - After 10-E1: `which=build` (build 2), then `which=launch` (launch 1).
     - After 10-G1: `which=proof` with empty `only` (proof 1: unit tests, contrast, audit, every clip of `film-list.txt`) and `which=screens` (screens 1, sets A to L, M and the stage sets X, Y, Z).
     - After 10-G2: `which=proof` with `only="testF100_ThirtyDays testF101_AllMoments testF102_ReducedMoments testF103_ReducedDayTurn testF104_StatesFirstTime"` plus the audit (proof 2).
     - Final: `which=screens` (screens 2), `which=popup` (popup 1), `gh workflow run native-tours.yml --ref claude/sleepy-albattani-bibb6n` with empty `only` (all six shards once), and `which=proof` with empty `only` (proof 3) only when screens 2 or the tours forced a code change.
     - Engine tests on Linux, here, in the background: `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --skip BalanceProbe` (about 30 minutes; the toolchain path is the one 0-A installed): `Executed N tests, with 0 failures`.
  7. Cut every film with `native/tools/filmstrip.sh <proof run id> native/design/polish/proof/stage-10` and open the strips with the Read tool. `review.md` gets one line per check: for `testF100_ThirtyDays`, "30 day turns, no stuck overlay, Home after each" with the sheet numbers; for `testF101` and `testF102`, one line per `ev.` row: the row id, the sheet, "full" or "reduced" as seen; for the screenshots, one line per shot of the screens run: the shot name and "matches" or the difference against `native/design/polish/board/shots/world-brass.png` (Home and the gold card moment) and DESIGN 1.1's ten rules (every other screen): ground, card grid, lit cards, one brass accent, colour carries meaning, money largest, at most two lit-brass surfaces, three channels, arrivals, ambient life. A difference is fixed (in the package that owns the file) before step 8.
  8. Ask the owner for a TestFlight build (decision 0.2, rule 4 of stage 0): `gh workflow run native-testflight.yml -R vaperboy/ledger --ref claude/sleepy-albattani-bibb6n -f ref=claude/sleepy-albattani-bibb6n`, only after he says yes. Copy R7 into `signoff.md` with the build number. The owner fills it in.
  9. Each Redo line: fix, rebuild only when the owner asks, and replay that stage's lines. Repeat until every line reads Pass.
  10. Sounds: any cue the owner has not marked Approved in the gallery's Sounds page at sign-off has its `.caf` removed and `MBSound` stays silent for it (stage 1-Q, DESIGN 9.4 rule 5).
  11. Only after every line reads Pass: write root `RELEASE_NOTES.md` (the new version's section: what changed for the player, in the sense of "What the player gets" of each stage spec, plain sentences, no internal names). Then the lead merges `claude/sleepy-albattani-bibb6n` into `native-swiftui` (by pull request, which runs `engine-tests` on macOS once, 89 minutes, accepted here as the single release check) and pushes.
  12. Submission: the owner's decision in R7's last line (update after 1.0.0 build 3, or replacement of the build in review) is carried out by the owner in App Store Connect with the TestFlight build of `native-swiftui`; no workflow submits for review. `ipa-build` and the AltStore release stay off (`ALTSTORE_RELEASE`) unless the owner asks.
- Beats (`testF100_ThirtyDays`, one day, real time):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | tap `next-day`; night tint, ring advances | `dayTurn` | `dayTurn` |
  | about 1,400 | dawn; morning card rises | `cardLand` (`cashLow` on a cash-low day) | none (`cashLow` on a cash-low day) |
  | about 2,400 | the test dismisses the card (`daily-continue`) | none | none |
  | day 7, 14, 21, 28 | recap instead of the morning card; `report-continue` finishes it | as 4-J | `weekClose` |

- Reduce Motion: `testF102_ReducedMoments` and `testF103_ReducedDayTurn` are the reduced versions; every row must show a cross-fade and the final frame, never a hard cut and never a missing element.
- Do not: push `native-swiftui`, `testflight-build` or `ipa-build` before step 11; start a TestFlight build the owner did not ask for; write release notes before sign-off; run proof per package (one batch per step of 6); commit `.mp4` files (only the JPEG sheets).
- Bugs to fix in passing: R5 DL-111, DL-112.
- Proof: `runs.txt` lists every run of step 6 green; `native/design/polish/proof/stage-10/` holds the sheets `testF100_ThirtyDays-01.jpg` onward, `testF101_*`, `testF102_*`, `testF103_*`, `testF104_*`; `review.md` has no open difference; `signoff.md` reads Pass on every line with the owner's date; the engine test line reads 0 failures.
- Size: L

## Order and parallel work (which packages can run at the same time, which files collide)

| Phase | Packages, in parallel | Why this order |
|---|---|---|
| 1 | 10-A, 10-E2, 10-F1 | 10-A rewrites every `MBEmptyState`, `MBSkeletonCard` and `MBLockedCard` call across `Features/` and closes `MBIcon.swift`; it must land before anyone edits those files. 10-E2 touches only art and asset folders; 10-F1 only `native/tools/ci/`. |
| 2 | 10-B, 10-C1, 10-C2, 10-C3, 10-C4, 10-C5 | All need 10-A's drawings and initialisers. Files are disjoint: 10-B owns `LevelLock.swift` and one line each of `RootView.swift`, `WorldApp.swift`, `GoalsApp.swift`; the C packages own the files in their lists. |
| 3 | 10-D1, 10-D2, 10-D3, 10-D4, 10-D5 | Folder-owned and disjoint (`Core/CloudBackup.swift` belongs to 10-D2, the rest of `Core/` to 10-D5). They follow phase 2 because they sweep the same screen files. Then `which=build` (build 1). |
| 4 | 10-E1 alone | Deletes the old kit and renames `Motion.sleep`/`Motion.elapsed` in every file; nothing else may be open. Then `which=build` (build 2) and `which=launch`. |
| 5 | 10-F2 alone | The guard can only be wired once the whole tree is clean. |
| 6 | 10-G1, then the first `which=proof` and `which=screens`, then 10-G2 alone, then the second `which=proof` | 10-G2's inputs are 10-G1's run results; 10-G2 may edit any file. |
| 7 | 10-H | Final runs, owner's sign-off, release. 10-H step 1 to 5 (films and identifiers) may be written during phase 6 because they touch only `FilmTests+10.swift`, `film-list.txt`, `filmstrip.sh`, the two identifier lines and the tours files. |

Files touched by more than one package, and the rule for each:
- `native/App/Ledger/Features/Root/RootView.swift`: 10-B (`TabContent` only) in phase 2, then 10-D4 in phase 3.
- `native/App/Ledger/Features/World/WorldApp.swift`: 10-B (one line) in phase 2, then 10-D3.
- `native/App/Ledger/Features/Goals/GoalsApp.swift`: 10-B (one call and one summary field) in phase 2, then 10-D4.
- `.github/workflows/native-ios.yml`: 10-F2 (phase 5), then 10-G1 (one line, phase 6).
- `native/tools/ci/design-guard-allow.txt`: written by 10-F1, appended by the D packages (each entry on its own line, the lead keeps every accepted line at merge), cleaned by 10-F2.
- `native/App/LedgerUITests/ScreenShotsTests.swift`: 10-G1 only (`extraArguments(for:)`); every other stage-10 test lives in its own new file.
- `native/App/LedgerUITests/film-list.txt`: 10-H only.
- `native/App/Ledger/Design/Icons/MBIcon.swift`: 10-A only (later packages report a missing case to the lead).

## Surface coverage

The surfaces of this stage are the deletion list (R5) and the 40 main screens of R1, plus the shared set and the locked screens.

| surface | file | package id |
|---|---|---|
| Empty state 1: Home: no company yet (`.emptyHome`) | `native/App/Ledger/Features/Home/HomeCards.swift` | 10-C1 |
| Empty state 2: Inbox (`.emptyInbox`) | `native/App/Ledger/Features/Inbox/InboxView.swift` | 10-C1 |
| Empty state 3: Reports (`.emptyReports`) | `native/App/Ledger/Features/Reports/ReportsView.swift` | 10-C1 |
| Empty state 4: Season Pass: collection tab (`.emptySeason`) | `native/App/Ledger/Features/Season/SeasonView.swift` | 10-C1 |
| Empty state 5: Cabinet (`.emptyCabinet`) | `native/App/Ledger/Features/Store/CabinetView.swift` | 10-C1 |
| Empty state 6: Company: Team (`.emptyTeam`) | `native/App/Ledger/Features/Companies/CompanyTeam.swift` | 10-C2 |
| Empty state 7: Company: hiring, applicants (`.emptyApplicants`) | `native/App/Ledger/Features/Companies/HireWorkersView.swift` | 10-C2 |
| Empty state 8: Company: volume contracts (`.emptyContracts`) | `native/App/Ledger/Features/Companies/CompanyContracts.swift` | 10-C2 |
| Empty state 9: Company: projects (`.emptyProjects`) | `native/App/Ledger/Features/Companies/CompanyProjects.swift` | 10-C2 |
| Empty state 10: Company: licences (`.emptyLicences`) | `native/App/Ledger/Features/Companies/PaperSignSheet.swift` | 10-C2 |
| Empty state 11: Company: equipment (`.emptyEquipment`) | `native/App/Ledger/Features/Companies/CompanyEquipment.swift` | 10-C2 |
| Empty state 12: Company: new-car showroom (`.emptyShowroom`) | `native/App/Ledger/Features/Companies/CarDealerSection.swift` | 10-C2 |
| Empty state 13: Company: used-car yard (`.emptyYard`) | `native/App/Ledger/Features/Companies/UsedCarYardView.swift` | 10-C2 |
| Empty state 14: Company: fish farm pens (`.emptyPens`) | `native/App/Ledger/Features/Companies/CompanyEnergy.swift` | 10-C2 |
| Empty state 15: Company page: company no longer exists (`.emptyCompanyGone`) | `native/App/Ledger/Features/Companies/CompanyDetailView.swift` | 10-C2 |
| Empty state 16: Company: Sales, no product (`.emptyProducts`) | `native/App/Ledger/Features/Companies/CompanySales.swift` | 10-C2 |
| Empty state 17: Company: business customers (`.emptyCustomers`) | `native/App/Ledger/Features/Companies/CompanyCustomers.swift` | 10-C2 |
| Empty state 18: Group tab: one company (`.emptyGroup`) | `native/App/Ledger/Features/Companies/GroupHome.swift` | 10-C3 |
| Empty state 19: Boardroom (`.emptyBoardroom`) | `native/App/Ledger/Features/Companies/GroupBoardroom.swift` | 10-C3 |
| Empty state 20: Chain: chain no longer exists (`.emptyNetwork`) | `native/App/Ledger/Features/Companies/ChainView.swift` | 10-C3 |
| Empty state 21: Franchises: no brand takes franchisees (`.emptyFranchise`) | `native/App/Ledger/Features/Companies/FranchiseBrandsView.swift` | 10-C3 |
| Empty state 22: Supply: nothing to supply (`.emptySupply`) | `native/App/Ledger/Features/Companies/CompanySupply.swift` | 10-C3 |
| Empty state 23: Startups tab: you run no startup (`.emptyStartups`) | `native/App/Ledger/Features/Phone/StartupsYours.swift` | 10-C3 |
| Empty state 24: Startups: your startup shares (`.emptyShares`) | `native/App/Ledger/Features/Phone/StartupsShares.swift` | 10-C3 |
| Empty state 25: Joint venture: partners (`.emptyPartners`) | `native/App/Ledger/Features/Companies/JointVenturePartners.swift` | 10-C3 |
| Empty state 26: Bank: statements (`.emptyStatements`) | `native/App/Ledger/Features/Phone/BankStatementsTab.swift` | 10-C4 |
| Empty state 27: Bank: loans (`.emptyLoans`) | `native/App/Ledger/Features/Phone/BankView.swift` | 10-C4 |
| Empty state 28: Activity (`.emptyActivity`) | `native/App/Ledger/Features/Phone/ActivityView.swift` | 10-C4 |
| Empty state 29: Desk (`.emptyDesk`) | `native/App/Ledger/Features/Phone/DeskApp.swift` | 10-C4 |
| Empty state 30: News (`.emptyNews`) | `native/App/Ledger/Features/Phone/NewsView.swift` | 10-C4 |
| Empty state 31: Reviews (`.emptyReviews`) | `native/App/Ledger/Features/Phone/CompetitionReviews.swift` | 10-C4 |
| Empty state 32: AirStay: your rentals (`.emptyRentals`) | `native/App/Ledger/Features/Phone/AirStayApp.swift` | 10-C5 |
| Empty state 33: TechPro: basket (`.emptyBasket`) | `native/App/Ledger/Features/Phone/TechProApp.swift` | 10-C5 |
| Empty state 34: Atlas: policies (`.emptyPolicies`) | `native/App/Ledger/Features/Phone/AtlasApp.swift` | 10-C5 |
| Empty state 35: Luxury: vault (`.emptyVault`) | `native/App/Ledger/Features/Phone/LuxuryVault.swift` | 10-C5 |
| Empty state 36: Marketplace: your listings (`.emptyMarketplace`) | `native/App/Ledger/Features/Phone/MarketplaceApp.swift` | 10-C5 |
| Empty state 37: Auctions (`.emptyAuctions`) | `native/App/Ledger/Features/Store/AuctionsApp.swift` | 10-C5 |
| Empty state 38: Market: Invest (`.emptyPortfolio`) | `native/App/Ledger/Features/Market/MarketInvest.swift` | 10-C5 |
| Empty state 39: Market: Exchange orders (`.emptyExchange`) | `native/App/Ledger/Features/Market/MarketExchange.swift` | 10-C5 |
| Empty state 40: Friends (`.emptyFriends`) | `native/App/Ledger/Features/Online/FriendsScreen.swift` | 10-C5 |
| Shared set: `MBEmptyState` (three shared drawings), `MBSkeletonCard`, `MBLockedCard` | `native/App/Ledger/Design/Components/MBStates.swift` | 10-A |
| Locked: `LevelLockCard`, `LevelLockScreen`, `LevelGuard`, `HomeNextUnlock`, `TabContent` locked tab | `native/App/Ledger/Features/Home/LevelLock.swift`, `Features/Root/RootView.swift:132` | 10-B |
| DL-01: `SupplyCost`, `SupplyWords` (no call site) | `native/App/Ledger/Features/Companies/SupplyLineViews.swift:8, :27` | 10-D1 |
| DL-02: `let active = all` (pointless alias) | `native/App/Ledger/Features/Companies/ChainSuppliers.swift:47` | 10-D1 |
| DL-03: `.confirmAction($pending)` attached inside `if !all.isEmpty` (duplicate confirm host) | `native/App/Ledger/Features/Companies/ChainSuppliers.swift:75` | 10-D1 |
| DL-04: `CompanyClub.Part.season` (never navigated) | `native/App/Ledger/Features/Companies/CompanyClub.swift:11, :56` | 10-D1 |
| DL-05: `rule: n >= 0` (always true, stray rule) | `native/App/Ledger/Features/Companies/CompanyClub.swift:110` | 10-D1 |
| DL-06: empty `MoreHeader` blurb | `native/App/Ledger/Features/Companies/CompanyClub.swift:23` | 10-D1 |
| DL-07: `ForEach([p])` over one element | `native/App/Ledger/Features/Companies/CompanyProperties.swift:106` | 10-D1 |
| DL-08: `opens: .sheet` on rows that open a confirm | `native/App/Ledger/Features/Companies/CompanyProperties.swift:194` | 10-D1 |
| DL-09: `TeamCardGroup` (no caller) | `native/App/Ledger/Features/Companies/CompanyTeamRoster.swift:133` | 10-D1 |
| DL-10: `PersonCard`, `TeamInitials` (kept by 7b for other callers) | `native/App/Ledger/Features/Companies/CompanyTeamRoster.swift:9-51` | 10-D1 |
| DL-11: `counterValue` no-op | `native/App/Ledger/Features/Companies/ContractDiscussionView.swift:354` | 10-D1 |
| DL-12: `OpsSheet` enum with one case | `native/App/Ledger/Features/Companies/CompanyOperations.swift:28` | 10-D1 |
| DL-13: `closing(cur)` called twice under complementary conditions | `native/App/Ledger/Features/Companies/CompanySettings.swift:21-22` | 10-D1 |
| DL-14: `CompanyCoverageScreen` unreachable (route `.ops(id, "Insurance and law firm")` produced nowhere) | `native/App/Ledger/Features/Companies/CompanyCoverage.swift:7; CompanyOperationsSheets.swift:25` | 10-D1 |
| DL-15: `EmptyView()` fallbacks that would show a blank page | `native/App/Ledger/Features/Companies/CompanySectionScreen.swift:41; CompanyOperationsSheets.swift:22` | 10-D1 |
| DL-16: `zoomSource` on each company row (dead behind the flag) | `native/App/Ledger/Features/Companies/CompaniesView.swift:327` | 10-D1 |
| DL-17: `BoardVoteLines`, `PopupChoiceRow` (no reference) | `native/App/Ledger/Features/Companies/GroupBoardroom.swift:364, :411` | 10-D1 |
| DL-18: `PlayerCompanyOffers`, `PlayerCompanyOfferSheet` (no reference) | `native/App/Ledger/Features/Companies/PlayerDealsViews.swift:149-383` | 10-D1 |
| DL-19: `GroupAddDestination.club` (no menu row) | `native/App/Ledger/Features/Companies/GroupAddMenu.swift:8; GroupView.swift:50` | 10-D1 |
| DL-20: `visibleSections` always returns every case (dead guard) | `native/App/Ledger/Features/Companies/GroupEntityPage.swift:18, :36` | 10-D1 |
| DL-21: `countryName` declared and unused | `native/App/Ledger/Features/Companies/EntityAbroad.swift:65` | 10-D1 |
| DL-22: stray `}            } else {` layout | `native/App/Ledger/Features/Companies/GroupView.swift:70` | 10-D1 |
| DL-23: `OrgMotion` pieces on chain rows (`OrgArrivals`, `OrgEdge`, `OrgConnector`, `OrgPin`) | `native/App/Ledger/Features/Companies/ChainView.swift:253, :314-317` | 10-D1 |
| DL-24: `BankPay.early` (no caller) | `native/App/Ledger/Features/Phone/BankMoveSheets.swift:9` | 10-D2 |
| DL-25: `BankLoansTab.loans` unused parameter; `.investments` branch returns `EmptyView()` | `native/App/Ledger/Features/Phone/BankView.swift:11, :38` | 10-D2 |
| DL-26: duplicated refusal and approval banner code | `native/App/Ledger/Features/Phone/BankLoanApply.swift:177-188, :513-524` | 10-D2 |
| DL-27: `Glyph.reviewStar` | `native/App/Ledger/Features/Phone/CompetitionReviews.swift:7` | 10-D2 |
| DL-28: News and PlayerNews chip code duplicated | `native/App/Ledger/Features/Phone/NewsView.swift; PlayerNewsSection.swift` | 10-D2 |
| DL-29: `ReturnLine` in Bank | `native/App/Ledger/Features/Phone/BankApp.swift:48` | 10-D2 |
| DL-30: `AnyButtonStyle` (no user) | `native/App/Ledger/Features/Phone/TechProProduct.swift:379` | 10-D2 |
| DL-31: `Mode.used` (never offered) | `native/App/Ledger/Features/Phone/TechProProduct.swift:30` | 10-D2 |
| DL-32: `LuxuryFacts.item` (no caller) | `native/App/Ledger/Features/Phone/LuxuryView.swift:125` | 10-D2 |
| DL-33: `costCard` never called | `native/App/Ledger/Features/Phone/NewCompanySetupView.swift:206` | 10-D2 |
| DL-34: `costLines` never called; `premises()` pass-through | `native/App/Ledger/Features/Phone/NewCompanyStart.swift:124` | 10-D2 |
| DL-35: `fund` unused; `t` parameter of `draft` unused; file name `NewCompanyOnePage.swift` no longer matches | `native/App/Ledger/Features/Phone/NewCompanyOnePage.swift:10` | 10-D2 |
| DL-36: `SettingsView.askStep` has no control | `native/App/Ledger/Features/Phone/SettingsView.swift:14, :36` | 10-D2 |
| DL-37: `cloudLine` "Needs iCloud set-up" branch unreachable; `CloudBackup` dead (`CloudConfig.iCloudReady = false`) | `native/App/Ledger/Features/Phone/SaveSlotsView.swift; Core/CloudBackup.swift:3-4` | 10-D2 |
| DL-38: `PhoneSection` grouping on the launcher | `native/App/Ledger/Features/Phone/PhoneApps.swift:95` | none: still used |
| DL-39: `MarketData` dead builders and types: `whatWins`, `marketKey`, `groups`, `rivals`, `isWatched`, `toggleWatch`, `compareRows`, `investedHistory`, `RivalItem`, `GroupItem`, `CompareRow` | `native/App/Ledger/Features/Market/MarketData.swift:156-421` | 10-D3 |
| DL-40: owner step and owner pills (who pays) of the old ticket | `native/App/Ledger/Features/Market/MarketTrade.swift:143` | 10-D3 |
| DL-41: `MarketBoardSource.swift` in the wrong folder | `native/App/Ledger/Features/Market/MarketBoardSource.swift` | 10-D3 |
| DL-42: `MarketHero`, `MarketLabel`, `MarketFormat`, `MarketLegacy.swift` | `native/App/Ledger/Features/Market/MarketApp.swift:233-; MarketLegacy.swift` | 10-D3 |
| DL-43: `ProfileAvatar` initials circle (maybe dead) | `native/App/Ledger/Features/Online/OnlineKit.swift:8` | 10-D3 |
| DL-44: offline and online election and president duplicates (`OnlineElectionScreen`, `OnlineDraft`, `OnlineStandForm`, `OnlinePresidentScreen`, `ServerWorldWords.initials`) | `native/App/Ledger/Features/World/OnlineWorldScreens.swift` | 10-D3 |
| DL-45: `CivicHoldButton.swift`, `extension Glyph` and six palettes in `WorldKit.swift` | `native/App/Ledger/Features/World/CivicHoldButton.swift; WorldKit.swift` | 10-D3 |
| DL-46: `StoreFloat`, `StoreSheen` stubs (callers `BoxView.swift:55, :959`, `StoreFx.swift:84, :173`), `CountingNumber`, `StoreAppear`, `StoreRays` | `native/App/Ledger/Features/Store/StoreFx.swift:22-38, :114` | 10-D4 |
| DL-47: `StoreLimitPill` (no reference) | `native/App/Ledger/Features/Store/StoreFeatured.swift:97` | 10-D4 |
| DL-48: `EventTier.frame` (never used) | `native/App/Ledger/Features/Store/StoreEvents.swift:56-62` | 10-D4 |
| DL-49: `BoxRarity.suspense` (no reference) | `native/App/Ledger/Features/Store/BoxView.swift:5-7` | 10-D4 |
| DL-50: `LookBackdrop` (no reference) | `native/App/Ledger/Features/Store/CabinetView.swift:285` | 10-D4 |
| DL-51: `StoreColors`, `BoxRarity.storeTint`, `StorePriceLabel` | `native/App/Ledger/Features/Store/StoreLook.swift:27` | 10-D4 |
| DL-52: "Show on your profile" list nothing reads (`ProfileLocal.showcase`, `setShowcase`, the Cabinet toggle) | `native/App/Ledger/Features/Store/CabinetView.swift:147-161; Features/Profile/ProfileLocal.swift:16, :58-61` | 10-D4 |
| DL-53: card badges carried, never set or drawn (`cardBadges`, `badgeIcons`, `badgeTexts`) | `native/App/Ledger/Features/Profile/ProfileLocal.swift:19, :48-51; Design/PlayerCard.swift:21-23` | 10-D4 |
| DL-54: legacy icon avatars: `PlayerAvatar.initials` and `.icon` never drawn; `AvatarModel.equip` uncalled; `GoldGood.avatar` never built | `native/App/Ledger/Features/Cosmetics/AvatarCatalog.swift:138-141, :145-198; Features/Store/StorePurchase.swift:7` | 10-D4 |
| DL-55: `CosmeticBadgeView`, `AccentRing`, `CountUpPercent`, `CosmeticKeys.badge` (no reference); `CosmeticKeys.theme` read | `native/App/Ledger/Features/Cosmetics/CosmeticsUI.swift:5-59; Features/Home/HomeInsights.swift:10` | 10-D4 |
| DL-56: `TaxEstimateCard` (no call site) | `native/App/Ledger/Features/Reports/TaxViews.swift:88` | 10-D4 |
| DL-57: `ReportPage.summary`; `CelebrationPopup.shown` | `native/App/Ledger/Features/Reports/ReportPrompt.swift:113` | 10-D4 |
| DL-58: all `companyID` branches of Reports (always nil; "Your share", `companyPeople`, per-company `ReportFormat`) | `native/App/Ledger/Features/Reports/ReportsView.swift; ReportLedger.swift` | 10-D4 |
| DL-59: `MorningBriefing.swift`, `DayCloseView.swift` (`priorityLine`, `newInboxTitle`, `bestDay`, `briefing`) | `native/App/Ledger/Features/Reports/MorningBriefing.swift; DayCloseView.swift` | 10-D4 |
| DL-60: `GoldPulse` callers | `native/App/Ledger/Features/Goals/HomeGoalStrip.swift:64; GoalsFeed.swift:126` | 10-D4 |
| DL-61: `LevelLockRow` (unused) | `native/App/Ledger/Features/Home/LevelLock.swift:62` | 10-B |
| DL-62: `HomeDecisionButtons.swift` (`HomeDecisionPopup`) | `native/App/Ledger/Features/Home/HomeDecisionButtons.swift` | 10-D4 |
| DL-63: `DayChip` unread fields | `native/App/Ledger/Features/Home/NextDayDock.swift:85-91` | 10-D4 |
| DL-64: `MessageCard` compact and bubble variants, `bubble(open:)` | `native/App/Ledger/Features/Inbox/InboxView.swift:367-393, :424-445` | 10-D4 |
| DL-65: `SidebarShell` (iPhone-only target) | `native/App/Ledger/Features/Root/RootView.swift:98-130` | 10-D4 |
| DL-66: `NoticePopup`, `OutcomePopup`, `DecisionPopup`, `RedAlertPopup` (hard-coded title), `ErrorPopup` | `native/App/Ledger/Features/Root/GamePopups.swift` | 10-D4 |
| DL-67: `DecisionChoices`, `DecisionAnswerButton` | `native/App/Ledger/Features/Root/DecisionAnswerKit.swift` | 10-D4 |
| DL-68: `ZoomSwitch`, `ZoomSource`, `ZoomDestination` gate on `ledger.zoomOn` | `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift:72-112` | 10-D4 |
| DL-69: `NavRoute.market` destination case (unreachable: rewritten to `.app(.market)`) | `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift:32` | 10-D4 |
| DL-70: `ProMark.swift` empty extension | `native/App/Ledger/Features/Paywall/ProMark.swift:25-26` | 10-D4 |
| DL-71: `FirstRunFlags.tour` written never read; `FirstRunFlags.customTabTip`; `CoachStop.happened` with no mark | `native/App/Ledger/Design/CoachMarks.swift:5-6, :15 (moved to `Features/Home/` by 6-H)` | 10-D4 |
| DL-72: `homeEvents`, `HomeEvent`, `paymentNotice`, `lastDayChanges`, `homeCliffhanger` (published, never drawn) | `native/App/Ledger/Core/GameStore.swift:143, :193-209, :509-521, :552` | 10-D5 |
| DL-73: `phoneAlerts` and `PhoneAlerts.all` (nothing reads them) | `native/App/Ledger/Core/GameStore.swift:969; Core/PhoneAlerts.swift:17-35` | 10-D5 |
| DL-74: `returnInfo`, `returnTab`, `returnToOrigin` stubs | `native/App/Ledger/Core/GameStore.swift:757-759` | 10-D5 |
| DL-75: stray `@available(*, deprecated…)` on `clearStack`; deprecated `open(_:on:)` | `native/App/Ledger/Core/GameStore.swift:833-835` | 10-D5 |
| DL-76: `GameStore.rewardsReadyCount` | `native/App/Ledger/Core/GameStore+Missions.swift:24` | 10-D5 |
| DL-77: `GameStore.dailyGoal()` | `native/App/Ledger/Core/GameStore.swift:612` | 10-D5 |
| DL-78: `GameStore.tellLuxury` | `native/App/Ledger/Core/GameStore.swift:709` | 10-D5 |
| DL-79: `AppTab.accent`, `AppTab.glyph`, `AppTab.symbol` | `native/App/Ledger/Core/GameStore.swift:11-` | 10-D5 |
| DL-80: `Core/CustomTab.swift` | `native/App/Ledger/Core/CustomTab.swift` | 10-D5 |
| DL-81: `Core/RememberedDetails.swift` | `native/App/Ledger/Core/RememberedDetails.swift` | 10-D5 |
| DL-82: `UITabBarAppearance` and `UITableViewCell.appearance()` set up for a UI that no longer uses them | `native/App/Ledger/LedgerApp.swift:22-31, :40` | 10-D5 |
| DL-83: `DailyBeat` `filler` flag never read | `native/Engine/Sources/Events/DailyBeat.swift:11, :73` | none: engine data |
| DL-84: `GoldPulse`, `DrawInOnce` (ignores duration), `StaggerReveal`, `ChipFlight`, `MotionOverlay`, `TransferChipView`, `MoneyBurst`, `MoneyTravel`, `GoldReveal`, `GoldRingMark` | `native/App/Ledger/Design/MotionFinance.swift` | 10-E1 |
| DL-85: `PulseOnce`, `Motion.count`, `Motion.settleSeconds`, `PowerMode`, `PressableStyle`, `MoneyFlash`, `LiveFigure` (move `Motion.sleep`/`Motion.elapsed` first) | `native/App/Ledger/Design/Motion.swift:12, :184` | 10-E1 |
| DL-86: `OrgMotion.fill`, `OrgMotion.chart`, `AnyTransition.orgNode` and the rest of `OrgMotion.swift` | `native/App/Ledger/Design/OrgMotion.swift:15` | 10-E1 |
| DL-87: `CountedFigure` (`delay` never read, first appearance never counts) | `native/App/Ledger/Design/CountedFigure.swift:27, :62, :65` | 10-E1 |
| DL-88: `AnimatedClip`, `LoopingPlayer`, `PlayerView`, `ArtLibrary.animationURL` (no `.anim.mp4` in the bundle) | `native/App/Ledger/Design/AnimatedArt.swift:18-22, :47` | 10-E1 |
| DL-89: `ActionTile`, `ThinProgress`, `LockedBlock`, `GlassGroup`, `Theme.Radius.appIcon`, `elevation()` no-op, `Theme.Shadow`, `Theme.scrim` (0 uses), empty `extension View {}`; near-dead with one or two uses: `IvoryPanel`, `StructureCrumbs`, `LedgerSeal`, `OverviewFigureCard`, `FixedScreen`, `OutsidePalette.passport` | `native/App/Ledger/Design/NewLook.swift:503; UnlockKit.swift:167-194; Glass.swift:33; Theme.swift:62, :263; ButtonSystem.swift:24-25; FinanceKit.swift; StructureKit.swift; AccountPalettes.swift; OverviewKit.swift; ScreenKit.swift` | 10-E1 |
| DL-90: `AppIconTile` painted-art branch unreachable; `ReturnLine`; tab-bar long press `changeable`/`onLongPress` | `native/App/Ledger/Design/NewLook.swift:265-307, :427-450, :705-752` | 10-E1 |
| DL-91: `PageSwipeGate` (written, never read) | `native/App/Ledger/Design/TabPager.swift:3-6; LedgerSlider.swift:127, :133` | 10-E1 |
| DL-92: `SegmentPager.tapOnly` (unreachable) | `native/App/Ledger/Design/SegmentPager.swift:11, :39-61` | 10-E1 |
| DL-93: nested popup hosts (`attach`, `claims`, `parentHost`) | `native/App/Ledger/Design/PopupHost.swift:25-58` | 10-E1 |
| DL-94: `DocumentView.close` (never called) | `native/App/Ledger/Design/DocumentViewer.swift:8` | 10-E1 |
| DL-95: `PopupRole.code`, `PopupVariant.report` | `native/App/Ledger/Design/PopupStyle.swift:15, :23` | 10-E1 |
| DL-96: `InfoPopoverButton` | `native/App/Ledger/Design/PopupKit.swift:4` | 10-E1 |
| DL-97: `ReturnBar`, `SidebarLabel` | `native/App/Ledger/Design/NavigationRoutes.swift:67-78` | 10-E1 |
| DL-98: `CardSection.rule` unused parameter | `native/App/Ledger/Design/PhoneKit.swift:51` | 10-E1 |
| DL-99: `ItemArt.catalogueImage` lookup of `art.<cat>.<id>` in empty folders; `ItemArt(avatar:)` (no caller) | `native/App/Ledger/Design/ItemArt.swift:12-17, :92` | 10-E1 |
| DL-100: AVAudioSession `.ambient` set-up that governs no system sound | `native/App/Ledger/Design/SoundCues.swift:33` | 10-E1 |
| DL-101: `AppLaunchSplash` (named for a splash it does not draw) | `native/App/Ledger/Design/AppLaunchSplash.swift` | 10-E1 |
| DL-102: every other whole file and trim of DESIGN.md 15.3 (the list in 10-E1 step 1) | `native/App/Ledger/Design/*` | 10-E1 |
| DL-103: unit tests of the deleted popup system: `PopupHostTests`, `PopupQueueTests`, `PopupSizingTests` | `native/App/LedgerTests/` | 10-E1 |
| DL-104: seven `store.band.*` image sets (no Swift or JSON reference, about 440 KB) | `native/App/Ledger/Assets.xcassets/Store/` | 10-E2 |
| DL-105: nine empty `Art/` folders (Contents.json only) | `native/App/Ledger/Assets.xcassets/Art/` | 10-E2 |
| DL-106: `HomeBackdrop` image set | `native/App/Ledger/Assets.xcassets/HomeBackdrop.imageset` | 10-E2 |
| DL-107: 18 `avatar.av.*` icons (848 KB) never drawn | `native/App/Ledger/Resources/Content/art/avatar.av.*.png` | 10-E2 |
| DL-108: 8 `event.*` banners, 8 `city.*` banners | `native/App/Ledger/Resources/Content/art/event.*.png, city.*.png` | 10-E2 |
| DL-109: 14 of 16 `icon.*` (all but `icon.gift`, `icon.xpstar`) | `native/App/Ledger/Resources/Content/art/icon.*.png` | 10-E2 |
| DL-110: 30 box frames `box.<kind>.f1` to `f5` and `offer.firstpurchase.png` | `native/App/Ledger/Resources/Content/art/box.*.f[1-5].png, offer.firstpurchase.png` | 10-E2 |
| DL-111: `which=tours` option and unread `only` input | `.github/workflows/native-ios.yml:7-11` | 10-H |
| DL-112: `testT99_Summary` in no shard; `tour-only.txt` read but missing | `native/App/LedgerUITests/FeatureToursTests.swift; .github/workflows/native-tours.yml:60` | 10-H |

## Risks and how each is contained

1. The sweep changes how screens look (a rounded value, a different role) where no one asked for a change. Contained: R3 fixes every mapping in advance with ties rounding up; the D packages may change values only, never layout; screens 1 (phase 6) and screens 2 (final) are compared shot by shot in `review.md` against `world-brass.png` and DESIGN 1.1, and a difference is fixed before sign-off.
2. Deleting code that is still used breaks the build on the Mac, where each run is billed tenfold. Contained: the grep-before-delete rule for every row of R5 and every type of DESIGN 15.3; `parse-check.sh` before each commit; one `which=build` after phase 3 and one after phase 4 instead of per package; 10-E1 runs alone so a leftover caller is fixed in the same package.
3. Earlier stages may have built the same screens differently from their specifications, so a locator in R1 finds nothing. Contained: every row also gives the data condition ("Empty when") as the second way to find the branch, and the drawing, text and action are fixed here regardless of what was there.
4. The accessibility audit reports noise on decorative layers and blocks the proof run. Contained: the issue handler ignores only two documented cases; every other issue is listed in one attachment per route so 10-G2 fixes them in one pass; no issue type is ignored wholesale.
5. The guard blocks a later legitimate change. Contained: the allow file takes an exact exception with a written reason, reviewed by the lead; stale entries fail so the list cannot grow silently; the script and its tests run on Linux in seconds.
6. The release reaches players early. Contained: no push to `native-swiftui`, `testflight-build` or `ipa-build` before 10-H step 11; TestFlight only on the owner's word; release notes only after every R7 line reads Pass.

## Needed from DESIGN.md

1. Decision 1.1b (liquid glass on black, chosen 1 Dec) is not yet in DESIGN.md: section 1.2 rule 1 still forbids `glassEffect`, and 15.2 rule 8 does not mention it. Proposal: amend 1.2 rule 1 to "No live blur and no materials outside the glass recipe: `glassEffect` and `GlassEffectContainer` are used only inside `Design/Surfaces/` and `Design/Components/` (cards, bars, sheets on iOS 26 and later, with the flat translucent fallback below)", and add that allow rule to 15.2 rule 8. The guard of R4 already encodes it (`glass-effect`).
2. `MBEmptyState` has three spellings across the documents (`drawing:title:action:` in DESIGN 6.12, `drawing:text:actionTitle:action:kind:` in stage 1-J, `drawing:title:actionTitle:action:kind:` in stage 4-B). Proposal: DESIGN 6.12 states the one initialiser of 10-A step 3 and the three static constructors `nothingYet(title:actionTitle:action:)`, `nothingFound(title:actionTitle:action:)`, `error(title:retry:)`.
3. Empty-state drawings are 120 x 80 (6.12) but `MBGlyph` paths are 24-unit (12.3), and the 24-unit test fails for them. Proposal: 12.3 adds "Empty-state drawings (`MBIcon.emptyDrawings`) are paths in a 120 x 80 unit box; `MBIcon.viewBox` gives each case's box; `MBGlyphShape` draws any case in its own box", and lists the 40 drawings of R1 (35 in R2, 5 in stage 7b).
4. `MBSeal` with `tone: .alarm` (6.4) sets `MB.alarmInk` on a fill from `MB.alarm` (3.42 : 1) to `MB.alarmLo`, below 13.4 rule 1 for 11 pt text. Proposal: the alarm seal's fill is a flat `MB.alarmLo` with a 1.5 pt `MB.alarm` edge (9.17 : 1), as 10-G1 step 2 builds.
5. 15.3 deletes `Motion.swift` but `Motion.sleep(_:)` and `Motion.elapsed(_:since:)` (stage 0-C2) are used by every timed beat of stages 4 to 9. Proposal: 7.1 lists `MBMotion.sleep(_:)` and `MBMotion.elapsed(_:since:)` (the slow-motion aware pause and clock) as part of `enum MBMotion`.
6. The first-time state is in PLAN's fixed work but not in DESIGN. Proposal: 6.12 adds "First time: the first time one of the 40 main screens shows its empty state on a device, the drawing draws on (0.6 s, `drawOn`), the text rises and the action arrives (`cardIn`, 300 ms); later visits show the finished state. Remembered by `MBEmptySeen` under `UserDefaults` key `mb.emptySeen`."
7. `MBLockedCard` (6.12) draws "the real card's content" under the frost but has no parameter for it. Proposal: `MBLockedCard(title:requirement:progress:progressText:onTap:preview:)` with an optional `@ViewBuilder preview`.
8. 15.2 rule 8's pattern list is the CI guard's contract but misses patterns this stage forbids for the same reasons (text styles through `.font(.headline)`, system colours `Color.red` and `.secondary`, `.animation(.easeOut...)` literals, `.sensoryFeedback`, `Font.custom`, the retired names of 15.3) and has no rule for where the allowed exceptions live inside `Design/`. Proposal: 15.2 rule 8 points to `native/tools/ci/design-guard.py` as the list of record, with R4's table copied in.
9. DESIGN 2.10 says radii have no value-for-value map. The sweep needs a fallback when a view's role is not obvious. Proposal: 4.2 adds the value bands of R3.3 as the fallback, and 4.1 adds the spacing bands of R3.4.
10. 13.2 rule 5 asks for CI screenshots at `.large`, `.accessibility1` and `.accessibility5` but names no mechanism. Proposal: name the launch argument `-UIPreferredContentSizeCategoryName` with `UICTContentSizeCategoryAccessibilityM` and `UICTContentSizeCategoryAccessibilityXXXL`, and the sets X and Y of 10-G1.

## Deliberately not done

- Signature moments of the 40 main screens (for example the inbox as a mail tray, the cabinet's lit niches, the bank's ledger tape): carried by the stages that rebuilt those screens (4 to 9, named in R1's Package column of the earlier stages); stage 10 adds only their empty, loading, error, locked and first-time states.
- `TabContent` locked tab, "a shuttered shopfront with the unlock requirement on a hanging sign; the shutter rattles when tapped" (`map/popups-navigation.md`): decision 10.1 chose frosted locked cards (`MBLockedCard`), and decision 1.3 allows no new paintings outside the 30; the shake on tap stays.
- `LevelLockCard` / `LevelLockScreen` / `LevelGuard`, "a padlocked door with the XP bar as the key being cut; at the level it snaps open" (`map/shell-start-home.md`): the frosted card with a ring gauge carries it (decision 10.1); the unlock itself is the level-up moment of stage 5 (`.rank` layout).
- `StartupsLockCard`, "padlocked incubator door with progress as a key turning" (`map/new-company-startups.md`): same reason; 7c-J built it as `MBLockedCard`.
- `ServerWorldGate`, "civic dome glyph draws itself as the loader" (`map/world-online.md`): loading is `MBSkeletonCard` everywhere (decision 10.1); 8c recorded the same.
- `ErrorPopup`, "a returned slip stamped NOT SAVED with a Retry action" (`map/popups-navigation.md`): no paper or stamps (decision 2.4 and the Midnight Brass world); errors are `MBEmptyState.error(retry:)` in place and the `saveError` event row of stage 5.
- `LedgerField`, "ledger numerals with a stamped currency mark; an invalid amount gets a red strike and shake" (`map/popups-navigation.md`): no ink (decision 2.4); `MBField` turns its edge `MB.loss`, shakes and shows the message (DESIGN 6.13), and the old field is deleted (10-E1).
- Wiring the unused art sets (`event.*` banners, `city.*` banners, 14 `icon.*`, `avatar.av.*`, `store.band.*`) into screens instead of deleting them: decision 1.3 limits new art to the 30 moment paintings and keeps existing art only inside cards where a stage uses it; none of these is used by any stage, so 10-E2 deletes them.
- `TaxEstimateCard` "wire it into Bank or the year report" (`map/day-loop-reports.md`): the recap (4-J) and the Bank (8a) already show tax; deleted (R5 DL-56).
- `PatienceWords` (`map/company-people-contracts.md` calls it unused): it is used by `CompanySaleSection.swift:188` and `CompanyFranchise.swift:416`, so it stays.
- `PhoneSection` grouping (`map/phone-core-bank.md` calls it unused): it orders `PhoneApp.launcher` (8a-A step 7), so it stays.
- The engine's `DailyBeat` `filler` flag (`map/game-events.md`): engine data read by stage 5's classifier, not app code; it stays.
- Two parallel premises art sets (`premises.*` and `cells/premises`, `map/art-audio-assets.md`): a size and art matter that stage 3 (3-G) owns, not dead code.
- An in-game accessibility settings page: decision 10.2 says none; the system settings drive everything (DESIGN 13.4 rule 7).
- A per-screen pixel diff against the mock-ups: only Home and the gold card moment have mock-ups (`board/shots/world-brass.png`); every other screen is compared against DESIGN 1.1's ten rules in `review.md` (10-H step 7).
