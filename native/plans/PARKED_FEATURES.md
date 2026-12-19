# Parked features and the deleted Startups app: map and plan

Read and plan only. No code was changed.

- Mapped commit: `0d72e496520ef8eca76f2fe5604c3e3442722018` (branch `engine/stage10-parking-plan`, cut from `engine/player-company`), 12 Dec 2026.
- Not yet merged when mapped (other helpers change these areas, so re-check after they merge): Features/Store, Profile, Cosmetics, Companies, Market, Phone (Bank, Inbox, Insurance, Startups setup), Design. The most exposed parts of this map are: Auctions (lives inside the Store service files), Startups (its screens are being reworked), Exchange/Pitch (Market), Franchise and Abroad (Companies).
- Method: file names and symbol searches over `native/`, `supabase/`, `.github/`. Line counts are rough (own files only). "Hooks" are files outside the feature that mention its symbols. The searches are in the appendix so anyone can rerun them. Items marked "verify" were not opened line by line.
- The repository is public (see `CLAUDE.md`). Parking inside the repo keeps the code visible to anyone. This plan only guarantees that the released app contains none of it. See open question 1.

## 1. Summary

Size of everything below: about 190 files and 29,000 to 32,000 lines, roughly 15 percent of the source (engine 756 files / 87,000 lines, app 644 files / 115,000 lines).

Biggest risks for 1.0 (details per feature below):

1. **AirStay is not what its name says.** The AirStay phone app today is the screen where a company rents offices and shops (premises market). The unlock row says "rent out rooms and homes to guests", but no guest-stay code exists. Parking the app as it is would remove premises renting, which 1.0 needs. Needs an owner answer (question 2).
2. **Expand abroad also gates the biggest trades.** `TradeUnlocks.feature(for:)` unlocks every trade that costs more than 1,500,000 to open through the Abroad level: salmon farm, shipping, airline, insurance company, bank, renewable power, oil and gas. With Abroad parked they become unreachable until re-gated.
3. **Level table gaps.** Auctions (level 8), Franchise (20), AirStay (22), Abroad (23) and Luxury (24) are level unlocks, and Invest, Exchange and Ventures open at the start. After parking, levels 8, 20, 22, 23 and 24 give nothing, and the last unlock is level 21 (joint ventures). Level rewards and the gate screens need a decision.
4. **The code is wired directly into the core.** The weekly loop (`GameEngine.runWorldProcesses`), message answers (`GameEngine`), net worth (`Valuation.netWorth` has fields for luxury, exchange, bids), trophies, company ranking, the unlock enum `LevelFeature`, the phone app enum `PhoneApp`, the Invest tab enum and the routes all name the parked features. Closed enums put the names into the compiled app. A seam (registry) must go in before any feature can be moved out.
5. **Test and tour tools ship in the app.** `Features/Gallery`, `Design/Gallery`, `Core/TestHooks*`, `Core/TourWorld`, mock services and the `-showcase-*` and `-ui-open` routes (`startups`, `app:auctions`, `-showcase-empire` adds a franchise) are compiled into the shipped app (only about 15 `#if DEBUG` blocks exist). Even a perfect parking leaks through these unless they leave the release target.
6. **Several features share files with core features.** Franchising and company sale share `PlayerDeals`; share exchange and co-owner shares share `Shareholders`/`CapTable`; energy markets and the cost of power for every trade share `EnergyMarket`; server "ventures" are joint ventures (which stay) while engine "Ventures" is the pitch feature (parked). Each needs a clean split, not a delete.
7. **JSON is shared too.** `trades.json` holds the club, startup, power, oil and gas, fund trades and puts `g_lawsuit` in every trade's event list; `mission_pool.json`, `desk.json`, `tables.json`, `itemcatalog.json`, `venue_items.json`, `countries.json` (a `football` block per country) and the unlock table mention parked content. All of it ships in the bundle as whole `Resources` folders today.

Recommended mechanism (section 12): features as separate Swift packages and app source folders, joined to the app only by one registry per side. Two build targets: the release app has no parked package and no parked folder; a second "lab" target adds them. No `#if` in feature code. Startups is deleted (git tag keeps the history). A leak guard in CI scans the built release app against per-feature term lists.

## 2. Reading guide

"Own" means files that belong to the feature and move with it. "Hook" means a line in another feature that calls into it. Paths start at the repository root. Save keys are keys of `GameState.rest` (an open JSON dictionary) or of a company's value bag.

Facts that matter for all features:

- `GameState.rest` is an open dictionary; unknown keys pass through load and save untouched, and `SaveMigrations.steps` is empty. Parked save keys can simply be absent in a 1.0 save.
- Engine resources are `.copy("Resources")` per target (whole folder into the bundle). The app adds `Resources/Content` as a folder resource. So nothing is split per feature today.
- The engine is one library product listing all 15 targets; `Businesses` depends on `Ventures`; `Simulation` depends on everything.
- Level features: `LevelFeature` (closed enum), `FeatureUnlocks.table` (one feature per level), `Gate` enum (`Businesses/Gates.swift`), `startingFeatures = invest, exchange, ventures`.
- Server: 106 migrations, applied in order by `.github/workflows/supabase-migrate.yml`; PostgREST exposes only schema `public` (`supabase/config.toml`); server tests are `supabase/tests/*.sql`; the December world reset is `supabase/admin/2026-12-world-reset.sql`.

## 3. Deleted for good: the old Startups app

What it is: software startups founded by the player, crowd funding of them by other players and server bots, the Startups phone app, the `startup` trade.

**Lives**
- Engine: `Businesses/StartupModel.swift` (126), `Businesses/StartupProducts.swift` (121), `Businesses/CrowdStartupRules.swift` (289), `Events/Startups.swift` (377), `Events/CrowdStartups.swift` (146), `Events/Funding.swift` (exit record, shared with trophies; verify), `Simulation/VentureActions.swift` startup half (lines 44 to 100: found, launch, builders, price, product use; the pitch half of that file stays with Pitch).
- JSON: trade `startup` in `Businesses/Resources/trades.json` (and its `order` entry); 20 `startup` entries in `Simulation/Resources/Content/season/mission_pool.json` (`d.e.rev.trade-startup.*`, `d.h.profit.trade-startup.*`); entries in `desk.json`, `itemcatalog.json`, `industrial_items.json`, `supply_map.json`, `professional_services.json`, `balance.json`, `events.json` (`webdev_startup`), `trade_icons.json`; trophies `su1` "Founder" and `sux` "An exit" in `Events/Trophies.swift`.
- Save keys: `founded` (`StateKey.foundedStartups`), `founder` (exit record), company type `startup` with company value `sw16`.
- App: `Features/Phone/StartupsView.swift` (263), `StartupsYours.swift` (699), `StartupFlows.swift` (262), `StartupMarketView.swift` (486), `StartupsShares.swift` (84); `Core/Online/StartupMarketService.swift` (266), `SupabaseStartupMarketService.swift` (302); `Features/Gallery/GalleryEmpireStartups.swift`; `PhoneApp.startups` and its glyph, accent and icon (`PhoneApps.swift`, `PhoneAppScreen.swift`, `PhoneAppHelp.swift`, `MBAppIcon`, `MBAccent`, `MBGlyph.ventures`); route `startups` (`README` routes, `RootView`); `Features/Founding/FoundCompanySummary.swift` (8 mentions); event cards in `Design/Events/Families/MBMoneyInEvents.swift` and `MBDealSignedEvents.swift`; admin mock `Core/Online/MockAdmin.swift`; `AdminService`.
- Art: `Resources/Content/art/trade.startup.webp`.
- Tours and films: `testT06_Startups` (workflow `native-tours.yml` FULL list), `testF7CJ01_StartupCard` (`film-list.txt`, `FilmTests7CJ.swift`), parts of `ScreenShotsTests`, `PopupShotsTests`, `FeatureToursTests` (8 mentions).
- Engine tests: `CrowdStartupTests.swift` (261), `StartupLifecycleTests.swift` (121); mentions in `BalanceAuditTests`, `BalanceCausesProbe`, `MoneyScalingTests`, `RulesAndPrizesTests`, `StakesAndSetupTests`, `LegacySaveTests`, `IndustrialItemsTests`, `Playtest/*`. App test: `LedgerTests/StartupCueTests.swift`.
- Server: tables `startups`, `startup_investments`, `startup_holdings`, `startup_offers` (migration `0004_startups.sql`, 318 lines), `0046_startups_open.sql` (518 lines: bot investors, expiry job `run_startup_expiry`, RPCs `startup_market`, `list_startup`, `report_startup_progress`, `report_startup_closed`), test `supabase/tests/startups_open.sql` (271). Mentioned in migrations `0009` (news), `0013` (admin), `0033` (account delete), `0034`, `0064`, `0067` (live feed), `0069`, `0071`, `0074`, `0083`, in `supabase/manual/*` and the world reset.

**Hooks (what breaks when it is gone)**
- `Valuation.worth` has a special line for the startup trade; `SpecialFamilies` routes the startup trade to `StartupModel`; `Capacity`, `Demand`, `IndustrialItems` mention startup products; `WorldRules` and `OnlineSettlementActions` mention startups; `CompanyPerformance`, `Ambitions` (3).
- `GameEngine` has no startup line in the loop, but `Ventures.weekly` and `VentureActions` carry the startup half.
- News: server live feed (`0067`) and `news_feed` (`0009`) have startup item types. Account deletion (`0033`) pays out startup holdings; the function must be rewritten when the tables go.
- Pitch overlap: the owner decided pitch replaces the crowd rules "where they overlap". `StartupsYours.swift` mentions pitch twice; `VentureActions` mixes both. Delete Startups first, then park Pitch, so the Pitch package never depends on `CrowdStartupRules`.

**Risk for 1.0**: low. No level, goal or ranking depends on it. Check `PlayerGoals` and the mission pool filter (missions have `needs.trade`, so they only appear for owners of the trade). Net worth: startup value is part of company value only. No replacement needed.

**Delete plan**: remove the files above, remove the trade and its mission entries, drop the server objects in one new migration (also remove the cron registration and rewrite `private.acct_venture_payout`-style account delete code that touches startups). Tag the commit before deletion (`archive/startups-before-delete`) instead of keeping a branch.

**Size**: 19 own files, about 5,050 lines (engine 1,060, engine tests 380, app 2,470, app test 36, server 1,110), plus about 20 engine and 20 app files with one-line hooks.

## 4. Parked 1: pitch, ventures and the exchange (Invest app)

Three parts that share the Invest app:

- **1a Pitch and ventures** (campaign, backers, convert to company, venture shares).
- **1b The exchange** (listing a company, buying and selling shares between players, price board for shares, live order book, share quotes).
- **1c The rest of the Invest app** (deposits, funds, crypto, the simulated stocks `Markets`, `Brokerage`, finance manager): not named by the owner. This map treats it as staying in 1.0 (question 3).

Naming trap: server tables `ventures`, `venture_partners`, `venture_meetings`, `venture_votes` (migrations `0005`, `0028`, `0029`, `0034`) are the **joint ventures** (partner with a friend, level 21). They stay. Engine `Events/JointVenture*.swift`, `Simulation/JointVentureActions.swift`, `Features/Companies/JointVenture*.swift` and `Core/Online/JointVenture*.swift` stay too. Engine module `Ventures` and `Simulation/Venture*`, `Pitch*` are the parked feature.

### 1a Pitch and ventures

**Lives**
- Engine: Swift package target `Ventures` (31 files, about 1,400 lines: `Pitch*`, `Venture*`), `Simulation/PitchReads.swift`, `PitchStateActions.swift`, `PitchWeek.swift`, `PitchWorldEffects.swift`, `VentureReads.swift`, `VentureWorld*.swift` (4 files), `VentureQuoteActions.swift`, pitch half of `VentureActions.swift`, `Events/VentureQuotes.swift`, `Events/Ventures.swift` (handles answers), `Businesses/VentureCompanyHook.swift`.
- JSON: none of its own (verify `desk.json` 4, `courses.json`, `market_classes.json`, `events.json` and `events_pack.json` 4 each, `decisions.json` 3: words like venture or pitch, some may be ordinary text).
- Save keys: `ven` (`StateKey.ventureWorld`), `pit` (`StateKey.pitchWorld`); venture stakes are read by `VentureStakes.value`.
- App: `Features/Ventures/PitchBackSheet.swift`, `PitchBuilderSheet.swift`, `PitchPageView.swift`, `VenturePageView.swift`, `VentureExchangeSection.swift`, `VentureTradeSheets.swift`; routes `MarketRoute.venture` and `.pitch` in `MarketApp.swift`; `Features/Founding/SalesChannelPicker.swift` (1).
- Tours and films: `FeatureToursVentures.swift` (105; tests `testT33_VentureExchange`, `testT34_VenturePage`, `testT35_VentureBuy`, `testT36_PitchConvert`), workflow `native-tours.yml` (names them in the FULL list).
- Engine tests (13 files, about 1,480 lines): `PitchRulesTests`, `PitchWorldTests`, `VentureDecisionTests`, `VentureFoundingTests`, `VentureQuotesTests`, `VentureShareTests`, `VentureTaxValuationTests`, `VentureTestSupport`, `VentureVotingTests`, `VentureWindUpTests`, `VentureWorldTests`, `VenturesTests`.
- Server: none of its own today (the pitch is engine only). The pitch needs server tables when it goes online (backers are players); build those inside the parked server folder from the start.

**Hooks in**
- `GameEngine`: `Ventures.handlesAnswer` (inbox answers), `Ventures.weekly` and `VentureWorldWeek.run` in loop day 4.
- `Valuation.netWorth`: `exchange: ... + VentureStakes.value(s)`; `Valuation` imports `Ventures`.
- `Events/CompanySale.swift` (1), `MoneyScalingTests`.
- `Unlocks.swift`: `LevelFeature.ventures` (opens at start), `Gate.ventures`; `Gates.swift`.
- Trophies and goals: none seen.

**Risk for 1.0**: low to medium. Net worth loses a term (zero for everyone in 1.0). The feature that opens at the start (`ventures`) disappears from the start list; tests `LevelGatesTests` and `UnlockGatesTests` assert "every feature has one row or opens at start". New players still start a company through Setup. Nothing to replace except the `startingFeatures` list. Pitch is the new way ventures start; if parked, 1.0 has no "start a company with other players' money", which the owner accepted.

**Size**: 62 files, about 4,800 lines (engine 2,720, tests 1,480, app 740, tour 105).

### 1b The exchange

**Lives**
- Engine: `Businesses/PublicExchange.swift` (354), `ExchangeRules.swift` (139), `ExchangeState.swift` (88), `Simulation/ExchangeActions.swift` (38), `ExchangePreviews.swift` (48), `Simulation/MarketPortfolio.swift` (231; verify, may also cover Invest), `Events/PublicCompany.swift` (131: listing a company), `Events/StockInsurance.swift` (88; verify), `Businesses/RivalGroups.swift` (466: made-up rival groups, also listed on the exchange; see below), `Events/PrivateEquity.swift` (161; verify, it feeds fund value), `Businesses/PlayerStakes.swift`, `GroupStakes.swift` (23).
- Shared with core co-ownership, **not** moved without a split: `Events/Shareholders.swift` (336: dividend policy and holder moods), `Businesses/CapTable.swift` (230), `ShareholderBoards.swift` (135), `CoOwnership.swift`, `Events/StakeStories.swift` (199). The owner kept "shares stay for companies that are sold". Only the listing and trading parts go; the cap table and dividend policy stay in core.
- Save keys: `xch` (instruments, positions, open orders), `idx` (world index), `pstk` (player stakes), `stakes` (minority stakes), `pe56` (private equity), `g27` (rival groups), `StateKey.stocks` is the simulated personal stock market and **stays**.
- App: `Features/Market/MarketExchange.swift` (549), `MarketExchangeLive.swift` (323), `MarketOrderTicket.swift`, `MarketStock.swift`, `MarketTicker.swift`, `ExchangePrices.swift` (107; this is the price board for energy and commodities, see parked 8), `Features/Company/CompanyPublic.swift` (the "On the stock exchange" card), `Features/Build/StockSection.swift` (158, this is stock of goods in a warehouse, **not** the exchange; keep), `Core/Online/SupabaseExchange.swift` (150), tabs `exchange`, `prices`, `players` in `MarketApp.swift` (`MarketUI.Tab`), `LevelFeature.exchange` gate card, `MarketRoute.stock`.
- Tests: `PublicExchangeTests` (316), `PublicCompanyTests`, `CapTableTests` (core), `CommodityExchangeTests` (see parked 8), `App/LedgerTests/MarketCloseMemoryTests.swift`, mentions in `BalanceAuditTests` (18), `OwnerMeetingsTests`, `CoOwnershipTests`, `StakesAndSetupTests`, `Playtest/PlaytestReworkTours`.
- Server: `0006_public_exchange.sql` (exchange_listings, exchange_holdings, exchange_orders, exchange_trades), `0018_exchange_wash_rules.sql` (exchange_value_log, wash rules, `place_exchange_order`, `delist_from_exchange`, `report_exchange_value`), `0060_exchange_live.sql` (356: calendar, holidays, matching, `exchange_tick`, `place_live_order`, `exchange_board`, `exchange_book`, `exchange_me`), `0086_online_trust.sql` (changes `place_live_order`), bot quoting in `0017`/`0072` (`bot_quote`, `bot_trades`), `0033_account_delete.sql` (`acct_exchange_buyout`), live feed `0067`; tests in `supabase/tests/online_rules.sql` (129 mentions), `security_fixes.sql` (60), `account_delete.sql`. Client live cadence `OnlineLogic/LiveCadence.swift` (`marketOrExchange`).
- Art: none of its own (verify `ArtLibrary`).

**Hooks in**
- `GameEngine`: `runExchangeDay()` in `tradeAndPay` (daily), `RivalGroups.answerPoach` (answers).
- `Valuation.netWorth`: `exchange: PublicExchange.holdingsValue + PlayerStakes.value + VentureStakes.value`, field `NetWorth.exchange`, `investments` total. `WealthStatement` (6) shows the same.
- Rankings: `CompanyRanking.swift` has 7 `RivalGroups` calls; `MarketCompare`, `MarketMap`, `CityMarket`, `Rivals`, `RivalDeals`, `RivalAbsorb`, `CustomerActions`, `PlayerCompanyDeals` call `RivalGroups` (they are the competitors in every city market). `RivalGroups` is therefore not only an exchange part. It needs the owner's answer in PLAYER_IS_COMPANY question 13 (see open question 5).
- Goals, trophies: trophy `listed` ("Listed on the stock exchange"), `Ambitions` (1), `Trophies.swift`.
- Tutorial and coach: `MarketApp` first-visit coach; check `FeatureToursCoach`.
- Computer players: server `bot_quote` quotes shares; engine `ComputerPlayers` has no exchange symbols (checked).
- Marketplace: none.
- Tax: share income taxed in `Taxes` and `Events/PublicCompany` (underwriting fee, tax); verify before moving.

**Risk for 1.0**: medium. (1) Net worth: the `exchange` term is zero for all players, no change in 1.0 math, but golden net worth tests (`nw_cafe_*.json`) and the `NetWorth` struct fields must be reshaped (contributions list instead of fixed fields). (2) Rankings: without `RivalGroups`, city markets lose their computer competitors unless replaced by computer players of the player market (that is already the plan in stage 4). Do not park `RivalGroups` as part of the exchange. (3) The Invest app keeps `overview` and `invest` tabs; the segmented tabs and `MarketTicker` must work without the other three. (4) A company cannot be listed, so the late-game cash-out is a sale only; the large "public company" tax and underwriting rules disappear.

**Size**: about 30 files, 3,500 lines for the pure exchange (engine 1,300, app 1,500, tests 450, server 710 incl. tests) up to 6,200 lines if `CapTable`, `Shareholders`, `RivalGroups`, `PrivateEquity` are counted; they should not all go.

## 5. Parked 2: football club

**Lives**
- Engine: `Businesses/FootballModel.swift` (789: leagues, transfers, bids, monthly accounts; `FootballModel.leaguesWeek`, `monthly`, `answerBid`), the family `club` in `Businesses/SpecialFamilies.swift` (6 mentions), `Simulation/SpecialActions.swift` (41 mentions: all club actions), `Businesses/VenueItems.swift` and `Resources/venue_items.json` (stadium items), `Giving.swift` (3), `Demand.swift` (3), `Events/StockInsurance.swift` (3), `RivalStories.swift` (2), `DeskStories.swift` and `WorldWeek.swift` (several `type != "club"` filters), `SupplyMigration.swift` (2), `Employees/StaffWeek.swift` (family weight "club").
- JSON: trade `club` in `trades.json` (plus `order`), `football` block in every country in `Countries/Resources/countries.json` (league names, 37 matches), `itemcatalog.json` (7), `venue_items.json` (5), `desk.json` (5), `uniforms.json`, `tables.json`, `trade_tuning.json`, `marketing_insurance.json`, `sales_ways.json`, `supply_map.json` (3), `balance.json`, `trade_icons.json` (3), `mission_pool.json` (about 8 club and nightclub entries; keep the nightclub ones), trophy `club` in `Events/Trophies.swift`.
- Save keys: `clubs` (`StateKey.footballClubs`), `lg` (`StateKey.leagues`); company value `fm` (shared name with `CompanyKey.tradeModel`; the club uses it).
- App: `Features/Company/CompanyClub.swift` (414), hooks in `CompanyDetailView.swift` (3), `CompanySectionScreen.swift` (2), `CompanyOperations.swift` (4), `Features/Rankings/CompetitionApp.swift` (2), `Design/Art/TradeArt.swift`, `ArtLibrary.swift`, `Design/Gallery/MBSample.swift` (3).
- Art: `Resources/Content/art/trade.club.webp`; `trade.nightclub.webp` is a different trade (stays).
- Inbox: message action `club24` (bids) in `GameEngine`; inbox layout test `InboxLayoutTests` (3).
- Tests: `SpecialTradesTests`, `SpecialTradesDifferentialTests`, `SpecialModelMoneyTests`, `ModelRulesTests`, `VenueItemsTests`, `OnlineWorldTests` (app, 2), `Golden/special_trades.json`.
- Server: none (`association_clubs` are trade associations, not football).

**Hooks in**: `GameEngine` (answers, `FootballModel.leaguesWeek` in loop day 1), `MonthEnd.swift:47` (`FootballModel.monthly`), `Valuation.worth` (club value special case), `WorldWeek` market filters, `DeskStories`, `RivalStories`, `Giving` (sponsoring), `Demand`, `Trophies`, `EventRows`/inbox report keys, supply migration.

**Risk for 1.0**: low. The trade is only reachable by choosing it (opening cost 0, trade `club`). Check: `Demand`, `Giving` and `VenueItems` code paths for club-only items must not block other venues. Replacement: none.

**Size**: 2 own files 1,203 lines, about 22 hook files, 8 JSON files, 1 art file.

## 6. Parked 3: luxury showroom and vault

**Lives**
- Engine: `Businesses/Luxury.swift` (317), `LuxuryExtras.swift` (118: island retreat, castle mode), `Simulation/LuxuryAccess.swift` (96), `MarketActions.swift` (19 mentions: buy, sell, use, castle, retreat), `Businesses/PlayerInventory.swift` (13: holdings of pieces), `StaffPerks.swift` (18: luxury venues for staff events), `Property/ConstructionCompletion.swift` and `ConstructionPlan.swift` (the word "raiseLuxury" there is a building upgrade, **not** this feature; keep), `WorldAndGivingActions.swift` (4), `CityMarket.swift` (3), `ReportModels.swift` (3), `BuildingHoldings.swift` (3), `Headquarters.swift` (fame bonus `Luxury.fameBonus`), `Events/TrophiesMore.swift` (3 trophies, e.g. `lxc5` "A car collection").
- JSON: `Businesses/Resources/luxury.json` (the catalogue, 8 files mention it), `logo_catalogue.json` (3), `balance.json`, `tables.json` (4).
- Save keys: `lux` (`StateKey.luxury`), `ret56`, `offW56`, `sickW` (retreat and sick-leave counters).
- App: `Features/Luxury/LuxuryShowroom.swift`, `LuxuryVault.swift`, `LuxuryView.swift`, `LuxuryItemSheet.swift`, `LuxuryGateBanner.swift` (about 1,020 lines), `PhoneApp.luxury`, `MarketplacePlayers.swift` (9), `Features/Build/UpgradeSheet.swift` (6), `BuildingScreen.swift` (3), `MoneyPeopleActions.swift` (3), `Design/Art/ArtLibrary.swift` (24 references), `MBThumbnail.swift`, `Design/Events/Families/MBRewardEvents.swift` (8), `Core/UnlockPrompt.swift`.
- Art: `Resources/art/cells/luxury/` (31 files, 848 KB, with `manifest.json`), `Resources/Content/art/luxury.*.jpg` (14 files), `equipment.vault.jpg`; cosmetics that only use the word "luxury" or "vault" as decoration (outfits `group: luxury`, `backdrop.*vault*`, goldpack `vault`) are **not** the feature; they stay.
- Tours and films: `FilmTests+Luxury.swift` (`testLuxury`), `PopupShotsTests` (11 mentions), `Playtest/PlaytestToursTests` (12).
- Tests: `LuxuryAccessTests`, `PropertySpecsTests` (20; verify, mostly property), `PlayerInventoryTests`, `MarketTests` (13), `StoreDealsOwnerHoursTests`, `CosmeticCatalogTests`.
- Server: none of its own (`0027_marketplace.sql` mentions; cosmetic catalogue migrations use the word as a group name).

**Hooks in**
- `Valuation.netWorth`: `luxury` field (`lux` entries not owned by a company); `Headquarters` fame; `MiscWeekly.swift:15` (`Luxury.ownerWeek`, `riskChecks`); `GameEngine` loop day 0 (`Luxury.weekly`).
- Tax: benefit-in-kind rules in `luxury.json` feed company car tax (`Taxes`; verify).
- Company use of pieces: `StaffPerks` venues, `PlayerInventory.venues`.
- Marketplace: second-hand luxury items in `MarketplacePlayers` (verify).
- Inbox: `appKeys` in `InboxAndReportReads.swift` includes `luxury`.
- Level: `LevelFeature.luxury` level 24, `Gate.luxury`.

**Risk for 1.0**: low to medium. Net worth loses its `luxury` term (zero unless bought); `NetWorth.luxury` and `totalAssets` need the contribution list. Company cars and vehicle equipment (`car_lux` etc.) are separate and stay. The wealth sink at level 24 disappears: late-game money has fewer sinks (watch the balance probes `BalanceProbe`, `MasteryProbe`). Replacement: none; check `Headquarters` fame still reaches its cap without it.

**Size**: 12 own files about 2,300 lines (engine 530 plus 680 in `Luxury*` helpers inside other files, app 1,020), 45 art files (about 1 MB), 79 hook files (mostly 1 to 3 lines; `ArtLibrary` and `MarketActions` are the big ones).

## 7. Parked 4: expand abroad

**Lives**
- Engine: `Businesses/Abroad.swift` (82: options, `expand`, `regulationMonth`, `hasDesk`, `foreignCountries`), `Businesses/Expansion.swift` (45: readiness for a new city; used by mastery, verify whether it is also used for domestic locations), `CompanySetup.swift` (country choice, `banReason`; 10 mentions), `Documents.swift` (document `foreign_entity`), `Simulation/CompanyTabActions.swift` (`abroadOptions`, `expandAbroad`), `NewCompanyPlan.swift`, `StartEstimate.swift`, `TradePickerReads.swift`, `MarketOverview.swift`, `MonthEnd.swift:59` (`Abroad.regulationMonth`), `Headquarters.swift` (fame: +4 per foreign country), `Ambitions.swift` (11 mentions: `abroadShare`), `Trophies.swift` (`abroad` "First company abroad") and `TrophiesMore.swift` (`abr50`), `RivalGroups.swift` (strategy weight "abroad": rivals expanding abroad), `SaveSystem/LegacyIds.swift` (1).
- JSON: unlock row text in `Unlocks.swift`, `tables.json` (3: the foreign entity document), `country_events.json` (17 mentions; most are normal country news, not this feature), `decisions.json` `d_export_trial` (a foreign distributor; verify it is not tied to subsidiaries), `trades.json` blurbs mentioning abroad (4).
- Save keys: head office desks `office` with key `cd_<country>`; a company's `countryCode` differs from `homeCountryCode`.
- App: `Features/Company/ExpandAbroadView.swift`, `Features/Company/EntityAbroad.swift`, `EntityExpansion.swift` (the "Grow" ladder that mentions abroad and franchise), `Features/Market/MarketData.swift` (2: country rows with "can expand here"), `Features/World/WorldCountries.swift` (6), `Design/Navigation/NavigationRoutes.swift` (2) and `NavigationHomes.swift` (1), `Features/Root/CompanyRouteDestinations.swift` (2), `Core/TestHookRunner.swift`, `Core/UnlockPrompt.swift`, `Features/Founding/FoundCompanySummary.swift`.
- Tests: `AbroadComplianceTests`, `OwnershipExpansionTests`, `LevelGatesTests` (8), `MasteryTests`, `MasteryProbe`, `CompanyCountryRulesTests`, `PlayerMarketBuyTests`.
- Server: none; `supabase/tests/market_competitors.sql` (2).
- Art, tours: `ScreenShotsStage8a` (2), `Playtest/PlaytestReworkTours` (3).

**What stays**: countries and their tax and labour rules (the player's home country picks them), foreign currencies and exchange rates (`ExchangeRates` is currency drift, **not** the share exchange), city market data. Only "open a subsidiary in another country" is parked. Question 5 of `PLAYER_IS_COMPANY.md` asks whether businesses abroad stay; this plan assumes they are parked.

**Hooks in and risk for 1.0**: **high for the trade ladder.** `TradeUnlocks.feature(for:)` returns `.abroad` for every trade with opening cost above 1,500,000: `salmon` (2,000,000), `shipping` (3,000,000), `power` (3,000,000), `insco` (5,000,000), `airline` (20,000,000), `bank` (20,000,000), `oilgas` (60,000,000). With Abroad removed they have no gate. Options: gate them by `bigTrades` (level 18), by a new level, or park them with energy and finance. Also the unlock text "open the largest trades such as airlines and oil and gas" must move. `Headquarters` fame loses its per-country bonus (small). The trophy ladder and `Ambitions` lose one ambition.

**Size**: 7 own files about 650 lines, 27 hook files, mostly one or two lines.

## 8. Parked 5: franchising

**Lives**
- Engine: `Businesses/Franchising.swift` (85), `FranchiseBrands.swift` (about 460; brand listings, locks), `FranchiseStandards.swift`, `PlayerDeals.swift` (franchise applications **and** company sale listings; split needed), `Simulation/FranchiseActions.swift` (61), `PlayerDealsActions.swift` (franchise half), `Businesses/BrandPapers.swift` (4), `StaffPerks.swift` (4), `SupplyDeals.swift` (5), `RivalAbsorb.swift` (11), `Events/CompanySale.swift` (6), `Simulation/PlayerCompanyDeals.swift` (7), `RealRulesActions.swift` (7), `AccountingReads.swift` (8), `Events/TrophiesMore.swift` (trophy ladder `fr`: first franchisee, five, 25, 100 units).
- JSON: `Businesses/Resources/franchise_brands.json`, `tables.json` (6), `trades.json` (franchise flags), `mission_pool.json` (family-level entries; verify), `Features/Gallery` samples.
- Save keys: `fbApps` (applications), `pfb` (own brands), `fbLock`, `fbIrr`; company values `fr` (franchisor) and `franchise` (franchisee), flag `fran` read by `Abroad.options`.
- App: `Features/Franchise/CompanyFranchise.swift` (about 900 lines), `FranchiseBrandsView.swift`, `PlayerDealsViews.swift` (franchise and sale views, split needed), `CompaniesForSale.swift` (15 franchise mentions; this is also the company sale list, core), `EntityExpansion.swift` (17), `GroupAddMenu.swift` (4), `GroupEntityDeals.swift`, `GroupEntityPage.swift`, `Core/Online/PlayerDealsService.swift` and `SupabasePlayerDealsService.swift`, `OnlineSession.swift` (4), `Core/TourWorld.swift` (12), `Design/Icons/MBIcon.swift` (4), `Design/Chat/MBTalk.swift` (4), `Root/CompanyRouteDestinations.swift` (3).
- Unlock: `LevelFeature.franchise` (level 20), `-showcase-empire` test hook adds a franchise.
- Tours and films: `FilmTests7CH.swift` (`testF7CH01_FranchiseMap`), `ScenarioTests` (21 mentions), `DeterminismSavesDatesTests` (14), `RealRulesTests` (11).
- Tests: `FranchiseStandardsTests`, `FranchiseStepsTests`, `PlayerDealsTests` (50), `ScenarioTests`, `LevelRewardsTests`, `ExploitSurfaceTests`, `EconomyExploitTests`, `KnobChangeTests`.
- Server: `0054_player_franchises.sql` (`franchise_listings`, `franchise_applications`, 201 lines), bots in `0072_bot_companies.sql` (10), world reset and `manual` scripts.

**Hooks in**: `GameEngine` (`Franchising.handlesAnswer`), `RivalAbsorb` (rivals buy franchise units), `CompanySale` and `PlayerCompanyDeals` (a franchisee company changes owner), `Abroad.options` (excludes franchisees), `AccountingReads`, `StaffPerks`. Marketplace and sale lists share `PlayerDeals`.

**Risk for 1.0**: medium. The business-sale flow (`PlayerDeals.companyListing`, `playerSaleUntil`) is core and shares the file; the split must be done first. Franchise trophies disappear. The player market already offers multi-location chains (`chain`, level 19), so growth still has a path. Without franchising, "royalties and brand standards" (plan question 11) are not needed in 1.0.

**Size**: 16 own files about 4,800 lines (engine 1,830, app 2,390, tests 380, server 200), 66 hook files; about 1,000 of those lines are the sale half that must stay.

## 9. Parked 6: auctions

**Lives**
- Engine: `Simulation/AuctionRules.swift` (106), `Simulation/BoxMoney.swift` (11), `Events/CompanySale.swift` (6, "auction" of companies; verify), `OnlineLogic/ConflictVoice.swift` (7), `OnlineLogic/LiveCadence.swift` (`auctions` cadence).
- JSON: `Features` unlock row (level 8); the artifacts (`Content/artifacts/artifacts.json`) are collectibles that come from boxes and stay; `decisions.json` (4; verify, probably ordinary bidding text); `industrial_items.json`, `itemcatalog.json` (words only).
- Save keys: `aucHold` (cash held in bids, read by `GameState.accountHeldInBids`), cash held in `Valuation.NetWorth.heldInBids`.
- App: `Features/Auctions/AuctionsApp.swift` (141), `Core/Online/SupabaseAuctions.swift` (62), `AuctionMock.swift`, **plus the store service stack that carries auctions**: `StoreSession.swift` (29 mentions), `StoreVault.swift` (19), `StoreService.swift` (16), `Core/Purchases/PurchaseManager.swift` (14), `Core/GameStore.swift` (14), `Features/Season/SeasonModel.swift` (14), `Features/Store/BoxHaul.swift` (8), `Features/Admin/AdminModel.swift` (6), `Features/Marketplace/MarketplaceApp.swift` (10: the Auctions tab), `PhoneApps.swift` (`PhoneTab.auctions`, `PhoneTab.requested` `.auctionListing`, deep link `app:auctions`). **These Store files are being changed by the Store, Profile and Cosmetics helpers right now. Do this feature last and re-map first.**
- Art: `Resources/art/cells/products/auction_listing.jpg` (product art for a "listing" product, probably unrelated; verify).
- Tours and films: `FilmTests+Auctions.swift` (21), `FilmTests+Online.swift` (6), `Playtest/PlaytestReworkTours` (6).
- Tests: `AuctionRulesTests` (109), `App/LedgerTests/SupabaseAuctionsTests` (24), `OnlineLiveTests` (13 to 20 mentions), `OnlineActionsTests` (8), `EconomyExploitTests` (18), `RulesAndPrizesTests`, `FounderEditionTradeTests` (10), `SeasonTwoAndAccountTests`, `CardCatalogTests`, `LevelGatesTests`.
- Server: `0007_gold_auctions.sql` (`auctions`, `auction_bids`, `auction_notices`, and the gold/artifact tables in the same file: **not** all auctions), `0020_cash_auctions.sql` (`list_artifact`, `place_bid`, `auctions_snapshot`, fees and increments), `0048_auctions_open.sql` (187: bot bidders, `private.auction_ticks`), `0066_auction_holds.sql`, `0086_online_trust.sql` (`auction_cash_check`), push triggers in `0025_device_tokens.sql` (`push_on_bid`, `push_on_auction_notice`), account delete `0033`, live feed `0067`; tests `supabase/tests/auctions_open.sql` (84), `online_rules.sql`, `account_delete.sql`.

**Hooks in**
- `Valuation.netWorth`: `heldInBids` term.
- Level: `LevelFeature.auctions` (level 8), `PhoneTab.feature`.
- Store and Season: a bundled cosmetic or artifact can be sold only through an auction; check `StoreVault` for "list artifact" actions in the Cabinet or Profile screens (trophy shelf, Wardrobe).
- Marketplace: the Auctions tab; PLAYER_IS_COMPANY marketplace design (buy and sell between players) is separate and stays.
- Goals/missions: none seen.

**Risk for 1.0**: medium. Artifacts can no longer be sold, only collected and shown on the trophy shelf. The unlock text for level 8 reads "sell your artifacts or bid on other players' pieces"; the level goes empty. Server: the auction tables live in the same migration as the gold wallet (`0007`), so shelving needs table-level moves, not file-level. Server bots and push triggers must stop.

**Size**: 12 own files about 3,300 lines (server 1,320, app 1,100, tests 480, engine 430), 115 hook files (mostly the store stack).

## 10. Parked 7: AirStay short-term rentals

**What the code shows (verify with owner, question 2)**
- The phone app `PhoneApp.airStay` (`Features/AirStay/AirStayApp.swift`, 903 lines with its art) lists `PlaceMarket.Offer` rows: premises that a company can rent (offices, shops, retail), with rent per month, desks and square metres, and a "franchise unit can start here" note. It is the premises market, written for the buyer side. Nine photos `Assets.xcassets/AppPhotos/airstay-*` are its pictures.
- The unlock row `FeatureUnlocks.table` (level 22) says "rent out rooms and homes to guests"; the hint says "List a room and set its price". No engine code creates guest stays (searched for guest, short stay, nightly). `Businesses/PlaceMarket.swift` and the Property module hold the real rental model, and `resrent` and `comrent` are ordinary landlord trades.
- Entry points: `EquipmentKit.swift` (`openApp(.airStay, ...)`), `GameStore.AppRequest.airStay(companyID:)`, `UpdateBadges.swift`, `CompanyOperationsSheets.swift`, `CompanySetupScreen.swift`, `Founding/CompanyFounding.swift`, `FranchiseBrandsView.swift`.

**Lives**: UI `AirStayApp.swift`, art (9 imagesets and `StayPhotos`), `FilmTests+AirStay.swift`, `FeatureToursFlows` (2), `ScreenShotsApps`, `AccessibilityAuditTests`; engine `Gates.swift` (`Gate.airstay`), `Unlocks.swift`, `InboxAndReportReads.appKeys`; tests `LevelGatesTests`, `Playtest/PlaytestBot`; icon and accent registries (`MBIcon`, `MBGlyph`, `MBAccent`, `MBAppIcon`, `MBGallery`, `StatesGallery`). No JSON, no save keys, no server.

**Risk for 1.0**: **high if parked as the app**: companies could not rent premises from the market (stage 4 and the "rent between players" decisions need it). If only the idea of guest rentals is parked, nothing needs to move: rename the app (for example "Places") and move its unlock earlier or to the start, and drop the guest wording from the unlock table. Plan: question 2 decides.

**Size**: 11 own files about 930 lines, 28 hook files.

## 11. Parked 8: energy and commodity markets

Two different things share the code:

- **A. The player-facing markets**: the price board tab, the ticker, commodity instruments on the exchange (`com:` rows: crude oil, fuel, building materials, salmon, electricity), the company energy page, and the two energy trades `power` (renewable producer) and `oilgas`.
- **B. The cost index**: `EnergyMarket.step` and `CommodityMarket.step` run every week in `WorldWeek.economy` and move `Economy.power`, `.oil`, `.fuel`, `.materials`, `.freight`. `SupplyCatalogue` multiplies the **electricity line of every trade** by `EnergyMarket.costFactor`; `Markets.swift` ties the simulated energy stock to `economy.oil`; `m_energy_crisis` and `m_energy_cheap` events and `d_energy_contract` read it. This index is part of how all companies' costs drift. It stays, but as a plain "input cost index" with no market, no player supply cap and no names (question 6).

**Lives (A, parks)**
- Engine: `Businesses/EnergyModel.swift` (362: model of the energy trades), `Businesses/EnergyMarket.swift` (155: demand, supply, player plants `playerSupplyCap`), `Businesses/CommodityMarket.swift` (97), `Simulation/SpecialActions.swift` (19 energy mentions), `SpecialFamilies.swift` (family `energy`; 6), `FinanceItemBases.swift` (8) and `FinanceItems.swift` (6) (finance items based on energy price; verify), `MarketEvents.swift`, `Reviews.swift`, `FranchiseBrands.swift` (2), `ItemTradeGroups+Finance.swift`, `Simulation/MarketPriceActions.swift` (`commodityPrice`), `Businesses/PublicExchange.swift` (commodity instruments, `commodityPrefix`).
- JSON: trades `power`, `oilgas` (and `fuelstation` buys fuel: stays), `supply_map.json` (power line for all trades: stays; producer lines for energy trades: park), `equipment_brands.json`, `desk.json`, `events_pack.json` (30 mentions; mostly weather and power-cut events that are ordinary), `country_events.json` (16), `mission_pool.json` (about 8 power and oilgas entries, plus "energy" family entries), `trade_icons.json` (7), `Golden/supply_kinds.json`, `Golden/special_trades.json`.
- Save keys: `emkt` (market snapshot and history `x`), `cmx` (`CommodityMarket.key`), `Economy` fields (stay).
- App: `Features/Market/ExchangePrices.swift` (price board), `Features/Market/MarketTicker.swift` (energy items), `MarketApp.swift` tab `prices` and `tickerTap` branch, `Features/Company/CompanyEnergy.swift` (about 380 lines), `CompanyDetailView` (2), `CompanySectionScreen` (2).
- Art: `trade.power.webp`, `trade.oilgas.webp`, `trade.fund.webp` is the investment fund trade (separate, stays unless question 3 says otherwise).
- Tests: `EnergyMarketTests`, `CommodityExchangeTests`, `SpecialTradesTests`, `SpecialTradesDifferentialTests`, `FinanceItemsTests`, `SupplyCatalogueTests` (3), `MoneyScalingTests` (3).
- Server: `0031_supply_players.sql` and `0104_player_market_base_prices.sql` carry energy goods in the supply lines (stay: they are base prices of ordinary goods); exchange instruments `com:` in `0060` (parked with the exchange).

**Hooks in**: weekly `WorldWeek.economy` (calls both steps; becomes a core cost index), `SupplyCatalogue` power line, `Markets` simulated energy stock, `Valuation.tradeMultiple` (family `energy` gets multiple 5), `WorldWeek.newMarket` scales rivals for family `fin` and `energy`, `Trophies` (`oil` "Black gold"), `Ambitions` (3).

**Risk for 1.0**: medium. The giant trades are gated by Abroad (section 7). If the cost index is kept, costs behave as today. If it is removed with the market, every trade's electricity and fuel cost becomes flat: simpler, but changes balance; recalibrate (`BalanceAuditTests`, `BalanceProbe`). Needs the two energy trades to leave `trades.json` and `supply_map.json` producer lines to be split.

**Size**: 7 own files about 1,270 lines, 43 hook files; most JSON mentions are normal electricity or fuel costs and stay.

## 12. Parked 9: lawsuits and big crisis events

The owner list is short; this map proposes a precise boundary so helpers do not guess (question 9).

**Proposed parked content**
- Lawsuits: `Businesses/Lawsuits.swift` (about 250: `begin`, `resolve`, `lose`, `weekly`, `answer` for message action `sue16`, legal debts `LegalDebts` key `legal`), the event `g_lawsuit` in `Events/Resources/events.json`, **and its entry in every trade's `ev` list** (54 mentions in `trades.json`), `StrategicDecisions`/`StrategicDecisionsCorporate` lawsuit options (verify), `Aftermath.swift`, `AftermathTriggers.swift`, `Simulation/AftermathQueue.swift` (follow-up events after a lost case: insurer reprices, relapse, headhunt, inspection), `Events/Misconduct.swift` (372; verify scope), `Businesses/Cyber.swift` (287; ransomware and attacks, verify whether it counts as crisis), insurance category `liab` events (21 events carry `cat: liab`, a hook into insurance).
- Big crises: events with severity 3 or macro shocks. In `events_pack.json`: `p_ransomware`, `p_fire_small`, `p_covid_style` (sev 3), `m_recession`, `m_energy_crisis`, `m_stock_crash`, `m_trade_war`, `m_rate_shock`, `m_inflation_spike` and the other `m_*` macro events (24 macro events), country crises in `country_events.json`.
- Proposed **not** parked: ordinary incidents (breakdown, inspection, fine, theft, power cut), the weekly economy phases (boom, steady, slowdown, recession in `WorldWeek.economy`), and the crime and conviction system (`Simulation/Justice.swift`, `IllegalRoutes.swift`, `World/RecordScreen.swift`, `ShadowScreen.swift`, server `0012_convictions.sql`), which belongs to the world and election features. Owner to confirm.

**Lives**: engine as above; message action `sue16` in `GameEngine`; save keys `court16` (open cases), bills key `legal`, company values `law` (lawyer) and insurance flags `ins.liab`; app `Design/Events/Families/MBLawEvents.swift` (11), `MBDecisionEvents.swift` (1), `Features/Staff/ManagerSheet.swift` (3), `Features/Phone/` insurance app text (the unlock row "cover your companies against fire, theft and lawsuits"); tests `AftermathTests`, `ChainsAndStreaksTests` (14), `InboxReportsGoalsTests` (9), `RequirementsAndSettlementTests` (3), `CustomersCompetitionTests`, `MisconductTests`, `IllegalRoutesTests`; server none of its own.

**Hooks in**: `GameEngine` loop day 3 (`Lawsuits.weekly`, `Cyber.weekly`, `Aftermath.weekly`), `EventEngine` pool, insurance (`Incidents.loss` pays out by category), `SpecialEvents`, `EventRows` (2), `Cyber` (5), `Insurance` app text, `law` firm trade (`trades.json` `law`, `professional_services.json`: legal services sold to other companies; the trade stays), `Trophies`.

**Risk for 1.0**: low to medium. The game gets calmer and less risky: insurance loses its "lawsuit" cover reason, so the Insurance app text and level row must change; fewer reasons to hire a lawyer or buy cover. Check the `Incidents.loss` path stays for fire and theft. Wealthy players lose one big downside; the "big crisis" cut may make late game too easy (balance probes).

**Size**: about 14 own files 2,800 lines (including justice and shadow screens if the owner includes them; about 1,600 without), 36 hook files, about 85 JSON entries.

## 13. Hooks across features: one table

| Where | Parked features it names | What to do |
|---|---|---|
| `GameEngine.runWorldProcesses` (weekly) | football, luxury, ventures, pitch, lawsuits, aftermath, brokerage (stays), energy, commodity | registry call `features.weekly(day)` |
| `GameEngine.tradeAndPay` (daily) | exchange (`runExchangeDay`) | registry call `features.daily` |
| `GameEngine` message answers | club24, franchise, ventures, rival groups, sue16 | registry answer handlers keyed by action id |
| `MonthEnd.closeMonth` | football monthly, abroad regulation | registry `features.monthly` |
| `MiscWeekly` | luxury | registry |
| `WorldWeek` | energy and commodity steps, `type != "club"` filters | cost index stays; filters move into the club module |
| `Valuation.worth` and `netWorth` | club value, startup value, luxury, exchange, bids, venture stakes | `NetWorth` gets `contributions: [id: value]`; parked modules add theirs; core reads none by name |
| `Headquarters` fame | luxury, abroad | registry fame bonus |
| `CompanyRanking`, `MarketCompare`, `MarketMap`, `CityMarket`, `Rivals` | `RivalGroups` | not parked with the exchange; decide with question 5 |
| `Trophies`, `TrophiesMore`, `Ambitions` | abroad, club, oil, listed, founder, exit, franchise ladder, luxury ladder | trophies become module-supplied lists |
| `Unlocks.swift` (`LevelFeature`, `table`, `startingFeatures`, `TradeUnlocks`), `Gates.swift` | auctions, franchise, airStay, abroad, luxury, invest, exchange, ventures | enum becomes string ids plus registry rows; trade gate rule re-pointed |
| `LevelRewards`, `level_rewards.json` | none named (outfits by name only) | check levels 8, 20, 22 to 24 for gap fillers |
| Goals (`PlayerGoals`, `GoalClaims`), tutorial (`Tutorial.swift`, `FirstRunTutorial`) | none found | none |
| Coach marks (`MarketApp` first visit, `FeatureToursCoach`) | exchange, prices | follow the tab |
| Season missions (`mission_pool.json`) | startup 20, football 8, energy 8, fund 6 | split into packs |
| Inbox (`InboxAndReportReads.appKeys`, `EventRows`, message actions) | luxury, airStay, club, lawsuit | appKeys from registry |
| News and stories (`PlayerNewsRules`, `DeskStories`, `RivalStories`, `desk.json`, server `news_feed`, live feed) | club, startup, exchange items | content packs; server news types |
| Computer players (`ComputerPlayers`, server `bot_*`) | none in engine; server bots touch startups, exchange, auctions, franchises (`0017`, `0046`, `0048`, `0072`, `0074`) | shelve with each server feature |
| Marketplace (`MarketplaceApp`, `PlayerMarket`) | auctions tab, luxury items, franchise sale | tab list from registry |
| Tax (`Countries/Taxes.swift`, `PublicCompany`, luxury benefit in kind) | exchange, luxury | verify before moving |
| Phone app list (`PhoneApp`, `PhoneSection`, `PhoneTab`, glyph, accent, icon registries, help text, update badges) | startups, luxury, airStay, auctions tab, market | app modules from registry |
| App routes (`GameStore.AppRequest`, `NavigationRoutes`, `CompanyRouteDestinations`, `MarketRoute`) | airStay, abroad, venture, pitch, stock | route enums open; parked routes from modules |
| Art lookups (`ArtLibrary`, `TradeArt`, `MBThumbnail`) | luxury (24), club, startup | art registry per module |
| Test and tour tools (`TestHookRunner`, `TourWorld`, Gallery) | all | leave the release target |

## 14. The recommended parking mechanism

### 14.1 The three candidates, compared for this codebase

| | (a) Packages and folders per feature, joined by one registry per side | (b) `#if FEATURE_X` conditions | (c) Move to branches |
|---|---|---|---|
| Not in the released app | Yes, by construction: the module is not linked and its folder is not in the target. Type names, enum cases and strings of parked code cannot be in the binary. | Only for code inside the `#if`. JSON and art in `Resources` are not touched by `#if`. Enum cases and switch cases must be wrapped too, or their names stay. | Yes (nothing in main). |
| Cheap to reconnect | Add the package to the lab or release spec and one line to the registry file. Code is compiled and tested every day in the lab build, so it does not rot. | Define a flag. But 9 flags give 512 combinations that nobody tests; some will not compile. | Expensive: the core moves fast (account model, stage 1 to 7 rewrites, new design layer); a branch cut now will not merge cleanly in six months and is never built by CI. |
| Work now | High but one-off: build the seam (hook points), then move files. About 300 call sites become registry calls, closed enums become string ids. | Medium: about 300 `#if` blocks in shared files, plus `#if` in switches. | Low: delete and keep a branch. |
| Code quality (the owner wants clean App Store code) | Best: core has no mention of parked features. | Worst: every shared file gets noise. | Best for main, but the branch has the dead weight. |
| JSON and art | Natural: each package has its own `Resources`; the app adds parked art folders only in the lab target. | Needs a separate mechanism anyway. | Natural. |
| Tests | Per-feature test targets, run on demand. Core tests run without them. | One test target compiled in several modes. | Tests live on the branch. |
| Repo secrecy | Code stays in the public repo (unless the parked packages move to a private repo, question 1). | Same. | Branch is public as well unless the repo is private. |

**Recommendation: (a)**, with one rule: no `#if` in feature code. Use (c) only for the Startups app (deleted): tag it, do not keep a branch.

Why not (b): it does not keep JSON, art or enum case names out of the bundle, it hides 512 untested builds, and it dirties the shared files the owner wants clean.
Why not (c): "cheap to reconnect" fails by drift, and it gives no compile check while parked.

### 14.2 The shape

Engine (Swift packages):
- `native/Engine` stays and is the **release** engine: no parked target, no parked JSON, no parked tests.
- New `native/EngineParked/Package.swift` (depends on `../Engine`): one library target per feature: `ParkPitch`, `ParkExchange`, `ParkFootball`, `ParkLuxury`, `ParkAbroad`, `ParkFranchise`, `ParkAuctions`, `ParkGuestStays` (only if question 2 says so), `ParkMarkets` (energy and commodity markets), `ParkCrises` (lawsuits and crises). Each has its own `Resources/` (content pack) and its own test target. One product `ParkedEngine` lists them.
- Seam in `GameCore` (new file group `FeatureSeam/`): `protocol GameFeature { id; unlockRows; weekly(day:); daily; monthly; answer(actionID:); netWorthContributions; fameBonus; trophies; contentPack }` plus `FeatureRegistry` (a plain array handed to `GameEngine` at start; empty in release). Closed enums become string ids with a registry lookup: `LevelFeature` (to a struct), `Gate`, the Invest `MarketUI.Tab`, `MarketRoute`, `PhoneApp`, `PhoneTab`, `AppRequest`. The core calls the registry; it never names a parked symbol.
- Choosing what is linked is done by **package selection**, not by an environment variable: SwiftPM caches the manifest result and an environment variable change is not noticed reliably. Release and lab are two different package sets, so nothing can be selected by accident.

App:
- New source folder `native/App/Parked/<Feature>/` (screens, art, assets) outside `native/App/Ledger`.
- `project.yml` gets a second app target `LedgerLab` (bundle id different, name "Ledger Lab", TestFlight internal only): sources `Ledger` plus `Parked`, dependencies `LedgerEngine` plus `ParkedEngine`. The release target `Ledger` keeps today's sources minus the test and tour tools (14.6).
- App seam: `Ledger/Registry/AppModules.swift` defines `protocol AppModule { id; phoneApp; tabs; routes; summaries; unlock rows }` and `static let all: [AppModule] = []`. The lab target excludes that file and includes `Parked/AppModules.swift` with the same symbol and the real list. Same trick for the engine side: `GameFeatures.all`. No `#if` anywhere.
- CI: every engine push builds `which=build` for both targets (the parked one is the early warning for rot); nightly runs the parked test targets on Linux (`swift test --package-path native/EngineParked`).

### 14.3 JSON content and art kept out of the bundle

- Pack format: each parked package has `Resources/pack/<file>.json` next to the file it extends. The loader (`ContentStore` in `GameCore`) loads the core file and merges packs from registered features by id: `{ "add": {"trades": {"club": {...}}, "order": ["club"]} }`, `{ "append": {"trades.*.ev": ["g_lawsuit"]} }`, `{ "remove": ... }` is never needed. Arrays that are lists of ids (trade `ev`, unlock rows, mission pool, trophies, supply lines, `order`) use `append`.
- A one-time splitter script (work piece J) reads per-feature id lists and writes both the cleaned core file and the pack files from the current JSON. This avoids nine helpers editing `trades.json` at once and keeps ids unchanged.
- `ContentValidationTests` runs twice: core only (must pass with no pack) and core plus all packs (must pass; this is the parked CI job).
- Art: parked art moves from `Resources/Content/art` and `Resources/art/cells/luxury` to `Parked/<Feature>/Art`. The release target never lists those folders. The art loader already falls back to a symbol when a picture is missing, so no code path breaks. Asset catalog entries (`AppPhotos/airstay-*`) move to a parked asset catalog.
- Words that only look like parked features (for example cosmetics named "vault" or "luxury", outfits, the trade `nightclub`, `raiseLuxury` building upgrades) are not moved; the leak guard has an allowlist for them.

### 14.4 Saves

- No version bump and no migration: `rest` is an open dictionary. Parked modules read their key with a default (`s.rest[key] ?? .object([:])`) and create it on first use. Keys stay as listed per feature (`xch`, `ven`, `pit`, `lux`, `clubs`, `lg`, `fbApps`, `pfb`, `court16`, `emkt`, `cmx`, `aucHold`, `founded`, `founder`).
- Company value bags (`fr`, `franchise`, `law`, `fm`) are read through the module, never by core code.
- New 1.0 saves never contain those keys, so a later update that returns the feature starts them fresh and old saves load unchanged.
- The one risk is a saved company of a parked trade type (`club`, `power`, `oilgas`): the trade does not exist in release content. 1.0 never creates one (no pack, no picker row), and the world reset removes old ones. A test should load a golden save with one such company and prove the game still runs (companies of unknown type are skipped today by `guard let bd = data.catalog[...]`).
- `NetWorth` and `Valuation` stop having named parked fields: use contributions keyed by module id.

### 14.5 Server

- Rule: the released client must not be able to see parked tables or call parked functions. PostgREST serves only schema `public`.
- Startups: drop tables, functions, cron entries and test in one new migration (no data worth keeping after the December world reset); rewrite account delete (`0033`) so it no longer touches them.
- Parked features: a new migration per feature moves tables to a schema named neutrally (`shelf`, not exposed in `config.toml`) with `alter table ... set schema`, drops the public functions and removes jobs and push triggers from the scheduler (`private.run_due_jobs` registration). The original function text stays in `supabase/parked/<feature>/restore.sql`, with a matching `shelve.sql`. Reconnecting is `restore.sql` as a migration. This also hides names from the generated REST schema listing.
- Tests: `supabase/tests/*.sql` for parked features move to `supabase/parked/<feature>/tests/` and run in a separate CI job after `restore.sql`. The default job proves the shelved database passes the remaining tests.
- Order: use the planned December world reset (`SERVER_RESET_STEPS.md`) as the moment to shelve; tables are empty then.
- Join traps: `0007_gold_auctions.sql` holds auctions **and** gold wallets and artifacts; `0005_joint_ventures` is not parked; `0033_account_delete.sql`, `0034_security_fixes.sql`, `0067_live_feed.sql`, `0069_write_once.sql`, `0086_online_trust.sql` each mention parked tables; the shelving migration must replace those functions.
- Client: `Supabase*` service files for parked features move with their module; the shipped client never calls a parked name, so nothing leaks to the server logs either.

### 14.6 Tools out of the shipped app

Move to a `Tools` source folder compiled only in `LedgerLab` and in CI test builds: `Features/Gallery/*`, `Design/Gallery/*`, `Core/TestHooks.swift`, `TestHookRunner.swift`, `TourWorld.swift`, mock services (`MockAdmin`, `JointVentureMock`, `AuctionMock`, ...), `ledger://test` URL handling. The `-ui-open` route list and README hook table apply to the lab target. UI tests and tours run on the lab target. Without this step the release still carries the names `startups`, `app:auctions`, `-showcase-empire` and the sample screens for every feature.

### 14.7 The leak guard

A script `native/tools/ci/leak-guard.py`, modelled on `legacy-names.py` and `design-guard.py`, with data in `native/tools/ci/leak-terms/<feature>.txt` (one distinctive term per line, with a kind: `symbol`, `text`, `file`, `server`). Two modes:

1. **Source mode** (Linux, seconds, runs in the `design-guard` job): scans `native/Engine`, `native/App/Ledger`, `supabase/migrations` after the last shelve migration for any term in a path that is not a parked folder. Catches mistakes at push time.
2. **Bundle mode** (Mac job, release configuration build of the `Ledger` target for the simulator): takes the built `Ledger.app` and checks
   - the file list of the bundle (including `LedgerEngine_*.bundle` resource folders and `Assets.car` contents via `assetutil --info`) against file-name patterns (`luxury.*`, `trade.club.*`, `airstay-*`, `franchise_brands.json`, `luxury.json`);
   - every JSON, plist and text file in the bundle for text terms (user-visible names such as "Expand abroad", "Football club", "AirStay", "Luxury showroom", ids such as `club24`, `sue16`, `fbApps`);
   - the main executable with `strings` and `nm` (type names, enum case names and Swift reflection strings stay in a release binary) for symbol terms (`PublicExchange`, `FootballModel`, `Franchising`, `LuxuryVault`, `Lawsuits`, `EnergyModel`, `PitchWorld`, ...);
   - the linked module list (`-Xlinker -map` output or `otool -L` plus the package product list) for `Park*` modules;
   - the Info.plist and entitlements.
3. **Term lists are generated, not typed**: `native/tools/ci/leak-terms-gen.py` extracts from each parked package its type names, public function names, JSON ids, string literals longer than 12 characters and asset names, minus a hand-kept allowlist of words shared with core (`club` as a word, `vault`, `luxury` as outfit group, `startup` in "start-up cost", `exchange` in currency exchange). The generated files are committed so a reviewer sees changes.
4. **The guard proves itself**: the same script runs in bundle mode on the `LedgerLab` build and must report hits for every enabled feature; zero hits there means the lists are broken.
5. **Server mode**: after the shelve migrations, a SQL test lists objects visible to `anon` and `authenticated` in schema `public` and fails when a name from `leak-terms/*.txt` of kind `server` appears.

Scope: the guard proves the app bundle and the visible server surface. It cannot prove that no player can infer a feature from marketing text or the App Store page.

## 15. Order of work and parallel pieces

Rule: one helper per row; rows in the same wave touch disjoint files. Shared files (the engine loop, `Unlocks`, `Valuation`, `PhoneApps`, `GameStore`, `MarketApp`, JSON files) are touched only by the seam and splitter pieces.

**Wave 0 (start now, no conflict with the running helpers, files only in new places or in `supabase/`)**
- **S: server shelving scripts** (`supabase/parked/**`, new migrations drafted but not numbered or applied, server tests split plan). Needs only `supabase/`. Size: L.
- **G: leak guard tooling** (`native/tools/ci/leak-guard.py`, `leak-terms-gen.py`, workflow job, the term lists from this document). Needs new files and one workflow edit. Size: M.
- **Q: owner questions** answered (section 16), especially 1, 2, 5, 7, 9.

**Wave 1 (after the Store, Profile, Cosmetics, Companies, Market, Phone and Design branches merge; re-map first)**
- **A: delete Startups** (section 3): engine, app, server migration, trade, missions, tours. Touches few shared lines; do it before the seam so the seam has less to carry. Size: M.
- **E: engine seam** (`GameCore/FeatureSeam`, registry hooks in `GameEngine`, `MonthEnd`, `MiscWeekly`, `WorldWeek`, `Valuation`, `Headquarters`, `CompanyRanking`, `Trophies*`, `Ambitions`, `Unlocks` and `Gates` become registry driven, `NetWorth` contributions, content merge loader). Adapters stay inside the current files at first so everything keeps compiling. Size: L. Only this helper edits those engine files.
- **P: app seam** (`AppModule` registry, `PhoneApp`, `PhoneTab`, `PhoneSection`, `AppRequest`, `NavigationRoutes`, `MarketUI.Tab`, `MarketRoute`, glyph/accent/icon registries, `UpdateBadges`, `UnlockPrompt`, art registry, tools moved to a `Tools` folder, second app target `LedgerLab` in `project.yml`). Only this helper edits those app files. Size: L. E and P touch disjoint trees and can run together.
- **J: JSON splitter** (one script, run once, commits the cleaned core JSON and the pack files for every feature; also runs `ContentValidationTests` in both modes). Needs the merge loader from E. Size: M.
- **R: re-gate the big trades and fill empty levels** (`TradeUnlocks`, `FeatureUnlocks.table`, level rewards) after question 7 and 8. Size: S. Run inside E's branch to avoid a second edit of `Unlocks.swift`.

**Wave 2 (eight helpers in parallel; each owns only its feature folder, its package and its tests; no shared files)**
- **F1 Pitch and ventures** (package `ParkPitch`; engine `Ventures` target moves in; Invest app tab content). Size: M.
- **F2 Exchange** (package `ParkExchange`; includes the split of `Shareholders` and `PlayerDeals`' stock parts only if question 4 says so). Size: L.
- **F3 Football** (`ParkFootball`; includes `countries.json` `football` blocks, `club` trade, `VenueItems` split). Size: S.
- **F4 Luxury** (`ParkLuxury`; art folders). Size: M.
- **F5 Abroad** (`ParkAbroad`; `Abroad`, `Expansion` split check, screens). Size: S.
- **F6 Franchising** (`ParkFranchise`; first split `PlayerDeals` so company sale stays in core). Size: L.
- **F7 Markets: energy and commodities** (`ParkMarkets`; keeps the cost index in core; moves `EnergyModel`, trades `power` and `oilgas`). Size: M.
- **F8 Lawsuits and crises** (`ParkCrises`; event pack, `Aftermath`, `Lawsuits`; trade `ev` lists via pack). Size: M.

**Wave 3**
- **F9 Auctions** (`ParkAuctions`): last, because it sits inside the Store service files; re-map after the Store branches merge. Size: M.
- **F10 AirStay**: no work if question 2 is answered "keep premises renting"; then only rename and unlock text (piece R). Otherwise a guest-stay design is its own project.
- **T: shared tests and goldens**: `BalanceAuditTests`, `MoneyScalingTests`, `ScenarioTests`, `DeterminismSavesDatesTests`, `Playtest/*`, `LevelGatesTests`, `UnlockGatesTests`, golden net worth files, `film-list.txt` and tour lists in `native-tours.yml`. One helper, after the feature pieces. Size: M.
- **V: release gate**: two-target CI (`which=build` for both), parked tests job (Linux), leak guard on the release build, parked server job. Then update `README` and `context/HANDOFF.md` and add `release` and `lab` entries to `level3-refs.txt` handling. Size: S.

Effort scale: S under 2 days of one helper, M 2 to 5, L 5 to 10. The seam pieces (E, P) decide the schedule; the rest runs in parallel.

## 16. Open questions for the owner (plain language)

1. **Is it a problem that the parked code stays visible in the public code repository?** The app will not contain it, but anyone can read the repository. If that matters, the parked parts can live in a private repository instead. Default: keep them in this repository.
2. **AirStay.** Today the AirStay app is where your companies rent offices and shops. Nothing in the code lets players rent out rooms to guests. Do you want to (a) keep this app in 1.0 under another name (for example "Places") because renting premises is part of the game, and park only the idea of guest stays, or (b) really remove it? Default: (a).
3. **Which investing stays?** Deposits, funds, coins and the pretend stocks are in the Invest app today. Do they stay in 1.0 (default), or does the whole Invest app go with the exchange?
4. **Shares in companies.** Co-owners, dividend rules and company sale are needed. Only putting your company on the stock exchange and trading shares is parked. Agreed?
5. **Rival groups (the made-up competing companies in every city).** They also appear in rankings. Keep them in 1.0, or replace them with computer players from the market? This was open in the earlier plan (question 13).
6. **Energy.** The two big energy trades (renewable power, oil and gas) and the price board are parked. The hidden electricity and fuel price that makes every company's costs go up and down stays, as a plain cost factor with no market. Agreed? Or should costs be fixed?
7. **Big trades.** Airline, bank, insurance company, shipping and salmon farm are unlocked by Expand abroad today. Which level should unlock them, or should they also wait for a later update? Default: unlock them at the big trades level.
8. **Empty levels.** Levels 8, 20, 22, 23 and 24 give nothing once their features are parked. Fill them with something (a reward, a bigger company limit, an existing feature moved earlier) or accept the gaps?
9. **Lawsuits and crises: what exactly?** Proposed: customer lawsuits and what follows them, the big world events (fire, ransomware, health scare, recession, energy crisis, stock crash, trade war), and the insurance cover wording about lawsuits. Not proposed: small incidents (breakdown, inspection, theft) and the crime and conviction screens. Yes?
10. **Trophies, missions, level rewards and news about parked features** disappear with them and come back with them. Agreed? (Outfits that are only named "luxury" or "vault" stay.)
11. **Artifacts without auctions.** Players can collect and show artifacts but not sell them. Agreed?
12. **A full test build.** Do you want a second app, "Ledger Lab", on TestFlight for you and testers with all parked features switched on, next to the real app? It is how parked features stay working while they are parked. Default: yes.
13. **Server data.** OK to delete the old Startups server tables for good, and to hide (not delete) the others until their feature returns? Default: yes, at the December world reset.
14. **Joint ventures** (starting a company with a friend, level 21) stay in 1.0. Agreed?
15. **Football club and countries.** The football leagues in every country file and the club trade leave the app. Agreed?

## Appendix: how to rerun this map

Run from the repository root on the branch to be mapped; record the commit.

- Own-file lists and external referrers per feature: the regexes used were

  - startups: `StartupModel|StartupProducts|CrowdStartup|StartupMarketService|StartupsView|StartupsYours|StartupFlows|StartupsShares|StartupMarketView|foundedStartups|startup_`
  - pitch and ventures: `\bPitch[A-Z]\w*|\bVentureWorld\w*|\bVentures\.|VentureStakes|VentureQuotes|VentureCompanyHook|StateKey\.(ventureWorld|pitchWorld)`
  - exchange: `PublicExchange|ExchangeOrder|ExchangeSide|ExchangeRow|exchangeMarket|runExchangeDay|ExchangeLivePage|MarketExchangePage|RivalGroups|PlayerStakes|GroupStakes|PrivateEquity|ShareholderBoards`
  - football: `FootballModel|CompanyClub|StateKey\.(footballClubs|leagues)|"club"|club24`
  - luxury: `\bLuxury\b|LuxuryAccess|LuxuryShowroom|LuxuryVault|LuxuryView|LuxuryItemSheet|LuxuryGateBanner|StateKey\.luxury|luxury\.json`
  - abroad: `\bAbroad\b|abroadOptions|expandAbroad|ExpandAbroad|EntityAbroad|foreign_entity|foreignCountries|\bExpansion\b`
  - franchise: `Franchis\w*|PlayerDeals\w*|CompanyKey\.(franchisee|franchisor)|fbApps|franchise_(listings|applications)`
  - auctions: `\bAuction\w*|aucHold|place_bid|list_artifact|PhoneTab\.auctions|heldInBids`
  - airstay: `AirStay|airStay|airstay`
  - energy: `EnergyMarket|EnergyModel|CommodityMarket|CompanyEnergy|ExchangePriceBoard|PriceBoardSummary|"emkt"|\bcmx\b`
  - lawsuits and crises: `Lawsuits|LegalDebts|Aftermath|Misconduct|sue16|g_lawsuit|court16`

  `git grep -cE '<regex>' -- native supabase .github` gives hits per file. Files that match a feature's own name patterns belong to it; the rest are hooks.
- Level and gate rows: `native/Engine/Sources/Businesses/Unlocks.swift`, `Gates.swift`.
- Trades per opening cost (Abroad gate): load `trades.json`, list `open` above 1,500,000.
- Net worth fields: `native/Engine/Sources/Businesses/Valuation.swift` (`NetWorth`).
- Shared JSON mentions: search the `Resources` folders for the same terms and read each hit; many (energy as electricity cost, "shares" as in stock-keeping) are ordinary content.
- After the pending branches merge, compare this document against the new mapping and update sections 3 to 12 (especially Store files for Auctions, Phone files for Startups, Market files for Exchange, Companies files for Franchise and Abroad).
