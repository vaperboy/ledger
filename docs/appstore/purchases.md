# The 13 in-app purchases

Decided by the owner on 25 December 2026 (decision D111). Ids come from `native/Engine/Sources/Simulation/PurchaseCatalog.swift`; prices are US tiers, as in `native/App/Ledger.storekit`. Apple allows 30 characters for a name and 45 for a description; every text below fits, so paste it as it is.

| # | Product ID | Type | US price | Name | Description (paste this) | What changed |
|---|---|---|---|---|---|---|
| 1 | com.ledger.gold.pouch | Consumable | 1.99 | Pouch of gold | 20 gold. First buy of this size is double. | New description |
| 2 | com.ledger.gold.purse | Consumable | 4.99 | Purse of gold | 55 gold. First buy of this size is double. | New description |
| 3 | com.ledger.gold.chest | Consumable | 9.99 | Chest of gold | 120 gold. First buy of this size is double. | New description |
| 4 | com.ledger.gold.vault | Consumable | 19.99 | Vault of gold | 260 gold. First buy of this size is double. | New description |
| 5 | com.ledger.gold.hoard | Consumable | 49.99 | Hoard of gold | 700 gold. First buy of this size is double. | New description |
| 6 | com.ledger.gold.treasury | Consumable | 99.99 | Treasury of gold (1,500) | 1500 gold. First buy of this size is double. | New product |
| 7 | com.ledger.starter | Consumable | 0.99 | Starter pack | 30 gold, once per player. | New product |
| 8 | com.ledger.season.bundle | Consumable | 9.99 | Season Pass | Premium pass for this season, one box. | New description |
| 9 | com.ledger.season.levels | Consumable | 19.99 | Season Pass + 10 tiers | Premium pass and 10 tiers at once, one box. | Renamed |
| 10 | com.ledger.pro | Non-consumable | 99.99 | Plus for life | Plus for life, 500 gold and a gilded icon. | Renamed, new description |
| 11 | com.ledger.founder | Non-consumable | 199.99 | Founder's Edition | Plus for life, 2500 gold, the Founders wall. | New description |
| 12 | com.ledger.plus.monthly | Auto-renewable, 1 week free | 4.99 | Magnate Plus, monthly | No ads, premium pass and 60 gold a month. | Price was 3.99 |
| 13 | com.ledger.plus.yearly | Auto-renewable, 1 week free | 39.99 | Magnate Plus, yearly | No ads, premium pass and 60 gold a month. | Price was 24.99 |

Removed: `com.ledger.pro.yearly` (39.99 a year). If someone somehow bought it, the game still treats it as Plus until it runs out.

The Starter Pack also holds a look. Until its picture exists the game does not show or promise it. When the picture is in, add "and a look" to its description.

## What each one gives

- **Gold packs**: the gold shown. The first purchase of each size gives double, once per size per player.
- **Starter Pack**: 30 gold (never doubled) and, once the picture exists, one look. Once per player. The game offers it once, after the first profitable month, only to players who have never paid.
- **Season Pass**: the premium track of the current season (at least 300 gold as you climb), 10 gold and a Cabinet box. **+ 10 tiers**: the same with 10 tiers opened at once. A season lasts 90 days.
- **Magnate Plus**: no ads, the premium pass every season, 60 gold a month, the Plus flair and icon, a club flair each month, the weekly double of game money without an ad.
- **Plus for life**: all of Plus for good, 500 gold at once and the gilded icon.
- **Founder's Edition** (Season 1 only): all of Plus for life, 2,500 gold, the Founder flair, the pack of pictures and logos, the gilded icon, the Season 1 pass with 10 tiers, the buyer's name on the Founders' wall on the map, and a building style and bank card once their pictures exist.

## Steps in App Store Connect

1. **Change two prices**: Magnate Plus monthly to 4.99, Magnate Plus yearly to 39.99.
2. **Delete one product**: the yearly Magnate Pro subscription (`com.ledger.pro.yearly`). If Apple will not delete it, choose "Remove from sale".
3. **Add two products**: "Treasury of gold (1,500)" (`com.ledger.gold.treasury`, Consumable, 99.99) and "Starter pack" (`com.ledger.starter`, Consumable, 0.99).
4. **Rename one**: "Season Pass Plus Levels" to "Season Pass + 10 tiers". (Magnate Pro is also renamed to "Plus for life" in step 5.)
5. **Two new descriptions**: Magnate Pro (new name "Plus for life") and the Founder's Edition, from the table above. Paste the other new descriptions too.
6. **Subscription group**: keep only the two Plus subscriptions, both in one group. With Pro yearly gone there is no second group to make.

Each purchase needs a name, a description and one review screenshot, and all must be attached to the first version.
