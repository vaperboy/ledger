# Stage 6: the new screens

Owner rules: `PLAYER_IS_COMPANY.md` (Build tab section; money and results live on Home and in the Bank; business list stays on Home; every feature has one home). Screens are thin views over GameStore; the engine actions exist from stages 1 to 3.

## 6a. Build tab (branch engine/stage6-build-tab)
- The Companies tab becomes Build. It manages every property: plots, buildings under construction, finished buildings, upgrades, condition and upkeep, insurance, town tenants and rent, factories and farms with their production lines, warehouses and stock.
- Flows: buy a plot, start a build (self-managed or project manager), upgrade, set rent, insure, start a production line, sell leftovers to the town, assign a building to a business.
- Native iPhone feel, following the repository's design system and the SwiftUI skills in .claude/skills.

## 6b. Home, Bank and business pages (branch engine/stage6-home-bank)
- Home lists the businesses and shows the one account, net worth and the debt warning (grace weeks left, selling down).
- Bank: one account, one loan list (unsecured and secured), one tax.
- A business page shows how to run it (staff, stock, prices, locations, premises) with sales and estimated profit; no balance of its own.

## 6c. Old screens removed
- Company money, company finance books, company bank accounts, company loan screens, group money screens and chain money cards go, with their routes and tours.
