# Stage 7 (part a). The company page and what a company owns

## What the player gets (five lines at most)

- Every company page opens on a hero card that belongs to its trade: the premises picture graded warm, the crest, an Open / Closed / At capacity light and one gauge that says what the trade does (covers served, shelves full, vehicles out, units let, stadium full).
- Machines, vehicles, properties, stock, licences and the plant are objects: a card with the real picture, a wear or occupancy ring that settles to its value and a status light; servicing sweeps the ring back up with a stamp.
- Pricing is a slider over a live demand curve: customers and profit roll while the thumb moves, with a detent when it crosses cost and market price, and the screen never stalls.
- The five tabs keep their structure but use one card, row, selector and button set; nothing on a company screen is a stock iOS control, a settings table or a bare toast with a wrong word.
- Closing a company, selling a machine, signing a supplier or a brand and changing a price each end with their own motion, haptic and sound instead of a text toast.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 7.1 What makes each trade look like itself. Chosen: **A header that belongs to the trade**. Every company page opens with a hero card: the trade's picture from existing art (graded warm), the company crest, a status light (open, closed, at capacity) and one signature gauge per family of trade (covers served for food, vehicles out for haulage, build progress for software, cars on the lot for dealers, and so on for about ten families). The five tabs keep their structure.
- 7.3 Things: equipment, premises, stock, pricing. Chosen: **Objects with gauges**. Each machine, vehicle and property is a card with its real picture, a wear or occupancy gauge that settles to its value and a status light. Servicing sweeps the gauge back up. Pricing is a slider over a live demand curve with customers and profit rolling as it is dragged (forecast computed off the drag path, not per tick in `body`), and a haptic tick when crossing cost and market price.

Also carried out here, from the stage 7 fixed work in PLAN.md: one container, row, selector and button set on every surface of this part; engine work out of `body` (item and car price forecasts per drag tick); confirm the spend that skips confirmation (ordering a car, `CarDealerSection.swift:190`); the bugs "discarded car price result" and "a failed sale shown as returned".

## Depends on, and what depends on it (stage and package ids)

Depends on (each must be merged on the polish branch before the first package of this stage starts; check with the `grep` given):
- Stage 0: launch hooks `-showcase`, `-showcase-trades`, `-ui-open company:<trade>[:<CompanySection case>]`, `-ui-slow`, `-ui-reduce-motion` (0-C2), the filmstrip pipeline (0-E), the gallery catalogue `native/App/Ledger/Features/Gallery/GalleryCatalog.swift` (0-D). Check: `grep -n "company:" native/App/Ledger/Core/TestHookRunner.swift`.
- Stage 1: tokens `MB.*`, `MBTextRole` and `mbText`, surfaces `mbCard`, `mbWell`, `mbFeatureCard`, `MBPictureBand`, `MBGround`, `MBArt` and `MBArtKey`, `MBIcon`, the components of DESIGN.md section 6 that are not built in this stage (`mbScreen`, `MBScroll`, `MBRow`, `MBSegmented`, the button styles, `MBHoldButton`, `MBChip`, `MBPill`, `MBStatusPill`, `MBSeal`, `MBMoney`, `MBHeroFigure`, `MBCrestWell`, `MBRingGauge`, `MBBarSlots`, `MBSparkline`, `MBGlowChart`, `MBCardGrid`, `mbSheet`, `mbConfirm`, `MBEmptyState`, `MBSkeletonCard`, `MBLockedCard`, `MBSlider`, `MBSwitch`, `MBStepper`, `MBField`). Check: `grep -rln "struct MBRingGauge\|func mbScreen\|struct MBHoldButton" native/App/Ledger/Design`.
- Stage 2: `MBMotion`, the named animations of DESIGN.md 7.2, `MBRollingFigure`, `MBHaptics`/`MBFeel`, `MBSound`/`MBSoundCue`, the grow transition with `mbTravelSource`/`mbTravelTarget` and the removal of `ZoomSwitch` (decision 2.2), `\.mbMotion`.
- Stage 3: `GameStore` is `@Observable` (3-B), `ScreenSummary` and `GameStore.summary(_:_:)` (3-B), `GameEngine: Sendable` (3-A), the image loader (3-E1).
- Stage 4: the Home company card is the zoom source of the company page (`mbTravelSource(id: "name-" + route.key)` and `"figure-" + route.key` on the Home card). This stage adds only the targets.
- Stage 5: `GameStore.show(_:tone:)` routes to `MBToast` (no message is dropped), `MBEventCenter`, `MBMomentStage`.

Depended on by:
- Stage 7 part b (people, power, empire): uses `MBObjectCard`, `MBTradeHero` (strip style on the Team tab), `TradeArt.crest`, and the frozen tab initialisers of 7a-C. It owns the surfaces listed as "stage 7b" in the coverage table.
- Stage 6 (founding): `CompanySetupScreen` keeps using `CompanyHero` (7a-Z does not delete it); the founding moment's card travels into the Home grid, not into `MBTradeHero`.
- Stage 10: the CI guard (10.3) forbids the patterns removed here; the per-screen empty states (10.1) for the company page use the `emptyCompany*` drawings named in this stage.

## Work packages

Rules for every package:
- Read DESIGN.md sections 6, 7, 8, 9 and 14 before starting. Every component, token, animation, haptic and sound name below is spelled as in DESIGN.md.
- No engine call, sort, filter, reduce or money formatting in a view `body` (DESIGN.md 14.1). Each surface gets one `Equatable` summary struct `<Screen>Summary: ScreenSummary` with `static func make(_ e: GameEngine, companyID: Int) -> <Screen>Summary`, read in the view as `store.summary("<key>.\(companyID)") { <Screen>Summary.make($0, companyID: companyID) }` (stage 3 3-B). Money in a summary is stored as `Double` plus `currencyCode: String` (= the company's `countryCode`, the key `e.currency(for:)` uses); pre-formatted text is stored as `String`.
- Keep every public initialiser of a tab view exactly as it is today (`CompanyOverview(engine:company:openPage:openTab:openOps:openMoney:)`, `CompanyOperations(engine:company:part:)`, `CompanySales(engine:company:)`, `CompanyMoney(engine:company:part:)`, `CompanyCustomers(engine:company:)`, `CompanyCloseButton(engine:company:)`, `CompanyClub(engine:company:)`, `CompanySoftwareSection(engine:company:)`, `CompanyProjectsPage(engine:company:)`, `CompanyMorePages(engine:company:pages:ruled:)`). Inside, use only `company.id` and the summary; the `engine` parameter stays until 7a-Z removes it. This is what lets packages run in parallel without breaking each other's build.
- Results of player actions: call `store.act { ... }`, read its result, then play exactly one haptic (`MBHaptics.play`) and at most one sound (`MBSound.play`) in the same run-loop turn, then show the toast with `store.show(text, tone:)`. A toast with tone `good`, `n` or `info` plays its own `toast` sound, so the call site plays no sound of its own in that case. Never play `refuse` and then show a `warn` toast: a `warn` toast plays `refuse` itself.
- Confirms are `mbConfirm($pending)` with the existing `PendingAction`. Destructive acts (sell, close, end, leave, drop) use the `MBHoldButton(tone: .danger)` footer; spends above 10 times `ConfirmThreshold` use `MBHoldButton(tone: .gold)`. A gift or a purchase is never `destructive: true`.
- Accessibility identifiers that exist today are kept on the element that replaces them (UI tests and tours read them). New ones are listed per package.
- Code comments: what and why in one or two lines; never a stage, package, plan or decision.
- Before each push: `swiftc -parse` on every changed app file. The app compiles only on macOS CI: one `which=launch` run per package, batched where the order section allows. Local commits only; the lead integrates.

### Reference: trade families, pictures and gauges

The engine holds 74 trades in `native/Engine/Sources/Businesses/Resources/trades.json` (field `fam`); `native/App/Ledger/Resources/Content/trade_icons/trade_icons.json` holds the same 74 ids with the same `family`. Ten families:

| Family | Trade ids (engine `id`) |
|---|---|
| `venue` (11) | `foodtruck`, `cafe`, `restaurant`, `nightclub`, `gym`, `hotel`, `casino`, `fun`, `skires`, `indoorski`, `pcbang` |
| `retail` (9) | `kiosk`, `boutique`, `webshop`, `grocery`, `hardware`, `cardealer`, `usedcar`, `wholesale`, `fuelstation` |
| `svc` (25) | `startup`, `cons`, `tutor`, `carclean`, `photo`, `handy`, `cleaning`, `webdev`, `mktg`, `law`, `acctfirm`, `staffing`, `barber`, `drivsk`, `physio`, `estate`, `pets`, `carrepair`, `dental`, `gamestudio`, `security`, `travel`, `insbroker`, `finbroker`, `laundry` |
| `prod` (7) | `bakery`, `brewery`, `furniture`, `salmon`, `factory`, `farm`, `vineyard` |
| `logi` (7) | `taxi`, `courier`, `trucking`, `shipping`, `airline`, `wh3pl`, `carrental` |
| `project` (6) | `construction`, `electrician`, `plumber`, `realdev`, `event`, `engcons` |
| `rent` (3) | `resrent`, `comrent`, `parking` |
| `fin` (3) | `insco`, `bank`, `fund` (retired: `SpecialFamilies.retiredTrades`; only old saves have them) |
| `energy` (2) | `power`, `oilgas` |
| `club` (1) | `club` (retired for founding; reached by buying a club) |

**The picture** (`TradeArt.hero`, built in 7a-B). Default: the company's own premises photo. Kind = `co.value("prem")["kind"].string` when that value is not null, else `Trade.premisesKind ?? "none"`. Square metres = `co.value("prem")["m2"].double` when above 0, else `Trade.premisesM2`. Base = `ArtLibrary.premisesKey(kind:squareMetres:variant: 0)` (for example `kitchen-large`). Variant v = `companyID % 3`: v = 0 gives `MBArtKey.cell(sheet: "premises", cell: base)`; v = 1 or 2 gives `MBArtKey.file("premises.\(base).\(v)")`; a base that starts with `none-` always gives `MBArtKey.file("premises.\(base).1")`. Overrides, where the premises photo does not show the trade (checked before the default):

| Trade id | Picture |
|---|---|
| `foodtruck` | `.cell(sheet: "items", cell: "foodtruck")` |
| `taxi` | `.cell(sheet: "items", cell: "taxi_cmf")` |
| `airline` | `.cell(sheet: "items", cell: "plane_s")` |
| `shipping` | `.cell(sheet: "items", cell: "ship_s")` |
| `salmon` | `.cell(sheet: "items", cell: "fishing_gear")` |
| `farm` | `.cell(sheet: "items", cell: "farm_tractor")` |
| `indoorski` | premises rule with kind `slope` |
| `resrent` | premises rule with kind `home`, 600 m² |
| `comrent` | premises rule with kind `office`, 600 m² |
| `parking` | premises rule with kind `yard`, 300 m² |
| `club` | premises rule with kind `gym`, 600 m² |

**The crest** (`TradeArt.crest`): the company's logo `MBArtKey.cell(sheet: "logos", cell: e.companyLogoID(companyID:))` when that id is not empty, else `MBArtKey.file("trade.\(co.type)")` (all 74 `trade.<id>.png` exist).

**The gauge** (`GameEngine.tradeGauge(companyID:)`, built in 7a-A). Shared values: `lw = co.value("lastW")`; weekly share `ws = lw["cap"].double > 0 ? min(1, lw["units"].double / lw["cap"].double) : 0`; weekly data present `wd = !lw.isNull && lw["cap"].double > 0`. "Centre" is the text in the ring; "Caption" is the line under the ring.

| Family | Label | Fraction (ring fill) | Centre | Caption | No data yet when |
|---|---|---|---|---|---|
| `venue`, trades for which `DailyTrade.tradesDaily(co, bd)` is true | "Covers served" (`hotel`: "Rooms let") | `t = DailyTrade.soldOn(co, week: state.week, day: state.day)`; `u = t["u"].double`; `dl = co.value("dl")`; `weekCap = dl["cap"].isNull ? lw["cap"].double : dl["cap"].double`; `days = dl["wd"].isNull ? 7 : dl["wd"].double`; `dayCap = weekCap / max(1, days)`; fraction `min(1, u / dayCap)` (0 when `dayCap` is 0) | `u` rounded | "of N today" (N = `dayCap` rounded) | `t.isNull` |
| `venue`, other trades (`gym`, member-week) | `gym`: "Members"; others "Covers served" | `ws` | `lw["units"]` rounded | "of N last week" (N = `lw["cap"]` rounded) | `!wd` |
| `retail` except the two car trades | "Shelves full" | `shelf = co.value("shelf").double`, `want = co.value("lastExp").double`; `min(1, shelf / want)` (0 when `want` is 0) | percent, for example "62%" | "until the next delivery" | `co.value("shelf").isNull` |
| `retail`: `cardealer` | "Cars on the lot" | `used / total` with `used = carDealerRows(companyID:).filter { $0.status != .onOrder }.count`, `total = carDealerSpaces(companyID:).total` | `used` | "of N spaces" | `total == 0` |
| `retail`: `usedcar` | "Cars on the lot" | `lot = usedCarLot(companyID:)`; `lot.used / lot.spaces` | `lot.used` | "of N spaces" | `lot == nil` or `lot.spaces == 0` |
| `svc` with a product being built (`softwareProduct(companyID:)` not nil and `phase != .live`) | "Build progress" | `product.progress` | percent | "test version" for `.beta`, "being built" for `.build` | never |
| `svc`, all others | "Hours booked" when `Trade.unit` contains "hour", else "Booked" | `ws` | percent | "of the week's capacity" | `!wd` |
| `prod`: `salmon` | "Ready to harvest" | `c = salmonCohorts(companyID:)`; `sum(fish × readyShare) / sum(fish)` | percent | "of the fish" | `c.isEmpty` |
| `prod`, others | "Line running" | `ws` | percent | "of capacity last week" | `!wd` |
| `logi` | "Vehicles out" | `ws` | `fleet = ownedEquipment(companyID:).filter { $0.kind == "veh" }.reduce(0) { $0 + $1.count + $1.leasedCount }`; centre `(ws × fleet).rounded()` | "of N vehicles" (N = fleet); when `fleet == 0`: centre percent, caption "busy last week" | `!wd` |
| `project`, developer (`projectBoard(companyID:)?.isDeveloper == true`) | "Units sold" | `sum(sold) / sum(units)` over `developments` (0 when units is 0) | `sum(sold)` | "of N homes" | no developments |
| `project`, others | "Jobs on site" | `ws` | `board.jobs.filter { $0.started }.count` | "crew X% busy" (X = `ws × 100` rounded) | `!wd` and no started job |
| `rent` | "Let" | `portfolio.occupancy` from `propertyPortfolio(companyID:)` | `sum(rows.leasedUnits)` rounded | "of N \(portfolio.unitWord)" (N = `portfolio.totalUnits`) | `portfolio == nil` or `rows.isEmpty` |
| `fin`: `FinanceBook.Kind.bank` | "Book in use" | `loans / (deposits + equity)` clamped 0...1 | percent | "of deposits and capital lent" | `financeBook == nil` |
| `fin`: `.insurer` | "Claims to premium" | `min(1, lossRatio)` | percent | "of premiums paid out" | same |
| `fin`: `.fund` | "Of high-water mark" | `min(1, unitValue / highWaterMark)` | percent | "unit value" | same |
| `energy`: `power` (`Trade.hasTrait("power")`) | "Output" | `ws` (power writes `cap` = `capacityMWh`) | percent | "of N MW" (N = `powerPlant(companyID:)?.megawatts` rounded) | `!wd` |
| `energy`: `oilgas` | "Fields producing" | `f = oilFields(companyID:)`; `f.filter { $0.state == "prod" }.count / f.count` | producing count | "of N fields" | `f.isEmpty` |
| `club` | "Stadium full" | `clubSummary(companyID:)?.fill` | percent | "last home match" | summary nil |

Status light (same struct): `.open` when `co.status == .open` and `salesLimit(co).kind != .capacity`; `.atCapacity` when open and the kind is `.capacity`; `.closed`, `.setup`, `.sold`, `.bust` from `CompanyStatus`. App mapping (7a-C): `.open` gives `MBStatusPill(text: "Open", state: .ok)`; `.atCapacity` gives `"At capacity"`, `.tight`; `.closed` gives `"Closed"`, `.closed`; `.setup` gives `"Setting up"`, `.live`; `.sold` gives `"Sold"`, `.closed`; `.bust` gives `"Bankrupt"`, `.bad`.

Ring tone (7a-C): `.caution` when the status is `.atCapacity`, or the family is `retail` (not the car trades) and the fraction is under 0.25; `.loss` when the status is `.open`, data exists and the fraction is 0; else the default brass.

---

### 7a-A. Engine: the trade gauge

- Goal: the hero's gauge shows a true number from the books for all 74 trades, and the number is tested on Linux.
- Files:
  - Create: `native/Engine/Sources/Simulation/TradeGauge.swift`, `native/Engine/Tests/LedgerTests/TradeGaugeTests.swift`
  - Change: none
  - Delete: none
- Build:
  1. In `TradeGauge.swift` (NEW) declare:
     ```swift
     /// The one figure that says what a trade does, read from the company's last day or week.
     public struct TradeGauge: Equatable, Sendable {
         public enum Family: String, Sendable, CaseIterable { case venue, retail, svc, prod, logi, project, rent, fin, energy, club }
         public enum Status: String, Sendable { case open, atCapacity, closed, setup, sold, bust }
         public var family: Family
         public var label: String
         public var fraction: Double      // 0...1, the ring fill
         public var centre: String        // "34", "62%"
         public var caption: String       // "of 40 today"
         public var hasData: Bool
         public var status: Status
     }
     public extension GameEngine {
         /// The trade gauge of one company; nil when the company does not exist.
         func tradeGauge(companyID: Int) -> TradeGauge?
         /// The family of a trade id, from the catalogue; svc when the id is unknown.
         func tradeFamily(_ tradeID: String) -> TradeGauge.Family
     }
     ```
  2. Implement `tradeGauge` with one `private func` per row of the gauge table above (`venueGauge`, `retailGauge`, `carLotGauge`, `svcGauge`, `prodGauge`, `logiGauge`, `projectGauge`, `rentGauge`, `finGauge`, `energyGauge`, `clubGauge`), using exactly the reads, labels and captions in the table. All reads named there are public today: `DailyTrade.tradesDaily`, `DailyTrade.soldOn`, `Company.value(_:)`, `Trade.unit`, `Trade.hasTrait`, `carDealerRows`, `carDealerSpaces`, `usedCarLot`, `softwareProduct`, `salmonCohorts`, `ownedEquipment`, `projectBoard`, `propertyPortfolio`, `financeBook`, `powerPlant`, `oilFields`, `clubSummary`, `salesLimit`. Percent text: `"\(Int((fraction * 100).rounded()))%"`. Counts: `Int(x.rounded())` as text. When `hasData` is false: `fraction = 0`, `centre = "\u{2013}"`, `caption = "after the first day"`.
  3. Clamp every fraction to 0...1 and turn NaN into 0.
  4. `TradeGaugeTests.swift` (NEW), `final class TradeGaugeTests: XCTestCase`:
     - `testEveryTradeHasAFamily`: for every trade in `GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 3).data.catalog.all`, `tradeFamily(t.id).rawValue == t.family`.
     - `testShowcaseGauges`: `let e = try GameEngine.showcase(days: 30, extraTrades: ["kiosk", "cleaning", "bakery", "trucking", "construction", "resrent", "power", "cardealer", "usedcar"])`; for each live company `g = e.tradeGauge(companyID:)!`: `0...1` contains `g.fraction`, `g.label` is not empty, `g.family == e.tradeFamily(co.type)`; for the café, `g.label == "Covers served"` and `g.hasData`; for `cardealer`, `g.label == "Cars on the lot"`; for `resrent`, `g.label == "Let"`.
     - `testClosedCompanyStatus`: close the café with `e.closeCompany(companyID:weeks: 4, giveUpRent: false, pauseSubscriptions: false)` and assert `tradeGauge(...)!.status == .closed`.
  5. Run `cd native/Engine && PATH=<toolchain>:$PATH swift test --filter TradeGaugeTests` (toolchain path from stage 0). Then run the full suite in the background (`--skip BalanceProbe`) and compare its failure list with the stage 3 baseline: no new failure.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: change any engine rule or stored value; read `lastW` from the app instead of here; call internal `DailyTrade.shape` (not visible from Simulation: use `dl["wd"]`); add `@MainActor`.
- Bugs to fix in passing: `CompanyOverview.swift:261` shows "Customers served" for every trade, a bank included; the gauge replaces it (7a-D removes the figure).
- Proof: `swift test --filter TradeGaugeTests` passes on Linux (paste the summary line in the commit body); full suite shows no new failure.
- Size: M

---

### 7a-B. Components: trade hero, object card, trade art

- Goal: one hero card and one object card that every company screen uses, both visible in the gallery in every state.
- Files:
  - Create: `native/App/Ledger/Design/Components/MBTradeHero.swift`, `native/App/Ledger/Design/Components/MBObjectCard.swift`, `native/App/Ledger/Design/Art/TradeArt.swift`
  - Change: the gallery catalogue. Run `test -f native/App/Ledger/Design/Gallery/MBSample.swift`: when it exists, change `native/App/Ledger/Design/Gallery/MBSample.swift` and `native/App/Ledger/Design/Gallery/MBGallery.swift` (Components page); when it does not, change `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`.
  - Delete: none
- Build:
  1. If `MBTradeHero.swift` or `MBObjectCard.swift` already exists (stage 1 may have stubbed them), replace its content with this package's version.
  2. `TradeArt.swift` (NEW): `enum TradeArt` with `static func hero(tradeID: String, premisesKind: String?, squareMetres: Double, companyID: Int) -> MBArtKey` (the picture rule and override table of the reference section, exactly), `static func crest(logoID: String, tradeID: String) -> MBArtKey`, `static func property(kind tradeID: String, propertyID: Int) -> MBArtKey` (the premises rule with the `resrent` / `comrent` / `parking` override kinds and m², variant `propertyID % 3`), `static func equipment(_ equipmentID: String, tradeID: String) -> MBArtKey` returning `.file(ArtAsset.equipment(equipmentID, trade: tradeID))`. Pure functions, no `UIImage`.
  3. `MBTradeHero.swift` (NEW):
     ```swift
     /// Everything the trade hero draws, already formatted.
     struct MBTradeHeroSummary: Equatable {
         var companyID: Int
         var routeKey: String          // NavRoute.company(id).key, for the travelling name and figure
         var name: String
         var kindLine: String          // "Café · London"
         var picture: MBArtKey
         var crest: MBArtKey
         var status: MBStatusPill.State
         var statusText: String
         var lightsOff: Bool           // closed, sold or bankrupt
         var worth: Double
         var currencyCode: String
         var gaugeLabel: String
         var gaugeFraction: Double
         var gaugeCentre: String
         var gaugeCaption: String
         var gaugeTone: MBRingGauge.Tone
         var hasGaugeData: Bool
     }
     struct MBTradeHero: View, Equatable {
         enum Style: Equatable { case full, strip }
         let summary: MBTradeHeroSummary
         var style: Style = .full
     }
     ```
  4. `.full` layout (DESIGN.md 6.7 `MBTradeHero`): `mbCard()` 238 high, full width. `MBPictureBand` with `summary.picture`, band height `0.42 x width`, kind line `summary.kindLine` (overline, rule 1.2.4 allows it here), `MBStatusPill(text: summary.statusText, state: summary.status)` top-right. `MBCrestWell(art: summary.crest, size: 78)` overlapping the band's bottom-left by 39 pt, 16 pt from the left edge. Below the band, left column: name `mbText(.screenTitle)` with `.mbTravelTarget(id: "name-" + summary.routeKey)`; `MBRollingFigure(value: summary.worth, currency: summary.currencyCode, role: .heroFigure, kind: .amount)` with `.mbTravelTarget(id: "figure-" + summary.routeKey)` and the caption "What you could sell it for" (`caption`, `MB.inkSoft`). Right column: `MBRingGauge(value: summary.gaugeFraction, label: summary.gaugeLabel, tone: summary.gaugeTone, size: 64, centre: summary.gaugeCentre)` (the `centre:` parameter is in "Needed from DESIGN.md"), under it the label (`caption`, `MB.ink`) and the caption (`micro`, `MB.inkFaint`), both centred under the ring, max width 96.
  5. `lightsOff` true: the picture gets `.saturation(0)` and `.brightness(-0.35)` on top of the band grade; the crest well `opacity(0.7)`. A change of `lightsOff` animates over 0.6 s `easeInOut` (the shop's lights going off or on).
  6. `.strip` layout: `mbCard(lift: .flat)` 64 high: `MBCrestWell` 44 at the left, name `name` and kind line `caption`, then `MBStatusPill`, then `MBRingGauge(size: 28)` (no centre text at 28). Used on the Manage, Sales and Stats tabs (and Team by stage 7b).
  7. Motion: on first appearance the ring runs `gaugeSettle` from 0 (DESIGN.md 7.2), delayed 420 ms so it starts after the grow transition lands; the centre text uses `.contentTransition(.numericText())`. When `gaugeFraction` changes later, `gaugeSettle` from the old value with no delay. When `worth` changes, `MBRollingFigure` rolls (caller passes `feedback: false`: the change is the day's, already felt) and the card plays `edgeFlash` in `MB.gain` or `MB.loss` by the sign of the change. The status pill cross-fades its text and dot on `MBMotion.fade`.
  8. Accessibility: the whole hero is one element (`.accessibilityElement(children: .ignore)`), label "<name>, <trade> in <city>, <status text>, worth <spoken worth>", then the ring as its own element "<gauge label>, <centre> <caption>". Strip: one element "<name>, <status text>, <gauge label> <centre>".
  9. `MBObjectCard.swift` (NEW):
     ```swift
     /// The ring on an object card: wear, occupancy or stock.
     struct MBObjectGauge: Equatable { var value: Double; var label: String; var tone: MBRingGauge.Tone }
     struct MBObjectCard: View, Equatable {
         enum Phase: Equatable { case rest, needsService, servicing, disabled, loading }
         let picture: MBArtKey?            // nil draws `icon` in a 44 pt mbWell circle instead of a band
         var icon: MBIcon = .wrench
         let name: String
         let detail: String
         let gauge: MBObjectGauge?
         let statusText: String?
         let statusState: MBStatusPill.State?
         var phase: Phase = .rest
         var action: (() -> Void)? = nil   // excluded from ==
     }
     ```
     Write `static func ==` by hand comparing every field except `action`. Layout exactly as DESIGN.md 6.7 `MBObjectCard`: `.half` picture card (140 high) with band 66, name `name`, detail `caption` (one line), bottom-right `MBRingGauge(size: 44)` with its `micro` label under it, top-right `MBStatusPill`. The card is a `Button` with `MBPressStyle` when `action` is not nil; a nil action draws no press.
  10. Object card motion: first appearance `gaugeSettle` from 0, staggered by `mbStagger(index)` from the caller (the grid passes the index). `phase` `.servicing`: the ring sweeps from its value to 1.0 on `MBMotion.gauge`; when the animation completes (`withAnimation(MBMotion.gauge) { ... } completion: { ... }`) play `MBHaptics.play(.stamp)` and `MBSound.play(.stamp)`, then the caller sets `.rest`. `.needsService`: the ring tone is the caller's (`.caution` or `.loss`). `.loading`: `MBSkeletonCard(kind: .half)`.
  11. Accessibility of the object card: one element "<name>, <gauge label> <value as percent>, <status text>", trait `.isButton` when it has an action.
  12. Gallery: add a section "Company" with entries `gallery-company-hero-<family>` for the ten families (sample summaries with the family's label and caption from the reference table; pictures: `cafe` kitchen, `kiosk` shop, `cleaning` home, `bakery` kitchen, `trucking` warehouse, `construction` home, `resrent` home, `bank` office, `power` yard, `club` gym), `gallery-company-hero-closed` (café, `lightsOff: true`, status `.closed`), `gallery-company-hero-strip`, and `gallery-company-object-<phase>` for the five object phases (a van: `.cell(sheet: "items", cell: "van_box")`, wear 0.62; the servicing entry plays the sweep on tap). With `MBSample` present the samples are static fixtures in `MBSample` named `tradeHero(_ family: TradeGauge.Family)`, `tradeHeroClosed`, `objectVan(_ phase:)`.
- Beats (hero first appearance, from the push):

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Grow transition starts (stage 2); name and worth copies travel | none | none |
| 380 | Spring passes 90% | `open` (stage 2 plays it) | none |
| 420 | Ring settles from 0 (`gaugeSettle`, about 600 ms); status pill fades in (150 ms) | none | none |
| 1020 | Ring at rest | none | none |

  Servicing sweep on an object card:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Ring sweeps from value to 1.0 (`MBMotion.gauge`) | none | none |
| about 600 | Sweep completes | `stamp` | `stamp` |
| 600 | Status pill cross-fades to "Serviced" `.ok` (150 ms) | none | none |

- Reduce Motion: the ring shows its value at once with the centre text cross-fading in 0.15 s; the lights-off change is a 0.15 s cross-fade; the servicing sweep becomes a 0.15 s cross-fade to full, and `stamp` haptic and sound still play.
- Do not: decode a picture in `body` (use `MBArt`); use `GeometryReader` (use `onGeometryChange` or the fixed sizes); animate a shadow or the picture's grade per frame (the lights-off change animates `saturation` and `brightness` of one image, once); invent family colours (the `trade_icons.json` family colours are not used: brass is the accent); show a percent at size 28.
- Bugs to fix in passing: `CompanyDetailView.swift:86` the header has no trade art, colour or icon; `CompanyRow` art at 28 pt is the only trade identity (Home is stage 4; the hero fixes the page).
- Proof: gallery screenshots of the twelve hero entries and five object entries in one `which=screens` run (`-showcase -ui-open gallery:company`); a filmstrip at `-ui-slow 4` of `gallery-company-object-servicing` shows the ring rising across at least 6 frames and the "Serviced" pill in the last frame; the same entry with `-ui-reduce-motion YES` shows no intermediate ring positions.
- Size: M

---

### 7a-C. The company page shell

- Goal: the page grows out of the tapped company card into the hero, the tabs are one gliding strip, and switching company or tab never rebuilds the whole page.
- Files:
  - Create: `native/App/Ledger/Features/Companies/CompanyPageSummary.swift`
  - Change: `native/App/Ledger/Features/Companies/CompanyDetailView.swift`, `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`
  - Delete: none
- Build:
  1. `CompanyPageSummary.swift` (NEW): `struct CompanyPageSummary: ScreenSummary` with `hero: MBTradeHeroSummary`, `tabs: [CompanyTab]`, `hasProjects: Bool`, `isSetup: Bool`, `exists: Bool`, `title: String`, `contextLine: String` (the "Store of …", "Run by …" text of today's `contextLine(_:_:)`), and `static func make(_ e: GameEngine, companyID: Int) -> CompanyPageSummary`. `make` reads: `e.state.company(companyID)`, `e.tradeGauge(companyID:)` (7a-A), `e.tradeName(_:)`, `e.cityName(_:)`, `CompanySale.estimatedValue(e.state, companyID:, data: e.data)`, `e.companyLogoID(companyID:)`, `e.tradeInfo(companyID:)`, `TradeArt.hero` and `TradeArt.crest` (7a-B), `CompanyDetailView.tabs(_:_:)`, `CompanyDetailView.hasProjects(_:_:)`, `CompanyRunner.of(_:_:)`, `e.chainOf(companyID:)`. Kind line: `tradeName + " · " + cityName`. Status, tone and `lightsOff` (`closed`, `sold`, `bust`) by the mapping in the reference section. `routeKey = NavRoute.company(companyID).key`.
  2. `CompanyDetailView.body` becomes, in this order of branches:
     - `store.engine == nil`: `mbScreen(title: "")` over an `MBScroll` holding `MBSkeletonCard(kind: .hero)` and two `MBSkeletonCard(kind: .half)`.
     - summary `exists == false`: `MBEmptyState(drawing: .nothingFound, title: "This company no longer exists", action: ("Back", { dismiss() }))` in `mbScreen(title: "")`. `dismiss` is `@Environment(\.dismiss) private var dismiss` on the view (`GameStore` has no pop function; `dismiss()` pops the pushed route).
     - `isSetup`: keep the current setup branch (`CompanySetupScreen(engine:company:)`), with `.appScreen(...)` replaced by `.mbScreen(title: "Setup", subtitle: co.name, trailing: { MBStatusPill(text: "Setting up", state: .live) })`. `CompanySetupScreen` itself is stage 6.
     - otherwise the page below.
  3. The page: `mbScreen(title: summary.title, subtitle: nil, showsBack: true, titleVisible: heroScrolledAway, trailing: { switcherButton; CompanyCustomiseButton(companyID:) })` (the `titleVisible:` parameter is in "Needed from DESIGN.md"), content one `ScrollView` with `LazyVStack(spacing: MB.Space.gutter, pinnedViews: [.sectionHeaders])`, side padding `MB.Space.page`, max width 560:
     - `MBTradeHero(summary: summary.hero)` with id `"hero"`. `onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 170 } action: { heroScrolledAway = $1 }` on the scroll view.
     - `Section { content(segment) } header: { tabStrip }`: `tabStrip` is `MBSegmented(selection: $segment, items: summary.tabs, style: .tabs)` with titles `tab.rawValue`, on a `MB.ground` background so content passes under it, accessibility label "Company sections", identifiers `company-tab-<id>` kept (`.coachAnchor(.companyTabs)` stays on it).
     - `content(_:)` keeps today's switch (Overview, Team, Manage, Sales, Stats) and calls the tab views with their unchanged initialisers. Only the selected tab is built. Each non-Overview tab is preceded by nothing (the hero at the top of the scroll is the same hero for all tabs).
     - The Stats sub-strip (`StatsPart`) and the Sales sub-strip (`SalesPart`) become `MBSegmented(.tabs)` with identifiers `stats-part-<name>` and `sales-part-<name>` kept.
  4. Tab change: `MBSegmented` plays `select` haptic and sound itself. The content swap: `.id(segment)` on the content group with `.transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? 12 : -12)), removal: .opacity))` inside `withAnimation(MBMotion.enter)`; `forward` = new index greater than old index. When the hero has scrolled away at the moment of the change, scroll to the section header (`ScrollViewReader.scrollTo("tabs", anchor: .top)`, no animation) so the new tab starts at its top. Programmatic jumps (`openPage`, `openTab`, `openMoney`) use the same animation; replace every `Motion.animate(Motion.quickAnimation) { ... }` in the file with `withAnimation(MBMotion.enter) { ... }`.
  5. Remove the horizontal paging: `SegmentPager` is no longer used on this page. The `.coachTopStrip(.companyPage, height: 150)` modifier moves onto the hero.
  6. `opsPage`: replace the sentinel `Binding(get: { OpsPart.setup } ...)` with a plain function `private func openOps(_ p: OpsPart) { store.push(.ops(companyID, p.rawValue)) }`; pass `Binding(get: { .supply }, set: { openOps($0) })` to `CompanyOperations(engine:company:part:)` so its initialiser stays as it is (7a-E reads the binding only by setting it). Remove `case setup = "Operations"` from `OpsPart` only in 7a-Z (it is used by `GameStore.setPath`).
  7. Switcher: `switcherButton` is `MBRoundButton(icon: .group, label: "Switch company")` shown only when `GroupPeers` has more than one company. Tap: build `GroupPeers.make(store, e, companyID:)` once into `@State var peers: GroupPeers?` and open `mbSheet(isPresented:title: "Your companies", detent: .fit)` with `MBRow`s: first row "<group name> in Group" (leading `MBIcon.group` well) when `peers.entity` exists (identifier `company-open-group`); then a section header `caption` "Stores of <family>" with one `MBRow` per family store; then "Your companies" / "Other companies" rows. Each company row: leading `MBCrestWell(art: TradeArt.crest(...), size: 44)` scaled to 36, title name, subtitle city, identifier `company-switch-<id>`. Choosing a row closes the sheet (`close` haptic from the sheet) and calls `store.replaceTop(with: route.with(company: id))`.
  8. `CompanyRouteDestinations.swift`: delete `CompanySwitcherBar`, `SwitcherLabel` and `companySwitcher(_:)` (the switcher now lives in the header); remove the three `.companySwitcher(route)` calls at lines 26-28; keep `GroupPeers` (moved unchanged into `CompanyDetailView.swift`, below the view). Keep `.id(route)` at line 50: a company switch must reset the page's state. Do not touch `ZoomSource`, `ZoomDestination` or `ZoomSwitch` (stage 2 owns them; if stage 2 has already removed them, nothing to do).
  9. Travel targets: the hero carries `mbTravelTarget` for `"name-" + routeKey` and `"figure-" + routeKey` (7a-B step 4). `CompanyRouteDestination` passes nothing extra.
  10. Header health chip: delete `HealthChip(label: e.companyHealth(co).label)` and `StatusChip` from the trailing slot (the hero's status pill replaces both; the call at line 88 runs `companyHealth` unmemoised on every pass).
  11. Remove `.navigationDestination(isPresented:)` from inside page content in this file (none remain here after the rewrite); the three others (`CompanyMoney.swift:25`, `CompanySales.swift:44-45`, `CompanyCustomise.swift:25`) are moved by 7a-G1, 7a-F1 and 7a-K to `store.push` routes.
- Beats: the grow transition is stage 2's; the hero's own beats are in 7a-B. Tab change:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Thumb glides (`MBMotion.pill`); outgoing content fades | `select` | `select` |
| 0 | Incoming content fades in from 12 pt to the side (`MBMotion.enter`, about 400 ms) | none | none |

- Reduce Motion: tab content cross-fades in 0.15 s with no offset; the thumb jumps (DESIGN.md 7.5); the push is a cross-fade (stage 2).
- Do not: rebuild all five tabs (only the selected one is built); call `GroupPeers.make` in `body` (only on tap); use `Menu`; keep a second safe-area inset above the tabs; put `navigationDestination` inside the scroll content; remove `.id(route)`.
- Bugs to fix in passing:
  - `CompanyDetailView.swift:88`: `e.companyHealth(co)` unmemoised in the header on every pass (removed).
  - `CompanyDetailView.swift:99-101`: the `opsPage` binding whose getter always returns `.setup` (replaced by `openOps`).
  - `CompanyDetailView.swift:66-80` with `SegmentPager`: neighbouring tabs are built and evaluated on every publish (only the selected tab is built).
  - `CompanyDetailView.swift:107-119`: the tab strip falls back to a horizontal scroll with a snapping pill (`MBSegmented` scrolls itself above 5 items and glides).
  - `CompanyRouteDestinations.swift:157-169` and `:187`: `GroupPeers.make` loops every group entity on every body of the switcher (now built once on tap).
  - `CompanyRouteDestinations.swift:189`: the switcher is a system `Menu` (now an `mbSheet` of `MBRow`s).
  - Closed, sold and bankrupt companies keep the open look with only a chip changed (`lightsOff` and the status pill).
- Proof: `which=screens` with `-showcase -showcase-trades kiosk,trucking,resrent,power,cardealer -ui-open company:cafe`, `company:trucking`, `company:resrent`, `company:power`, `company:cardealer` (five shots, one per family, hero visible with picture, crest, pill and ring). A filmstrip (stage 0-E) of the Home company card tap into the café page at `-ui-slow 4` shows the name and worth travelling into the hero and the ring filling after the card has landed. A second strip shows a tap on "Stats" then "Sales" with the thumb gliding. With `-ui-reduce-motion YES` the strip shows a cross-fade only.
- Size: L

---

### 7a-D. Overview tab

- Goal: the Overview reads as a dashboard of cards about this company, with the one thing to fix on top and a gold chart that draws itself.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyOverview.swift`, `native/App/Ledger/Features/Companies/CompanyMainChart.swift`
  - Delete: none
- Build:
  1. In `CompanyOverview.swift` add `struct CompanyOverviewSummary: ScreenSummary` with: `status: CompanyStatus`, `issues: [IssueSummary]` (value type: `id`, `icon: MBIcon`, `tone: Tone` (`.loss` or `.caution`), `title`, `sub`, `action` text, `target: Target`), `tiles: [TileSummary]` (label, value `Double?`, text `String?`, `kind: MBMoney.Kind?`, sub), `chart: [Double]` (monthly cash, revenue or profit by the chosen metric, at most 24 points), `chartLabels: [String]` (month short names), `allClearText: String`, `currencyCode`, and `static func make(_ e: GameEngine, companyID: Int)`. `Target` is an enum with cases `ops(OpsPart)`, `tab(CompanyTab)`, `page(OverviewPage)`, `money(CompanyMoneyPart)`, `message(Int)`, `setup`; the view maps it to today's closures (`openOps`, `openTab`, `openPage`, `openMoney`, `store.openMessage`, `store.openCompany(_:section: .setup)`).
  2. Move every engine read of today's `body`, `issues(_:_:_:)`, `staffMatters`, `keyFigures` and `hero` into `make`: `companyHealth`, `operationsFigures`, the inbox filter (`e.state.inbox.filter { $0.companyID == id && $0.status == "open" }`), the staff scan, `store.teamOverviewNow ?? engine.teamOverview()` becomes `e.teamOverview()` inside `make` (memoised by `store.summary`), `openingChecklist`, the `loans.contains` scan. Issue order and texts stay as today.
  3. Layout (inside the shell's scroll, after the hero): an `MBCardGrid` with these items:
     - The fix-first card (when `issues` is not empty), `.full` `.fit`: `mbCard()` with a 2 pt leading accent line in the first issue's tone, a 44 pt `mbWell` circle with `MBIconView(issue.icon, size: MB.Icon.m, color: tone)`, title `name`, sub `caption` (3 lines), `MBPrimaryButtonStyle(.regular)` with the action text (identifier `company-fix-first`). With more issues: an `MBQuietButtonStyle` "N more need you" (identifier `company-needs-more`) that expands, inside the same card, a list of `MBRow`s (leading icon well, title, subtitle, trailing action text in `MB.brass`) with the `fold` height change and `mbStagger(index)` on the rows. Icons: `nocap` `.wrench` or `.warning`, `cash` `.warning`, `behind` `.warning`, `nobody` `.person`, `ask` `.inbox`, `setup` `.document`, `closed` `.settings`, `matters` `.person`, `people` `.team`.
     - When `issues` is empty and the company is open: one `.full` `.strip` card with `MBIconView(.check, size: MB.Icon.m, color: MB.gain)` and `allClearText` (identifier `company-all-clear`).
     - Chart card `.full` `.fit` (only open or closed companies): `CompanyMainChart` (step 5).
     - Four `.half` tiles (only open or closed companies): "Sales last week" (`MBMoney`, `cardFigure`, `.amount`), "Profit last month" (`MBMoney`, `cardFigure`, `.change`, "–" when no month closed), "Margin, 12 months" (percent text with `.monospacedDigit()`), "Cash lasts" ("N weeks" or "–", sub "at current costs"). The "Customers served" and "Team" figures are removed (the hero's gauge and the Team tab say them).
     - Sold or bankrupt: no grid; one `.full` `.strip` card with the verdict text ("No longer yours" / "Bankrupt").
  4. When the first issue is resolved (its id leaves `issues`), the fix-first card's content swaps with `cardOut` for the old and `cardIn` for the new (key the content by `issues.first?.id`); when the list empties, the card leaves with `cardOut` and the all-clear strip enters with `cardIn`, with `MBHaptics.play(.outcomeGood)` once (not on first appearance: track the previous first id in `@State`).
  5. `CompanyMainChart.swift`: replace the Swift Charts body with `MBGlowChart(points: summary.chart, range: metric, labels: summary.chartLabels)` inside `mbCard()`, a header row with title "Cash" / "Revenue" / "Profit" (`cardTitle`) and `MBSegmented(selection: $metric, items: [.cash, .revenue, .profit], style: .range)` (labels "Cash", "Revenue", "Profit", accessibility label "Chart"), and a second `MBSegmented(.range)` for the span "6M", "1Y", "2Y" under the chart. The caption line under the title: "<amount> up/down <amount> over <span>", where span is the real length: `points.count` months ("over 3 months" when only 3 exist, never a claimed "1 year"). The chart's empty state (fewer than 2 points) is `MBGlowChart`'s own ("Your chart starts tomorrow" replaced by "The chart starts when the first month closes" for this caller: pass it as `emptyText:` if `MBGlowChart` has the parameter, else keep its default). Cash below zero: the area under the zero line is drawn in `MB.loss` @22% (add `negativeFill: true` only if `MBGlowChart` supports it; else nothing). The metric's series come from `CompanyHealth.cashSeries`, `revenueSeries`, `profitSeries` (computed in the summary, not here: `CompanyMainChart` takes `points` and `labels` in a new initialiser `CompanyMainChart(series: CompanyChartSeries)` where `CompanyChartSeries: Equatable` holds the three arrays and the month labels).
  6. Motion: the chart draws on once per session (`drawOn`, DESIGN.md 7.8 `sparkDraw`); a metric or span change cross-fades the path in 0.25 s (DESIGN.md 6.5). Tiles' figures roll with `MBRollingFigure` (`feedback: false`).
  7. Keep `CompanyHero`, `PageGroup`, `RowRule`, `CompanyIssue` and `CompanyRunner` in this file unchanged (others use them; 7a-Z decides). `FixFirstCard` is deleted (its only caller is this file).
- Beats (fix-first card resolved):

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Old content `cardOut` (`MBMotion.exit`) | none | none |
| 120 | New content `cardIn` (`MBMotion.enter`) | none | none |
| 0 (list emptied) | Card `cardOut`; all-clear strip `cardIn` | `outcomeGood` | none |

- Reduce Motion: swaps are 0.15 s cross-fades; the chart shows at once with a 0.15 s fade; figures cross-fade.
- Do not: compute issues or figures in `body`; use Swift Charts' default styling; show two pills stacked around the chart without labels; claim a span longer than the data; keep the 42 pt serif figure.
- Bugs to fix in passing:
  - `CompanyOverview.swift:304`: full `engine.state.inbox.filter` per body pass (moved into `make`).
  - `CompanyOverview.swift:287`: `teamOverview()` as a whole-game fallback per body pass (moved).
  - `CompanyOverview.swift:309`: `loans.contains` scan per body pass (moved).
  - `CompanyOverview.swift:261`: "Customers served" shown for a bank or a fund (removed).
  - `CompanyOverview.swift:213`: `Theme.Space.xxl` spacing that leaves empty air (grid gutter).
  - `CompanyMainChart.swift:63`: the bare grey sentence before the first month (designed empty state).
  - `CompanyMainChart.swift:85`: "over 1 year" claimed when only 3 months exist (real span).
  - `CompanyMainChart.swift`: metric and span switches jump the marks with no animation (cross-fade).
- Proof: `which=screens` `-ui-open company:cafe` (open café with an issue: the showcase café has thin months) shows fix-first card, chart, four tiles; `-showcase-trades resrent -ui-open company:resrent` shows the tiles without "Customers served". A filmstrip of the first open of the café shows the chart drawing on over at least 8 frames.
- Size: M

---

### 7a-E. Manage tab

- Goal: Manage is a floor of stations (stock, suppliers, licences, properties, equipment, protection), each an object with a ring and a light, how busy the place is reads as a ring and a row of weeks, complaints fold into their outcome, and closing a company is held and lands with a seal.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyOperations.swift`, `native/App/Ledger/Features/Companies/CompanyPerformance.swift`, `native/App/Ledger/Features/Companies/CompanyOperationsSheets.swift`, `native/App/Ledger/Features/Companies/CompanyOtherSections.swift` (only `CompanyOtherSections`, lines 7-90; `ChainStaffShortages` from line 92 is stage 7b and stays byte-for-byte), `native/App/Ledger/Features/Companies/CompanyCloseButton.swift`
  - Delete: none
- Build:
  1. `CompanyOperations.swift`: add `struct ManageSummary: ScreenSummary` with `make(_:companyID:)` reading `e.licences(companyID:)`, `e.propertyPortfolio(companyID:)`, `e.equipmentRelevance(companyID:)` (once), `e.equipmentNeeds(companyID:)`, `e.ownedEquipment(companyID:)`, `co.inventory`, `co.int("stockPol", 1)`, `e.tradeGauge(companyID:)` (retail shelf fraction), `e.operationsFigures(companyID:)`, `CompanyDetailView.availableSections`. It holds one `StationSummary` per station (fields: `id`, `picture: MBArtKey?`, `icon: MBIcon`, `name`, `detail`, `gauge: MBObjectGauge?`, `statusText`, `statusState`, `target: OpsPart?` or `sheet: Bool`) and the performance values of step 3.
  2. Stations grid: an `MBCardGrid` of `.half` `MBObjectCard`s, in this order, each shown only when today's row is shown:
     - Stock: picture `.cell(sheet: "items", cell: "warehouse")`, detail "<amount> tied up" (or "No stock held"), gauge "Shelves" = the retail shelf fraction when the family is `retail`, else none; status `OpsWords.stock[level]` with `.ok`. Opens the stock sheet. Identifier `manage-stock`.
     - Suppliers: picture `.cell(sheet: "items", cell: "van_box")`, detail "Who supplies what you sell", no gauge, no status. Opens `.supply`. Identifier `manage-suppliers`.
     - Licences: picture nil, icon `.licence`, gauge "Held" = held / total, status "All held" `.ok` or "N missing" `.bad`. Opens `.licences`. Identifier `manage-licences`.
     - Properties (rent family): picture `TradeArt.property(kind: co.type, propertyID: 0)`, gauge "Let" = `portfolio.occupancy`, detail "N properties". Opens `.premises`. Identifier `manage-properties`.
     - Equipment: picture `TradeArt.equipment(<first owned equipmentID>, tradeID: co.type)` (icon `.wrench` when none owned), gauge "Condition" = the mean `seenCondition` of every owned unit and vehicle, status "N missing" `.bad` when missing > 0, "N need service" `.tight` when any unit is worn (`seenCondition < 0.48` and `daysInRepair == 0`), else "In order" `.ok`. Opens `.equipment`. Identifier `manage-equipment`.
     - Protection (every open company): picture `.cell(sheet: "items", cell: "security_shield")`, detail "Insurance, law firm, cyber", no gauge. Opens `.insurance` (the screen rebuilt by 7a-I4). Identifier `manage-protection` (NEW).
     - Plant, Fish, Club leaf pages: `CompanyMorePages` rows are replaced, on this tab, by one `.half` `MBObjectCard` each: Plant (picture `TradeArt.hero(...)` of the company, gauge = the trade gauge), Fish (picture `.cell(sheet: "items", cell: "fishing_gear")`, gauge "Ready" = salmon fraction), Club (picture as Club hero, gauge "Stadium full"). Each pushes `.companyAt(id, .energy / .salmon / .club)` with `store.push`.
     Cards use `mbCard(lift: .flat)` when more than 8 are on screen (DESIGN.md 6.6 rule); `mbStagger(index)` on first appearance.
  3. `CompanyPerformance.swift`: replace the hero and chart with one `.full` `.fit` card: left `MBRingGauge(value: capacityUse, label: "How busy", tone: <.loss when stopped, .caution when at capacity or held, else brass>, size: 96)`; right the limit text (`body`, 3 lines) from `OperationsFigures.limit.text`; below, `MBBarSlots(values: weeks.map(\.demand), labels: weeks.map { "W\($0.week % 100)" }, currentIndex: weeks.count - 1)` with a 2 pt `MB.inkFaint` dashed line at the capacity height of each slot (draw it as a `Canvas` overlay on the slots: one dash per slot at `capacity / maxDemand` of the slot height). Slots where demand exceeded capacity use the `MB.caution` fill instead of brass (pass through `MBBarSlots`' per-slot tone if it exists; else draw those slots' fill in the overlay). Remove the explanatory sentence ("Bars are customers wanting…"): the legend is two `micro` labels under the slots, "Customers wanting" with a brass dot and "What it can serve" with a dashed line sample. Before the first week: the ring shows "–" and the caption "Shows after the first trading week".
  4. `CompanyOperationsSheets.swift`:
     - `OpsPageDestination`: wrap every page in `mbScreen(title:subtitle:)` instead of `SettingsPage`; `.setup` returns `MBEmptyState(drawing: .nothingFound, title: "Nothing here", action: ("Back", { dismiss() }))` instead of `EmptyView()`. The non-rental premises case keeps its AirStay hand-off as `MBEmptyState(drawing: .nothingYet, title: "Premises are in AirStay", action: ("Find a place in AirStay", { store.openAirStay(companyID: co.id) }))`.
     - `OpsSettingSheet`: delete `OpsSheet` and the switch scaffolding; the stock sheet is `StockSheet(companyID:)` shown with `mbSheet(isPresented:title: "Stock", detent: .fit)` from the Stock station. Content: `MBSegmented(selection:items: [0, 1, 2], style: .tabs)` with "Lean", "Balanced", "Generous"; under it the inventory figure `MBRollingFigure(value: co.inventory, ..., role: .cardFigure, kind: .amount)` with caption "tied up in stock"; one `caption` line per level: Lean "Less cash tied up; runs out sooner", Balanced "Covers a normal week", Generous "Rarely runs out; ties up about 40% more cash" (the engine's stock targets are 0.75, 1 and 1.4 times the base: `CompanyWeek.stockHandle`). Choosing a level: `store.act { $0.setStockPolicy(companyID:level:) }`, then `store.saved(...)` as today. Delete the "STOCK" caps label that repeated the title.
  5. `CompanyOtherSections.swift` (complaints): the section is a `.full` `.fit` card titled "Complaints" with an `MBBadge(count:)` and the caption "Answer within two weeks". Each complaint is an inner `mbWell` block: `MBPortrait(face: nil, mood: nil, size: .s)` showing the initials fallback, name `name`, the quote `body` in `MB.ink` (sans, not serif), then three `MBChip`s "Refund", "Apologise", "Ignore" (identifiers kept). On a chip: the chip fills (`MB.selectedTop`, 150 ms hold, the others fade to 0.3), the act runs, and the block folds (`fold`, DESIGN.md 7.2) into one line with a dot and the outcome sentence: Refund: `MB.gain` dot, "Refunded. The customer is satisfied.", haptic `moneyOut(size)` with the refund's `MBMoneySize`, sound `coinOut(size)`; Apologise accepted: `MB.gain`, `outcomeGood` / `outcomeGood`; Apologise refused: `MB.loss`, `outcomeBad` / `outcomeBad`; Ignore: `MB.loss`, "Ignored. Expect a bad review.", `outcomeBad` / `outcomeBad`. No toast (the folded line is the result). The folded line leaves with `cardOut` after 2.5 s.
  6. `CompanyCloseButton.swift`: delete `HoldButton` only if `grep -rn "HoldButton(" native/App/Ledger` shows no caller outside this file; World screens use it today (`ShadowScreen.swift`, `ElectionScreen.swift`, `OnlineWorldScreens.swift`), so keep the struct and stop using it here. `CompanyCloseButton.body`: an `MBSecondaryButtonStyle(.regular)` button "Close company" with its label in `MB.loss`, full width, identifier `company-close`, at the bottom of the Manage tab. Tap opens `mbConfirm($pending)` with: for the refusal path, title "It cannot be closed", the refusal text, footer `MBHoldButton(title: "Hold to file for bankruptcy", doneTitle: "Filed", tone: .danger, duration: 2.0)`; for the normal path, the thing at the top is the hero picture (`TradeArt.hero`, 64 pt), title "Close <name> for good?", amount `MBMoney` of `terms.toOwner` ("you receive about"), effect line "<N> people lose their jobs; the assets are sold", risk line in `MB.loss` with the debts text when `fromAccount > 0`, footer `MBHoldButton(title: "Hold to close", doneTitle: "Closed", tone: .danger, duration: 2.0)`.
  7. Closing lands (`windUpCompany` returns true): the seal is shown inside the confirm sheet, not on the hero (the hero belongs to 7a-B and 7a-C). After `MBHoldButton` lands, the sheet stays open 0.9 s while `MBSeal(text: "Closed", sound: false)` lands over the sheet's picture with `sealLand` and `MBHaptics.play(.sealThud)` (DESIGN.md 8.4.6: closing is `holdLand` then `sealThud`); then the sheet closes. The summary's status is now closed, so the hero's `lightsOff` turns true and 7a-B step 5 animates it over 0.6 s. Then the toast "<name> is closed down, its things sold and its debts paid." with tone `n`, plus " The other owners did not want this." when pushed through alone. Bankruptcy filed: the same sequence with `MBSeal(text: "Bankrupt", tone: .alarm, sound: false)` and no toast (the engine's bankruptcy alarm is stage 5's). The `sound:` parameter is item 6 of "Needed from DESIGN.md"; until it exists, call `MBSeal(text:)` and accept the second `stamp`.
- Beats (closing a company, after the hold lands):

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Hold lands (button scales 0.96 to 1.0) | `holdLand` | `stamp` (hold button's) |
| 120 | `MBSeal("Closed")` lands over the sheet picture (`sealLand`) | `sealThud` | none |
| 1020 | Sheet leaves (`sheetOut`) | `close` | none |
| 1020 | Hero lights go off (0.6 s); status pill cross-fades to "Closed" | none | none |
| 1100 | Toast arrives | none | `toast` |

- Reduce Motion: seal fades in 0.15 s (haptics and sounds kept); lights-off is a 0.15 s cross-fade; stations' rings show their values at once; complaint fold is a 0.15 s cross-fade with the height jumping.
- Do not: use `DragGesture(minimumDistance: 0)` inside the scroll (the old hold fought scrolling); use `SettingsTable`, `LedgerRow`, `PageGroup` or `SettingsPage` on these surfaces; show a separate `PendingAction` dialog after the hold; play `warning` for a successful close; compute `equipmentRelevance` twice.
- Bugs to fix in passing:
  - `CompanyOperations.swift:51-93`: `licences`, `propertyPortfolio`, `equipmentRelevance` (twice), `equipmentNeeds`, `ownedEquipment` computed in `body` (moved into `ManageSummary.make`).
  - `CompanyOperations.swift:94`: Equipment uses the settings gear glyph (now its own picture).
  - `CompanyOperations.swift:100-121` and `CompanyPerformance.swift:28-35`: a bar chart that needs a sentence to be read (ring plus labelled slots).
  - `CompanyPerformance.swift:15`, `CompanySales.swift:89`, `CompanyOverview.swift:212`: `operationsFigures` called three times per page build (each tab reads its own summary once).
  - `CompanyOperationsSheets.swift:22`: `.setup` route draws a blank screen.
  - `CompanyOperationsSheets.swift:57-67`: one-case `OpsSheet` switch scaffolding (deleted).
  - `CompanyOperationsSheets.swift:71`: "STOCK" caps label repeating the title (deleted).
  - `CompanyOtherSections.swift:64`: tap haptic only, no outcome haptic; `:84-87` result only as a toast; the card vanishes with no transition (fold with its outcome).
  - `CompanyCloseButton.swift:32`: `DragGesture(minimumDistance: 0)` competes with scrolling and does not cancel when the finger leaves; `:43-50` no haptic ramp during the 3 s; closing ends in a toast only.
- Proof: `which=screens` `-showcase-trades trucking -ui-open company:trucking:operations` shows the station grid with rings and lights and the How busy card. UI test `testCloseCompany` (NEW, in `native/App/LedgerUITests`): open `company:gym:operations`, tap `company-close`, press and hold the hold button 2.5 s; the filmstrip at `-ui-slow 2` shows the ring filling, the "Closed" seal landing and, after the sheet leaves, the hero picture in grey with the "Closed" pill.
- Size: L

---

### 7a-F1. Sales tab and the price slider

- Goal: prices are set by dragging a lit slider over a live demand curve, customers and profit roll while dragging, the thumb clicks at cost and at market price, and the product list rolls to the new price.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanySales.swift`, `native/App/Ledger/Features/Companies/ItemPriceSheet.swift`, `native/App/Ledger/Features/Companies/ItemPriceControls.swift`
  - Delete: none
- Build:
  1. `CompanySales.swift`: `struct SalesSummary: ScreenSummary` with `make(_:companyID:)` reading `e.salesItems(companyID:)`, `co.lastWeekRevenue`, `CompanyHealth.revenueSeries` (via `e.companyHealth(co)`), `e.brandValue(companyID:)` with `BrandWords.label(score:)`, `e.operationsFigures(companyID:)`, the marketing spend sum of `co.value("mkt").object` (once), `DealerAddons.supports(co)`, and one `ItemRowSummary` per item (step 3).
  2. Sales layout: a `.full` `.fit` card "Sales last week": `MBRollingFigure(value: week, ..., role: .bigFigure, kind: .amount)`, `MBSparkline(points: last 12 revenue months)`, then a `caption` line "Brand <word> · best seller <name>" (or "No one could be served"). Then the products area (step 3, or the car sections, unchanged calls). Then one `.half` `MBObjectCard` "Marketing" (picture nil, icon `.bell`, detail "<amount> a week" or "No campaigns", opens `MarketingSheet` in `mbSheet(..., detent: .full)`), and one `.half` card "Warranty, loans and insurance" when `DealerAddons.supports(co)` (icon `.shield`; it sets `showAddons = true`). Keep `.navigationDestination(isPresented: $showAddons) { DealerAddonsPage(companyID:) }` and `.navigationDestination(isPresented: $showHire)`, attached to the outermost view of `CompanySales.body` (not to an inner stack); 7a-Z replaces the add-ons one with a route. `OverviewSettingsCard "Marketing and more"` with its single row is deleted.
  3. `ItemsList`: rows are `MBRow`s in one `.full` card: leading `MBArt` thumbnail (`ThumbSpec(.trade)` art for the item, 36 pt, radius `slot`), title item name, subtitle status · discount · units, trailing `MBRollingFigure(value: price, role: .rowFigure, kind: .amount, feedback: false)` with the profit note under it in `MB.gain` / `MB.loss`. When a row's price changes (after the sheet closes) its figure rolls and the note colour cross-fades on `MBMotion.flashOut`. `ItemRowSummary` (built in `SalesSummary.make`) holds everything a row shows: one `e.itemPage(companyID:itemID:)` per item per engine change, not per row per render. The "Add a product" row uses `MBIcon.plus` in a well (not the hire glyph). `FirstItemPicker` stays as it is. Keep `LazyVStack`.
  4. Remove `DispatchQueue.main.asyncAfter(deadline: .now() + 0.35)` in `showPrice`: with one sheet host (`mbSheet`) the new-item sheet's content step changes to the price step inside the same sheet (DESIGN.md 6.10: one sheet, steps cross-slide). Implement: replace `showMarketing`, `priceFor` and `addingService` with one `@State var sheet: SalesSheet?` where `enum SalesSheet: Identifiable, Equatable { case newItem(Bool), price(String), marketing }`, and one `mbSheet(item: $sheet)` whose content switches on the case. `NewItemSheet`'s `onAdded` sets `sheet = .price(id)` directly: the change from `.newItem` to `.price` is a step change inside the same sheet (12 pt cross-slide on `MBMotion.enter`). Delete the `asyncAfter` in `showPrice`.
  5. `ItemPriceSheet` content, top to bottom (owner sets the price):
     - The price figure: `MBRollingFigure(value: draftPrice ?? item.price, role: .bigFigure, kind: .amount, feedback: false)` with "each" or "per service" (`caption`). Tapping it opens the typed entry: an `MBField` (keep today's typed behaviour from `PriceStepperField`: commit on submit or blur).
     - `PriceDemandCurve` (NEW view in `ItemPriceControls.swift`): a `Canvas`, full width, 96 high. It draws the forecast units against price over `lo...hi` (step 6) as a monotone line (`MB.Stroke.spark` 1.6, `MB.brassLine`) with an area `MB.brassHi` @20% to clear, two vertical `MB.inkFaint` ticks at cost and market price (labelled "Cost", "Market" in `micro`), and a cursor: a 1.5 pt `MB.brassHi` @50% vertical line at the current price with a 9 pt `MB.brassSpark` ring on the curve. The part of the curve below cost is drawn in `MB.loss` @70%. Accessibility: hidden (the figures below say it).
     - `MBSlider(value: $draft, range: lo...hi, step: ItemPriceWords.step(market:cur:), marks: [(unitCost, "Cost"), (market, "Market")])`. `MBSlider` plays `step` per step and `detent` with the thumb pulse when crossing a mark (DESIGN.md 6.13): this is the "haptic tick when crossing cost and market price".
     - Two figures side by side: "Customers a week", a `Text` of the rounded units with `mbText(.cardFigure)`, `.monospacedDigit()` and `.contentTransition(.numericText(value: units))`, changed inside `withAnimation(MBMotion.roll)`; and "Profit a week" (`kind: .change`: `units × (price − unitCost)`, the same formula as today's `liveLine`).
     - Three `MBChip`s "Cheap", "Market", "Premium" (identifiers `item-price-cheap`, `-market`, `-premium` kept): set the draft to `market × 0.85`, `market`, `market × 1.15` (rounded to the cent as today) with `withAnimation(MBMotion.enter)` so the thumb and cursor glide.
     - Then today's "More" fold (promotion and group listing), the loss block and "Stop selling this", restyled: the promotion picker becomes `MBSegmented(.tabs)` over `PriceMoves.discountOptions(co.type)`; the weeks `Stepper` becomes `MBStepper(value: $weeks, range: 1...26)`; the group listing switch becomes `MBSwitch`; "Stop selling this" is an `MBQuietButtonStyle(role: .cancel)` that opens `mbConfirm` with `MBHoldButton(tone: .danger, title: "Hold to stop selling")`.
     - Footer: `mbSheetFooter { Button("Done") }` with `MBPrimaryButtonStyle(.large)` (identifier `item-price-done`, `.guideHint` kept).
     - Manager-set prices: three `MBRow`s (Price, Market price, Cost each) and `MBSecondaryButtonStyle(.small)` "Change" (identifier `item-price-take-back`).
  6. Forecast off the drag path (decision 7.3, DESIGN.md 14.1.4):
     - On sheet appear, in `.task(id: itemID)`: copy the engine (`let e = store.engine`), then in `Task.detached(priority: .userInitiated)` compute 24 samples: prices `lo + (hi − lo) × i / 23` for `i` in 0...23, each `e.itemForecast(companyID:itemID:price:discountPercent:)`; also `e.itemPage(companyID:itemID:)` once and `e.itemPriceRange(companyID:)`. Write the result on the main actor into `@State var curve: PriceCurve` (NEW `struct PriceCurve: Equatable { var prices: [Double]; var units: [Double]; var unitCost: Double; var market: Double; var lo: Double; var hi: Double }`). Until it arrives, the curve area is an `MBSkeletonCard`-style shimmer block 96 high and the slider is disabled.
     - While dragging: `units` for the draft price is the linear interpolation between the two neighbouring samples (no engine call). The two figures roll from these values.
     - Exact refinement: on each draft change, cancel the previous refinement task and start `Task { try await Task.sleep(for: .milliseconds(50)); let f = await Task.detached { e.itemForecast(...) }.value; exact = f }` so at most one exact forecast runs per 50 ms; when `exact` arrives for the current draft, the figures roll to it.
     - `body` never calls the engine. Delete the two calls at `ItemPriceSheet.swift:129-130`.
  7. Commit on Done (and on drag end, as today via `commitPrice`): `store.act { $0.setItemPrice(...) }`; refused: `MBHaptics.play(.refuse)` is played by the `warn` toast: just `store.show(why, tone: "warn")`; changed: `store.saved(...)` as today.
  8. `ItemPriceControls.swift`: delete `PriceBar` (its `GeometryReader` goes) and `PriceStepperField` once the sheet no longer uses them (only `ItemPriceSheet.swift` does); keep `ItemPriceWords`. Add `PriceDemandCurve` and `PriceCurve`.
  9. Keep `ProfitBand` (lines 77-101 of `ItemPriceSheet.swift`) unchanged: `UsedCarPageView.swift` uses it until 7a-J2 lands; 7a-Z deletes it.
- Beats (dragging the price):

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| each step | Thumb and cursor follow the finger; figures roll from the sampled curve (`MBMotion.roll`) | `step` (at most 20 a second) | none |
| crossing cost or market | Thumb pulses 1.0 to 1.2 to 1.0 | `detent` | none |
| +50 after the last move | Exact forecast replaces the sampled values; figures roll the small difference | none | none |
| Done | Sheet leaves; the row's price rolls; note colour cross-fades | `pressMain` (button) | `tapMain` (button) |

- Reduce Motion: figures cross-fade instead of rolling; the cursor and thumb still follow the finger (direct manipulation is not decoration); quick chips jump the thumb with a 0.15 s fade.
- Do not: call `itemPage` or `itemForecast` in `body`; run more than one exact forecast per 50 ms; use `GeometryReader`, `Stepper`, `Toggle`, `SegmentedPill` or `PopupRow`; draw customer silhouettes or flying coins; hard-code `listingTrades` in the view (move the set `["grocery", ...]` at `:116` into `SalesSummary.make` as a computed `canList: Bool`); time a sheet change with `asyncAfter`.
- Bugs to fix in passing:
  - `ItemPriceSheet.swift:129-130`: `itemPage` and `itemForecast` in `body` at drag frequency (up to 120 a second on the main thread).
  - `ItemPriceSheet.swift:65`: `engine.itemPage` per row per body (moved into the summary).
  - `ItemPriceSheet.swift:52`: the hiring glyph on "Add a product".
  - `ItemPriceSheet.swift:116`: `listingTrades` hard-coded in the view.
  - `ItemPriceSheet.swift:279` and `:290`: the "More" fold content pops in (now `fold` with `mbStagger`).
  - `ItemPriceControls.swift:82-131`: `PriceBar` is a `GeometryReader`, the handle jumps on quick picks, no detents.
  - `CompanySales.swift:67-69`: `DispatchQueue.main.asyncAfter(0.35)` before the price sheet.
  - `CompanySales.swift:94`: `value("mkt").object` reduced per render.
  - `CompanySales.swift:29-31`: a card "Marketing and more" holding one row.
- Proof: UI test `testItemPriceDrag` (NEW): `-showcase -ui-open company:cafe:salesMarket`, tap the first item row, drag the slider thumb from left to right over 2 s; filmstrip at `-ui-slow 2` shows the cursor moving along the curve and the "Customers a week" figure changing in at least 10 consecutive frames; the CI hitch test (stage 3 `PerfMetricsTests`) adds this drag and must report zero hitches. Screenshot of the sheet at rest shows curve, Cost and Market ticks, slider and both figures.
- Size: L

---

### 7a-F2. Sales sheets: new product, marketing, supplier

- Goal: adding a product, buying marketing and choosing a supplier are sheets in the house style with figures that roll, and signing a supplier is held like any deal.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/NewItemSheet.swift`, `native/App/Ledger/Features/Companies/MarketingSheet.swift`, `native/App/Ledger/Features/Companies/ItemSupplier.swift`
  - Delete: none
- Build:
  1. `NewItemSheet`: content only (the sheet frame is the caller's `mbSheet`). Title comes from the sheet (`mbSheet(title: isService ? "Add a service" : "Add a product")`); delete the inline `.popupText(.title)` heading. Options are `MBRow`s with a leading `MBArt` thumbnail (`ThumbSpec(.trade)` art of the item when it has one, else `MBIcon.plus` well), title, subtitle the advisor figures ("+£X a week · N buyers") or, when the advisor is missing, "Hire a market advisor to see this" with `MBIcon.lock`; remove the identical "Ready at once" sub-line. Own name: `MBField(text:)` plus `MBSecondaryButtonStyle(.small)` "Add". Tapping an option opens `mbConfirm` ("It goes on sale at once.") with `MBPrimaryButtonStyle(.regular)` "Add". Success: `MBHaptics.play(.outcomeGood)`; no toast (the sheet steps on to the price step, 7a-F1 step 4). Replace `AnyView` in the `ForEach` with a `@ViewBuilder` function.
  2. `MarketingSheet`: header `MBRollingFigure(value: total, role: .bigFigure, kind: .cost)` "a week" and `caption` "N channels running". Each channel is a `.full` card: name `name`, `MBRoundButton(icon: .info, label: "About <channel>")` opening an `.fit` `mbSheet` with the help text, `MBSwitch(isOn:)`; when on, an `MBStepper(value:range:)` for the budget (fades in with `cardIn` on the stepper row) and the effect caption in `MB.gain` / `MB.loss`; a reach ring `MBRingGauge(value: reach, label: "Reach", size: 44)` where `reach = estimate.customersLift / max(1, bestLiftAcrossChannels)` computed in the summary. The total is computed once per change in a `MarketingSummary.make` (not per row: O(n) not O(n²)). Switch on/off: `MBSwitch` plays `select`; steps play `step`; the confirm on big jumps stays (`mbConfirm`). Results: a refused change toasts with tone `warn`.
  3. `ItemSupplier.swift` `SupplierPopup`: keep the three steps (list, confirm, end) as one sheet whose content cross-slides 12 pt on `MBMotion.enter` (DESIGN.md 6.10); the sheet height animates with the content (no jump).
     - List: `MBField` search with `MBIcon.magnifier`; `MBSegmented(.range)` "Cheapest" / "Most reliable" and the goods-quality `MBSegmented`; "Your supplier now" `MBRow` with an `MBChip(title: "In use", isSelected: true)`; supplier `MBRow`s (leading `MBCrestWell` 36 with the supplier tile art, title, caption "price · quality · delivery", trailing a 36 x 5 trust capsule drawn as `MBRingGauge(size: 28)` labelled "Trust"). Tapping a row expands it in place (`fold` in reverse: height grows on `MBMotion.enter`) to show `SupplierCompanyCard` and one `MBSecondaryButtonStyle(.regular)` "Use this supplier" (one button for the expanded row only, not one primary per row).
     - Confirm: the two crests side by side (`MBCrestWell` 44: yours left, the supplier right) with a 1.8 pt brass line between them (`MB.Stroke.thread`, drawn on with `drawOn` 0.25 s), the price line, the charge-mode `MBSegmented` for own companies, and the footer `MBHoldButton(title: "Hold to sign", doneTitle: "Signed", tone: .gold)`. On land: the hold's `holdLand` and `stamp`; then the sheet closes; toast with tone `good` from `store.outcome` as today.
     - End: `mbConfirm` with `MBHoldButton(tone: .danger, title: "Hold to end the contract")` and the fee as `MBMoney`.
     - Loading: while `market.sync` runs (`.task` at `:294`), the online group shows two `MBSkeletonCard(kind: .strip)` rows.
     - Performance: build the sheet's rows in `SupplierSheetSummary.make` from `itemPage`, the market listings (filtered once), `SupplyLandedBasis.rows` and the sort, keyed by the search text and the ranking: recompute in a `.task(id: query + rank)` after a 150 ms pause in typing, off the main thread with an engine copy. Replace `@ObservedObject SupplyMarketStore.shared` with reading the listings once per `.task(id:)` (if `SupplyMarketStore` is `@Observable` after stage 3, read only `listings`).
- Beats (signing a supplier):

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Confirm step slides in; thread draws between the crests (250 ms) | none | none |
| hold | Hold ring fills | `holdClimb` | `holdRise` |
| land | Button lands "Signed" | `holdLand` | `stamp` |
| +400 | Sheet leaves; toast | `close` | `toast` |

- Reduce Motion: step changes and row expansion are 0.15 s cross-fades; the thread appears with a fade; figures cross-fade.
- Do not: show more than one primary-looking button in the supplier list; rebuild the supplier list on every keystroke synchronously; keep `@ObservedObject` on a shared store inside the sheet; use `Toggle`, `Menu` or `AnyView`.
- Bugs to fix in passing:
  - `NewItemSheet.swift:29`: own `.popupText(.title)` heading instead of the sheet title.
  - `NewItemSheet.swift:30`: `AnyView` per row.
  - `NewItemSheet.swift:44`: identical "Ready at once" filler on every option.
  - `MarketingSheet.swift:65`: `row()` recomputes the total across all channels for every row (O(n²)).
  - `MarketingSheet.swift:98`: no haptic on the switch path; the stepper row appears with no animation; the total does not roll.
  - `ItemSupplier.swift:148`, `:178`: listings filtered twice per body; `:179` `SupplyLandedBasis.rows` per keystroke; `:82` `@ObservedObject SupplyMarketStore.shared`; `:372` a full-width primary button per row; `:99-105`, `:344`, `:363` step and row swaps snap and the sheet height jumps; `:294` no loading state while online listings load.
- Proof: `which=screens` of the new-product sheet, marketing sheet and supplier list (`-ui-open company:cafe:salesMarket`, then UI taps by identifier). Filmstrip of the supplier confirm step showing the thread drawing and the hold ring filling.
- Size: M

---

### 7a-G1. Stats: finances and company settings

- Goal: the money of a company opens on a headline, costs read as proportional bars, and "close for a while" is a card of controls in the house style.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyMoney.swift`, `native/App/Ledger/Features/Companies/CompanyStatsFigures.swift`, `native/App/Ledger/Features/Companies/CompanySettings.swift`, `native/App/Ledger/Features/Companies/CompanyLabourCard.swift`
  - Delete: none
- Build:
  1. `CompanyMoney.swift`: `struct FinancesSummary: ScreenSummary` built once from `financeOverview`, `companyHealth` (once), `companyOverviewStats` (once, shared by both figure blocks), the loans of this company (one `filter` pass, reused for "Owed" and payment stress), `CompanySupplierRecords` inputs. Layout as an `MBCardGrid`:
     - Headline `.full` `.fit` card: "This month" result `MBHeroFigure(label: "Profit this month", amount:, currency:, unit: nil, delta: change vs last month, deltaCaption: "on last month")`, then revenue and margin as two `caption` figures. When nothing is wrong, a `MB.gain` dot line "Paying on time" (the reassurance that was missing).
     - Payment stress (only when present): `.full` card with a `MB.caution` or `MB.loss` 2 pt accent line, each warning an `MBRow`.
     - Costs `.full` card: `MBSegmented(.range)` "This month" / "This year" (one `@State period` for the whole Stats tab, passed to every block); total `MBMoney` `bigFigure` `.cost`; the five largest cost lines as `MBRow`s with a proportional bar under each title (an `mbWell` capsule 6 high, its fill `MB.brass` @70% with width = share of the total, settling with `gaugeSettle`, `mbStagger(index)`); "All N costs" `MBQuietButtonStyle` expands the rest with `fold`. The donut chart is removed (it duplicated the list below it).
     - "Owed" `.half` card (loans total, payables) and "Records" `.half` card (supplier records summary) that push their pages.
     - "Company settings" `.full` `.strip` card that sets `part = .settings`. Keep the existing `navigationDestination(isPresented:)` of `CompanyMoney.body` (line 25) on the outermost view, as it is; `MoneyPageDestination` wraps its page in `mbScreen(title: part.title, subtitle: co.name)` instead of `SettingsPage`. 7a-Z replaces it with a route. (A `store.push(.companyPart(id, .finances, "Settings"))` would push a second company page under the settings page, so it is not used.)
     - `CompanyLabourCard` `.full` card (step 3).
     - The "Book" leaf (finance trades) stays a `CompanyMorePages` call from the shell (7a-G2 restyles it).
  2. `CompanyStatsFigures.swift`: becomes the costs block and the legal block above, reading the shared summary and the shared period; the empty case "No costs booked in this period yet" is a line inside the costs card (`caption`, `MB.inkSoft`), not a full `EmptyState` in mid-stack. `ArrowAmount(live: true)` becomes `MBRollingFigure(role: .rowFigure, kind: .change, feedback: false)`.
  3. `CompanyLabourCard.swift`: one `.full` card "Rules in <country>" with the country flag (the emoji flag text of the country, `body`) at the right of the title; label/value lines as `MBRow`s without chevrons; the `InfoLine` becomes `MBRoundButton(icon: .info, label: "About the rules")` opening an `.fit` `mbSheet` with the text.
  4. `CompanySettings.swift` (page pushed from Stats): `mbScreen(title: "Company settings", subtitle: co.name)`; "Close for a while" card: `MBSegmented(.tabs)` over the week choices, two `MBSwitch` rows ("Give up the rent", "Pause subscriptions"), and `MBSecondaryButtonStyle(.regular)` "Close for N weeks" opening `mbConfirm` with `MBHoldButton(tone: .danger, title: "Hold to close for N weeks")`. On success: the summary's status turns closed, so the hero's lights go off when the player returns; here: haptic `holdLand` (button), toast tone `n` "<name> is closed for N weeks.". Reopen (closed companies): `MBPrimaryButtonStyle(.regular)` "Open again"; success: `MBHaptics.play(.outcomeGood)`, toast tone `good`; the hero's lights come back on (0.6 s). Branch exit rows become `MBRow`s with `MBQuietButtonStyle` actions behind `mbConfirm` (`MBHoldButton(tone: .danger)`). Documents and permits: `MBRow`s. Deleted company: `MBEmptyState(drawing: .nothingFound, title: "This company no longer exists", action: ("Back", { dismiss() }))` in place of the plain `Text` at `CompanyMoney.swift:41`.
- Beats: costs bars settle 35 ms apart (`mbStagger`), each on `MBMotion.gauge`; no haptic, no sound.
- Reduce Motion: bars show at once with a 0.15 s fade; `fold` is a cross-fade.
- Do not: build `CompanyStatsFigures` twice; keep two `@State period`s; use `Toggle`, `SegmentedChoice`, `SharpTable`, `CardSection`, `LedgerSection`, `StatStrip` or `FlatRow` on these surfaces; call `closing(cur)` twice.
- Bugs to fix in passing:
  - `CompanyMoney.swift:74`: unmemoised `companyHealth` in `owedCard`.
  - `CompanyMoney.swift:92`, `:113`: two separate `engine.state.loans.filter` scans.
  - `CompanyMoney.swift:25`: `navigationDestination(isPresented:)` inside pager content.
  - `CompanyMoney.swift:41`: plain `Text` fallback for a deleted company.
  - `CompanyStatsFigures.swift:94-116`: donut legend duplicates the list; each block has its own period so the legal block ignores the switch; `:81` a full `EmptyState` in the middle of a stack; the period switch redraws with no animation.
  - `CompanySettings.swift:21-22`: `closing(cur)` called twice under complementary conditions.
- Proof: `which=screens` `-ui-open company:cafe:finances` (headline, costs bars, owed, settings card) and the settings page (UI tap). Filmstrip of switching "This month" to "This year" shows the bars resettling.
- Size: M

---

### 7a-G2. Stats: customers, the finance book and the leaf pages

- Goal: customers read as a rating that fills and accounts that are people, and every leaf page (Book, Plant, Fish, Club, Projects) opens in the same shell with its own mark.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyCustomers.swift`, `native/App/Ledger/Features/Companies/CompanyFinanceBook.swift`, `native/App/Ledger/Features/Companies/CompanySectionScreen.swift`
  - Delete: none
- Build:
  1. `CompanyCustomers.swift`: `CustomersSummary.make` reads `reviewSummary`, and per account `keyAccountInfo` and `keyAccountProfile` once per engine change (not per account per render). Layout:
     - Rating `.full` card: the rating as `bigFigure` with five `MBIconView(.star, size: MB.Icon.m)` stars that fill one by one on first appearance (each star's fill is a `trim`-free opacity change from `MB.hair` to `MB.brassHi`, 35 ms apart via `mbStagger`), half stars as a mask; under it the happy / neutral / unhappy split as one 8 pt capsule with three segments (`MB.gain`, `MB.inkFaint`, `MB.loss`) whose widths settle with `gaugeSettle`; the star histogram as five `MBRow`-height lines with proportional bars (same bar recipe as 7a-G1). No reviews: the stars outline only and "Reviews arrive once customers come".
     - "Who buys" `.half` card: `MBRingGauge(size: 44)` "Business" share.
     - Key accounts: one `.full` card per account: leading `MBPortrait(face: nil, mood: relationship, size: .m)` (mood = relationship 0...1 when the profile has it; else nil), name, "Runs a …" `caption`, discount as `MBSegmented(.range)` over the discount choices (plays `select`; today the tiny buttons had no haptic), "Dinner" `MBSecondaryButtonStyle(.small)` and "End contract" `MBQuietButtonStyle(role: .cancel)` behind `mbConfirm` with `MBHoldButton(tone: .danger, title: "Hold to end")`. Dinner success: the mood ring rises on `MBMotion.gauge` (the relationship warming), haptic `outcomeGood`, toast tone `good`. Remove the hard-coded 11 pt font at `:141`.
     - `CompanyContracts` stays a call (stage 7b restyles it).
  2. `CompanyFinanceBook.swift`: `mbScreen`-less content (it sits in `CompanySectionScreen`). Regulator banner: `.full` card with `MB.caution` accent line, `MBIconView(.gavel, ...)` and `body` text (no SF Symbol, no hard-coded 14/15 pt font). Figures in `.half` tiles (`MBMoney`). Products: `MBRow`s with `MBSwitch` ("Offered"); salespeople rows with `MBSecondaryButtonStyle(.small)` "Verify". The bank meter becomes `MBRingGauge(size: 64)` "Capital ratio" with `requiredRatio` as the 100% point and tone `.caution` under it. Copy: "under Finances" becomes "under Stats", "under Operations" becomes "under Manage" (`:33`, `:115`, `:130`).
  3. `CompanySectionScreen.swift`:
     - `CompanySectionScreen`: `mbScreen(title: <section title>, subtitle: co.name)` over `MBScroll`; titles: `.book` "Book of business", `.energy` "The plant" (oil: "The fields"), `.salmon` "The farm", `.club` "The club", `.chain` keeps its view (stage 7b). Replace the `default: EmptyView()` at `:41` with `MBEmptyState(drawing: .nothingFound, title: "Nothing here", action: ("Back", { dismiss() }))`; this is what a `.market` route now shows. Use `MB.Space.page` padding (not `Theme.Space.margin`).
     - `CompanyMorePages`: each leaf is an `MBRow` with its own leading mark, not `Glyph.opsBox` for all: Book `MBIcon.bank` in a well; Plant a 36 pt `MBArt` thumbnail of `TradeArt.hero(...)` for the company; Fish a 36 pt `MBArt` thumbnail of `.cell(sheet: "items", cell: "fishing_gear")`; Club `MBIcon.flag` in a well; Chain `MBIcon.group` in a well. (On the Manage tab these appear as object cards, 7a-E step 2; this view remains for the Stats "More for this business" call.)
     - `CompanyProjectsPage`: one `.full` card per job: title `name`, "stage · due date" `caption`, an `MBRingGauge(value: progress, label: "Done", size: 44)` at the right; `ProjectsSummary.make` reads `projectBoard(companyID:)` and the company's own timelines (filter `projectTimelines()` once in `make`, not in `body`). When a job's progress crosses 1.0 between two summaries, its ring settles to full and `MBHaptics.play(.stamp)` plays once. Empty: one `.full` `.strip` card with the line "Nothing running at the moment." (`body`, `MB.inkSoft`). `CompanyProjects` stays a call (stage 7b owns tenders).
- Beats: stars 35 ms apart (`mbStagger`), each `MBMotion.enter` opacity; split bar and histogram bars on `MBMotion.gauge`. No haptic or sound on appearance.
- Reduce Motion: stars and bars show at once with a 0.15 s fade.
- Do not: call `keyAccountInfo`, `keyAccountProfile`, `reviewSummary` or `projectTimelines()` in `body`; use `GeometryReader` for the bars (use a `Layout`-free `HStack` of `frame(width:)` computed from `onGeometryChange` once); use SF Symbols directly or raw fonts; draw a crowd of faces or clinking glasses.
- Bugs to fix in passing:
  - `CompanyCustomers.swift:141`: hard-coded 11 pt line; `:154`: discount buttons with no haptic; `:143`: per-account engine calls in body; the bars and stars never animate.
  - `CompanyFinanceBook.swift:32-35`: SF Symbol and hard-coded 14/15 pt font in the regulator banner; `:33`, `:115`, `:130`: copy names tabs that no longer exist ("under Finances", "under Operations").
  - `CompanySectionScreen.swift:41`: `default: EmptyView()`, so a route to `.market` is blank; `:69`: `Glyph.opsBox` for every leaf so Plant, Fish, Club and Book look the same; `Theme.Space.margin` padding while tabs use `page`.
  - `CompanySectionScreen.swift:82`: `engine.projectTimelines()` covers the whole game and is filtered per company in body.
- Proof: `which=screens` `-ui-open company:cafe:customers` (rating card, split bar, accounts) and `-showcase-trades construction -ui-open company:construction:projects`. Filmstrip of the customers card's first appearance shows the stars filling one after another.
- Size: M

---

### 7a-H. Equipment

- Goal: the equipment screen is a workshop of object cards that settle to their wear, servicing sweeps the ring back up with a stamp, and selling lands a Sold seal before the page leaves.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyEquipment.swift`, `native/App/Ledger/Features/Companies/EquipmentKit.swift`, `native/App/Ledger/Features/Companies/EquipmentDetailScreen.swift`
  - Delete: none
- Build:
  1. `CompanyEquipment.swift`: `EquipmentSummary.make` reads `equipmentRelevance` (once), `equipmentNeeds`, `ownedEquipment`, `shortNeeds`, the flattened units and vehicles, running costs. Layout in `mbScreen(title: "Equipment", subtitle: co.name)`:
     - Header `.full` `.strip` card: "N machines · M vehicles" `name` and an `MBStatusPill` ("All in order" `.ok` or "N need attention" `.tight`).
     - "Missing but needed" `.full` card with `MBRow`s (leading `MBArt` thumbnail via `TradeArt.equipment`, trailing price text, "Opens TechPro" `caption`), each opening TechPro as today.
     - Machines, vehicles, software: each a section of `.half` `MBObjectCard`s (grid: `LazyVGrid` with two flexible columns, spacing `MB.Space.gutter`, because a fleet can exceed `MBCardGrid`'s 14 items; cards use `mbCard(lift: .flat)` when more than 8). Card: picture `TradeArt.equipment(equipmentID, tradeID:)`, name (unit name or vehicle name), detail ("2019 · bought used", "86,000 km · driver Sam"), gauge "Condition" = `seenCondition`, tone `.caution` for 0.25...0.48, `.loss` under 0.25, default above; status: in repair `"In repair"` `.bad` (`daysInRepair > 0`), worn `"Needs service"` `.tight`, else `"Good"` `.ok`; phase `.needsService` when worn. Tap pushes the detail (`store.push`-free: keep `navigationDestination(item:)` attached to the outermost view of the screen, as today at `:37`).
     - Software plans: `MBRow`s with monthly cost and `MBStatusPill`.
     - Running costs: one `MBRow` at the bottom.
     - No equipment: `MBEmptyState(drawing: .nothingYet, title: "No equipment yet", action: ("Open TechPro", ...))`.
  2. `EquipmentKit.swift`: delete `EquipmentWearBar` and `EquipmentListRow` once neither file uses them (only these two files do). Keep the `GameStore` extension at line 6 and `\.equipmentTrade`.
  3. `EquipmentDetailScreen.swift`: `EquipmentDetailSummary.make` reads `ownedEquipment`, `equipmentNeeds`, `tradeInfo`, `carRepairGarages` once per engine change (today they run in `body`, `:89-92`, `:223`). Layout:
     - Hero `.full` card 238 high: `MBPictureBand` with the equipment picture (band 0.42 × width), `MBStatusPill` top-right; name `screenTitle`; value now as `MBHeroFigure(label: "Value now", ...)`; at the right `MBRingGauge(value: seenCondition, label: "Condition", size: 64)`.
     - Details `.full` card of `MBRow`s (year, warranty, wear word, kilometres, lease).
     - Actions: one `MBPrimaryButtonStyle(.large)` for the main action (Service when worn or in warranty service is due, else Replace in TechPro), the others `MBSecondaryButtonStyle(.regular)` in a two-column grid, sell actions `MBQuietButtonStyle(role: .cancel)` at the bottom. The vehicle "Repair" `Menu` becomes a `.fit` `mbSheet` of garage `MBRow`s (name, price, days) opened by an `MBSecondaryButtonStyle` "Repair".
  4. Service: `store.act { $0.serviceEquipment(companyID:equipmentID:) }`. `.ok`: set the hero ring's phase to servicing: the ring sweeps from its value to 1.0 on `MBMotion.gauge`, at the end `MBHaptics.play(.stamp)` and `MBSound.play(.stamp)`, the status pill cross-fades to "Serviced" `.ok`; no toast; VoiceOver announcement "Serviced". Not `.ok`: the existing "Not enough cash" path as `mbConfirm` with `MBPrimaryButtonStyle` "Get a loan".
  5. Sell (unit, all, vehicle) and return lease: `mbConfirm` with the picture (64 pt), the price "roughly 78% of its book value" text and `MBHoldButton(tone: .danger, title: "Hold to sell")` (or "Hold to return"). On land: if the result is a sale (`v > 0`): an `MBSeal(text: "Sold")` lands over the hero band centre (`sealLand`, haptic `sealThud`; the hold's `stamp` sound already played), toast tone `good` "Sold for <amount>."; after 900 ms the screen pops with the system back (`dismiss()`), so the player sees the seal before leaving. If the vehicle was leased and is returned (the act reports a return): no seal, toast tone `n` "Returned to the lessor.", pop after 300 ms. If the sale failed (`v == 0` and not a lease): `store.show("Not sold.", tone: "warn")`, no pop.
  6. End lease, cancel plan, move to inventory: `mbConfirm` with `MBHoldButton(tone: .danger)`; results as today with the haptic rules of this document (success `outcomeGood` or nothing extra; failure `warn` toast).
- Beats (service): as 7a-B servicing table, on the detail hero ring. Selling:

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Hold lands, confirm sheet leaves | `holdLand` | `stamp` |
| 250 | `MBSeal("Sold")` lands on the hero (`sealLand`) | `sealThud` | none |
| 300 | Toast | none | `toast` |
| 1150 | Screen pops | `close` | none |

- Reduce Motion: ring sweep and seal become 0.15 s fades; haptics and sounds kept; the pop is the reduced push of stage 2.
- Do not: `dismiss()` immediately after a sell (the toast showed over a vanishing screen); report a failed sale as returned; use `destructive: false` with `tone: .danger`; hand-roll a capsule `Menu` label; keep a `GeometryReader` in a row; decode `ShopPhoto` at 240 pt on the main thread (use `MBArt`).
- Bugs to fix in passing:
  - `EquipmentDetailScreen.swift:314`: "Vehicle returned." with tone good whenever `v == 0`, including a failed sale (step 5).
  - `EquipmentDetailScreen.swift:293` (and the other `askSell…`): `destructive: false` with `tone: .danger`.
  - `EquipmentDetailScreen.swift:296`, `:305`, `:315`: toast then immediate `dismiss()`.
  - `EquipmentDetailScreen.swift:286`: service success has no haptic.
  - `EquipmentDetailScreen.swift:89-92`, `:223`: `ownedEquipment`, `equipmentNeeds`, `tradeInfo`, `carRepairGarages` in body.
  - `EquipmentDetailScreen.swift:227`: hand-rolled capsule `Menu` label for Repair.
  - `CompanyEquipment.swift:64-69`: `header` recomputes `shortNeeds` and flat-maps all units every body.
  - `EquipmentKit.swift:30`: the middle wear band is grey and reads as disabled; `GeometryReader` in every row; `SlotImage` decode per row.
- Proof: `which=screens` with `-showcase-trades trucking -ui-open company:trucking:operations` then UI tap `manage-equipment` (object card grid with rings and pills), then the first vehicle (detail hero at rest with its ring). The servicing motion is proven by the gallery entry `gallery-company-object-servicing` (7a-B) and by the owner's TestFlight checklist item "Service a worn machine: the ring sweeps up and lands with a stamp".
- Size: M

---

### 7a-I1. Properties

- Goal: a rental company's properties are cards with their building, a let ring and a condition ring, and buying, letting, renovating and selling each answer with their own motion.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyProperties.swift`
  - Delete: none
- Build:
  1. `PropertiesSummary.make` reads `propertyPortfolio` (once), the listings, and, for the open property only, `tenantOffers` (computed when the detail sheet opens, into the sheet's own `@State`, off the main thread).
  2. Portfolio `.full` card: `MBHeroFigure(label: "Portfolio value", ...)`; three `.half`-width figures in a row: "Rent a week" (`MBMoney`), "Gross yield" (percent), "Let" (`MBRingGauge(size: 44)` = `portfolio.occupancy`). The crammed caption line at `:33` becomes two `caption` lines: "N properties · M units" and "Mortgages <amount>".
  3. Owned properties: `.half` `MBObjectCard`s: picture `TradeArt.property(kind: co.type, propertyID: p.id)`, name, detail "N units · rent <amount> each", gauge "Let" = `p.leasedUnits / p.units`, status: condition word with `.ok` above 0.6, `.tight` 0.35...0.6, `.bad` below. Tap opens the property sheet.
  4. Property sheet (`mbSheet(item:, detent: .half)`; delete `ForEach([p])` and the nested `VStack`s): top a picture band 120 high; two rings side by side, "Let" and "Condition" (`MBRingGauge(size: 64)`); figures (value, mortgage, rent a week); actions as buttons, not inline text: "Renovate" `MBSecondaryButtonStyle(.regular)` showing its cost on the button ("Renovate · £X": the cost known before the confirm), "Tenants" `MBSecondaryButtonStyle(.regular)` which expands the tenant list in place with `fold` and `mbStagger` (`MBRow`s: tenant, m², rent, weeks left as `MBTermCapsules(total:done:)` when the lease has a length), "Sell" `MBQuietButtonStyle(role: .cancel)`.
  5. Renovate: `mbConfirm` with `MBPrimaryButtonStyle(.regular)` (or `MBHoldButton(tone: .gold)` above 10 × `ConfirmThreshold`); success: the condition ring sweeps up to its new value (`MBMotion.gauge`) with `stamp` haptic and sound at the end; no toast.
  6. Lease to a tenant offer: success: the let ring settles to its new value; haptic `sealThud`, sound `stamp`, `MBSeal(text: "Signed")` lands on the sheet's picture band.
  7. Sell (to market or to the tenant): `mbConfirm` with `MBHoldButton(tone: .danger, title: "Hold to sell")`; success: `MBSeal(text: "Sold")` lands on the picture band (`sealThud`), the sale amount rolls into the company's cash where shown; the `MoneyBurst` at `:212` is deleted (DESIGN.md 6.4 `MBDeltaLabel` replaces it); after 900 ms the sheet closes and the property card leaves the grid with `cardOut`. The tenant sale (`sellBuilding`, `:231-232`) gets the same seal (today it had a haptic but no moment).
  8. For sale (listings): `MBObjectCard`s with picture `TradeArt.property`, detail "Rent <a> a week each · yield <y>", status the condition word, and the price as the detail's second line; tap opens `mbConfirm` (not a chevron promising a sheet) with the mortgage LTV `MBSegmented(.tabs)` and `MBPrimaryButtonStyle` / `MBHoldButton(tone: .gold)` "Buy". Bought: the new property card enters with `cardIn`, haptic `sealThud`, sound `stamp`, seal "Signed" not shown (the card arrival is the moment).
- Beats (selling a property):

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Hold lands | `holdLand` | `stamp` |
| 250 | `MBSeal("Sold")` lands on the picture band | `sealThud` | none |
| 1150 | Sheet leaves | `close` | none |
| 1150 | Property card `cardOut`; neighbours close the gap (`MBMotion.enter`) | none | none |
| 1200 | Toast "Sold for <amount>." | none | `toast` |

- Reduce Motion: rings, seal and card exit become 0.15 s fades; haptics and sounds kept.
- Do not: use `SettingsTable`, `SettingsTableRow`, `Card`, `PeopleSheet`, raw `.font(.caption2)` or `popupText` buttons; keep `MoneyBurst`; show a chevron on a row that opens a confirm.
- Bugs to fix in passing:
  - `CompanyProperties.swift:33`: count, yield, units and a disclaimer crammed into one dot-joined caption.
  - `CompanyProperties.swift:51`, `:186-190`: raw `.font(.caption2)` with `Theme.ivoryFaint`.
  - `CompanyProperties.swift:62`, `:191`: settings-table chrome for property lists.
  - `CompanyProperties.swift:106`: `ForEach([p])` and nested `VStack`s.
  - `CompanyProperties.swift:124-132`: actions as inline text buttons; renovate shows no cost before the confirm.
  - `CompanyProperties.swift:194`: `opens: .sheet` on rows that open a confirm.
  - `CompanyProperties.swift:212`: `MoneyBurst` (removed); `:231-232`: `sellBuilding` success with no moment.
  - `CompanyProperties.swift:127`, `:133`: tenants list pops in.
- Proof: `which=screens` `-showcase-trades resrent -ui-open company:resrent:properties` (portfolio card, property cards with rings, listings) and the property sheet. Filmstrip of a sale at `-ui-slow 2` shows the seal landing and the card leaving.
- Size: M

---

### 7a-I2. Plant, fields, fish farm and software

- Goal: a power plant, oil fields, fish pens and a software product are shown as objects with rings, and ordering, drilling and building have weight.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyEnergy.swift` (`CompanyEnergy` and `CompanySalmon` only; `FlatRow` at lines 7-28 stays byte-for-byte: 26 files use it), `native/App/Ledger/Features/Companies/CompanySoftware.swift`
  - Delete: none
- Build:
  1. Power (`CompanyEnergy`, power branch): `.full` card "The plant": `MBRingGauge(size: 96)` "Output" (the trade gauge fraction) with "N MW installed" `caption`; figures "Producing" MW, "Being built" MW, "Output last week" MWh as `cardFigure` texts; average price and market index as `MBRow`s (index tinted `MB.caution` below 0.85, `MB.gain` above 1.15, as today). When `building > 0`: an `MBRingGauge(style: .segments(n), size: 64)` "Being built" where n = `weeksToReady` at the time of the first order seen (store nothing new: use segments = 8 and fill = `1 − weeksToReady / 8` clamped, caption "ready in N weeks"). "Build more": `MBStepper(value: $blocks, range: 1...20)` where the order is `blocks × 5` MW (5 to 100 MW; the old stepper moved in steps of 5), the cost as `MBMoney` `bigFigure` `.cost` that rolls with the stepper, and `MBHoldButton(tone: .gold, title: "Hold to order N MW")` when the cost is above 10 × `ConfirmThreshold`, else `MBPrimaryButtonStyle(.regular)` "Order N MW" behind `mbConfirm`. Ordered: haptic `sealThud`, sound `stamp`, toast tone `good`; the "Being built" ring appears with `cardIn`. No plant (`powerPlant == nil`): `MBEmptyState(drawing: .nothingYet, title: "No generation yet", action: ("Order capacity", <scroll to Build more>))` instead of zeros.
  2. Oil branch: fields as `.half` `MBObjectCard`s: picture nil with icon `.factory`, name, detail "N M bbl left · <state>", gauge label "Output", fraction = `weeklyBarrels / (the largest weeklyBarrels among the company's fields)` computed in the summary (the engine does not store a field's starting size, so a "left" ring cannot be drawn); status "Producing" `.ok`, "Developing" `.live` with "in N weeks", "Depleted" `.closed`. Stakes: three `MBChip`s "2 M bbl", "5 M bbl", "10 M bbl" with prices, then `MBPrimaryButtonStyle` "Buy stake" behind `mbConfirm` (`MBHoldButton(tone: .gold)` above 10 × `ConfirmThreshold`). Drill: one `.full` card with `MBIconView(.factory)` (not the hiring glyph), the cost, and `MBHoldButton(tone: .gold, title: "Hold to drill", duration: 1.6)`. Result: discovery: haptic `rewardRise`, sound `reward`, the new field card enters with `cardIn` and a 1.5 pt `MB.brassHi` edge flash (`edgeFlash`), toast tone `good` "Oil found. The field is in your list."; dry well: haptic `outcomeBad`, sound `outcomeBad`, toast tone `n` "A dry well."
  3. `CompanySalmon`: figures (fish, biomass, price per kg) as a `.full` card; each cohort a `.half` `MBObjectCard`: picture `.cell(sheet: "items", cell: "fishing_gear")`, name "Pen <n>", detail "<fish> fish · <kg> kg each", gauge "Ready" = `readyShare`, status "Ready" `.ok` at 1.0 else "Growing" `.live`. The two system `Toggle`s become `MBSwitch` rows; on change: `store.act { $0.setSalmonAutomation(...) }`, read the result: refused shows a `warn` toast; applied plays nothing more than the switch's `select`. The fixed line "About 18 months to harvest." moves into the empty-pens state only. Empty pens: `MBEmptyState(drawing: .nothingYet, title: "No fish in the pens", action: nil)` with the caption.
  4. `CompanySoftware.swift`: before a product: kind and payment model as two `MBSegmented(.tabs)` (or a `.fit` `mbSheet` of `MBRow`s when there are more than 5 kinds), list price line, `MBPrimaryButtonStyle(.regular)` "Start building" behind `mbConfirm`; success: haptic `outcomeGood`, toast tone `good`. With a product: `.full` card: `MBRingGauge(style: .segments(10), size: 96)` "Build progress" (`progress`), phase text ("Being built", "Test version", "On sale"); figures (customers, sales last week, team cost) as `cardFigure`; coders: `MBStepper(value: coders, range: 0...20)` replacing "− coder" / "+ coder" text buttons, and `MBSecondaryButtonStyle(.small)` "Code yourself"; pricing model `MBSegmented(.tabs)` (no `Menu`); internal share `MBSegmented(.range)`. When the phase changes to `.live` between two summaries: haptic `rewardRise`, sound `reward` (a launch is a reward, DESIGN.md 8.2) and a toast tone `info` "<name> is on sale.", played once per product (store the last seen phase in `@AppStorage("software.phase.<companyID>")` and play only when it moves to `live`).
- Beats: drilling: hold `holdClimb` / `holdRise` for 1.6 s; land `holdLand` / `stamp`; result at once (`rewardRise` + `reward` or `outcomeBad` + `outcomeBad`) and toast. Ordering MW: `sealThud` / `stamp`, toast.
- Reduce Motion: rings show at once with a 0.15 s fade; card entrances fade.
- Do not: use `Toggle`, `Picker`, `Menu`, `StepperPill`, `TinyButtonStyle`, `EntityCard` or `IconCircle`; show the hiring glyph on Drill; discard the salmon act results; show zeros when there is no plant.
- Bugs to fix in passing:
  - `CompanyEnergy.swift:168`: `Glyph.hire` on the drill card; `:98`: `Glyph.invest` for every field.
  - `CompanyEnergy.swift:186-190`: a discovery resolves to "Discovery. Check your inbox." in a toast.
  - `CompanyEnergy.swift:235-236`: salmon toggles call `store.act` and `store.saved` without checking the result; no haptic.
  - `CompanyEnergy.swift:230`: "About 18 months to harvest." always shown.
  - `CompanyEnergy.swift:59`: `weeksToReady` only as sub-text, no build progress visual; no-plant state shows zeros.
  - `CompanySoftware.swift:35-36`: two system menu `Picker`s; a `Menu` for the pricing model; no haptics at all.
- Proof: `which=screens` `-showcase-trades power,salmon,webdev -ui-open company:power:energy`, `company:salmon:salmon`, `company:webdev` (software card on Overview). Oil has no showcase start (`oilgas`): screenshot from a UI test that starts one only if `startCompany(tradeID: "oilgas")` succeeds in the showcase; else the owner's TestFlight checklist item "Oil fields page".
- Size: M

---

### 7a-I3. Football club

- Goal: owning a club shows a club: a stadium ring, form as lit pips, a league table that reads like one, and staff, transfers and sponsors as cards.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyClub.swift` (the `CompanyClub` view, lines 10-356; `ClubMarketView` from line 358 is stage 7b and stays byte-for-byte)
  - Delete: none
- Build:
  1. `ClubSummary.make` calls `clubSummary(companyID:)` once and `transferWindow` once (today both run in body and again in each sub-page). Sub-pages read the same summary (pass it down; they no longer call the engine).
  2. Hub (Manage tab for a club): `.full` card "League · season N": position as `bigFigure` ("4th of 20"), points, played; form as up to 5 pips (12 pt circles: W `MB.gain`, D `MB.inkFaint`, L `MB.loss`, each with its letter in `micro` under it for colour-blind reading) that light in sequence on first appearance (`mbStagger`, opacity 0.2 to 1). Stadium `.half` card: `MBRingGauge(size: 64)` "Stadium full" = `fill`, capacity caption. Squad strength `.half` card: `MBRingGauge(size: 44)` "Squad" = `squadStrength / 100` with `FootballModel.wordForStrength`. Hub links as `.half` `MBObjectCard`s with icons (no pictures exist): Budget `.coinOut`, Staff `.team`, Transfers `.personPlus`, Sponsors `.signature`, Table `.stats`; each pushes its sub-page with `navigationDestination(item: $part)` attached to the outermost view (as today at `:32-34`) but the page wraps in `mbScreen`, not `SettingsPage`.
  3. Budget page: wage share `MBSlider(value:range: 0.4...0.9, step: 0.01, marks: [(0.62, "Typical")])`, ticket level `MBSegmented(.tabs)`; results through `store.act` with `warn` toasts on refusal.
  4. Staff page: coach and assistant as `.full` cards led by `MBPortrait(face: nil, size: .m)` with name, rating and wage; "Dismiss" `MBQuietButtonStyle(role: .cancel)` behind `mbConfirm` with `MBHoldButton(tone: .danger)`. Candidates as a list of cards entering with `cardIn` and `mbStagger` (today they pop in at `:172`); "Hire" `MBSecondaryButtonStyle(.small)`; hired: haptic `personJoin`, sound `personJoin`, toast tone `good`.
  5. Transfers: three tier cards; "Sign" `MBHoldButton(tone: .gold, title: "Hold to sign")` enabled only in the window; window closed: `MBLockedCard(title: "Transfer window closed", requirement: "Opens in N weeks", progress: …)`.
  6. Sponsors: per slot a card with the current sponsor or offers as `MBRow`s; signing: `MBHoldButton(tone: .gold)`, land `holdLand` + `stamp`, `MBSeal(text: "Signed")` on the slot card.
  7. Table page: one `.full` card with a `LazyVStack` of `MBRow`s (position, club, played, points); the player's club row highlighted with `MB.selectedTop` to `MB.selectedBottom` fill and `MB.selectedEdge` (rankings are a list: DESIGN.md 1.1 rule 2).
  8. Past seasons: `MBRow`s; the first row gets no rule above it (`:110` `rule: n >= 0` is always true: use `n > 0`). Remove the `MoreHeader` with the empty blurb at `:23` (the hero heads the page). Delete `Part.season` and its branch at `:56` (nothing navigates to it).
- Beats: form pips 35 ms apart; stadium ring settles 420 ms after appearance (`gaugeSettle`). No sound on appearance.
- Reduce Motion: pips and rings show at once with a 0.15 s fade; candidates fade in together.
- Do not: draw a stadium bowl or kit silhouettes (no art; code-drawn crowds are not part of the chosen language); use `SettingsTable`, `SettingsPage`, `SharpTable`, `EntityCard`, `Glyph.gym` or hard-coded fonts; leave a navigable case without a destination.
- Bugs to fix in passing:
  - `CompanyClub.swift:23`: `MoreHeader` with an empty blurb.
  - `CompanyClub.swift:56`: `Part.season` never navigated (dead branch).
  - `CompanyClub.swift:110`: `rule: n >= 0` always true, a stray rule above the first past season.
  - `CompanyClub.swift:103-104`: form as 12 pt letters with an empty-valued row; `:67` hard-coded font size.
  - `CompanyClub.swift:122`: stadium shown as `Glyph.gym`.
  - `CompanyClub.swift:172`: candidate list appears with no transition.
  - `clubSummary` called in body and again in each sub-page; `transferWindow` twice.
- Proof: the showcase cannot found a club (`club` is retired for founding). Proof is the gallery entry `gallery-company-hero-club` (7a-B) plus, in the owner's TestFlight checklist, "Buy a club in Group, open it: stadium ring, form pips, table". If a UI path exists in the showcase at `-showcase-level 40` (`ClubMarketView` "Found a club"), add `testClubPage` that founds one and screenshots the hub.
- Size: M

---

### 7a-I4. Protection: insurance, law firm and cyber

- Goal: the orphaned insurance, law firm and cyber screen is reachable from Manage and reads as a shield that gains a segment per protection switched on.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyCoverage.swift`, `native/App/Ledger/Features/Companies/CompanySecurity.swift`
  - Delete: none
- Build:
  1. Reachability: 7a-E adds the Manage station "Protection" (`manage-protection`) that pushes `.ops(id, OpsPart.insurance.rawValue)`, which `OpsPageDestination` already routes to `CompanyCoverageScreen`. This package only rebuilds the screen.
  2. `CompanyCoverageScreen`: `mbScreen(title: "Protection", subtitle: co.name)`, max width 560 (not 760). Top `.full` card: `MBRingGauge(style: .segments(n), size: 96)` "Covered", n = the number of offered policies plus 2 (law firm, cyber level above none); filled segments = policies on + (law firm chosen ? 1 : 0) + (cyber level > 0 ? 1 : 0). When a segment is added, the ring settles (`gaugeSettle`) and `MBHaptics.play(.stamp)` plays; removed: settles down, no haptic.
  3. Policies: `MBRow`s with `MBSwitch` (replacing the check/ring toggles), trailing monthly premium `rowFigure`. Results: on `.done` the switch stays; `needInsurer` shows the `warn` toast "Choose an insurer first."
  4. Advisers (insurer, law firm): `MBRow`s with the current provider and `MBSecondaryButtonStyle(.small)` "Change" opening an `.fit` `mbSheet` of provider `MBRow`s; hire success: haptic `outcomeGood`, toast tone `good`; drop: `mbConfirm` with `MBHoldButton(tone: .danger, title: "Hold to drop")`, result toast tone `n` (today the drop had no haptic at `:162`: the hold provides it).
  5. `.task { store.act { $0.prepareAdvisers(companyID:) } }` at `:34`: run it only when the summary says advisers are not prepared (`CoverageSummary.needsAdvisers`), so appearing does not write to the store each time (DESIGN.md 14.1.5).
  6. `CompanySecurity.swift` (`CompanySecurityCard`, cyber): `.full` card "Cyber": levels as `MBSegmented(.tabs)` (radio rows removed; the thumb glides between levels); "Leave it to the manager" `MBQuietButtonStyle`; offline backups `MBSwitch`; "Train staff" `MBSecondaryButtonStyle(.small)`; figures (attacks stopped, risk) as `cardFigure` texts; the last log line as `caption`. Remove the hard-coded 11 pt and 13.5 pt fonts (`:16`, `:63`). Results with `store.settle` stay; haptics per this document's rules.
- Beats: a protection switched on: switch `select`; segment settles (`MBMotion.gauge`); at rest `stamp` haptic, no sound (the toast is not shown for a switch that succeeded; VoiceOver announces "<policy> on").
- Reduce Motion: segments jump with a 0.15 s fade; haptic kept.
- Do not: mutate state on every appearance; use `MoreHeader`, `FigureCard`, `CardSection`, raw `.font(.caption)` or `Theme.ivory*`; cap width at 760.
- Bugs to fix in passing:
  - `CompanyCoverage.swift`: unreachable from the app (no row or route produces `.ops(id, "Insurance and law firm")`); `:34` `.task { prepareAdvisers }` mutates state on every appear; raw fonts and `Theme.ivory*` colours; width 760 against 1100 elsewhere; `:162` drop action with no haptic.
  - `CompanySecurity.swift:16`, `:63`: hard-coded 11 pt and 13.5 pt fonts; the check does not move between levels.
- Proof: `which=screens` `-ui-open company:cafe:operations`, UI tap `manage-protection`: the Protection screen with the segmented shield ring, policies and cyber card.
- Size: S

---

### 7a-J1. New-car dealer

- Goal: the showroom shows the cars, pricing a car is a slider with a live result, ordering a car is confirmed, and a brand deal is signed with a hold.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CarDealerSection.swift`, `native/App/Ledger/Features/Companies/CarDealerBrand.swift`, `native/App/Ledger/Features/Companies/DealerAddonsView.swift`
  - Delete: none
- Build:
  1. `CarDealerSection`: `CarDealerSummary.make` reads `carDealerRows`, `carDealerSpaces`, `carDealerSupplier`, `carDealerHasBuyer`, `carDealerOffers` once. Showroom: `.half` `MBObjectCard`s per car: picture `.file(UsedCarPhotos.name(family:title:))` (the existing photo rule), name, detail "<status> · <body>", gauge none, status "In stock" `.ok`, "Reserved" `.live`, "On order" `.closed`; the asking price and profit as a second detail line (`rowFigure` text). "Order cars" `MBPrimaryButtonStyle(.regular)`. Empty showroom: `MBEmptyState(drawing: .nothingYet, title: "The showroom is empty", action: ("Order cars", ...))`.
  2. `CarPriceSheet` (`mbSheet(item:, detent: .fit)`): title the car; cost rows as `MBRow`s; `MBSlider(value: $price, range: cost...list × 1.2, step: priceStep, marks: [(cost, "Cost"), (listPrice, "List")])`; the profit `MBRollingFigure(kind: .change)` computed in the view from `price − cost`; `priceStep = cur.scaledPrice(50)` is computed in `CarDealerSummary.make` (pure arithmetic on summary values, no engine call); `MBField` for typed entry. Commit on Done: `let r = store.act { $0.carDealerSetPrice(...) }`; `.applied`: `store.saved("price " + amount)`; `.refused(why)`: `store.show(why, tone: "warn")`. (Today the result was discarded at `:166`.)
  3. `CarOrderSheet` (`mbSheet`, `.half`): offers as `MBRow`s (thumbnail photo, brand model, cost / list). Tapping a row now opens `mbConfirm` (today it ordered at once, `:190`): title "Order <model>?", `MBMoney` cost, effect line "Paid on delivery; it takes one space in the showroom", `MBPrimaryButtonStyle` "Order" (or `MBHoldButton(tone: .gold)` above 10 × `ConfirmThreshold`). Result: applied: haptic `sealThud`, sound `stamp`, toast tone `good` "Ordered. It arrives in N weeks."; refused: `warn` toast with the reason.
  4. `CarDealerBrand.swift`: brand list as `.full` cards: `MBCrestWell(art: .file("trade.cardealer"), size: 44)` (no marques exist), brand name `name`, segment `caption`, margin as `cardFigure` percent, standards met as an `MBRingGauge(size: 28)` "Standards"; tap opens terms in the same sheet (step change, 12 pt cross-slide). Terms: `MBRow`s; the model range as `MBChip`s in a wrapping row (`WrapRow`), not a comma list. Sign: `MBHoldButton(tone: .gold, title: "Hold to sign", doneTitle: "Signed")`; disabled with `blockedReason` "Standards not met" (the disabled rule plays `refuse` and shows the reason as a toast). Signed: `MBSeal(text: "Signed")` lands on the brand card (`sealThud`). Contract view: results as `MBRingGauge(size: 64)` "Pace" with 1.00 as full (caption "N of M cars this year"), warnings as `MBRow`s with `MB.caution` dots; renewal offer `.full` card with "Renew" `MBPrimaryButtonStyle(.regular)` and "Not now" `MBQuietButtonStyle`: read "Not now"'s result (`carBrandDeclineRenewal`): applied: toast tone `n` "Renewal declined."; refused: `warn` toast. "Leave the contract" `MBQuietButtonStyle(role: .cancel)` behind `mbConfirm` with `MBHoldButton(tone: .danger, title: "Hold to leave · penalty <amount>")`; success haptic is the hold's (`holdLand`), toast tone `n` (today `Haptics.success` with tone warn, `:213`).
  5. `DealerAddonsView.swift`: `DealerAddonsSummary.make` calls `dealerAddonPreview` once per car class (three calls total, not four per render). Page `mbScreen(title: "Warranty, loans and insurance", subtitle: co.name)` (fixes the missing ground on the success branch at `:272`). Preview: `MBSegmented(.tabs)` "Cheaper" / "Typical" / "Dearer" and the expected net per sale as `MBRollingFigure(role: .bigFigure, kind: .change)`. Each add-on a `.full` card: requirements as `MBRow`s with `MB.gain` / `MB.inkFaint` check dots (no SF Symbols at `:206-209`), phase `MBStatusPill` ("In review" `.live`, "Approved" `.ok`, "Declined" `.bad`), review countdown as `MBRingGauge(style: .thinning, size: 28)`. Apply: `mbConfirm` with the fee; result read (`settle`'s return at `applyPopup`). Approved controls: `MBSwitch`, warranty months and rate and commission as `MBStepper`s; each change reads its result: refused shows the `warn` toast (today discarded at `:228-234`).
- Beats: ordering a car: `sealThud` / `stamp` then toast. Signing a brand: hold `holdClimb` / `holdRise`, land `holdLand` / `stamp`, seal `sealLand` with `sealThud` 120 ms later.
- Reduce Motion: seal and step changes fade 0.15 s; profit figures cross-fade.
- Do not: order without a confirm; discard any `store.act` result; use `Theme.surface`, `GoldButtonStyle`, `GreyOutlineButtonStyle`, `TinyButtonStyle`, `Glyph.group` for brands, SF Symbols or hard-coded fonts; fetch all rows to find one car in the price sheet body (`:128`).
- Bugs to fix in passing:
  - `CarDealerSection.swift:166`: `_ = store.act { $0.carDealerSetPrice(...) }` discards the result: no feedback at all.
  - `CarDealerSection.swift:190`: ordering a car is one tap with no confirm though it commits money on delivery.
  - `CarDealerSection.swift:128`: `CarPriceSheet` fetches all `carDealerRows` each body.
  - `CarDealerBrand.swift:195`: "Not now" ignores the result; `:213`: success haptic with tone "warn"; `:77`: `Theme.surface` hand-built cards; `:93`: `carBrandTerms` per body; `:123`: model range as a comma-joined text; `:66`: hard-coded font.
  - `DealerAddonsView.swift:228-234`: warranty and commission steppers discard results; `:32`, `:51`: four previews per render; `:272`: success branch without the screen ground; `:35`, `:107`, `:164`, `:220`: hard-coded fonts; `:206-209`: grey SF Symbol plus/minus.
- Proof: `which=screens` `-showcase-trades cardealer -ui-open company:cardealer:salesMarket` (showroom cards), then UI taps: a car (price sheet), "Order cars" then an offer (confirm sheet visible: the order now asks first).
- Size: M

---

### 7a-J2. Used-car yard

- Goal: the yard reads as a lot with a ring of spaces, a car's page is a deal desk whose price slider moves the odds dial, and a sale stamps the photo.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/UsedCarYardView.swift`, `native/App/Ledger/Features/Companies/UsedCarPageView.swift`, `native/App/Ledger/Features/Companies/CompanyInventorySection.swift`
  - Delete: none
- Build:
  1. `UsedCarYardView.swift`: `UsedCarYardSummary.make` reads `usedCarStock`, `usedCarLot`, `usedCarBuyers`, and one `usedCarQuote` per car at its asking price (once per engine change, not per row per render). Lot `.full` card: `MBRingGauge(size: 64)` "Cars on the lot" (`used / spaces`) with "N free spaces"; auto-repair `MBSwitch` row (result read). Cars: `.half` `MBObjectCard`s: picture `.file(UsedCarPhotos.name(family:title:))`, name, detail asking price, status from `usedCarStatusText` ("Ready" `.ok`, "In repair" `.tight`, "Quoted" `.live`, "Just arrived" `.live`), stuck cars `.bad` "Stuck", reserved cars `.live` "Reserved"; the profit reading as a second detail line in `MB.gain` / `MB.loss`. Cars at the garage at 0.5 opacity as today. Buyers and last six sales as `MBRow`s. Empty yard: `MBEmptyState(drawing: .nothingYet, title: "The yard is empty", action: ("Buy cars in Marketplace", ...))`. Replace the `AnyView` rows at `:144` with a `@ViewBuilder` function; keep `LazyVStack`/`LazyVGrid` for more than 8 cars.
  2. `UsedCarPhoto`: delete it once neither `CarDealerSection.swift` (7a-J1 stops using it) nor this package's files use it; if 7a-J1 has not landed, keep it.
  3. `UsedCarPageView.swift`: hero `.full` card: the car photo as `MBPictureBand` with its status pill, title, badges as `MBStatusPill`s. Figures as `.half` tiles (bought for, repairs, holding so far, fair value). Price block: `MBSlider(value: $draft, range: fair × 0.7...fair × 1.4, step: priceStep, marks: [(buyPrice + repairs, "Break-even"), (fairValue, "Fair")])`; `MBField` typed entry (`priceStep = cur.scaledPrice(50)`, in the summary); the odds dial `MBRingGauge(value: weeklyOdds, label: "Sells this week", size: 64)` and "about N weeks" `caption`; profit `MBRollingFigure(kind: .change)`. Forecast off the drag path, the same pattern as 7a-F1 step 6: on appear compute 16 quotes across the slider range in a detached task with an engine copy (`usedCarQuote(companyID:carID:price:)`), interpolate `weeklyOdds`, `expectedWeeks` and `profit` while dragging, refine with an exact quote at most every 50 ms. `ProfitBand` is no longer used (7a-Z deletes it).
  4. Repair and wholesaler offer: buttons `MBPrimaryButtonStyle(.regular)` / `MBSecondaryButtonStyle(.regular)` (no `GoldButtonStyle` / `GreyOutlineButtonStyle`). The wholesaler offer is read from the summary (built in `make` from the inbox message, not from raw JSON `m.value("data")["price"]` in the view: add the price to the summary). Accept: `store.answer(m, option: 0)`, then read the answered message's outcome (the car leaves `usedCarStock` in the next summary): when the car is gone, `MBSeal(text: "Sold")` lands on the photo (`sealThud`), toast tone `good` "Sold to the wholesaler.", pop after 900 ms; when it is still there, toast tone `n` "The wholesaler's answer is in your inbox." (today the success toast came before any answer, `:219-220`). Selling to a buyer (when the car's status flips to sold between summaries while this page is open) plays the same seal.
  5. `CompanyInventorySection.swift`: `InventorySectionSummary.make` filters `e.inventoryItems` once with `inventoryStockProblem` / `inventoryRepairOffers` (today twice per body, `:18-22`, `:36`). Rows are `MBRow`s with a leading `MBArt` thumbnail of the item (the Marketplace art key the item already has), title, "condition · worth X", trailing `MBSecondaryButtonStyle(.small)` "Stock it" or "Repair". "Stock it" success: the row leaves with `cardOut`, haptic `outcomeGood`, toast tone `good` "<item> is in the showroom."; repair success: haptic `outcomeGood`, toast tone `good` "<item> is being repaired." (today success showed nothing, `:55`).
- Beats (wholesaler sale): accept tap `press`/`tap`; when the next summary shows the car gone: seal `sealLand` with `sealThud`; toast `toast`; pop at +900 ms with `close`.
- Reduce Motion: seal fades; dial and figures cross-fade; row exits fade.
- Do not: call `usedCarQuote` in `body` or per slider tick; read raw inbox JSON in a view; claim a sale before the answer is known; use `AnyView`, system `Toggle`, `FlatRow`, `FigureStrip` or `IconCircle`; fly a thumbnail into the showroom (no flying objects).
- Bugs to fix in passing:
  - `UsedCarPageView.swift:19`: `usedCarQuote` re-run in body on every slider tick.
  - `UsedCarPageView.swift:213`: `wholesalerOffer` scans the whole inbox per body; `:197`: raw inbox JSON read in the view.
  - `UsedCarPageView.swift:219-220`: "Sold to the wholesaler." shown before the answer resolves.
  - `UsedCarPageView.swift` and `UsedCarYardView.swift`: success branch without the screen ground.
  - `UsedCarYardView.swift:154`: `usedCarQuote` per row per body; `:144`: rows wrapped in `AnyView`; lot shown as two numeric rows; system `Toggle`.
  - `CompanyInventorySection.swift:18-22`, `:36`: double inventory scans per body; `:55`: repair success silent.
- Proof: `which=screens` `-showcase-trades usedcar -ui-open company:usedcar:salesMarket` (lot ring and car cards; the showcase yard must hold cars: if empty, the shot shows the designed empty state, which is also a valid proof of that state), then a car page. Filmstrip of dragging the price shows the odds ring and profit figure changing across frames.
- Size: M

---

### 7a-K. Customise and rename

- Goal: choosing a banner, a logo or a name changes the company card in place with a press and a stamp, without a hitch.
- Files:
  - Create: none
  - Change: `native/App/Ledger/Features/Companies/CompanyCustomise.swift`, `native/App/Ledger/Features/Companies/CompanyRename.swift`
  - Delete: none
- Build:
  1. `CompanyCustomiseButton`: an `MBRoundButton(icon: .edit, label: "Customise")` (it sits in the header's trailing slot placed by 7a-C). Tap sets `open = true`; keep `.navigationDestination(isPresented: $open) { CompanyCustomiseView(companyID:) }` on the button as today. 7a-Z replaces it with a `NavRoute` (that needs `NavigationRoutes.swift` and `CompanyRouteDestinations.swift`, which this package does not own).
  2. `CompanyCustomiseView`: `mbScreen(title: "Customise", subtitle: co.name)`. Preview at the top: the live `CompanyCardView` as today, framed in `mbCard()`, caption "As other players see it", `ShareLink` with `MBSecondaryButtonStyle(.small)`. `MBSegmented(.tabs)` "Name" / "Logo" / "Banner". Grids of `LookTile`s restyled: `mbCard(lift: .flat)` tiles with `MBArt` pictures, locked tiles at 0.4 opacity with `MBIcon.lock`; a tap on a locked tile plays `refuse` and shakes the tile (`shake`), and the "how to unlock" note updates (no toast).
  3. Applying a banner: the preview's new banner fades in over the old one with `withAnimation(MBMotion.enter)` on the banner image's opacity (keyed by the banner id), haptic `select`. Applying a logo: the preview crest plays `crestPop` (DESIGN.md 7.2), haptic `stamp`, sound `stamp`. Clearing a logo: haptic `tick`.
  4. Share image: move `refreshShare` (the 3× `ImageRenderer` and PNG write, `:70-71`, `:115-126`) off the per-change path: render only when the player taps Share (`ShareLink(item:)` with a `Transferable` that renders on demand), so tile taps never render. `bannerGrid`'s rewards filter (`:164-167`) moves into a `CustomiseSummary.make`.
  5. Rename (`CompanyRename.swift`, `CompanyRenameHost`): the name sheet is `mbSheet(isPresented:title: "Company name", detent: .fit)` with `MBField(text:)` and the cost note; footer `MBPrimaryButtonStyle(.regular)` "Rename" (or "Change now · N gold" with the gold icon when on cooldown). Short of gold: `mbSheet` content step "Not enough gold" with `MBPrimaryButtonStyle` "See gold packs" (same sheet, step change). Success: haptic `outcomeGood`; toast tone `good` "Now called <name>." The hero's name setting in letter by letter is added by 7a-Z inside `MBTradeHero.swift` (this package does not edit that file).
  6. Deleted company: `MBEmptyState(drawing: .nothingFound, title: "This company no longer exists", action: ("Back", { dismiss() }))` instead of the plain `Text` at `:73`.
- Beats (applying a logo):

| ms | What happens | Haptic | Sound |
|---|---|---|---|
| 0 | Tile press | `tick` (press) | none |
| 0 | Preview crest `crestPop` (`MBMotion.reward`) with one ring (0.5 s) | `stamp` | `stamp` |

- Reduce Motion: banner and crest changes are 0.15 s fades; haptics and sounds kept.
- Do not: run `ImageRenderer` or write files on the main actor on tile taps; filter rewards in `body`; use `Haptics.warning` for a locked tile (it is `refuse`).
- Bugs to fix in passing:
  - `CompanyCustomise.swift:70-71`, `:115-126`: `refreshShare` renders a 3× PNG synchronously on the main actor on appear and on every change (a hitch per tile tap).
  - `CompanyCustomise.swift:164-167`: `bannerGrid` rebuilds and filters all rewards each render.
  - `CompanyCustomise.swift:73`: plain `Text` fallback for a deleted company.
  - `CompanyCustomise.swift:25`: `navigationDestination(isPresented:)` inside the header button (kept, moved to a route in 7a-Z).
  - `CompanyRename.swift:68-76`: rename feedback is a toast only and the title just swaps (letter reveal added in 7a-Z).
- Proof: `which=screens` of the customise screen (`-ui-open company:cafe`, tap the customise button). Filmstrip of tapping an unlocked logo tile shows the crest pop. The CI hitch test adds ten consecutive tile taps and must report zero hitches.
- Size: M

---

### 7a-Z. Integration sweep

- Goal: no dead types, no leftover engine parameters and no stray `navigationDestination` remain from this stage.
- Files:
  - Create: none
  - Change: every file changed by 7a-C to 7a-K that still holds an item below, plus `native/App/Ledger/Design/NavigationRoutes.swift` and `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift` for the routes of step 3
  - Delete: none (types are deleted inside their files)
- Build:
  1. Delete when `grep -rn "<name>" native/App/Ledger` shows no use outside the defining file: `ProfitBand` (`ItemPriceSheet.swift`), `UsedCarPhoto` (`UsedCarYardView.swift`), `EquipmentWearBar` and `EquipmentListRow` (`EquipmentKit.swift`), `DemandCapacityChart` (`CompanyOperations.swift`), `OpsWords` (keep `stock` names if `StockSheet` uses them), `CarStockCard`, `PriceBar`, `PriceStepperField`. Keep `CompanyHero` (`CompanySetupScreen.swift` uses it, stage 6), `PageGroup` and `FlatRow` (used across stage 7b and stage 8 files), `HoldButton` (World screens, stage 8).
  2. Remove the unused `engine:` parameter from the tab views and from their calls in `CompanyDetailView.swift`: `CompanyOverview`, `CompanyOperations`, `CompanySales`, `CompanyMoney`, `CompanyCustomers`, `CompanyCloseButton`, `CompanyClub`, `CompanySoftwareSection`, `CompanyProjectsPage`, `CompanyMorePages`, and the car and yard sections. Keep the parameter where a stage 7b file still calls the view with it (check each call site with `grep`).
  3. Routes: add `NavRoute` cases `.companyCustomise(Int)`, `.dealerAddons(Int)` and `.companySettings(Int)` with keys `"company.\(id).customise"`, `"company.\(id).addons"` and `"company.\(id).settings"`, destinations `CompanyCustomiseView(companyID:)`, `DealerAddonsPage(companyID:)` and `MoneyPageDestination(part: .settings, companyID:)` in `CompanyRouteDestination` (each with the company's `companyID` in `NavRoute.companyID` so the backdrop follows); replace the `navigationDestination(isPresented:)` in `CompanyCustomise.swift`, `CompanySales.swift` (add-ons) and `CompanyMoney.swift` with `store.push`. The "Open settings" issue on Overview (`goMoney(.settings)`) pushes `.companySettings(id)` too.
  4. Remove `case setup = "Operations"` from `OpsPart` and the `.setup` branches, after checking `GameStore.setPath` (`Core/GameStore.swift:777`) no longer compares against it (change `ops != .setup` there to nothing: every `OpsPart` is now a page).
  5. Rename reveal: in `MBTradeHero.swift` the name text reveals letter by letter (30 ms a letter, a `TextRenderer`) when `summary.name` changes after first appearance; Reduce Motion: 0.15 s cross-fade.
  6. Run `swiftc -parse` on every changed file; one `which=launch` run; then the stage proof batch.
- Beats: rename reveal 30 ms per letter.
- Reduce Motion: as step 5.
- Do not: delete a type still used by another stage's file; change behaviour while removing parameters.
- Bugs to fix in passing: the `navigationDestination(isPresented:)` placements inside pager or scroll content (`CompanyMoney.swift:25`, `CompanySales.swift:44-45`, `CompanyCustomise.swift:25`).
- Proof: CI app-build green; `grep -rn "ProfitBand\|EquipmentWearBar\|DemandCapacityChart" native/App/Ledger` prints nothing; the stage's screenshot batch is unchanged in layout against the batch taken before this package.
- Size: S

## Order and parallel work (which packages can run at the same time, which files collide)

1. 7a-A (engine) and 7a-B (components) run at the same time: no shared file. 7a-B uses `TradeGauge.Family` only in the gallery samples; until 7a-A lands, its samples use string family names and are switched to the enum when 7a-A lands (one line per sample).
2. 7a-C after 7a-A and 7a-B (it calls `tradeGauge`, `TradeArt` and `MBTradeHero`).
3. After 7a-C, these run in parallel; their files do not overlap: 7a-D, 7a-E, 7a-F1, 7a-F2, 7a-G1, 7a-G2, 7a-H, 7a-I1, 7a-I2, 7a-I3, 7a-I4, 7a-J1, 7a-J2, 7a-K. They depend on 7a-B (`MBObjectCard`, `TradeArt`), not on each other, with these exceptions:
   - 7a-I4's screen is reachable only after 7a-E adds the Protection station; 7a-I4 can be built and proven by `-ui-open` of the route earlier.
   - 7a-F1 and 7a-F2 meet at the new-product to price step: F2 changes `NewItemSheet`'s content; F1 owns the sheet presentation in `CompanySales.swift`. F2 must not present sheets; F1 must not edit `NewItemSheet.swift`.
   - 7a-J1 and 7a-J2 both stop using `UsedCarPhoto`; only 7a-Z deletes it.
   - 7a-F1 keeps `ProfitBand`; 7a-J2 stops using it; only 7a-Z deletes it.
4. Shared files across stages (sequential, never at the same time): `CompanyOtherSections.swift` (7a-E edits lines 7-90; stage 7b edits `ChainStaffShortages`), `CompanyClub.swift` (7a-I3 edits `CompanyClub`; stage 7b edits `ClubMarketView`), `CompanyEnergy.swift` (`FlatRow` is not edited by anyone in this stage), `CompanyDetailView.swift` (stage 7b adds the Team tab content through `CompanyTeam`, without editing this file).
5. 7a-Z last, after every other package of this stage is merged.
6. CI batching: build 7a-A on Linux only; push 7a-B with 7a-C as one launch run; then one launch run per three parallel packages merged together; one screens run for the stage proof at the end (Mac minutes are billed tenfold).

## Surface coverage

| surface | file | package id |
|---|---|---|
| CompaniesView | Features/Companies/CompaniesView.swift:8 | stage 4 |
| CompanyRow | Features/Companies/CompaniesView.swift:285 | stage 4 |
| CompanyTable | Features/Companies/CompaniesView.swift:208 | stage 4 |
| AllCompaniesList | Features/Companies/CompaniesView.swift:186 | stage 4 |
| CompanyDetailView | Features/Companies/CompanyDetailView.swift:40 | 7a-C |
| CompanyOverview | Features/Companies/CompanyOverview.swift:199 | 7a-D |
| CompanyHero | Features/Companies/CompanyOverview.swift:10 | 7a-D (callers move off it; the type stays for stage 6's `CompanySetupScreen`) |
| FixFirstCard | Features/Companies/CompanyOverview.swift:119 | 7a-D |
| CompanyMainChart | Features/Companies/CompanyMainChart.swift:6 | 7a-D |
| CompanyOperations | Features/Companies/CompanyOperations.swift:33 | 7a-E |
| CompanyPerformance | Features/Companies/CompanyPerformance.swift:7 | 7a-E |
| OpsSettingSheet | Features/Companies/CompanyOperationsSheets.swift:42 | 7a-E |
| OpsPageDestination | Features/Companies/CompanyOperationsSheets.swift:7 | 7a-E |
| CompanyOtherSections | Features/Companies/CompanyOtherSections.swift:7 | 7a-E |
| CompanyCloseButton | Features/Companies/CompanyCloseButton.swift:63 | 7a-E |
| CompanySales | Features/Companies/CompanySales.swift:7 | 7a-F1 |
| CompanyMoneySummary | Features/Companies/CompanyMoney.swift:53 | 7a-G1 |
| CompanyStatsFigures | Features/Companies/CompanyStatsFigures.swift:9 | 7a-G1 |
| CompanySettings | Features/Companies/CompanySettings.swift:9 | 7a-G1 |
| CompanyCustomers | Features/Companies/CompanyCustomers.swift:8 | 7a-G2 |
| CompanyFinanceBook | Features/Companies/CompanyFinanceBook.swift:7 | 7a-G2 |
| CompanySectionScreen | Features/Companies/CompanySectionScreen.swift:8 | 7a-G2 |
| CompanyMorePages | Features/Companies/CompanySectionScreen.swift:46 | 7a-G2 (Manage tab use replaced by 7a-E) |
| CompanyProjectsPage | Features/Companies/CompanySectionScreen.swift:76 | 7a-G2 |
| CompanyCoverageScreen | Features/Companies/CompanyCoverage.swift:7 | 7a-I4 |
| CompanyCustomiseView | Features/Companies/CompanyCustomise.swift:31 | 7a-K |
| CompanyRenameHost | Features/Companies/CompanyRename.swift:7 | 7a-K |
| CompanyManagement | Features/Companies/CompanyManagement.swift:9 | stage 7b |
| ChainStaffShortages | Features/Companies/CompanyOtherSections.swift:92 | stage 7b |
| CompanySwitcherBar | Features/Root/CompanyRouteDestinations.swift:180 | 7a-C |
| CompanyRouteDestination | Features/Root/CompanyRouteDestinations.swift:5 | 7a-C (zoom plumbing: stage 2) |
| OverviewTable | Design/OverviewKit.swift:124 | stage 4 |
| StructureRow | Design/StructureKit.swift:83 | stage 7b |
| CompanyEnergy (power) | Features/Companies/CompanyEnergy.swift:30 | 7a-I2 |
| CompanyEnergy (oil) | Features/Companies/CompanyEnergy.swift:135 | 7a-I2 |
| CompanySalmon | Features/Companies/CompanyEnergy.swift:195 | 7a-I2 |
| CompanyEquipmentScreen | Features/Companies/CompanyEquipment.swift:8 | 7a-H |
| EquipmentDetailScreen | Features/Companies/EquipmentDetailScreen.swift:30 | 7a-H |
| EquipmentListRow / EquipmentWearBar | Features/Companies/EquipmentKit.swift:40 | 7a-H (deleted in 7a-Z) |
| CompanyInventorySection | Features/Companies/CompanyInventorySection.swift:7 | 7a-J2 |
| CompanyProperties | Features/Companies/CompanyProperties.swift:7 | 7a-I1 |
| CompanySecurityCard | Features/Companies/CompanySecurity.swift:7 | 7a-I4 |
| CompanyClub | Features/Companies/CompanyClub.swift:10 | 7a-I3 |
| ClubMarketView + offer sheet | Features/Companies/CompanyClub.swift:358 | stage 7b |
| PublicCompanyCard | Features/Companies/CompanyPublic.swift:8 | stage 7b |
| CompanySoftwareSection | Features/Companies/CompanySoftware.swift:10 | 7a-I2 |
| CompanyLabourCard | Features/Companies/CompanyLabourCard.swift:8 | 7a-G1 |
| ItemsList | Features/Companies/ItemPriceSheet.swift:22 | 7a-F1 |
| ItemPriceSheet | Features/Companies/ItemPriceSheet.swift:103 | 7a-F1 |
| SupplierPopup | Features/Companies/ItemSupplier.swift:80 | 7a-F2 |
| NewItemSheet | Features/Companies/NewItemSheet.swift:7 | 7a-F2 |
| MarketingSheet | Features/Companies/MarketingSheet.swift:7 | 7a-F2 |
| WorkerGrowthSection | Features/Companies/GrowthBrandResearch.swift:7 | stage 7b |
| GroupBrandLine | Features/Companies/GrowthBrandResearch.swift:130 | stage 7b |
| ResearchRow + ResearchSheet | Features/Companies/GrowthBrandResearch.swift:174 | stage 8 |
| GivingView | Features/Companies/GivingView.swift:7 | stage 8 |
| PromiseMaker | Features/Companies/PromiseMaker.swift:8 | stage 7b |
| CarDealerSection + CarPriceSheet + CarOrderSheet | Features/Companies/CarDealerSection.swift:62 | 7a-J1 |
| CarBrandScreen / Terms / Contract | Features/Companies/CarDealerBrand.swift:17 | 7a-J1 |
| DealerAddonsPage / DealerAddonsView | Features/Companies/DealerAddonsView.swift:257 | 7a-J1 |
| UsedCarYardSection | Features/Companies/UsedCarYardView.swift:109 | 7a-J2 |
| UsedCarPageView | Features/Companies/UsedCarPageView.swift:7 | 7a-J2 |

## Risks and how each is contained

- The DESIGN.md components this stage builds on (`MBRingGauge`, `mbScreen`, `MBSegmented`, `mbSheet`, `MBHoldButton`) are not yet in the code. Contained: the "Depends on" checks are run before the first package; if a component is missing, the stage waits instead of building a local substitute.
- Two stage 3 and DESIGN.md naming sets exist for summaries and pictures (`ScreenSummary` / `store.summary` against `<Screen>Summary` / `store.revision`; `ArtLoaded` against `MBArt`). Contained: this document uses `ScreenSummary` with `store.summary(_:_:)` and `MBArt`; "Needed from DESIGN.md" asks for one statement of which wraps which.
- Removing the horizontal swipe between company tabs changes a habit. Contained: the strip is pinned and always visible, tab changes animate, and the owner's TestFlight checklist asks about it; adding a swipe back later touches only `CompanyDetailView.swift`.
- Off-main forecasts (price, used car) can arrive after the sheet closed or after the price changed. Contained: each result is tagged with the draft price it was computed for and is dropped unless it still matches; tasks are cancelled in `onDisappear`.
- Clubs, fin trades and oil cannot be founded in the showcase, so CI cannot screenshot their pages. Contained: gallery samples for their heroes, explicit TestFlight checklist items, and the engine test of every family's gauge on Linux.
- Leaving `navigationDestination(isPresented:)` in two places until 7a-Z. Contained: each is attached to the outermost view of its screen (not inside lazy or scroll content), and 7a-Z replaces them with routes.

## Deliberately not done

- Per-trade header dioramas (`CompanyDetailView` signature: awning with oven glow, monitors, forecourt with bunting, a queue outside): decision 7.1 uses the trade's picture from existing art, graded warm; "lights off" (saturation 0, brightness −0.35) and the At capacity pill carry the state instead. No new art outside the 30 paintings (decision 1.3).
- Company switch as a page turn with the diorama sliding across (`CompanySwitcherBar`): no page-turn language was chosen; the new route rebuilds and its hero settles as on any open.
- Worth as a swinging price tag (`CompanyOverview`), the memo slip on a corkboard stamped "DONE" (`FixFirstCard`), the till receipt curling from the Sales hero (`CompanySales`), the ledger book with red ink (`CompanyMoneySummary`), the handwritten complaint note, coins sliding across and the crumpled card (`CompanyOtherSections`), the calendar on the wall and the "Back in N weeks" card on the door (`CompanySettings`), the sealed dossier and envelope (research, club offer): decision 2.4 rules out flying coins, receipts and ink, and the chosen world (1.1) has no paper props; the equivalent beats use folds, seals, rings and rolling figures.
- The roller shutter pulled down while holding to close (`CompanyCloseButton`): the hold uses `MBHoldButton`'s ring and the `holdClimb` ramp (decision 2.3); the shop's lights going off on the hero is the closing image.
- Chart line with a coin "tink" (`CompanyMainChart`): no coin sound on a chart; the chart draws on silently (DESIGN.md 9.1 lists no chart cue).
- Customer silhouettes walking off when over capacity (`CompanyPerformance`) and the crowd of customer dots above the price bar (`ItemPriceSheet`): decision 7.3 chose a live demand curve; capacity reads as a ring and labelled week slots.
- A shelf that visibly fills (`OpsSettingSheet`), a floor plan of stations (`CompanyOperations`), a workshop strip with tilted thumbnails and a lift (`CompanyEquipmentScreen`), lit facade windows (`CompanyProperties`), turbines spinning, a drill cross-section and a gusher (`CompanyEnergy`), pen rings with fish dots (`CompanySalmon`), a stadium bowl and kit silhouettes (`CompanyClub`), parking bays and a delivery truck (`CarDealerSection`, `UsedCarYardSection`), dealership signage plates and a speedometer needle (`CarBrandScreen`), a vault door, storm front and ticker tape (`CompanyFinanceBook`), scaffolding and a topping-out flag (`CompanyProjectsPage`): decision 7.3 chose objects with gauges over illustrated scenes; each of these is carried by an `MBObjectCard`, an `MBRingGauge` (segments where the scene counted parts) or a seal, with no new art.
- The thumbnail zooming into the equipment detail hero by matched geometry (`CompanyEquipmentScreen`): the push uses the standard grow transition of stage 2 only where DESIGN.md 7.4 lists it ("an object card opening its detail" is listed: it applies automatically once the object card is a `matchedTransitionSource`, which this stage does not add because `navigationDestination(item:)` pushes are not `NavRoute`s). Adding it needs an equipment `NavRoute` (follow-up for stage 10).
- Two glasses clinking and a crowd of faces (`CompanyCustomers`), the IOU card (`PromiseMaker`, stage 7b), the gift plaques (`GivingView`, stage 8): people and gifts are other stages; here the relationship ring rises instead.
- Banner sweeping like fabric and the sign repainted with a brush (`CompanyCustomiseView`, `CompanyRenameHost`): no cloth or paint language; banner cross-fade, crest pop and the letter-by-letter name (7a-Z) instead.
- The rubber-stamp form for add-on approval (`DealerAddonsView`): approval arrives during the day turn, when no seal may play over the grid (DESIGN.md 10.2); the add-on card shows the Approved pill on the next visit.
- The "ship it" stamp for software (`CompanySoftwareSection`): a launch plays the reward haptic and sound with a toast; no seal word for a product launch exists in the seal list.
- Horizontal swipe between company tabs: replaced by the pinned `MBSegmented` strip (risk listed above).

## Needed from DESIGN.md

1. `MBRingGauge` gains `centre: String? = nil` (shown instead of the percent at sizes 64 and 96; at 44 as `smallFigure`) and the nested type name `MBRingGauge.Tone` with cases `brass` (default), `gain`, `caution`, `loss`. The trade hero needs "7" with "of 12 spaces", not "58%".
2. `MBTradeHero` gains `style: .full | .strip` (the strip is 64 pt: crest 44, name, status pill, ring 28) and its summary type `MBTradeHeroSummary` as defined in 7a-B step 3. Add both to section 6.7.
3. The family table in 6.7 is corrected to the engine data, which has no per-day counts outside daily trades and no members in clubs: `club` label "Stadium full" (value `FootballModel.Summary.fill`; the only club trade is a football club); `venue` reads today only for trades that trade daily, else last week, and overrides `hotel` "Rooms let", `gym` "Members"; `retail` override "Cars on the lot" applies to `usedcar` as well as `cardealer`; `svc` label is "Hours booked" only when the trade's unit contains "hour", else "Booked"; `prod` `salmon` "Ready to harvest"; `project` developers "Units sold"; `fin` per kind: bank "Book in use", insurer "Claims to premium", fund "Of high-water mark"; `energy` `oilgas` "Fields producing". Point to `GameEngine.tradeGauge(companyID:)` as the one source.
4. `mbScreen` gains `titleVisible: Bool = true` (the title fades on `MBMotion.fade`), so a page whose hero already shows the name can show it in the header only after the hero scrolls away.
5. `MBObjectCard` takes `picture: MBArtKey?` with an `icon: MBIcon` fallback drawn in a 44 pt `mbWell` circle when no picture exists (licences, protection, club hub links, oil fields), and an optional `action`.
6. `MBSeal` text list (6.4) adds "Closed" (closing a company) and "Bankrupt" with `tone: .alarm` is already listed; state that a seal landing right after a `MBHoldButton` landing does not replay `stamp` (one `stamp` per event, DESIGN.md 9.2 "not restarted within 60 ms" does not cover the 120 ms gap): give `MBSeal` a `sound: Bool = true` parameter, false after a hold.
7. One sentence in 14.2 and 14.3 saying how the stage 3 names relate: `ScreenSummary` is the protocol every `<Screen>Summary` conforms to and `GameStore.summary(_:_:)` is the way to read one; `MBArt(_ key: MBArtKey)` is built on stage 3's `ArtLoaded` with `MBArtKey` mapping to `ArtSource` (`.cell(sheet:cell:)` to `ArtLibrary.cellSource`, `.file(name)` to `ArtAsset.source(name)`).
8. `MBGlowChart` gains `emptyText: String?` (the company chart says "The chart starts when the first month closes") and `negativeFill: Bool` (the area under zero in `MB.loss` @22% for a company's cash).
9. New empty-state drawings for the company page (decision 10.1, `MBGlyph`): `emptyCompanyGone` (a shuttered shopfront line), `emptyEquipment` (a spanner and a box), `emptyShowroom` (a car outline), `emptyYard` (a parking bay outline), `emptyPens` (a ring of water). Until they exist, the shared `.nothingYet` and `.nothingFound` drawings are used as written in the packages.
