# Stage 4: the player-to-player marketplace in the game

Owner rules: `PLAYER_IS_COMPANY.md` (F7–F10, small rules, Build tab). Engine rules: the PlayerMarket module. Server rules: migrations 0098–0107.

## 4a. Market state and actions (branch engine/stage4-wiring)
- Listings, trades history and the reference prices live on GameState. Player actions: list (goods, machine or vehicle, building for sale, building for rent, plot, whole business), renew, withdraw, buy, rent. Every action moves money on the one account and moves Holdings records (stock lots, machines as one record per machine with its age, buildings, plots, staff contracts with a business sale).
- Deliveries: same country next day, abroad 3 to 5 days plus shipping.
- Until the server is wired (stage 9), the world's other sellers are the local computer players (ComputerPlayerSeeder ids), whose offers are kept by ComputerPlayerPlanner each week; essential goods always have a fair offer (MissingOfferFiller).
- Machines become one Holdings record per machine with its own age, using the normal id counter.

## 4b. Old sellers removed (branch engine/stage4-removal)
- Delete the generated sellers: Marketplace (weekly used listings), the vendor pool in EquipmentMarket, formula sell-back, StoreOrders for generated offers, the supplier stack (Suppliers, SupplyTerms, SupplyDeals, supply map choices), rival buyouts, own-company TechPro offers and own-company shipping.
- Goods a business uses come from its stock lots, bought on the market; cost of goods is the real cost of the lots used, not a formula.

## Order
4a first, then 4b on top of it. 4b is the stage where the game must not ship until the computer players keep every market stocked.
