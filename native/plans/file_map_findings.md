Found by reading the code on `engine/player-company` (13 Dec 2026). Nothing is deleted; this is a list for the owner to decide. Re-run the scan with `python3 native/tools/ops/file_map.py --audit` (types declared twice, app files no route or type reaches, engine functions with no caller). `--check` fails if a path named here no longer exists, so edit this file when you remove or move one.

**Features implemented twice** (still open; save slots, the store shelf and the Admin Bots naming are done)
- Rivals: done 20 Dec 2026. One system, `E:Businesses/Competitors.swift` and `RealPlayers.swift`, fed by `E:ComputerPlayers`, shown in `A:Features/Market/MarketCompetitors.swift`. Server bots (migrations 0017, 0071 to 0078, 0115 retires them) against `computer_players` (0111 to 0114).
- Save slot items: gone from the app and the engine catalogue (GoldBoxesTests guards it). Only the server rows remain: three `saveSlot` gold items (gold.slot.1 to 3), the season reward slot.extra and the price table (migrations 0081 and 0155). Removing them needs a new migration.

**Screens and files no route or type reaches**
- `A:Core/Online/SupabaseFriendPlay.swift` and `SupabaseMarketplace.swift` are protocol extensions of `SupabaseOnlineService`; their members are called through the service protocols, so they stay. In `SupabaseMarketplace.swift` only marketBrowse and marketMine have a caller outside tests and mocks; marketCancel, marketOffer, marketRespond and marketAnswer have no caller (Marketplace owner decides).
- Routes only tests and the gallery use: `NavRoute.galleryStates`, `galleryEmpire`, `gallery`.
- The whole `A:Features/Gallery` folder and `A:Design/Gallery` are developer galleries, reached only through `NavRoute.gallery` and test hooks; the UI tests and tours in `LedgerUITests` open nearly every gallery page, so they stay.

**Engine functions nothing in the app or engine calls**
- Cleaned on 14 Dec 2026: the three functions with no caller (Rivals.nextMove, CompanySale.traction, setGovernmentAdmins) and every function only a test of itself called were deleted with those tests, together with the types and functions that became unused by it.
- 106 engine functions are still called only from tests (79 in Simulation, 21 in Businesses, the rest in Property, Finance, Events, OnlineLogic, ComputerPlayers and SaveSystem); `--audit` prints them as `TESTS-ONLY`. They stay because tests use them to set up or to check real behaviour (the playtest bots, money-loop checks, supplier, club, board and market flows); deleting them means moving those tests to the real path first.

**Unused code removed 25 Dec 2026** (owner: "Remove the old code not in use"; every item is in `REMOVALS.md`)

**Built but with no button or caller: kept, owner decides (25 Dec 2026)**
- Player actions: price discount campaign (`PriceMoves.startCampaign`), manager duties and meetings (`setManagerDuty`, `meetForProposals`, `personReport`), office right hand (`setRightHand`), ad that doubles a grant (`DoubleGrantLink`, `watchForDouble`), ending a supplier (`supplierEnd`), releasing a sold company (`releaseSoldCompany`), market recognition (`acknowledgeRecognition`).
- Not connected yet: `finishRebuild`, `hoardingLevy`, `mayTakeStarterPlace`, `mayResellStarterPlace`, `jobPressure`, `marketHaul`, `deliveryVans`, `locationTerms`, `ChatUnreadCounts`, chat `deliveryLine`, `adminCityTax`, `ventureFund`, `buyAvatar`.

**Duplicates, 25 Dec 2026**
- Done: player-listed places take the same move-in path as `setPremises` (moving period, franchisor rent); one company car lease rate; home averages from the server (`home_average`, 0460) with the modelled figure offline; averages draw with `MarketStrip`; one freight calculation; one `DebtNotice`; one after-tax profit series on Home and Stats (`E:Simulation/ProfitAfterTax.swift`).
- Kept, not one thing: `market_list` sells items from your private inventory with offers, `player_market_listings` sells company assets at a set price (`A:Features/Marketplace/MarketplacePlayers.swift`). Joining them needs a server change and would drop the offer buttons.
- Kept, not one thing: personal machine leases (`E:Finance/MachineLeases.swift`: monthly, 36 months, buy out or give back) and company leases (`E:Businesses/CompanyCosts.swift`: a weekly company cost with VAT). One record needs a save migration and an owner decision.
- Board meetings (`E:Businesses/BoardMeetings.swift`) and joint venture meetings (`E:Events/JointVenture.swift`) left as asked.
- `SharedBuildService.ventureFund` and `FundingService.fundingStart` call the same server function; both have callers.
