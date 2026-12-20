Found by reading the code on `engine/player-company` (13 Dec 2026). Nothing is deleted; this is a list for the owner to decide. Re-run the scan with `python3 native/tools/ops/file_map.py --audit` (types declared twice, app files no route or type reaches, engine functions with no caller). `--check` fails if a path named here no longer exists, so edit this file when you remove or move one.

**Features implemented twice** (still open; save slots, the store shelf and the Admin Bots naming are done)
- Rivals: `E:Businesses/Rivals.swift`, `RivalGroups.swift`, `RealRivals.swift`, `RivalPriceCut.swift`, `RivalStories.swift` against `E:ComputerPlayers` and `A:Features/Market/MarketCompetitors.swift` (GAME_MAP section 8, item 3). Server bots (migrations 0017, 0071 to 0078, 0115 retires them) against `computer_players` (0111 to 0114).
- Business money: `E:Finance/AccountingLedger.swift`, `CompanyFigures.swift` and `Payments.swift` against the one account in `E:GameCore/State/PlayerBooks.swift` (GAME_MAP section 8, item 2).
- Starting a company has two flows: `A:Features/Start/FounderSetupScreen.swift` (first run, from `StartView`) and `A:Features/Founding/FoundCompanyScreen.swift` (Home > Start a business). Check they can share one.
- Marketplace has two entry points for buying: `A:Features/Marketplace/MarketplaceApp.swift` (Buy, Deals) and `A:Features/MarketTrade` (Trade) (GAME_MAP section 8, item 5).
- Save slot items: gone from the app and the engine catalogue (GoldBoxesTests guards it). Only the server rows remain: three `saveSlot` gold items (gold.slot.1 to 3), the season reward slot.extra and the price table (migrations 0081 and 0155). Removing them needs a new migration.

**Screens and files no route or type reaches**
- `A:Core/Online/SupabaseFriendPlay.swift` and `SupabaseMarketplace.swift` are protocol extensions of `SupabaseOnlineService`; their members are called through the service protocols, so they stay. In `SupabaseMarketplace.swift` only marketBrowse and marketMine have a caller outside tests and mocks; marketList, marketCancel, marketBuy, marketOffer, marketRespond, marketAnswer and marketWithdraw have none (Marketplace owner decides).
- Routes only tests and the gallery use: `NavRoute.galleryStates`, `galleryEmpire`, `gallery`.
- The whole `A:Features/Gallery` folder and `A:Design/Gallery` are developer galleries, reached only through `NavRoute.gallery` and test hooks; the UI tests and tours in `LedgerUITests` open nearly every gallery page, so they stay.

**Engine functions nothing in the app or engine calls**
- Cleaned on 14 Dec 2026: the three functions with no caller (Rivals.nextMove, CompanySale.traction, setGovernmentAdmins) and every function only a test of itself called were deleted with those tests, together with the types and functions that became unused by it.
- 106 engine functions are still called only from tests (79 in Simulation, 21 in Businesses, the rest in Property, Finance, Events, OnlineLogic, ComputerPlayers and SaveSystem); `--audit` prints them as `TESTS-ONLY`. They stay because tests use them to set up or to check real behaviour (the playtest bots, money-loop checks, supplier, club, board and market flows); deleting them means moving those tests to the real path first.
