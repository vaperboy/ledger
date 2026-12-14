# Player is the company: decisions and audit

## Decided by the owner (8 Dec 2026)
- The player is the company: one account, one owner of every building, machine, vehicle and stock, one employer, one loan book, one tax bill under the player's home-country rules.
- A business (café, gym) is a label that groups the premises, staff, equipment and customers it uses. No money, debts, accounts or profit figures of its own. A whole business can be sold to another player as that bundle at the seller's price.
- The Companies tab becomes a list of activities; opening one shows how to run it. Money and results live only on Home and in the Bank.
- Every other trader is a player: real players plus computer players that follow exactly the same rules and actions. No special sellers, vendors, landlords or brokers.
- The Marketplace is player to player for goods and stock, equipment and vehicles, buildings and premises (sell or rent out) and whole businesses, at the seller's price.
- Shares, co-owners, startups, boardrooms and investors stay (how they fit is open question D below).
- Saves: fresh start for everyone when the new engine ships.
- The bank stays one account; nothing may mention separate company accounts.

## Decided by the owner (8 Dec 2026, section F)
- F1 Activity pages show sales and an estimated profit per activity. The profit is a read-only estimate from the player's books, never a balance or account.
- F2 Customers stay a simulated town. Only traders must be players.
- F3 Job applicants stay generated people. Staff are on contracts with the player; selling a business moves their contracts to the buyer.
- F4 Selling a whole business always moves the lease to the buyer; the landlord has no say. Loans stay with the seller.
- F5 One income tax on all player profit at home-country rates. No corporate tax. Businesses abroad are allowed and taxed at home.
- F6 A player who cannot pay gets a grace period of a few weeks, then the bank sells assets down until the debt is paid.
- F7 Computer players look like real players: no badge, ranked like everyone. The world starts with two per country (46), each selling stock, equipment and vehicles and renting out buildings in its home country, so every country has a choice of at least two sellers. The number is checked against the weekly run cost measured in stage 5.
- F8 A computer player always keeps at least one offer of every essential good, at a fair market price.
- F9 Marketplace prices must stay within a band around the market price, plus a small sales fee.
- F10 Rent between players: monthly, fixed term, one month notice. Two missed payments let the landlord evict. No sub-letting.
- F11 A chain becomes one business with several buildings. Franchising stays: another player runs your brand, pays royalties, keeps your standards.
- F12 Shares: option 2, a separate venture company with its own account and shareholders. Shares, ventures, startups and the exchange are open from level 1.
- F13 The exchange lists venture companies and player companies that go public. Made-up rival groups are removed.
- F14 Levels, rankings, goals and season pass count net worth.
- F15 Gold, cosmetics, season pass, store and auctions stay as they are.
- F16 Fresh start keeps account gold, cosmetics and purchases; game progress resets.
- F17 One big release to players at the end. Testers get a TestFlight build after each stage, except while stages 2 to 4 leave the world without sellers.

## Decided by the owner (8 Dec 2026, follow-up)
- Working: each stage starts straight away; the stage brief is sent as information. Stop only for a new design question.
- Allowed without asking: tag build 18 as before-player-company, merge stage branches into engine/player-company, send TestFlight per stage.
- No tester builds during stage 1. The first tester build after stage 0 comes with stage 6.
- Server steps are run on the owner's PC through the desktop app, not handed over as instructions.
- Tax: tune the one income tax so a typical player pays about the same total as today. Wealth tax stays where the home country has it.
- Failing to pay: 4-week grace period, then the bank sells idle things first (unused stock, equipment, empty buildings) and running businesses last.
- Marketplace: price band from half to double the market price; 3 percent fee paid by the seller; listings last 4 weeks with free renewal.
- Goods and equipment from abroad: allowed, a few days slower and with a shipping cost. Same country: next day. Buildings are always local.
- Computer players also run businesses (cafés, gyms) under the same rules, so towns have competition.
- Online only. No offline mode.
- One manager per business, paid like other staff. Board and group delegation levels are removed.
- Venture dividends: the board proposes, holders of more than half the shares approve.


Code audited: branch `night/integ` at `/home/user/wt-integ` (commit 80e49898). Read-only. Nothing was built or run (7 GB free on disk, and this is a reading audit). All counts come from grep over `native/Engine/Sources` and `native/App/Ledger` and are "files / matching lines": they show size, not exact work.

Size of the whole thing today: engine 557 Swift files, about 80,700 lines (Businesses 268 files / 45,700 lines, Simulation 193 / 22,400, Events 38 / 7,000). App 741 files, about 126,000 lines (Design 25,600, Companies feature 28,200, Phone feature 13,800, Core 15,700). Engine tests: 346 files, 47,000 lines. App unit tests 58 files, UI tests/tours/film tests 70 files, 7,300 lines. Server: 88 migrations (30,000 lines SQL), 33 SQL test files (5,400 lines), 7 edge functions.

## Decided by the owner (8 Dec 2026, Build tab)
- The Companies tab is replaced by a Build tab for managing every property. The list of businesses stays on Home; businesses run inside buildings.
- Building: buy a plot, buy materials from other players, hire a builder crew, wait some weeks. Or hire a project manager who does all of it for a large fee (about 15 to 20 percent of the build cost).
- Factories: production chains of 2 to 3 steps (for example sand to glass to windows, grain to flour to bread). Each step needs its own machines and workers. Output can be used or sold on the marketplace.
- Building types: house, apartments, mansion; hotel, casino, restaurant; factory, warehouse, farm; shop, office, parking, data centre.
- Extras: upgrades and condition (floors, rooms, luxury level, upkeep); land plots and neighbourhoods whose value rises and falls; permits and insurance (for example a casino licence); shipping and logistics with trucks and warehouses.
- Tenants: the simulated town rents homes, offices and shops, and players can rent through the marketplace.
- Timing: inside the rebuild and in the one big release. The engine part goes in stages 2 to 4, the screens in stage 6.

---

## A. Today's model in plain words

**One pile of money already exists, but every business still behaves as if it had its own.**
The game state keeps one cash number (`GameState.cash`) and one list of loans. The code that loads a save copies that one number into every company each time it changes (`mirrorCash`, `GameCore/State/GameState.swift`), so every company "shows" the same balance. The Bank screen still lists "company accounts" (`bankCompanyAccounts`, `Simulation/BankReads.swift`) on top of that. Older saves had real per-company cash; a migration (`pool` flag) merged it. So the money half of "one account" is about 60 percent done; the bookkeeping half is not.

**A "company" is the unit of everything.** `Company` (`GameCore/State/Company.swift`) is a loose bag of keys (JSON dictionary, not typed fields). One café is one Company, and it carries its own:
- profit books for week, month, year, last year and all time (`Books`), a monthly history, and a per-company ledger of every money movement for 104 weeks (`AccountingLedger`);
- bills owed (wages, rent, tax, legal, stock), money owed to it (receivables), loss carried forward, tax accrued, tax due flag, share capital, ownership percent, "retained cash";
- one premises record (`prem`: size, rent, owned or leased, value, deposit), one list of equipment and vehicles, its own staff list, its own manager, stock level, prices, reputation, quality;
- a country (businesses can sit abroad) and a status (`setup, open, closed, sold, bust`).
Every payment goes through `Payments.companyPays/companyReceives(companyID:...)`, which moves money in the single pool but tags it to that company's books and ledger.

**Loans.** Two kinds: personal and "biz" (`kind == "biz"`, tied to a `companyID`, with a guarantee rule). The Bank screen shows loans per company account. Company loans can go bad and push the company bust (`Simulation/Failure.swift`: creditors take the assets, `sellToCreditors`).

**Tax.** Two layers. Each company accrues its own corporate tax from its own profit with its own loss carry-forward, in the country the company sits in (`Simulation/MonthEnd.swift`, `Countries` tax tables); special rates for oil, salmon, power. On top there is a personal tax year for the player (`PersonalTaxYear`, `Finance/PersonalFinance.swift`, `Simulation/TaxSettlement.swift`): dividends, salary, wealth tax, an estimate, a year-end settlement and overdraft line.

**Property.** A company has one premises record. Premises come from a generated list of "places to rent" with made-up landlord names (`CompanySetup.Listing`, `PremisesExtras`, `PlaceMarket`). The player can also own "props" (investment properties) and, by running a Rental business, be a landlord to their own other companies (`RentalModel`, `PremisesExtras.rentToLandlord`). A head office (`Headquarters`) is a player-level thing already.

**Equipment and vehicles.** Stored per company (`eq`, `veh`, `units`, `lease`, `eqL`). Bought from a generated pool of makers and used-equipment sellers (`EquipmentMarket` 745 lines, `Marketplace` 333 lines: used listings are made from a seeded random generator each week; `StoreOrders` is the shopping basket). Sold back at a formula price (`sellEquipmentUnit`, `sellVehicle`). Separately the player has a personal "garage" (`PlayerInventory`, luxury items) that can be listed on the real player-to-player marketplace.

**Staff.** Stored inside each company (`staff`). Candidates come from a generated pool (`people`, `Hiring`). Wages, social costs and payroll run per company (`Employees/`, `Payroll`). A manager is a staff member assigned to one company; there is a manager/board delegation ladder per company and per group (`Manager*.swift`, 20 files).

**Groups, chains, franchises.** A "chain" is a set of Company records sharing a `chain` id (each location is its own Company). `GroupHome`/`StructureTree` show the player's empire as a tree (you, chains, companies, branches, head office). Franchising (`Franchising`, `FranchiseBrands`, 1,165 lines) lets the player franchise a brand to computer rivals or real players; the franchisee pays royalties. Joint ventures (`JointVenture*`, server table `0005`) pool a company between several real players. "Intercompany supply" (`IntercompanySupply`, `GroupSupplyRule`) lets one of your companies sell to another with its own prices and bills.

**Suppliers and stock.** Day to day, goods are not real items. The weekly company run (`Businesses/CompanyWeek.swift`) works out cost of goods as a formula from sales and a cost rate, books it as "Stock and supplier purchases", and tracks a stock level. On top of that sit supplier choices: a supply map of lines per trade (`supply_map.json`), supplier relationship scores and terms (`Suppliers`, `SupplyTerms`, `SupplyDeals`), and real-player supply contracts and listings (`PlayerSupply`, server `0003`, `0031`, `0077`). Where real players do not cover a line, the server's computer players open supplier companies (migration `0031`, `0072`, `0078`).

**Customers and rivals.** Customers are simulated demand per city (`CityMarket`, `Demand`). Competitors are generated rival businesses and rival "groups" with their own cash, debt and strategy (`Rivals`, `RivalGroups`, `RivalAbsorb`, `RivalDeals`), which you can buy out, merge with, or franchise. Real players' companies appear as competitors via the server (`RealRivals`, migration `0047`).

**Player-to-player today.** Real: a server marketplace for personal items (`market_listings`: car, van, plane, boat, equipment, luxury; migration `0027`; app `MarketplaceApp`, `MarketplacePlayers`), whole-company sale to another player with a snapshot (`0064`, `company_listings`, `PlayerDeals`), franchise applications (`0054`), supply listings and a sales desk for goods (`0073`, `0077`), startups with crowd shares (`0004`), joint ventures (`0005`), a public exchange for stocks/commodities (`0006`, `0060`), boards (`0028`, `0079`), cash and gold auctions. Payments run through server "settlements" that each game applies once (`OnlineSettlements`, `MarketSettlements`).

**Computer players today.** On the server only, as SQL (`bots`, `bot_companies`, `bot_ledger`, `bot_trades` tables; functions `bot_tick`, `bot_company_tick`, `bot_desk`, `bot_actions`; migrations `0017`, `0023`, `0072`, `0073`, `0076`, `0078`). They have their own bookkeeping and their own rules, written separately from the Swift game. They do not run the game engine, so they do not follow "exactly the same rules" as a real player. Inside the single-player engine, competitors are the generated Rivals described above.

---

## B. Inventory of what contradicts the new model

Counts are "files / lines mentioning". One file often appears under several rows.

### B1. Engine data model (`GameCore`, `Company`)
- `GameCore/State/Company.swift`: Company carries money and profit fields that must go: `cash`, `books`, `monthlyHistory`, `transactions`, `payables`, `receivables`, `lossCarryForward`, `lossCarryAtYearStart`, `yearProfitSoFar`, `taxAccrued`, `taxDue`, `taxDueWeek`, `taxPrevYear`, `shareCapital`, `injectedCapital`, `retainedCash`, `ownerNetFlow`, `weeksNegative`, `unpaidMonths`, `wageShortfall`, `managerMonthlyWage`/`managerProfitBonus` (move to the staff member), `ownership`. About 20 of its fields.
- `Company` is an untyped JSON dictionary. Assets, premises, staff and equipment live inside it (`prem`, `eq`, `veh`, `units`, `lease`, `staff`). The new model needs these owned by the player and referenced by the business. `CompanyKey` lists about 70 keys (`GameCore/State/SaveKeys.swift`).
- `GameState.cash` mirrors into `Company.cash` (`mirrorCash`, 3 files).
- `GameState.loans` with `Loan.companyID` and `kind == "biz"` (`GameCore/State/Records.swift`).
- `Company.status` `.bust` / `.sold` and `Company.countryCode` (foreign companies).
- `GameState.companies` is both "the businesses" and "the money holders": 186 files / 483 hits use `.cash` (mostly reading the pooled number).

### B2. Simulation and day loop
- `Businesses/CompanyWeek.swift` (461), `DailyTrade` (360), `DayLoop` (453), `DayAccrual` (115), `Simulation/MonthEnd.swift` (194): every run is per company and books profit per company. Company-level week result (`WeekResult`: revenue, cogs) feeds reports and goals.
- `Payments.companyPays` / `companyReceives` (`Finance/Payments.swift`): 101 files / 298 direct calls (202 files / 481 hits with variants). Per-company categories (`cogs, wages, rent, mkt, ins, oth, dep, int, fine, loss, acc, fin`) in `Books.expenses`.
- `Ledger.move(.company(id))` and `CashHolder.company`: 17 files / 33 hits. `cashFlow["co<id>"]` per-company flow keys.
- Cost of goods is a formula, not a purchase from anyone (`CompanyWeek.stockHandle`, `costRate`). This is the "faceless vendor" at the heart of the day loop.
- Customers (`CityMarket`, `Demand`, `Competition`, `CustomerMix`, `KeyAccounts`, `JobContracts`, `VolumeTenders`, `ProjectTenders`): simulated demand with no player behind it. See open question F2.
- 72 trades in `Resources/trades.json`, plus special models per trade: `SalmonModel`, `FootballModel`, `ProjectModel`, `StartupModel`, `UsedCarDealer`, `CarDealer`, `Brokers`, `RentalModel`, `EnergyModel`, `CommodityMarket`. Each reads and writes company money and premises.

### B3. Finance, ledger, tax
- `Finance/AccountingLedger.swift` (86, per-company 104-week ledger; 14 files), `Finance/CompanyFigures.swift` (94: company assets, debts, bills owed, runway; 21 files), `Books` in `Company.swift` (48 files / 108 hits of `books.add` / `.books`), `monthlyHistory` (53 files / 84 hits), `receivables`/`payables` (24 files / 66 hits).
- `Simulation/AccountingReads.swift`, `FinanceReport.swift`, `CompanyStatsReads.swift`, `CompanyWeekCompare.swift`, `EarlyPayment.swift`, `InvoiceBook`, `KeyAccounts`: per-company reports, bills and early payment. About 1,500 lines together with MonthEnd, Failure and CreditorPressure.
- Corporate tax per company with per-country rate and special trade rates (`MonthEnd.swift` lines 9 to 180, `FinanceReport` lines 97 to 180, `Misconduct`, `Countries/Country.swift` `corporateTax`): 4 files for loss carry, 11 for tax accrual.
- Personal tax (`PersonalFinance`, `TaxSettlement`) already is the "one tax bill" shape, but it sits next to corporate tax and dividends (`Payments.payDividend`, `dividendPolicy`; 41 files mention dividend). Two taxes today, one wanted.
- `Valuation.swift`: net worth sums per-company values and bills (`CompanyFigures.billsOwed` across live companies).
- `Ledger.gaps` audit of per-holder cash.

### B4. Loans
- `Simulation/LoanApplication.swift` (201), `LoanFlow.swift` (169), `Businesses/LoanChecks.swift`, `LoanGuarantee.swift`, `Finance/Banking.swift` (346): `kind: "biz"`, `companyID`, guarantees, per-company borrower name and currency. Loans touch 89 files / 357 hits.
- Dealer financing (`DealerAddons`), equipment finance (`EquipmentMarket.Payment.finance/.lease`, `RentalFinanceSetup`, `RentalFinanceActions`, `FinanceItems`, `FinanceManager*`): equipment loans live on the company.
- App: `Phone/BankLoanApply`, `BankLoanDetail` (company loan screens), `Phone/BankSummary`.

### B5. Property and premises
- `CompanySetup.swift` (listings with made-up landlord names), `PremisesExtras`, `PremisesProposals`, `PremisesActions`, `PlaceMarket` (227, generated "offers"), `OwnListings`, `RentalModel`/`RentalUnits`: premises are one record per company, rented from invented landlords (17 files / 42 hits of "landlord").
- `Company.value("props")` property list and `CompanyFigures.propertyValue`.
- `Abroad.swift`, `ExpandAbroadView`, `Documents` ("foreign_entity"): businesses in other countries with their own tax law.
- `Headquarters.swift` (308): already player-level, but its staff and rent sit outside the company model.
- App: `CompanyProperties`, `PremisesPicker`, `EntityAbroad`, `EntityExpansion`, `ExpandAbroadView`, `FoundCompanyScreen`/`CompanySetupScreen`.

### B6. Equipment and vehicles
- Stored per company: 32 files / 163 hits (`CompanyKey.equipment`, `vehicles`). `EquipmentOwned`, `EquipmentUnits`, `EquipmentWarranty`, `EquipmentOutage`, `VehicleCatalog`, `VehicleRunning`, `Uniforms`.
- Generated sellers: `EquipmentMarket` (745: maker pool, new/used/vehicle offers, finance and lease), `Marketplace` (333: weekly generated used listings with hidden defects), `StoreOrders` (377), `Simulation/MarketActions`, `MarketplaceActions`, `UsedCarActions`, `CarDealerActions`. `sellEquipmentUnit` sells at a formula price to nobody.
- `PersonalEquipment`, `PlayerInventory` (440) already player-level and already listable to real players (good base).

### B7. Staff
- `staff` per company: 138 files / 525 hits of `.staff`. `Employees/` (633 lines), `Hiring*` (7 files), `Manager*` (20 files, about 4,000 lines), `Staff*` (11 files), `AutoHire`, `Dismissal`, `EmploymentContract`, `Payday`, `PayPlans`, `WorkerBonus`.
- Employer is a company (`Person.employerID`, `Payroll.weeklyCost(co)`); manager and board ladder is per company and per group (`GroupManagement`, `ManagerBoards`).
- Candidate pool is generated (`Hiring`, `people`), not players. Staff are not "traders", so this can stay (question F3).
- App: `CompanyStaffRoster`, `CompanyTeam*`, `HireFlowKit`, `HireTalkView`, `HireWorkersView`, `HiringApplicantCard`, `ManagerSheet`.

### B8. Supply, sellers, landlords, brokers (the non-player counterparties)
- Supplier layer: `Suppliers`, `SupplierTerms`, `SupplyTerms`, `SupplyDeals`, `SupplyOffers`, `SupplyCatalogue`, `SupplyMap`, `SupplyMigration`, `SupplyFit`, `SupplyGenerosity`, `SupplyLanded`, `AccountSupply`, `IntercompanySupply`, `GroupSupplyRule`, `SupplyMarketRules`, `Simulation/Supplier*`, `SupplyLines`, `GroupSupplier`. About 3,300 lines in 25 or so files; "supplier" appears in 132 files / 832 hits.
- Vendor relationship scores (`vendorRelations`, `Suppliers.relationship*`) and `EquipmentMarket.Vendor`: made-up vendors.
- Rivals as generated sellers/buyers (`Rivals`, `RivalGroups`, `RivalAbsorb`, `RivalDeals`, `RivalStories`): about 1,800 lines, 48 files / 270 hits. Buying out a rival is a trade with a made-up seller.
- `Brokers` (336; insurance and finance brokers earning commission from simulated policies/loans) and `CarDealer`/`DealerAddons`/`UsedCarDealer`: not faceless sellers to the player, but they simulate counterparties (insurers, banks, buyers). Count 26 files / 77 hits for "broker".
- Landlords: invented landlord names in `CompanySetup`, `PremisesExtras`, `PremisesProposals`.
- Server: bot suppliers and bot buyers (`0031`, `0072`, `0073`, `0074`, `0078`).

### B9. Marketplace
- Engine `Marketplace.swift` generates listings from a seeded random generator (market magic). `CityMarket`, `CommodityMarket`, `PlaceMarket` do the same for places and goods.
- Real player marketplace covers only personal garage items (`PlayerInventory`, server `0027`), whole companies (`PlayerDeals`, `0064`), supply listings (`0077`), franchises (`0054`). Missing: goods/stock as real items, business equipment already in use by a company, buildings for sale or rent, a whole business bundle as defined in the new model.
- Fixed-price auctions and the Store/Auctions app (`AuctionsApp`, `0007`, `0020`, `0048`) are separate (cosmetics/gold/cash); they are not part of this model and can stay.
- App: `MarketplaceApp` (552), `MarketplaceListing` (316), `MarketplacePlayers` (1,168), `MarketCards`, `Companies/CompaniesForSale`, `CompanySellSheet`, `CompanySaleSection`, `PlayerDealsViews`.

### B10. Ownership, shares, startups, boards, investors (kept, but conflicting)
- `CapTable` (231), `CoOwnership` (131), `GroupStakes`, `PlayerStakes`, `GroupPeople`, `BoardMeetings` (251), `StartupModel`, `StartupProducts`, `CrowdStartupRules` (289), `JointVenture*`, `PublicExchange` (354), `ExchangeState`, `ExchangeRules`, `PublicRules`, `Simulation/VentureActions`, `VentureQuoteActions`, `ExecutiveActions`, `ExchangeActions`: about 2,500 lines. Searches: "shares" 81 files, "startup" 74 files / 773 hits, "boardroom" 15 files, "cap table" 16 files, "investor" 19 files.
- Every one of these assumes the business has its own value, cash and profit (valuation from profit, dividends from company cash, investors paid from company profit, share price). See section D.
- Server: `0004` startups, `0005` joint ventures, `0006`/`0018`/`0060` exchange, `0028`/`0079` boards, `0029` venture dividends, `0052`/`0057` player groups.

### B11. Online and server
- Bots: `bots`, `bot_companies`, `bot_ledger`, `bot_trades` tables and about 25 `bot_*` functions across `0017, 0023, 0072, 0073, 0074, 0076, 0078` (about 1,500 lines); 25 of 88 migrations mention bots; test files `bot_buyers.sql`, `desk_personas.sql`, `sales_desk.sql`, `market_competitors.sql`.
- Server company records: `companies_public`, `company_listings`, `company_offers`, `supply_listings`, `desk_requests`, `market_listings`, `exchange_listings`; each stores per-company price level, cash reports and snapshots built from the per-company model.
- `OnlineSettlements`/`MarketSettlements` (company sale, stake sale, refund) assume a Company snapshot.
- App `Core/Online`: 66 files, 11,400 lines (`SupabaseMarketplace`, `SupabaseSupply*`, `SupabaseStartupMarketService`, `SupabaseJointVenture`, `PlayerDealsService`, `DeskService`, `PlayerCompetitors`, `MockMarketplace`, `MockSupplyMarketService`, `Sim/FakeSupabase`).
- `RealRivals`/`PlayerCompetitors`: real companies shown as competitors with price level and staff.

### B12. Save
- `SaveSystem/` (654 lines): `SaveMigrations`, `SaveGrowth`, `LegacyIds`, `HeldMoneyMigration`, `ProgressionMigration`, `LegacyHoldings` and `dissolveHoldings/retireStartupStakes/dropFinanceManagers` called in the `GameState` decoder. All of this exists to carry old saves forward. With a fresh start for everyone it can be deleted (about 650 lines plus decoder code).
- Whole save is a JSON dictionary with `rest` as an untyped bucket: state shape can be rebuilt freely with no migration.

### B13. UI screens (App)
- Companies feature: 118 files, 28,200 lines. Company money screens: `CompanyMoney` (221), `CompanyFinanceBook` (201), `CompanyDashboard` (512, profit tiles), `CompanyPerformance`, `CompanyStatsFigures`, `CompanyPageSummary`, `CompanyOwnership` (167), `CompanyProperties` (347), `CompanyEquipment`, `CompanyOperations`, `CompanySettings`, `CompanyCloseForGood`, `CompanyPublic`, `CompanyFranchise`, `CompanyChain`.
- Group/entity screens: `GroupHome` (385), `GroupView`, `GroupBoardroom` (434), `GroupBoards`, `GroupEntityMoney`, `GroupEntityDeals`, `GroupStructureTab`, `GroupSupplier*`, `GroupTabs`, `ChainView`, `ChainNetworkCard`, `ChainLocationViews`, `EntityAbroad`, `EntityExpansion`: about 3,000 lines.
- Joint venture screens: 3 files, 1,665 lines. Startups: `StartupsView`, `StartupsYours` (699), `StartupMarketView` (486), `StartupFlows`, `StartupsShares`: 1,800 lines.
- Bank: `BankView`, `BankApp`, `BankAccountView`, `BankLoanApply`, `BankLoanDetail`, `BankSummary`, `BankTransactions`, `BankStatementsTab`: company account tabs and company loans (about 13,800 lines in all of `Phone/`).
- Home: `HomeSummary` (profit tiles by company), `HomeCards`, `DayResultCard` (per-company day effects, `DayEffect` has `company` and `money`).
- Figures: "profit/Profit" 59 files / 261 hits; `.cash` 50 files / 130; "loan" 43 files / 321; "tax" 54 files / 185; "supplier" 50 files / 428; "chain" 44 files / 320; "franchise" 29 files / 311; "startup" 37 files / 544; "board" 85 files / 623; "shares" 42 files / 211.
- Founding: `FoundCompanyScreen`, `CompanySetupScreen`, `PremisesPicker`, `TradeChoiceCard`, `NewCompanyRoute`, `StartCompanyEstimator` (start estimate with premises, equipment, cash).
- Routes in `README.md` and the test hooks (`company:<trade>:<section>`, `entity:<index>`, `-showcase-empire`) all name the old model.

### B14. Tours and tests
- Engine tests: 346 files. Touching cash 161, loans 73, chain 81, supplier 63, tax 57, group/boardroom 54, ledger 49, startup 34, rivals 17, marketplace 17, franchise 19, co-owner/cap table 10, JV 4, player deals/supply 9. Roughly 150 to 200 files change or go; 35 are named directly after the affected areas (cash, ledger, loan, tax, chain, franchise, startup, joint, supplier, market, rival, group).
- App tests: 58 unit-test files and 70 UI/tour/film files (`FeatureToursCompany`, `FilmTests*`, `ScreenShotsEmptyC*`, `CompanyBatchTourTests`, `FinanceTourTests`, `TenderFilmTests`, `TeamFilmTests`, `ProjectsFilmTests`, `film-list.txt`), plus `Core/TourWorld.swift`, `Core/TestHooks*`, `Demo.swift` (showcase game).
- Server tests: 33 SQL files, at least 10 touch bots, desk, supply or company listings.

---

## C. What gets simpler, what is deleted, what is new

### C1. Can be deleted outright (rough counts)
| Group | Files | Lines (about) |
|---|---|---|
| Per-company books and ledger: `AccountingLedger`, `CompanyFigures`, `Books`, `MonthRecord`, `AccountingReads`, `CompanyWeekCompare`, `EarlyPayment`, `InvoiceBook`, `KeyAccounts`, company part of `FinanceReport` | 10 | 1,500 |
| Company failure and creditors: `Failure`, `FailureWarnings`, `CreditorPressure`, `ClawBack`, bust/sold states | 4 | 450 |
| Company-level corporate tax and loss carry (`MonthEnd` company part, dividends policy, `ownerNetFlow`, retained cash) | parts of 8 | 600 |
| Business loans and guarantees (`kind == "biz"`, `LoanGuarantee`, `LoanChecks`, company parts of `LoanFlow`/`LoanApplication`) | 4 | 500 |
| Made-up counterparties: `Rivals`, `RivalGroups`, `RivalAbsorb`, `RivalDeals`, `RivalStories`, `RealRivals` | 6 | 1,800 |
| Supplier catalogue, terms, relationship, intercompany: the supply stack listed in B8 | about 25 | 3,300 |
| Generated markets: `Marketplace`, `PlaceMarket`, `OwnListings`, vendor pool in `EquipmentMarket`, `CompanySetup` listings, `PremisesExtras.freeSpace`, landlord names | 5 plus parts | 1,500 |
| Old-save carriers: `SaveSystem/*` migrations, `LegacyHoldings`, `dissolveHoldings` and friends | 8 | 700 |
| Server bots (SQL): bot tables and functions, bot-only tests | 7 migrations (rewritten, not dropped) | 1,500 |
| App company money screens (list in B13) | about 20 | 4,500 |
| App group/entity money screens | about 15 | 3,000 |
| App company loan screens and company bank accounts | 4 | 1,200 |
| App Rivals/competitors that show made-up businesses (`CompetitionApp`, `MarketCompetitors`, parts) | 3 | 1,000 |
| Tests that only exist for the above | 150 to 200 files | 15,000 to 20,000 |

Order of magnitude: delete or rewrite about 15,000 to 20,000 engine lines (20 to 25 percent), 15,000 to 20,000 app lines (12 to 16 percent), 1,500 to 2,500 server lines, and 150 to 200 test files.

### C2. What becomes simpler
- One account, one profit and loss, one loan book, one tax calculation instead of per-company arithmetic repeated 100+ times (`companyPays` call sites drop from 298 to a single player-level call).
- No intercompany transfers, no per-company overdraft, no company bankruptcy, no company-level dividends, no share capital for ordinary businesses.
- Net worth, the Bank and Home read straight from one place (no per-company roll-ups, `CompanyFigures`).
- Save is smaller, and no migration code is carried.
- "Chain" stops being a hack of many Company records and becomes one business with several premises.
- Supplier and rival logic (the most invented layer) is replaced by listings, which are simple.

### C3. What must be built new
1. **Asset records owned by the player** (engine): `Building` (own or rented, size, location, rent terms, who it is let to), `Equipment unit`, `Vehicle`, `StockLot` (goods with quantity, quality, unit price), `Employee`. Each has an owner (player id), and an optional "used by business X" assignment.
2. **Business as label** (engine): `Business {id, type, name, assigned premises, assigned equipment, staff, customers/regulars, prices, settings}` with no money fields. Capacity, quality and demand are computed from what is assigned.
3. **Player-to-player listings, one engine model with five kinds**, each at the seller's price: goods/stock, equipment and vehicles, buildings for sale, buildings for rent (rent per month, lease length), whole business bundle. One rule set for create, edit price, withdraw, buy, rent, deliver, pay, tax on sale; one server table family; one app screen family.
4. **Buying real goods**: stock becomes real lots bought from other players (or produced from your own business) instead of the cost-of-goods formula. This is the largest change in the day loop.
5. **Computer players that use the same actions**: a "player driver" that reads a player's state and calls the same engine actions a human screen calls (found a business, rent, buy listing, list goods, hire, set prices). Runs the real engine, headless, on a server (the engine builds on Linux; tests already run there). Replaces the SQL bots.
6. **Sell a whole business as a bundle**: seller lists a business at an asking price; the bundle moves the label, the assigned premises (owned only; leases need landlord consent or end), equipment, stock lots, staff (employment contracts), customers. Buyer pays the seller's price. A first version exists as a company snapshot (`PlayerDeals`, `0064`) but must be rebuilt on the new asset records.
7. **Rent your building to another player** and **move a business into your own building**: lease contract between two players (rent, term, notice, deposit), monthly settlement; moving a business is "assign this building to that business" with a move cost and downtime if there are staff and stock to move.
8. **Fresh-start world seed**: with no made-up sellers or landlords, a new world needs starting supply. Computer players must be seeded early enough that day one has things to buy and rent (see risk in E).
9. **Home and Bank screens as the only money screens**, plus an activity page per business (staff, stock, prices, premises).
10. **Single-tax rules under the home country** applied to the whole income of the player, including income from premises abroad (rules to decide, F5).

---

## D. Shares, co-owners, startups, boardrooms and investors against "a business has no money"

**The conflict.** All of this machinery says: this business has a value, makes a profit, can pay a dividend, and part of it belongs to someone else. A share of a café is a share of its profit and its value. In the new model the café has no profit and no value of its own; the player owns the building, the oven and the staff contracts. So: what does a 20 percent shareholder own? What does a startup investor put money into, and where does the dividend come from? What does a boardroom vote on if the business cannot spend anything?
Code touching this: about 2,500 engine lines, 3,500 app lines (JV 1,665, startups 1,800, boardroom/boards about 700), and server migrations `0004, 0005, 0006, 0028, 0029, 0052, 0079`.

**Option 1: Shares sit on the player (the company), not on a business.**
The player is "Ledger company X" with shares. Co-owners, investors and boards are about the player's whole company: they own a percentage of everything and of all profit. Businesses stay plain labels.
- For: matches "the player is the company" literally; cap table, dividends, boardroom and valuation can all be computed on the one account; very simple to explain.
- Against: co-owning one single business with a friend stops being possible; startups (a new game idea owned by many) no longer exist as separate things; investors have to buy into the whole empire. It changes what a joint venture means.
- Effort: lowest on the data model, but all startup and JV screens and server tables change meaning. About 8 to 10 working days.

**Option 2: A "venture account" is a separate small company, which can hold money.**
A startup, joint venture or co-owned business is a *separate entity with its own account*, created for that purpose. It is exactly like a player in the rules (one account, owns things, employs staff), but it is owned by shares, and its owners are players. A normal business is still a label with no money. When you put a business into a venture, you move its assets and staff to the venture; when you take it back out, they move back.
- For: keeps startups, JV, boards, crowd investment and dividends almost as they are (`StartupModel`, `CapTable`, `BoardMeetings`, the exchange); real co-ownership remains; it is a clean rule ("a shared company is a company; a plain business is a label").
- Against: two kinds of "who has money" exist (player, venture), so the "no money in a business" rule has an exception; moving assets in and out must be built; players may find it confusing which of their things sit where.
- Effort: moderate, about 10 to 15 working days (assets moving between owners is needed anyway for sale and rent).

**Option 3: Shares give a claim on what the business earns for the owner, tracked as a revenue share, not as business money.**
The business has no account. The player agrees a "profit share" contract: X percent of the *player's net result from that business* (computed by the game as sales minus the costs directly assigned to the business, for the contract only) goes to the co-owner every month. Startups and investors buy these contracts. Boardroom is a vote on the shared settings (prices, hiring, premises) only.
- For: keeps the idea of co-owners and investors and lets one business be shared while the account stays singular; closest to how a "label" can still carry a deal.
- Against: needs a profit figure per business after all (even if hidden from the normal screens), which contradicts "no profit figures of its own"; easy to cheat or argue about which costs count; dividends and valuation become contract mechanics.
- Effort: about 8 to 12 working days, with the most rules to settle (what costs count).

**Recommendation to discuss:** Option 2 if the player wants startups and joint ventures to keep feeling the same; Option 1 if simplicity matters more than keeping every shared feature. Option 3 breaks the rule the player just set, so it should be the last choice.
A decision is needed before the engine stage on ownership, but not before stages 1 to 4 below, which can proceed with shares switched off.

---

## E. Staged rebuild plan

Order: engine first (Linux tests), then app (compiled by CI), then server. Each stage ends with engine tests passing for what it touched and one CI compile per stage. Estimates are working days of one agent, and include fixing tests and tours (the biggest hidden cost). Ranges are wide on purpose: the code is large and heavily cross-wired (100+ files call `companyPays`).

Whole project: about 130 to 190 working days of one agent. Several stages can run in parallel on separate branches (marked), which would shorten the calendar time to about 3 to 4 months with 2 or 3 agents.

**Stage 0: Decisions and a safety net (3 to 4 days)**
- Answer section F. Freeze new work on the old model. Tag the current state. Write the new data model on one page (assets, business, listings, tax).
- Build a "model contract test" that fails if a business carries money fields (used later as the finish line).
- Player notices: nothing.

**Stage 1: One account, one P&L, one loan book, one tax (engine) (12 to 16 days)**
- Adds: player-level books (week/month/year categories), player-level payables and receivables, single loan book without `companyID`, one tax calculation under the home-country rules, player bankruptcy rule, one cash-flow audit.
- Deletes: `AccountingLedger`, `CompanyFigures`, per-company `Books`, `MonthRecord`, company loan kinds and guarantee, corporate tax per company, company failure and creditors, `mirrorCash`, dividends policy for plain businesses (about 5,000 lines).
- How: keep `companyPays(companyID:)` as a thin wrapper that records the business only as an activity tag (sales units, customers) and writes to the player books. This lets the 100+ call sites compile unchanged and be cleaned up in later stages.
- Risks: balance. Corporate tax plus personal tax become one; income tax rates and wealth tax need re-tuning (`BalanceProbe` tests). Company loss and bankruptcy flows disappear: the player now bankrupts only as a whole.
- Tests: all cash, loan, tax, ledger, failure suites (about 80 files) change.
- Player notices (not yet in the app): in engine only. In the app, company money numbers that read the books show zero until Stage 6, so this stage should be kept on a branch and merged with Stage 6, or the app gets a thin read adapter.

**Stage 2: Player-owned assets: buildings, equipment, vehicles, staff (engine) (15 to 20 days)** (can start in parallel with 1 on separate files)
- Adds: asset registry owned by the player (building, equipment unit, vehicle, employee) with an optional "used by business" field; payroll and rent paid by the player for all.
- Deletes: per-company `prem`, `eq`, `veh`, `units`, `lease`, `staff` storage; per-company payroll; per-company manager wage fields; company-owned head office staff. Generated landlord names.
- Risks: the largest data move; trade models (72 trades) read premises and equipment through `Company`; the migration of every reader (about 80 files).
- Player notices: still in engine only.

**Stage 3: Business as label (engine) (12 to 18 days)**
- Adds: `Business` label that groups assigned buildings, equipment, staff and customers; capacity, quality and demand computed from what is assigned; a business can have several buildings (this replaces chains); franchise becomes "another player runs your brand with your rules".
- Deletes: `Company` money fields (B1), `chain` records as separate companies (`Chains`, `ChainBranches`, `ChainHierarchy`, `ChainLocations`: 1,000+ lines reworked), intercompany supply, group supply rule, group entity money, foreign "entity" per business (premises abroad stay, but tax is the home country's).
- Risks: delegation ladder (`Manager*`) is per company; reworking it per business is a design choice. The special trade models have to be adapted one by one.
- Player notices: still engine.

**Stage 4: Player-to-player marketplace core (engine) (15 to 20 days)**
- Adds: listing model with five kinds (stock lots, equipment/vehicles, buildings to sell, buildings to rent, whole businesses) at the seller's price; buy, rent, withdraw; delivery; real goods inventory replacing cost-of-goods formula; lease contract; business bundle sale; moving a business into your own building; transfer and sale tax.
- Deletes: `Marketplace`, `PlaceMarket`, `OwnListings`, the supplier stack (about 3,300 lines), vendor pool in `EquipmentMarket`, formula sell-back, `StoreOrders` basket for generated offers, rival buyouts.
- Risks: this is the heart of the design. A world with no invented sellers is empty on day one; goods flows are not balanced until computer players exist (Stage 5). A market with only a handful of players may have no stock or no rental places at all (price-setting power goes to whoever is there). Needs a short list of rules: price bounds (or none), listing fees, expiry, and a "no one is selling" outcome for the player.
- Tests: new suites per listing kind; 63 supplier and 17 market suites change.

**Stage 5: Computer players that use the same actions (engine plus new server worker) (12 to 18 days)**
- Adds: a "player driver": policy code that reads a game state and calls the engine's player actions; runs the real engine on a Linux worker (the Engine package builds on Linux today). A seed set of computer players (one for each essential supply line and a few landlords) so the world is not empty. Deterministic and rate-limited.
- Deletes: SQL bots (`bots`, `bot_companies`, `bot_ledger`, `bot_trades`, about 25 functions), `Rivals` simulation, bot desk and bot buyers.
- Risks: server cost (a headless engine per computer player; saves must be stored and the weekly run is heavy); balance (a computer player that is too good or too weak distorts every price); anti-cheat (computer players must go through the same server checks as real ones, which is the point). Measure the weekly run time first (a spike in Stage 0).
- Player notices (after server stage): the world is made of other players only, some of them labelled computer.

**Stage 6: App: Home, Bank, Companies tab as activities list (13 to 20 days)**
- Adds: Activities list (each business, with how many staff, stock, open/closed), activity page ("how to run it": staff, stock, prices, premises), Home and Bank as the only money screens, loan screens without company, tax screen under one set of rules.
- Deletes: `CompanyMoney`, `CompanyFinanceBook`, `CompanyDashboard` profit tiles, `CompanyOwnership`, company bank accounts, company loan screens, group money screens, chain/network money cards (about 8,000 lines).
- Risks: design guard (`design-guard.py`), screens that read the old read-models (`CompanyScreenReads`, `ReadModels`). CI compile once per stage, but many compile errors at first (no Mac): plan for 3 to 5 compile cycles.
- Player notices: the Companies tab changes; no money on activity pages; Home and Bank show everything.

**Stage 7: App: marketplace screens by asset type (10 to 15 days)**
- Adds: one marketplace app with tabs Goods, Equipment and vehicles, Buildings (sell/rent), Businesses; list, edit price, buy, rent; my listings; messages.
- Deletes: the generated "places" and "new equipment" shopping screens, supplier directory and relationship screens, rival and competition screens.
- Player notices: shopping for stock, equipment and premises is now other players' offers only.

**Stage 8: Shares reconcile (per section D) (8 to 15 days)**
- Adds/changes: the chosen option in the engine, app (startups, joint ventures, boardroom) and server tables.
- Can be done after Stage 4 and run in parallel with Stage 6/7.
- Player notices: startups and joint ventures keep working but reflect the chosen model.

**Stage 9: Server (14 to 20 days)**
- Adds: asset-listing tables (five kinds), lease table, bundle sale, settlement rows for each, the computer-player worker, fresh world reset (`supabase/admin/2026-12-reset.sql` shows a reset script already exists).
- Deletes: bot SQL, desk prices and supply bots, company snapshots built from the old Company, server per-company cash reports.
- Risks: all online tests, sync, settlement idempotency; a single-player (offline) mode must still work with computer players that run locally or are simulated by the same driver.
- Player notices: fresh world for everyone; real players find each other's listings.

**Stage 10: Tests, tours, showcase, cleanup (10 to 14 days, partly inside each stage)**
- Rewrite `TourWorld`, `Demo.swift`, test hooks and `README` routes; delete tours for removed screens (about 40 of the 70 UI files); update `film-list.txt`.
- Delete save migrations (`SaveSystem/*`), keep a version stamp to refuse old saves.
- Player notices: fresh start for everyone (save reset), release notes.

**Suggested cut points to ship something earlier:** after Stage 1+6 (single account in the UI), after 4+7 (marketplace). Do not ship between stages 2 and 4: the world has no sellers.

---

## F. Open questions for the player

1. **Profit per activity.** Is it fine that a business shows no money at all, only activity numbers (customers served, items sold, stock, staff)? Or may the activity page show "sales" as a number (not profit)? Without any per-business figure, a player cannot tell which activity loses money.
2. **Customers.** Customers stay simulated (the town buys at the café)? Or are customers also players? This audit assumes simulated customers and simulated staff candidates stay, because only *traders* must be players.
3. **Staff market.** Applicants stay generated people (not players)? And are employees owned by the player through contracts only (no sale of people, but a business sale moves their contracts)?
4. **Business sale rules.** When a whole business is sold, do rented premises move to the buyer? (The landlord must agree.) Do loans stay with the seller (assumed yes)? Do the staff contracts move and does the staff have a say?
5. **Tax.** One bill under the home country: is it a single income tax on all player profit (no corporate tax at all), or one corporate-style tax? What happens with premises and sales in other countries (VAT, local rules)? Do we still allow businesses abroad?
6. **Bankruptcy.** With one account, a player who cannot pay goes bankrupt as a whole. Is that the rule? What is lost (all businesses, or sell-down by the bank)?
7. **Computer players.** How many at the start? Do they have visible names with a mark "computer player" or look like real players? Do they ever stop when real players cover the market (server bots do this today)? Must they appear in rankings?
8. **Empty market.** If no player sells flour, what happens to the baker? Does the business stop, or is there a minimum guarantee that a computer player always keeps one cheap offer? (A permanent cheap offer is the "faceless vendor" you want removed; a rule is needed.)
9. **Price limits.** May a seller ask any price (a 1,000,000 coin loaf)? Any limits, listing fees or taxes on sales? Do you want a sanity band around a reference price as the server has today (`0064`)?
10. **Rent.** Rent between players: monthly, fixed term, notice period, what if the tenant does not pay? Can a landlord evict? Can a tenant sub-let?
11. **Chains and franchises.** A chain becomes one business with several buildings: agreed? Franchising stays as "another player runs under your brand": royalties and brand standards stay?
12. **Shares.** Which of the three options in D (shares on the player, separate venture company, profit-share contract)? And do ordinary players start with shares/co-owners switched off until late game?
13. **Public exchange and rival groups.** Stocks of made-up rival groups (`PublicExchange`, `RivalGroups`) are not players. Remove, or replace by shares of real/computer players?
14. **Progress and rankings.** Levels, rankings, goals and the season pass use company profit and valuation in many places (`PlayerGoals`, `Valuation`, `Milestones`, `CompanyRanking`). Which player-level figure counts instead (net worth, income)?
15. **Existing content.** Gold, cosmetics, season pass, store and auctions stay as they are? (This audit assumes yes: they do not touch company money.)
16. **Fresh start.** One reset for everyone, one release, no old saves. Is any of the player's profile (level, gold, cosmetics) kept? (Account-level data is separate from the game save and can be kept.)
17. **Launch size.** The audit estimates 130 to 190 days of one agent. Is it one big release at the end, or releases at the cut points in section E (after stage 6 and after stage 7)?

## Decided by the owner (9 Dec 2026, working speed)
- Run as many helpers at once as the work allows, provided no two of them code the same part.
- Never queue CI runs: when a newer push contains everything an older run is checking, cancel the older run.
- An hourly check restarts any helper that a server restart stopped.

## Decided by the owner (9 Dec 2026, small rules)
- Loans like a real bank: normal loans up to about 5 times yearly income; buildings and machines can be mortgaged up to 70 percent of their value; a start loan for new players. Rate is the central bank rate plus a margin by credit score.
- Forced sale after the grace period: 75 percent of value, offered to players first, the bank buys the rest. During grace, new loans and big purchases are blocked.
- Factories and farms sell to players first; the simulated town always buys leftovers at a low price.
- Construction takes realistic time (house about 4 months, hotel 1 to 2 years).
- Insurance is optional, but required on any building that secures a loan.
- Farms have seasons; perishable goods spoil unless stored cold.
- Overnight helpers may commit, push and merge engine branches, start and restart helpers, run and cancel CI on engine branches, and clean the cloud workspace. Smaller points are decided within these rules and listed in the morning report.

## Decided by the owner (9 Dec 2026, shipping)
- Every time the app build is green, send it to TestFlight straight away; the screen tours, screenshots and tests run while the owner tests. Problems found go into the next build. This replaces "no tester builds until stage 6".

## Decided by the owner (10 Dec 2026, testing findings)
- Nothing sells unless the player chooses it: products start switched off; goods sales never exceed the stock actually held; a business earns nothing while setting up; every money movement has a clear reason.
- Every bottom sheet closes with its X, a swipe down or a tap outside.
- The round middle button is Home on inner screens and Next day only on Home. Tabs slide in the direction of the tab order. Group rows show an arrow.
- Next day: a 2-second full-screen city film (one per season, made with OpenArt) while the day runs, then a one-screen day report with one line per business.
- Sales match real life: products and services sell in whole units (only goods sold by measure, like litres or kilos, can be fractional), and money earned always equals units sold times the price charged. Product lists show units sold and money earned for the same period.

## Decided by the owner (12 Dec): pitch, fund, convert
- A venture starts as a pitch (campaign): the player chooses how to pitch it and pays for samples and marketing.
- Funding comes from the player and from other players (computer players look like players, so they count). No funding from anyone else.
- When 80% of the goal is reached the player can convert it into a regular company: choose premises, workers and manager. The company is run and can be sold like any other.
- If the goal is not reached by the deadline, everyone is refunded except what the player spent on samples and marketing.
- Backers get shares of the company that is created.
- It becomes the way ventures start; shares stay for companies that are sold. One home, replaces the old Startups crowd rules where they overlap.

## Decided by the owner (12 Dec): readability and customization
Readability (everywhere: business and group pages, Home, phone apps, pop-ups and hiring)
- The city picture stays, blurred and darkened behind cards so text always reads.
- Text is bigger and bolder: white values, clearer labels, follows the iPhone text size.
- Content never hides behind the bottom bar; headers are short.
Customization
- Problems today: hard to find, choices barely show in the game, confusing.
- One Customise screen under Profile with three parts: You, Your businesses, App look. The Store only sells and links there.
- App look: full themes (background, colours and card style together). Themes are the backgrounds already sold in the Store; the default is free, every other theme is bought with gold.
- Businesses: name, colour and an icon from a set.
- The avatar and business look show on the Home header and business rows, on marketplace listings and the exchange, and on rankings and player cards.
- Use art that already exists.

## Corrected by the owner (12 Dec, later): look and customization like modern apps
- Overall look: clean Apple-style, feels like Revolut: plain backgrounds, clear type, system-like lists, art only as accents. Replaces "picture blurred behind cards". Done through the shared design layer, not by rebuilding screens.
- Customization is three things: app settings like other apps (appearance, accent, sounds, haptics); a cosmetics shop like modern games (browse, preview, buy, use); branding for businesses (name, colour, icon).
- Purchases: wants a modern store (featured, bundles, daily offers, clear prices), direct real-money buys of looks, and a pass or subscription. New real-money products need the owner in App Store Connect; only existing products are used until then.

## Withdrawn by the owner (12 Dec, evening)
- The readability, look and customization work above is stopped and its code thrown away. Nothing from those two sections is to be built unless the owner asks again.

## Decided by the owner (12 Dec, evening): Wardrobe is the one place for customization
- Wardrobe holds: You (avatar, outfit, hair), app background and bank card, Your businesses (name, colour, icon; replaces the Customise screen on each business), app settings (accent colour, sounds, haptics).
- Wardrobe look: big live preview on top, item grid below, tap to try, one Use button; locked items show price and Buy right there.
- Cabinet moves to Profile as a trophy shelf that other players can see.
- Backgrounds: when one is used, cards turn solid dark and the picture dims automatically so text reads on every screen.
- Backgrounds show on every screen, dimmed, with solid cards.
- Profile, top to bottom: player card, key numbers, trophy shelf (the old Cabinet), then short links (Wardrobe, Settings).
- Store: one scrolling front page with a big featured banner, then rows (Featured, Daily deals, Bundles, Gold, Boxes, Pass). Selling features: daily deals with a countdown, bundles and a one-time starter pack, Best value and Most popular tags with bonus gold on gold packs, limited-time season items with days left. Deals, bundles and limited items are paid with gold only; real money buys gold packs as today (no new Apple products).
- Store animations: items shine and gently move, a short celebration on purchase then Use now (opens the Wardrobe), gold counter counts up or down; box openings unchanged.
- Offers outside the Store: a small offer card on Home and a Buy button on locked Wardrobe items; no pop-ups.

## Decided by the owner (12 Dec, evening): UI patch 3
- Buttons: one compact size everywhere; a larger one only for the single main action on a screen. Fixed in the shared button (discussions, hiring and all other screens).
- Bank app opens directly on the account.
- Insurance is removed from the company management screen; it lives only in the Insurance app.
- Phone apps never redirect into a business page: every action finishes inside the app, cleanly.
- Startup setup: step by step, one decision per screen with a progress line and a short summary at the end.
- Closing by dragging down or diagonally is removed from apps and screens; only the native Apple swipe back remains for apps and submenus. Pop-up sheets still close with X, swipe down or tap outside.
- Inbox opens on All: Needs you on top, then the rest grouped by day; filters stay as chips.

## Decided by the owner (12 Dec, late): what ships in 1.0 and what is parked
- Deleted for good: the old Startups app (software startups, crowd funding, its server parts where safe).
- Parked for later updates (kept in the project, each behind one switch, cheap to reconnect): pitch, ventures and the exchange; football club; luxury showroom and vault; expand abroad; franchising; auctions; AirStay short-term rentals; energy and commodity markets; lawsuits and big crisis events.
- No leak: parked features are not in the released app at all (no code, texts, pictures, buttons, news, level rewards, store items or server data that reveal them).
- 1.0 must be fully playable and enjoyable without them, with clean code ready for the App Store: no notes or prompts in code, no unused code, rewrite where needed.

## Decided by the owner (12 Dec, late): two apps
- Live app: the published game, parked features left out entirely.
- "Ledger Admin": a separate app installed next to the live one (own bundle id, icon and save; the owner creates the app entry in App Store Connect once). Offline only, no server. All parked features switched on, all levels and features open from the start, everything in the Store owned, and test tools: add money and gold, skip days, jump to a date.

## Decided by the owner (12 Dec, late): parking details (see PARKED_FEATURES.md)
- Parked features move to a separate private project; the main project stays public and builds free. The Admin app pulls the parked code in. A private project has to be created by the owner (steps to be given).
- AirStay is parked; renting premises lives in the Marketplace only.
- The big trades (salmon, shipping, airline, bank, insurance company, power, oil and gas) are parked together with Expand abroad.
- Levels that unlock nothing after parking keep existing and give gold or a cosmetic reward.
- Still open: whether personal investing and rival groups stay, and what exactly counts as lawsuits and crises.

## Approvals and decisions given by the owner (12 Dec, night): work without asking
- PC steps I may do myself in the browser: revoke old Apple certificates if the upload needs it; create the "Ledger Admin" app in App Store Connect; create the private GitHub project for parked features; adjust App Store Connect settings the builds need (TestFlight groups, test info). Sign-in and codes are typed by the owner.
- Live server: I may run the real world reset myself after the final dry run is clean and a backup exists.
- Releases: TestFlight for both apps automatically when green; I may also submit the live app for App Store review when everything is green.
- Cleanup without asking: delete finished helper branches and worktrees after merging; delete the old Startups app with its tests, server parts and tours; delete unused assets; spend OpenArt credits on films or art when a screen needs it (up to the 192 left).
- Personal investing and rival groups stay in 1.0.
- Parked: lawsuits and large crises (strikes, scandals, recessions). Small weather and everyday events stay.
- Balance: I tune from simulations and log every change in this plan for review.
- The Hire button opens the negotiation talk. Large payments in hiring use a normal confirm button, no hold. Levels that unlock nothing give gold, amounts picked by me. Ledger Admin uses the live icon with an ADMIN badge, named "Ledger Admin".

## Changed by the owner (12 Dec, night): full game first, parking later
- The 1.0 scope and parking of features is ON HOLD. Nothing is removed or parked now. The full game as it is gets finished, built and polished first, then released.
- The Admin app, leak guard and server shelving wait until the owner asks again. PARKED_FEATURES.md stays as the map for later.
- The approvals above still stand (PC steps, live reset after a clean dry run and backup, TestFlight, App Store submission, cleanup, balance tuning).
- The old Startups app is no longer deleted for now.

## Decisions by the owner (12 Dec, late evening)
- Old screens: review first, the owner picks what to fix (list in OLD_SCREENS_REVIEW.md).
- Fix text cut off: Marketplace header and hiring ask line. Other unconfirmed screen fixes skipped.
- Balance now: cafe hiring payback (must be 4 to 16 weeks) and huge computer-player listings. Idle-player drift skipped.
- Pitch backers get their share of profit every week.
- Update ideas saved in UPDATE_ROADMAP.md.
- Release order: backup, live world reset, final TestFlight, then App Store submission.
- Private repo for parked code and the Ledger Admin entry: prepare when Chrome is connected, move no code, parking stays on hold.
- Build 38 regressions to fix: broken pop-ups, notification bubbles, missing product pictures in the Marketplace, services shown twice (products use the same toggle menu as services). Smooth animations (count-up numbers, drawn graphs) restored and added.

## Co-owned companies (12 Dec, night)
- The biggest owner runs the company day to day. The board can vote to hire a manager instead.
- Votes are needed for: selling the company, big spending, loans, hiring or firing the runner or manager.
- A vote passes with more than half of all shares (at least 51 percent of voting rights).
- Profit is paid to owners every real day by share, by the server at one time for everyone. Losses are covered by company cash only.
- Owners selling shares offer them to co-owners first, then the Marketplace.
- Board meetings: an owner with at least 25 percent can call one, with 6, 12, 24 or 48 hours notice. Invite by push notification outside the app and in-app notification.
- Owners can vote in advance. Owners who neither attend nor vote in advance do not vote, and a decision still needs 51 percent of all voting rights.
- Owners who were away get a notification about decisions made when they come back.
- Home: the existing Group section. No new app.
- Shared (co-owned) companies run on the server: one game week per real day for everyone. The runner's phone sends only decisions (prices, stock, staff and the rest), never money; the server applies them at the next daily tick and works out profit from the company's own books. Playing fast on the phone does not move a shared company. Owners are paid after each daily tick.
- No speed limit on solo play or online effects; the server checks every trade and ranking update instead.

## Changed by the owner (12 Dec, 23:11)
- No parking after launch for now, no Ledger Admin app and no private repo. The full game ships as is.
- Before the App Store: clean code, no unnecessary files in the repo or the app bundle.

## Overnight approvals (12 Dec, 23:15)
- Fix every exploit finding (native/plans/EXPLOIT_AUDIT.md on engine/audit-exploits). Server fixes go live after local tests pass.
- The App Store release waits until all critical holes are fixed. TestFlight builds keep coming.
- The server keeps every player's money; the phone sends decisions only.
- Sign in with Apple is required for online play; solo play works without. Apple App Attest on; action limits per minute.
- No speed limit on weeks; the server checks every market action, ranking and trade instead.
- Rent and leases are paid by real time on the server.
- Build shared companies on the server and board meetings in Group overnight.
- Old screens: send the list only, fix none.
- Release when everything is green and the critical holes are fixed: backup, live world reset, final TestFlight, App Store submission.
- App Store listing prepared by Claude: description, keywords, screenshots, privacy and age rating.
- Ads: Apple's tracking permission prompt once; ads work either way.
- Delete the old Startups app; pitch replaces it.
- Unused art (13 Dec): keep and connect the box-opening videos (play on box opening), the box designs (Store items) and the spring items (a spring season). The world pictures and the startup picture are deleted.

## Feature inventory decisions (13 Dec, night)
- World (elections, voting, donating, president's desk) stays admin-only for now.
- Gift codes: bring back the admin code maker; players redeem in Settings > Redeem code.
- Fix the admin Bots tab for the 46 computer players; add a Support link in Settings; bring back machine financing and leasing; AirStay uses Marketplace buildings instead of its own building market.
- Today's shelf is replaced by daily deals (12 Dec Store decision); old shelf wording goes.

## Changed by the owner (13 Dec, ~00:50): online only
- No solo or offline play. The game is online only and always signed in with Sign in with Apple. One wallet, held on the server.
- Pitch self-backing is allowed; all backers' money is held (escrowed) until the pitch converts at 80 percent or is refunded.
- Company value (13 Dec): a company younger than 6 months (26 weeks) is worth only what it owns (premises, machines, stock; companies hold no cash, the player has one account); from 6 months its profit track record also counts. This stops new shops inflating net worth, levels and rankings.
- Company value multiple (13 Dec): from 26 weeks a company's profit record counts at 2.5 times its yearly profit (was 4). The server's net worth must use the same rule.
- Failing (13 Dec): a player who only presses Next day and makes no decisions goes bankrupt within at most 8 game weeks. No instant loss: clear warnings first (account in the red, bills due, a last-chance notice). The old 27-week grace freeze is replaced by this. Careless play (overhiring, overpricing, no restocking, spending a big loan, ignoring tax) also fails fast.

## Launch decisions (13 Dec, 02:15)
- FEATURE FREEZE: after the list in OWNER_REQUESTS.md is built, only fixes until launch. New ideas go to UPDATE_ROADMAP.md.
- Build before launch: an "update required" screen (server sets the minimum build), a maintenance screen switched on from the server, crash reports (Apple's built-in reports sent to our server, no third party).
- First 15 minutes: film the current start and show the owner before changing anything.
- No beta round: straight to the App Store when everything is green.

## Bedtime decisions (13 Dec, 02:30). The feature freeze starts after this list.
- Company money: find every place a business is treated as holding its own money and fix it; a business shows only what it earned and cost.
- Save slots are removed (one game per player, online only). No refund for bought slots; the world resets anyway.
- Sounds setting: leave as is.
- Bank: tapping a transaction opens its detail (what, who, why).
- Redo in the new look: Rankings and Friends, Goals and Season pass, Inbox and News, Founding and Day report (besides Luxury, AirStay, Marketplace, Insurance).
- Marketplace goods: picture, name, price per sensible pack (for example a 50 kg sack), amount picked with plus and minus. No raw per-kg rows with sliders.
- Inbox: short one-line cards answered right on the card; tap for the full message; similar ones grouped.
- Founding: one total price; details behind a tap.
- Bankruptcy: a short "what went wrong" screen, then start over with starting money; level, gold and cosmetics are kept.
- Milestones: a full-screen moment with a trophy and gold at the first million, 10M, 100M and 1 billion.
- Luxury opens by net worth, no application; owned items show on the profile for others.
- Invest: always real data, no dead ends (no "share unknown", no "try again", no analyst needed for basics).
- Go-live: security goes to the live server tonight as soon as its tests pass, together with the live world reset (backup first) and the build that contains it.
- App Store: Claude prepares the listing; the owner tests the final build and says go. No submission without him.
- At most 6 helpers at once, merged after each one.
- A build is ready for the owner only after every screen is photographed and checked for cut-off text and a large-text and VoiceOver check passes.
- Every morning: one short report plus a test checklist for the build.
- English only at launch.

## Suppliers come back (13 Dec, 02:40)
- The supplier system removed in stage 4b returns, connected to players instead of made-up sellers.
- Each business has Suppliers: real and computer players who sell what it needs. The player picks a supplier per product, negotiates terms and a contract (price, delivery, standing order) and restocks from them.
- Group buying: chains get a discount. A player's own farm or factory can supply his own companies.
- Relationship scores (better terms the longer you buy) do not come back.
- Raw goods leave the Marketplace. The Marketplace keeps premises, machines, vehicles, plots and businesses. Farms and factories sell their goods through supplier contracts and from their own page.
- Goods show as a picture, a name and a price per sensible pack.
- Owner answers, 13 Dec 12:15 and 12:40: automatic refill below level 6 stays. Contracts renew on the same terms with an Inbox note. Payment is when ordering, no 14 or 30 day terms. Only one supplier per product.
- No negotiation talk for suppliers. A seller's price is the price it already set for that product in its own business management, the same price it sells at; business customers pay that price. There is no separate supplier price. Computer sellers use their listed price and their stock is their capacity.
- The buyer picks one supplier per product from a list: picture, seller face and name, price per pack, how much of the weekly need it can cover, Choose. Cheapest first, full sellers greyed out. Computer players pick by price and free capacity on their own; real players pick by hand. A short tutorial shows the first time Suppliers opens, using the existing coach marks.
- Selling is automatic: a business that makes or stocks a product is offered as a supplier. The seller gets an Inbox note for each new business customer with the weekly order and how much capacity is now used; when nearly full it says to expand or open another location in the same chain. Orders above capacity are refused and the buyer sees the seller as full.
- Capacity is what the seller makes or stocks per week (farms and factories: machines and staff; shops and wholesalers: shelf space of the premises). More locations or bigger premises give more capacity. "Promised to business customers" is the sum of the weekly orders of all contracts on that seller and product.
- What can be supplied: the goods each trade already uses. New goods must plug in through the data files only (the owner wants the economy closed into one circle before release: cars, fuel, meat, fish, salon and clinic supplies, building materials, business services; another helper writes that design first).
- Big customer deals (13 Dec, 02:25): they come back for private customers only (large private orders the player can win and negotiate). Business customers are always players, never made-up companies. Rivals and buyouts, TechPro and the friend discount stay removed unless the owner asks.

## Built from the night approvals (13 Dec): patch-approved
- Level gold: every level 2 to 100 already paid gold; levels 23 to 30 unlock no feature, so their gold now rises: 23: 3, 24: 3, 25: 4 (and the tux), 26: 4, 27: 5, 28: 5, 29: 6, 30: 8 (and the camel coat). Before: 2 each, 4 at level 30. Level 1 starts the game and pays nothing. Server catalogue regenerated as migration 0140.
- Level-up pop-up: shows the gold and the outfit picture; a level with no unlock reads "Reward: Gold for reaching it" instead of "Nothing new".
- No hold-to-sign in hiring: the hiring and pay talks use one Confirm button; job ad, agency, bigger premises and adviser hire use the normal Pay button; paying for a staff course is a normal button.
- Hold stays where it cannot be undone or the sum is very large: letting a worker go, laying off, closing or opening a location, leaving a franchise or group, franchising, founding a company, buying boxes and big luxury sales, donations, votes, energy orders and drilling, and other talks with a large amount.
- The Hire button already opened the negotiation talk directly (checked on applicant rows and manager candidates).
- Plain words: staff mood rings are gone from the Team lists, the ownership list and the talk header; the word (Happy, Content, Mixed, Unhappy, Leaving) is shown instead. The Expand abroad note no longer gives percentages.

## Built from the bedtime decisions (13 Dec): patch-approved
- Bank: tapping a movement (Account tab latest movements, Statements lines) opens one detail screen with what, who, why, date and balance after; the old company transaction screen is replaced. Engine test: every statement line has a readable reason.
- Milestones: the first 1 million, 10 million, 100 million and 1 billion of net worth already had a trophy and a full-screen trophy moment; they now carry gold: 5, 15, 40 and 100. Gold is paid once per device through the local vault. When the game is online the vault cannot be credited without a server change, so the moment says the gold arrives with the next server update and the amount is kept in the device settings (ledger.milestone.goldWaiting). Waiting for the server.
- Invest: share of the market is a real percent without an analyst (analysts still add precision, forecasts and reports); no "Share unknown", no "Try again", no "Not measured"; empty states say what to do. A wrong percent on the company market page (100 times too big) is fixed.
- Moments: rank, level and milestone moments share one layout: the card is only as tall as its content; a rank-up shows "New rank" with the title large, the gold and outfit picture of that level, and one "Next" line (the line under the card is gone).

## Idle shops and managers (13 Dec 16:45)
A shop nobody acts on loses customers (50 percent a week after one idle week); owner actions bring them back. A manager of quality 0.6 or more keeps them, weaker managers lose a share. Start cash is smaller (keep 20 percent, 3 weeks of costs as a grant) and the overdraft line is 10000. See OVERNIGHT_CHOICES.md "Idle shops earn less".
