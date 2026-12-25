# The 12 in-app purchases

Ids come from `native/Engine/Sources/Simulation/PurchaseCatalog.swift`; prices and descriptions are the US tiers in `native/App/Ledger.storekit`.

| # | Product ID | Type | US price | Display name | Needs account |
|---|---|---|---|---|---|
| 1 | com.ledger.gold.pouch | Consumable | 1.99 | Pouch of gold (20) | yes |
| 2 | com.ledger.gold.purse | Consumable | 4.99 | Purse of gold (55) | yes |
| 3 | com.ledger.gold.chest | Consumable | 9.99 | Chest of gold (120) | yes |
| 4 | com.ledger.gold.vault | Consumable | 19.99 | Vault of gold (260) | yes |
| 5 | com.ledger.gold.hoard | Consumable | 49.99 | Hoard of gold (700) | yes |
| 6 | com.ledger.season.bundle | Consumable | 9.99 | Season Pass | yes |
| 7 | com.ledger.season.levels | Consumable | 19.99 | Season Pass Plus Levels | yes |
| 8 | com.ledger.pro | Non-consumable | 99.99 | Magnate Pro | no |
| 9 | com.ledger.founder | Non-consumable | 199.99 | Founder's Edition | no |
| 10 | com.ledger.plus.monthly | Auto-renewable, 1 week free | 3.99 | Magnate Plus, monthly | no |
| 11 | com.ledger.plus.yearly | Auto-renewable, 1 week free | 24.99 | Magnate Plus, yearly | no |
| 12 | com.ledger.pro.yearly | Auto-renewable | 39.99 | Magnate Pro, yearly | no |

- Subscription groups in the test file: `plus` (10, 11) and `pro` (12). Plus and Pro in separate groups let one player hold both; the app hides the Pro subscription from Plus members. Put all three in one group in App Store Connect ([checklist.md](checklist.md)).
- Each purchase needs a name, a description and one review screenshot, and all must be attached to the first version.
