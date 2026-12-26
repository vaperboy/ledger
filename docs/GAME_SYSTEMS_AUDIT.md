# Magnate (Ledger): game systems audit

Checked 25 Dec 2026 against `claude/next-build` at `a78b6f174` (batch 11), compared with `main` at `b19506a26` (TestFlight build 74). Sources: the files themselves and CI run records. Nothing was run on a device for this audit.

## How to read it
| State | Meaning |
|---|---|
| **Tested** | In build 74 and covered by automated tests. Not a promise that it is free of faults. |
| **Built, unseen** | Code is on `next-build`; its screens have not been seen running in a build, or its server part is not live. |
| **Partly** | A named part is missing. |
| **Planned** | Decided, no code. |

Three facts that apply to everything:
1. `next-build` at this commit has had **no CI run at all** (commits are marked `[skip ci]`). The last Mac compile of this branch that CI passed is `877cf922d` (run 51638293170, 24 Dec 17:52 UTC); later parts were reported compiled on the rented Mac up to batch 6, batches 7 to 11 are not recorded as compiled.
2. The live server has migrations up to `0191` (status read, run 51559957049, 24 Dec; no migrate run since). Everything numbered `0192` to `0422` is **not live**.
3. "Tests" lists test classes that exist. It does not say they pass on this commit (see `QA_BASELINE.md`).

## Size on `next-build`
- Engine: `native/Engine`, pure Swift, double-entry ledger, all rules. 576 test files, 609 test classes, about 4,000 test functions.
- App: `native/App/Ledger`, SwiftUI over one `GameStore`. 162 or more unit test files; UI tours, films and screen pictures in `LedgerUITests`.
- Server: Supabase, 231 migrations, 138 SQL test files, edge functions `admob-ssv`, `apple-revoke`, `attest`, `invite`, `send-push`, `store-notify`, `store-purchase`.
- 91 trades in the picker. iPhone only, iOS 18+, English only, 32 sound files, gold skyline app icon, shown name "Magnate".

## Systems
Paths: `E:` is `native/Engine/Sources/`, `A:` is `native/App/Ledger/`, `F:` is `A:Features/`. "Server" is the migration numbers; "-" means on the phone only.

### Starting and running a company
| System and what it does | Engine | App | Server | Tests | State |
|---|---|---|---|---|---|
| **Start a business**: pick trade, place, sign, money, sign the paper | `E:Businesses`, `E:Simulation/StartChoices*` | `F:Founding` | 0232 | StartChoices, StartPayback, EveryTradeCanOpenAndRun; sql start_city_supply | Tested; new step pages and four first trades unseen |
| **Company pages**: today, team, results, manage, sales, customers, growth | `E:Businesses`, `E:Simulation/CompanyPageReads` | `F:Company` | - | CompanyPageReads, CompanyScreenReads, CompanyTabs; app CompanyScreens | Tested (build 74); redrawn pages unseen. Owner said on 24 and 25 Dec they do not match the mockups |
| **Prices and marketing**: price sheet with people reacting; ads ordered from agencies, game-run or players' | `E:Simulation/PriceCrowd`, `E:Businesses/Agencies` | `F:Marketing`, `F:Company/ItemPrice*` | 0290, 0291 | PriceCrowd, AgencyOrder, AgencyCampaign; sql agency_orders | Built, unseen |
| **Suppliers**: one per good, price, capacity, group buying | `E:Businesses/Supplier*` | `F:Suppliers` | 0160 | SupplierContract, SupplierFailure, SupplierTradeNeeds | Tested |
| **Hiring, staff, wages** | `E:Employees`, `E:Businesses/Hiring*` | `F:Staff` | - | HiringRebuild, HireOnePath, MarketWage | Tested; free replacement of an early leaver unseen |
| **Shared job market and town tools** | `E:Businesses/JobMarket`, `E:Simulation/CityJobs` | hiring pages, Admin | 0355 | CityJobs, CityWork; sql city_work | Built, unseen |
| **Managers**: authority, weekly budget, targets | `E:Businesses/Manager*` | `F:Staff/Manager*` | - | ManagerHiring, ManagerAuthority, ManagerTargets | Tested; new manager page unseen |
| **Contracts and tenders** (talks) | `E:Businesses/ContractTalk`, `JobContracts` | `F:Contracts`, business Sales | - | ContractTalk, JobContracts, VolumeTenders | Tested |
| **Payment contracts**: buy by signature, pay daily | `E:Simulation/PaymentContract*` | `F:Contracts/Contract*` | - | PaymentContract; app PaymentContractFlow | Tested |
| **Market research** | `E:Businesses/MarketResearch` | `F:Company/GrowthBrandResearch` | - | only touched by RealRules | Tested (thin) |
| **Weekly focus** (Inbox decision) | `E:Businesses/WeeklyFocus` | Inbox | - | only touched by DecisionDelivery, Engagement | Tested (thin) |
| **Extra locations and stores** | `E:Businesses/BusinessLocations`, `Stores`, `StorePlans` | `F:Company/OpenStoreFlow` | - | BusinessLocations, StorePlans, StoreForecast | Tested |
| **Factories, farms, production, stock** | `E:Production` | `F:Build/ProductionSection`, company pages | 0198 | ProductionLine, ProductionRun, FarmFactory; sql farm_factory_goods | Tested; "farms earn only from their lines" unseen, 0198 not live |
| **Franchising** | `E:Businesses/Franchis*` | `F:Franchise` | - | FranchiseSteps, FranchiseStandards, FranchiseReads | Tested; brand page unseen |
| **Football club** | `E:Businesses/FootballModel`, `ClubSquad` | `F:Company/CompanyClub` | - | ClubSquad, ClubGateForecast | Tested; new pages unseen |
| **Expand abroad** | `E:Businesses/Abroad`, `Expansion` | `F:Company/ExpandAbroadView` | - | BuildAbroad, AbroadCompliance, Import | Tested |

### Group
| System and what it does | Engine | App | Server | Tests | State |
|---|---|---|---|---|---|
| **Group view, boardroom, owners, partners** | `E:Businesses/CoOwnership`, `CapTable`, `BoardMeetings` | `F:Group` | - | BoardMeeting, CapTable, CoOwnership; app GroupPages | Tested; redrawn pages unseen |
| **Chain**: own farm, factory and shops supply each other | `E:Simulation/GroupChain` | `F:Group/GroupChain` | - | GroupChain | Built, unseen |
| **Head office and directors** | `E:Businesses/Headquarters`, `E:Simulation/GroupOffice`, `E:LateGame/Directors` | `F:Group/GroupHeadOffice` | - | GroupOffice | Built, unseen |
| **Goals for the year** | `E:Simulation/GroupYearGoals` | `F:Group/GroupGoals` | - | GroupYearGoal | Partly: reward is good name and logos; the sign or flag art is missing |
| **Joint ventures** | `E:Events/JointVenture*` | `F:JointVentures` | - | JointVenture, JointVentureRemote | Tested |

### Map, city, property, homes
| System and what it does | Engine | App | Server | Tests | State |
|---|---|---|---|---|---|
| **City map**: places, plots, renting, building, letting; zones and town rules | `E:Property/City`, `E:Property` | `F:Build` | 0200-0208 | CityRules, CityZones, City, BuildPlot, PlotLetting; sql city_* | Built, unseen (plots and construction were in build 74; the city map is new). Owner: map far from the mockups |
| **Own building, floor by floor** | `E:Property/BuildingFloors` | `F:Build/Building*Page`, `F:AirStay/AirStayFloors` | 0345, 0346 | BuildingFloor; sql building_floors | Built, unseen |
| **Plot and building dressing**, building looks | `E:Simulation/PlotDressing`, `E:Businesses/PremisesLooks` | `F:Build/PlotLook`, `F:Company/CompanyBuildingLookPage` | - | PremisesLook | Partly: other players cannot see your look |
| **Areas**: crowds, noise, risk, land yield, streets, map layers, street of the month | `E:Property/City/Life/Area*` | `F:Build/CityArea*` | 0380 | AreaLife, AreaHook; sql city_street_votes | Built, unseen; the winner's plaque is not drawn |
| **People of the city** | `E:Property/City/Life/People*` | `F:Build/CityPersonCard`, Customers, Team | - | CityPeople | Built, unseen |
| **Building together**: shopping centre, joint build, contests, parties, rare places | `E:Property/City/Life/Together*` | `F:Build/CentrePages`, `VenturePages`, `SharedPlacePanel` | 0300-0305, 0350-0354 | CityTogether, CityCentreTenancy; sql together* | Built, unseen |
| **Funding big projects** | `E:Property/City/Life/TogetherFunding` | `F:Build/Funding*` | 0306-0308, 0395 | CityTogether; sql funding_pages | Built, unseen |
| **City services**: jobs on buildings, offers, standing deals, estate agents | `E:Property/City/Life/Services*` | `F:Services` | 0320, 0321 | CityServices, CityServicesMoney; sql city_services | Built, unseen; letting through agents not built |
| **Deliveries, harbour warehouse, supply deals** | `E:Businesses/DeliveryRules` | `F:Suppliers/Delivery*`, `WarehouseScreen` | 0350 | Delivery, LocalGoods; sql goods_deals | Built, unseen |
| **Traffic, jams, road money, road projects, lawsuits** | `E:Businesses/TrafficRules` | `F:Roads`, Admin | 0385, 0386 | Traffic; sql roads | Built, unseen |
| **Homes**: rooms, garage, collections, renovate, flip, sell | `E:Simulation/Home*` | `F:Homes` | 0250-0257 | Homes; sql homes* (6); app HomesApp | Built, unseen |

### Late game
| System and what it does | Engine | App | Server | Tests | State |
|---|---|---|---|---|---|
| **Landmarks** | `E:Simulation/CityLandmarks`, `E:LateGame` | `F:Build/LandmarkPages` | 0313, 0315 | LateGame; sql late_game | Built, unseen |
| **Hosted events, sponsoring, museum, Most helpful** | `E:LateGame`, `E:Simulation/Museum` | `HostedEventPages`, `SponsorPages`, `MuseumPages`, `HelpfulRanking` | 0311, 0312, 0314, 0316 | LateGame, LateGameAppReads | Built, unseen |
| **Fairness**: starter plots, protected customers, big-group cost | `E:LateGame` | map card, Group | 0310 | LateGame | Built, unseen |

### Money and markets
| System and what it does | Engine | App | Server | Tests | State |
|---|---|---|---|---|---|
| **Bank, loans, tax, bankruptcy** | `E:Finance`, `E:Simulation/Bank*` | `F:Bank` | - | BillsAndLoans, TaxBill, LoanFlow, SecuredLoan | Tested; money trouble page unseen |
| **Insurance** | `E:Businesses/Cover`, `Claims`, `Accidents` | `F:Insurance` | - | InsuranceClaims, CoverRules | Tested |
| **Stock exchange, funds** | `E:Investments`, `E:Businesses/Exchange*` | `F:Market` | earlier migrations | PublicExchange, CommodityExchange | Tested |
| **Pitch and ventures** | `E:Ventures` | `F:Ventures` | earlier | PitchRules, VentureVoting, VentureTradeExploit; sql pitch_escrow | Tested |
| **Marketplace** | `E:PlayerMarket` | `F:Marketplace` | 0183 | PlayerMarketBuy, PlayerMarketModel; sql player_market_* | Tested |
| **Auctions** | `E:Simulation/AuctionRules` | `F:Auctions` | 0183 | AuctionRules; sql auctions_open | Tested |
| **Selling a company** by bids, deal screen, deal chat | `E:Simulation/CompanyPackage`, `PlayerCompanyDeals` | `F:Company/CompanySaleSection`, `F:Marketplace/DealScreen` | 0240, 0370 | MarketplaceBusinessSale; sql business_sales_marketplace | Built, unseen. **0240 drops `buy_company_listing`, which build 74 calls** |
| **Private offers** | `E:Simulation/PlayerCompanyDeals` | `F:Friends/PrivateOffers*` | 0192 | PrivateDeals, PrivateOfferBooking; sql private_offers | Built, unseen |
| **Looks market** (resell looks for gold) | `E:Simulation/LookTrade` | `F:Marketplace/Look*` | 0375 | LookTrade; sql look_market | Partly: home styles, furniture and six building styles cannot be sold |
| **Market price right now** | `E:Simulation/CityMapReads` | `F:Marketplace/MarketStrip*` | 0340, 0341 | sql market_averages; app MarketStrip | Built, unseen |
| **AirStay** (all renting and letting) | `E:Businesses/PlaceMarket` | `F:AirStay` | earlier | PlaceLetting; sql rent_clock | Tested; homes and floors inside it unseen |
| **World economy and trade between countries** | `E:Businesses/SharedEconomy`, `TradeRoutes` | `F:World` (from News: countries, trade, news) | 0280, 0281 | SharedEconomy, ExportSales, RecessionSales; sql world_economy | Partly: imports do not use the shared freight and duty table; city rivals are still computer companies inside the save |
| **Computer players** (look like players) | `E:ComputerPlayers` | none | earlier | ComputerPlayerWorld, ComputerPlayerGuard; sql computer_players | Tested |

### Player, progress, store
| System and what it does | Engine | App | Server | Tests | State |
|---|---|---|---|---|---|
| **Home, bottom bar, start menu, tutorial** | `E:Simulation/DailyDigest`, `FirstSteps` | `F:Home`, `Root`, `Start` | - | DailyDigest, Tutorial; app HomeLayout | Tested; new Home and 17-step tutorial unseen |
| **Next day and day report** | `E:Simulation` | `F:NextDay` | - | DayLoop, DayReport; app DayTurn | Tested; loop fix after build 74 unconfirmed |
| **Decisions, events, news** | `E:Events` | `F:Decisions`, Inbox | - | EventSystem, Decisions; app EventRouter | Tested |
| **Goals, missions, level ladder** | `E:Simulation/PlayMissions` | `F:Goals` | - | Ladder, GoalClaims; sql progression | Tested; redrawn Missions page unseen |
| **Battle Pass** | `E:Simulation` season content | `F:Season` | 0334 | SeasonPass, PassPacing; sql pass_bonus, fair_pass | Tested; redrawn pass pages unseen, server cap (0334) not live |
| **Store**: gold, boxes, looks, plans, money packs, deals | `E:Simulation` | `F:Store` | 0295-0297, 0365 | GoldBoxes, Store, PurchaseCatalog; sql store_* | Tested; redrawn Store unseen. Purchases never tested in this audit |
| **Profile, Wardrobe, company look, trophies** | `E:Simulation`, `E:Events/Trophies*` | `F:Profile`, `Wardrobe`, `Trophies` | 0272 | Cosmetics, TrophiesMore | Tested; company look studio unseen |
| **Luxury** | `E:Businesses/Luxury*` | `F:Luxury` | - | LuxuryAccess | Tested |
| **Rankings and reviews** | `E:Businesses/CompanyRanking` | `F:Rankings` | 0332 | sql fair_boards, board_scopes | Tested; profit-per-week board not live |
| **Friends, challenges, player groups, chat** | `E:OnlineLogic` | `F:Friends`, `PlayerGroups` | 0333 | FriendChallenge; sql friends_play, fair_friends | Tested; per-week averages not live |
| **Inbox, Settings, What's new, Phone** | `E:GameCore` messages | `F:Inbox`, `Settings`, `WhatsNew`, `Phone` | - | MessageStore, InboxLayout, PhoneApps | Tested |

### Accounts, safety, running the game
| System and what it does | Engine | App | Server | Tests | State |
|---|---|---|---|---|---|
| **Guest play and sign in** | `E:OnlineLogic/AccountNeeds` | `F:Account` | 0331, 0365 | AccountNeeds; sql guest_upgrade, guest_plans | Built, unseen |
| **Saves and cloud backup** | `E:SaveSystem` | `A:Core/SaveWriter` | earlier | SaveVersion, SaveStore, LegacySave | Tested; new save steps must be checked with a build 74 save |
| **Delete account, export** | `E:OnlineLogic/AccountSnapshot` | `F:Settings` | 0397 | sql account_delete | Tested; text removal (0397) not live |
| **Fair time limits** (week ceiling, money allowance) | server | - | 0330-0334 | sql fair_time, fair_money | Built, not live |
| **Name filter, report, block** | `E:GameCore/NameFilter` | Admin > Reports | 0390-0392 | NameFilter; sql text_filter, moderation | Built, not live |
| **Notifications and push** | `E:Simulation/AwayNotices` | `A:Core/Push*`, `Reminders` | 0180, 0270, 0420, 0422 | AwayNotice; sql push_categories, event_pushes | Tested for build 74 types; newer types not live. `send-push` needs redeploying |
| **Analytics, owner numbers, crash reports** | - | `A:Core/Diagnostics`, Admin | 0150, 0177, 0271, 0421 | sql analytics, owner_health; app Analytics | Tested up to 0177; 0271 and 0421 not live |
| **No connection, update required** | - | `A:Core/Online/LaunchGuard` | earlier | LaunchRules; sql launch_essentials | Tested |
| **Rewarded ads** | - | `A:Core/Ads` | earlier | app TrackingPolicy | Tested (thin) |
| **World elections** (admin only) | `E:Simulation` | `F:World`, Admin | earlier | Government | Tested; not for players until 2.0 |

### Planned, no code
Mini games, politics and city votes for players (2.0), themed seasons, role changes as the group grows, one special mechanic per trade, company life stages, languages other than English.

## Gaps found while checking
1. The first TestFlight build is to hide unfinished screens and list what is missing (decision D089). No hiding switch and no missing list were found in the repository.
2. `OWNER_REQUESTS.md` on `next-build` sends "left out" items to `swarm/LATER.md`. That file is not in the repository, so the list would be lost.
3. `context/CURRENT_STATUS.md`, `TEST_STATUS.md` and `TASK_BOARD.md` still describe 8 Dec.
4. `GAME_MAP.md` section 8 is stale in places (suppliers and insurance open at level 1 in the code; company value and Marketplace items are old), and it has several doubled rows.
5. Rules added after build 74 change balance: hardware stores earned above the limit and a first boutique or kiosk almost nothing (owner log, 24 Dec); three balance tests were failing on the area branch (run 51729502582).

The 19 Dec audit (supplier needs per trade, duplicate code, event inventory) is in git history; current duplicates and dead code are tracked in `native/plans/file_map_findings.md` and `FILE_MAP.md`, supplier needs in `goods_use.json` and `overhead_shape.json`.

## Business money
- Business money: one store (checked 24 Dec). The second store was a retained-cash number on every business (`act.retained`); it was deleted on 20 Dec with save step 22 (`one-store-for-business-money`). What is left is not a copy, and `BusinessMoneyStoresTests` keeps it so:
    - `GameState.cash`: the only spendable money of the player. No business has a balance. A joint venture (`Venture.cash`) and computer players (`computerCash`) have their own money; it moves to or from the player only through `Ledger`.
    - `cash0` and `flow`: opening money and the sum of all moves, read only by `Ledger.gaps` to report cash changed outside the ledger.
    - `led` (`AccountingLedger`): exact money moved per business, per week, for 104 weeks. `log` (`statement`): whole-number bank lines per day with the balance after, for all money, last 600 lines.
    - `Company.activity`: the results of one business, with costs that move no money (wear) or are paid later. `PlayerBooks`: the player's own results, with homes and buildings, without the past of a bought business; its stored week starts on day 0, a business week on that business's own day, so neither is shown as "this week": Home and the business cards show the last 7 days from `lastSevenDays(_:)` and `playerLastSevenDays` (sum of the live businesses, without homes and buildings).
    Rivals vs computer players is now one (done 20 Dec). Selling a business (Marketplace only) and renting out places (AirStay only) are now one each.
