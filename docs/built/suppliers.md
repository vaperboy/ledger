# Suppliers: real players first, then the Government import (D127)

Branch claude/w-79-suppliers. The trace below describes build 77, before this work. It was written down after the first engine edits, not before them.

## Where a seller, a price or an offer came from in build 77

| Source | Where | What a player saw |
|---|---|---|
| Computer wholesalers, "cp-" owners with invented names, characters and trading ends | ComputerLandlords.wholesalerName / wholesalerCharacter, filled on the device by PlayerMarketWeek listings | Invented firms in the seller lists, supplier profiles, running deals |
| Computer goods listings in the local market world | ComputerPlayerExecutor `.listGoods` | Goods offers from computer traders |
| Computer goods listings on the server | cp_try_list in 0112 to 0114, run by cp_run_all (0141) | The same, on the market pages |
| Government import filler | MarketFiller.owner "cp-market", PlayerMarketWeek.refreshImportOffers | One import offer, priced from the device's own list price when no shared price was held |
| Import price | GoodsMarket landed price; server 0178, 0195, 0198 (goods_prices, goods_market) | Shared price for signed-in players, a local estimate otherwise |
| First order price band | SupplierMarket.supplierPrice, supplierOpenListing | The price taken could differ from the price listed |
| Own group discount (two or more businesses buying the same good) | SupplierBook.groupRate | A lower price than the one listed |
| Services help desk | ServiceHelp, ComputerLandlords.helpDeskName | "Government help desk" |
| Real players' listings | player_market_listings, mirrored into the save by PlayerMarketServerGoods | Offers on the market pages, not as suppliers |
| Real players' standing deals | goods_deal_* on the server, SupplyDealScreens | Only started by the seller's side of the market; not the company's supplier in the game |
| Vans, harbour warehouse | DeliveryReads, CompanySuppliers, CityMapView | Entrances on the company's supplier page and the map |

Server rules that touch goods but not the seller: 0419 (supply stops when the supplier ends), 0530 (listed goods held back), 0543 (real days).

## What is true now

- Sellers of a good are real players' listings, then one "Government import". The device creates no other seller, and computer players' goods listings read from the server are thrown away.
- A real player is chosen as supplier online (goods_deal_take): a standing deal at the listed price, first delivery at once. The game keeps it as the company's supplier, so daily use runs from it. A missed delivery or an ended deal falls back to the Government import with one message.
- The import price is the server's import price when one has been read, and never below the server's market price plus 0.01. The amount taken is the amount shown.
- Once a device has read server prices it never prices an import itself: a good without a server price has no import offer. Offline it shows the last prices with their age; running deals keep their agreed price.
- A guest reads prices through goods_prices_public (no sign-in). Before the first reading, or until migration 0597 is applied, the built-in estimate prices are used so the tutorial and the first shop work.
- Old saves: deals with invented sellers become Government import deals at the same price and amount. Stock, money paid and goods in transit are untouched.
- Computer players list no goods on the device, and on the server after 0597.
- "Remove the more": the More row and its page are gone. Use my own and feedback are on the seller list, Local or imported is on the supplier page.
- Vans and the harbour warehouse are on the one hidden list (LaterFeatures, deliveryVans and harbourWarehouse). Rules and data stay.
- Harbour warehouse: the entrance shows only for a player who already has one or has rented space in or out, so the saving stays and rent can be stopped. Nothing is taken from them.

## With the live server as it is today (0597 not applied)

- Seller lists show the Government import (and a company's own production). No real player is offered as a new supplier: the app asks for goods_prices_public, finds it missing and keeps player sellers closed (setPlayerDealsOpen).
- Computer traders are not shown, although the server still lists their goods.
- Signed-in players get server prices from goods_market as before. Guests and new players without sign-in get the built-in estimate prices.
- Standing deals made the old way (Deals with players, offered by the seller) still work and count as the company's supplier.
- A save that already holds a computer trader's listing loses it at the first online reading; until then it can still show on the marketplace pages while offline.
- After 0597 is applied the player sellers appear at the next online reading. Nothing else needs shipping.

Proven: engine tests for the closed state and the thrown-away computer listings. Not tested: the app against the live server; the reading of the "function missing" answer is the existing SupabaseWire mapping.

## Migration to apply

supabase/migrations/0597_suppliers_real_players.sql, at any time; the app works without it (above) and offers player sellers once it is there. Nothing has been applied to the live server. It deletes and drops nothing; live computer goods offers are set to withdrawn.

supabase/admin/2026-12-world-reset.sql and its tests no longer require an offer for every essential good.

## Choices to confirm

1. The services help desk is also called "Government import".
2. Before the first server reading (a new guest offline, or before 0597 is live) imports use built-in estimate prices.
3. The discount for two own businesses buying the same good is gone.
4. Club wording that mentions supplier discounts (TradeAssociations) is unchanged; no such discount is applied by suppliers.
5. A real player as supplier starts at once, at the listed price, for the amount the company needs per week or what the listing has.
6. The warehouse entrance stays for players who already have one.
7. A listing priced in another currency than the player's home currency follows the existing settlement rule (gameRate).

## Proof

- App compile: run 51902540618 on b3e11aae5 (suppliers merged with claude/w-79-join at cc309fdfd), success. Commits after it change tests and notes only.
- SQL on a local Postgres: all 214 test files passed, supabase/tests/suppliers_real_players.sql among them. Two buyers are tested one after the other with a limited stock, and a repeated request; two requests at the very same instant are not tested (the listing row is locked).
- Engine: 120 suites that touch suppliers, markets, restock, warehouse, tutorial or the hidden list, 1061 tests, on the first merge. Every failure left is on the build 77 list (FoodRecipes, MoneyLiteralLint, ProductArt, UsedCarDealer) after the three fixes below, which were run again together with the second merge's suites.
- The whole engine suite was not finished.
- Not tested: the app on a device or simulator, any screen picture, two real players against the live server.

Test changes that follow from D127: offers from a computer seller are replaced by a real player's or a made seller in ServicesSuppliers, GroupChain, SupplierFailure, SupplyByHand and PlayerMarketGoods; ComputerPlayerWorld no longer counts computer goods offers, and keeps the import outside the price band and the computer players' money. PlaceLetting now counts rent across the year end.

## Starting trades, before and after

26 weeks, 3 seeds in the UK and Norway, built-in prices (no server reading), a temporary probe that was not committed.

| Trade | Net worth week 0 / 5 / 26 before | after | Sales week 26 before / after | Closed of 6 before / after |
|---|---|---|---|---|
| Cafe | 100182 / 91215 / -70830 | same | 37324 / 37324 | 6 / 6 |
| Barber | 101767 / 100858 / 51217 | same | 33799 / 33799 | 1 / 1 |
| Kiosk | 104350 / 96532 / -8568 | same | 35171 / 35171 | 6 / 6 |
| Factory | 54741959 / 55342311 / 65752979 | 54741959 / 55342307 / 65751423 | 5329204 / 5329204 | 0 / 0 |

The cafe and the kiosk close in every run of this unattended probe, before and after alike. With server prices the import costs what the server says, which this probe does not measure.

## Balance guards

BalanceGuardTests was run. testCapitalHeavyTradesEarnModestReturns fails, as it did on build 77: one trade is under -10% a year (now -11.9%). The first two returns in its list are lower than in the build 77 record (21.6% to 11.2%, 43.7% to 35.3%). Which change did that was not measured; advice: compare this test on claude/w-79-join alone before any tuning. Nothing was tuned. BalanceGuardCityTradesTests did not finish and has no result.
