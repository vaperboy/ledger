Found by reading the code on `engine/player-company` (13 Dec 2026). Nothing is deleted; this is a list for the owner to decide. Re-run the scan with `python3 native/tools/ops/file_map.py --audit` (types declared twice, app files no route or type reaches, engine functions with no caller). `--check` fails if a path named here no longer exists, so edit this file when you remove or move one.

**Features implemented twice** (still open; save slots, the store shelf and the Admin Bots naming are done)
- Selling a business: `E:Events/CompanySale.swift` with `A:Features/Companies/CompaniesForSale.swift` and `CompanySaleSection` is the old company sale; `E:PlayerMarket/Listing.swift` (kind Businesses) is the Marketplace one. Three types are named Listing (`E:Businesses/PremisesListings.swift`, `E:Events/CompanySale.swift`, `E:PlayerMarket/Listing.swift`).
- Renting out places: AirStay runs on `E:Businesses/PlaceMarket.swift`, `ComputerLandlords.swift` and server `market_listings`, while Marketplace leases run on `E:PlayerMarket` and `player_market_leases` (GAME_MAP section 8, item 4).
- Rivals: `E:Businesses/Rivals.swift`, `RivalGroups.swift`, `RealRivals.swift`, `RivalPriceCut.swift`, `RivalStories.swift` against `E:ComputerPlayers` and `A:Features/Market/MarketCompetitors.swift` (GAME_MAP section 8, item 3). Server bots (migrations 0017, 0071 to 0078, 0115 retires them) against `computer_players` (0111 to 0114).
- Business money: `E:Finance/AccountingLedger.swift`, `CompanyFigures.swift` and `Payments.swift` against the one account in `E:GameCore/State/PlayerBooks.swift` (GAME_MAP section 8, item 2).
- Starting a company has two flows: `A:Features/Start/FounderSetupScreen.swift` (first run, from `StartView`) and `A:Features/Founding/FoundCompanyScreen.swift` (Home > Start a business). Check they can share one.
- Marketplace has two entry points for buying: `A:Features/Phone/MarketplaceApp.swift` (Buy, Deals) and `A:Features/MarketTrade` (Trade) (GAME_MAP section 8, item 5).
- Save slot items: the catalogue still has three `saveSlot` gold items (gold.slot.1 to 3), the season reward slot.extra and their server rows (migrations 0081, 0155 and the price table). They do nothing now. Remove them with the next generated catalogue.

**Screens and files no route or type reaches**
- `A:Core/Online/SupabaseFriendPlay.swift` and `SupabaseMarketplace.swift` are protocol extensions of `SupabaseOnlineService`; their members are called through the service protocols, so they stay. In `SupabaseMarketplace.swift` only marketBrowse and marketMine have a caller outside tests and mocks; marketList, marketCancel, marketBuy, marketOffer, marketRespond, marketAnswer and marketWithdraw have none (Marketplace owner decides).
- Routes only tests and the gallery use: `NavRoute.galleryStates`, `galleryEmpire`, `gallery`.
- The whole `A:Features/Gallery` folder and `A:Design/Gallery` are developer galleries, reached only through `NavRoute.gallery` and test hooks.

**Engine functions nothing in the app or engine calls**
- `E:Businesses/Rivals.swift`: nextMove (made-up rivals, left to that cleanup)
- `E:Events/CompanySale.swift`: traction (selling a business, left to that cleanup)
- `E:Simulation/WorldRulesActions.swift`: setGovernmentAdmins (only an app test, ElectionSummaryTests, calls it)

104 more engine functions are called only from tests (62 in Simulation, 29 in Businesses, the rest in Property, GameCore, Events and others); `--audit` prints them as `TESTS-ONLY`.
