Found by reading the code on `engine/player-company` (13 Dec 2026). Nothing is deleted; this is a list for the owner to decide. Re-run the scan with `python3 native/tools/ops/file_map.py --audit` (types declared twice, app files no route or type reaches, engine functions with no caller). `--check` fails if a path named here no longer exists, so edit this file when you remove or move one.

**Features implemented twice**
- Store shelf: `A:Features/Store/StoreShelfView.swift` is a second Store front. The Store tab runs on `A:Features/Store/StoreApp.swift` with `StoreFront` and `StoreFeatured` sections. Its route `NavRoute.storeShelf` is never pushed; only the gallery opens it. It also carries a second "Save slots" row.
- Save slots: Settings (`A:Features/Phone/SettingsView.swift`) and the unreachable shelf above both open `A:Features/Phone/SaveSlotsView.swift`; the engine side is one (`E:SaveSystem`).
- Selling a business: `E:Events/CompanySale.swift` with `A:Features/Companies/CompaniesForSale.swift` and `CompanySaleSection` is the old company sale; `E:PlayerMarket/Listing.swift` (kind Businesses) is the Marketplace one. Three types are named Listing (`E:Businesses/PremisesListings.swift`, `E:Events/CompanySale.swift`, `E:PlayerMarket/Listing.swift`).
- Renting out places: AirStay runs on `E:Businesses/PlaceMarket.swift`, `ComputerLandlords.swift` and server `market_listings`, while Marketplace leases run on `E:PlayerMarket` and `player_market_leases` (GAME_MAP section 8, item 4).
- Rivals: `E:Businesses/Rivals.swift`, `RivalGroups.swift`, `RealRivals.swift`, `RivalPriceCut.swift`, `RivalStories.swift` against `E:ComputerPlayers` and `A:Features/Market/MarketCompetitors.swift` (GAME_MAP section 8, item 3). Server bots (migrations 0017, 0071 to 0078, 0115 retires them) against `computer_players` (0111 to 0114).
- Business money: `E:Finance/AccountingLedger.swift`, `CompanyFigures.swift` and `Payments.swift` against the one account in `E:GameCore/State/PlayerBooks.swift` (GAME_MAP section 8, item 2).
- Starting a company has two flows: `A:Features/Start/FounderSetupScreen.swift` (first run, from `StartView`) and `A:Features/Founding/FoundCompanyScreen.swift` (Home > Start a business). Check they can share one.
- Marketplace has two entry points for buying: `A:Features/Phone/MarketplaceApp.swift` (Buy, Deals) and `A:Features/MarketTrade` (Trade) (GAME_MAP section 8, item 5).
- Admin Bots tab `A:Features/Online/AdminBotsSection.swift` still lists computer players beside the server bot code above.

**Screens and files no route or type reaches**
- `A:Features/Store/StoreShelfView.swift` (route never pushed, see above).
- `A:Features/Phone/ShopKit.swift` has no code, only imports.
- `A:Design/Events/MBCashTint.swift` is an empty extension.
- `A:Features/Companies/HireFeedback.swift`: type `HireFeedback` is used nowhere else.
- `A:Core/Online/SupabaseFriendPlay.swift` and `SupabaseMarketplace.swift` are only protocol extensions of `SupabaseOnlineService`; keep until the protocol methods they implement go.
- Routes only tests and the gallery use: `NavRoute.galleryStates`, `galleryEmpire`, `gallery`.
- The whole `A:Features/Gallery` folder and `A:Design/Gallery` are developer galleries, reached only through `NavRoute.gallery` and test hooks.

**Engine functions nothing in the app or engine calls** (no test calls them either)
- `E:Businesses/Ambitions.swift`: buyPriceFactor
- `E:Businesses/LivingWorld.swift`: isDark
- `E:Businesses/LuxuryExtras.swift`: offerBonus
- `E:Businesses/ManagerMeetings.swift`: analystReport
- `E:Businesses/PriceReaction.swift`: lowestOwnPrice, reactionScore
- `E:Businesses/Rivals.swift`: nextMove
- `E:Events/CompanySale.swift`: traction
- `E:GameCore/State/GameState+EquipmentHoldings.swift`: moveEquipmentLines
- `E:Simulation/EmploymentReads.swift`: groupSetLevel
- `E:Simulation/PlayerMarketServerGoods.swift`: detachServerListing
- `E:Simulation/StructureTree.swift`: structureHealth
- `E:Simulation/TeamSearch.swift`: teamPeople
- `E:Simulation/WorldRulesActions.swift`: setGovernmentAdmins

104 more engine functions are called only from tests (62 in Simulation, 29 in Businesses, the rest in Property, GameCore, Events and others); `--audit` prints them as `TESTS-ONLY`.
