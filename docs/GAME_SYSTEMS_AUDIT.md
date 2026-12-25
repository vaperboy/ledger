# Ledger: game systems audit

Audit of `main` at 187ecdec (build 68, Suppliers), 19 Dec 2026. Sources: code reading by five audit passes, the engine and SQL results of CI run 49753534981, the every-screen screenshots of run 49446979561 (build 63). "Not verified" marks what was read but not run.

## 1. Architecture
- Engine: `native/Engine`, pure Swift, about 826 files. Double-entry ledger, deterministic random numbers, all rules. Tests run on Linux (462 test classes).
- App: `native/App/Ledger`, SwiftUI, about 660 files and about 950 views over one `@Observable` `GameStore`. Compiles only on macOS CI.
- Server: Supabase, 132 migrations (0001 to 0174), 7 edge functions, 58 SQL tests.
- Size: 2,019 Swift files, 264,000 lines. About 180 to 220 player screens.

## 2. System inventory
| System | State |
|---|---|
| Found a business (73 trades), run it, prices, products, hiring, managers, contracts, tenders | Working |
| Decisions, events, news (about 490 JSON entries) | Working |
| Build, plots, factories, production, suppliers | Working; real-player suppliers not built |
| Bank, loans, tax, insurance, bankruptcy and restart | Working |
| Invest, exchange, funds, pitch and ventures | Working; venture share pricing exploit listed in EXPLOIT_AUDIT (H6) not re-checked |
| Franchising, joint ventures, group, boardroom | Working to partial; shared companies wait for the server update |
| Chains, market research, weekly plan, notebook, abroad | Partial (one or two screens, small effects) |
| Luxury, football club, AirStay | Present; PARKED_FEATURES proposes hiding them |
| Rivals, computer players, real players | Done 20 Dec: one competitor system (`Businesses/Competitors.swift`); computer players and real players are the only rivals; the feature id stays `rivals` at level 8 and reads "Competing players" |
| Marketplace | Two buying entries (Buy and Deals for personal items, Trade for the player market) |
| Founding | Done 20 Dec: one flow (`Founding/FoundCompanyScreen`) at first run and from Home; first run only asks face, name and country (`Start/FounderSetupScreen`), then the tutorial guides the full flow |
| Store, gold, boxes, pass, plans | StoreKit 2 wired to server validation; MISSING.md "mock" note is stale |
| Friends, groups, chat, auctions, elections | Code present; depend on migrations that are not confirmed live |
| Sound | 28 cues defined, 0 audio files in the repository: the game is silent |
| App icon | Placeholder (near-black square) |
| Analytics | None (no retention, funnel or purchase events) |
| Localisation | English only, text in code |

## 3. Core loop
- Next day: full-screen cover of at least 2.0 s, then a day report with Continue. A week is about 14 taps and 14 s of cover before any decision.
- Daily decision: at most one "day move" card every 3 days, 2 options ranked by the engine, effects of 5 to 10 percent.
- Weekly focus: push, lean or train, 3 percent each.
- Business page: price level, item prices, marketing budgets, knobs (2 per trade, set once).
- Result: pressing Next day is close to the best play. `testTendingTheShopBeatsLeavingItAlone` is in the known failures.

## 4. Progression
- Levels come from XP only (20 a day, 15 a week, goals, missions). Net worth does not drive levels, although GAME_MAP says so.
- 22 unlocks at levels 1 to 22. Levels 23 to 100 give rank titles, gold and outfits only.
- Level 22 takes about 16 game weeks with all missions and about 74 weeks with Next day only (arithmetic from the XP table, not a test).
- Goal ladder M1 to M10 covers the first 13 weeks. After that the goals are daily and weekly missions and the pass.

## 5. Economy
- Demand multiplies about 25 factors plus a hand-set level per trade (0.71 to 8.0). Explainable through its parts list, fragile to tune.
- 16 balance tests are parked as known failures (price ceiling, capital return, hiring payback, passive bot, active growth, start net worth within 2 percent).
- Gold buys in-game cash: money packs up to 1,060 gold a week, about 1.06 million game NOK, against a start of 190,000. The phone applies the credit after the server takes the gold.
- The server accepts the phone's claimed cash within a cap per game week. Game weeks are reported by the phone, up to 1,040 per call. A modified client can mint cash (read from 0131 and 0142, not run).

## 6. Save system
- Envelope version 17, atomic writes, previous copy, weekly backups, quarantine of unreadable saves.
- No migration steps: saves older than 17 are refused. Adding keys is safe; renaming or removing keys breaks saves.
- Cloud save is one slot, last writer wins on the client side.

## 7. Server and security
- Solid: Apple receipt chain check with pinned root, idempotent grants, server-side box rolls with shown odds and pity, RLS on public tables, locked private schema, `search_path = ''` on definer functions, rate limits with Apple sign-in and App Attest, account delete and export, ad reward signature check. No secrets in the repository.
- Risk: OWNER_REQUESTS records the live server stopped at migration 0117. If still true, the security work (0119 to 0150), the wallet, store deals, feedback and suppliers are not live. Live state not verified in this audit.
- `store-purchase` does not compare the bundle id (the notify function does).

## 8. Open bugs and weaknesses found
1. `GoldenSaveGeneratorTests` fails on `main`: golden save out of date.
2. `MoneyLiteralLintTests` fails on `main`: `GovernmentMachineShop.swift:10` side-id literal needs an allowlist entry.
3. Screenshot run of build 63 skipped all 28 business-page pictures ("no company row on Home") and the normal-size Home pictures.
4. Largest text size: Home header cut off, Phone launcher labels wrap one letter per line, Bank tabs clipped.
5. Demo game businesses both run at a loss and show "0 of 9 covers".
6. Accessibility audit: contrast failures on 32 screens (TEST_STATUS), not re-run.
7. GAME_MAP section 8 item 1 is fixed in code (26 weeks, 2.5 times) but still listed; "net worth drives levels" is wrong.

## 9. Leave untouched
- Double-entry ledger, deterministic random numbers, golden fixtures.
- Demand parts list and JSON content pipeline.
- Bank grace, forced-sale order, bankruptcy restart screen.
- Save store (atomic, backups, quarantine).
- Brass and near-black identity, Plus Jakarta Sans, design tokens and the design guard.
- Day-turn pipeline (off-main compute, sky phases, seasonal film), Reduce Motion handling, haptics.
- Phone launcher and level-gated unlock animations.
- Receipt validation, server box rolls, RLS and gate.

## Same feature built twice (scan of 19 Dec 2026)
Method: a copy scan of every app and engine file (blocks of 8 or more lines repeated across files) plus three read-only reviews of all app, Businesses and Simulation/GameCore/Finance/Events code. Items marked (checked) were confirmed in the code by hand; the rest come from the reviews.

### Game rules (engine), by risk to players
1. Business health: one rule in `Simulation/Insights.companyHealth`, turned back into an enum by matching words in `StructureTree`; competitors use the same words through `BusinessHealth.competitor`; the app maps it three more ways (`Group/GroupStructureTab.pill` shows a business under 3 months old as green "New" and merges Thriving into Healthy (checked), `HealthChip`, `OnlineKit`), and `Core/Online/OnlineSession` scores friends' view on other rules.
2. Market wage three ways (checked): `Employees/Wages.market`, `Businesses/Hiring.marketWage` (no demand factor, used by hire talks and auto-hire), `ManagerModel.marketWage` (fees, raises).
3. Prices two models (checked): weekly manager pricing sets item prices (`SalesItems`), but answering a manager price proposal moves the old company-wide `priceLevel` (`PriceMoves.managerStep`, ManagerWeek 251/254). Discounts three ways.
4. Hiring two paths (checked): `StaffingPlan.fillOne` → `ManagerHiring.fill`, and `ManagerOpening.hireOne` (first 8 weeks, own cash rule, skips the search); set-up has a third copy of the offer maths; target headcount twice.
5. Restocking two models: `GoodsRestock.run` runs whenever suppliers are not unlocked, `SupplierRestock.run` otherwise; `GameEngine` calls `SupplierRestock.run` twice per company day (before the week when goods are empty, and after) (checked); opening stock bought by two functions.
6. Personal tax estimate two formulas: `PersonalFinance.taxEstimate` (no wealth tax) is the fallback for the stored `breakdown().total`, so the shown figure jumps when the store fills.
7. Loan interest: `Banking.rate` applies the contact perk and the floor, about 15 places add policy rate and margin themselves; the start-loan margin 0.045 is typed in three files.
8. Weekly cost of a business three formulas (`CompanyFigures.weeklyCostEstimate`, `PlayerPayroll.weeklyCost` with inflation cap, payroll without it).
9. Leases: machines monthly in `Finance/MachineLeases`, company equipment and vans weekly in `CompanyCosts.leaseInstalments` with two different month-to-week conversions; places a third model.
10. Messages: done 20 Dec. One store (`GameState.messages`) written through `addMessage` (with `note` and `news` as its short forms); every message has a kind and falls in one of two lists (`Message.list`: Inbox for things to act on, News for the rest). Week report, day report, journal and feed read that store; the separate news, report-line, feed and journal copies, the Government news tab, the press candidate list and the "notice from the last note" step are deleted. Old saves move into the store with the save upgrade (version 20).
11. Decisions: done 21 Dec. One event system (see "Event system (21 Dec)"): one catalogue, one queue, one post path (`postEvent`), one expiry path (`expireEvents`).
12. Reports: day report, daily digest, week recap and story, report summary, digest and annual report each write their own sentences; `netWorthChange` defined five times.
13. Progression: XP and gold granted in ladder, missions, milestones, trophies, shared goals and login streak with no single grant; `sweepLadder` runs twice on week close.
14. Net worth worked out about 30 times a day turn, plus a second simpler formula in `Holdings+Reads`.
15. Business money: one store (checked 24 Dec). The second store was a retained-cash number on every business (`act.retained`); it was deleted on 20 Dec with save step 22 (`one-store-for-business-money`). What is left is not a copy, and `BusinessMoneyStoresTests` keeps it so:
    - `GameState.cash`: the only spendable money of the player. No business has a balance. A joint venture (`Venture.cash`) and computer players (`computerCash`) have their own money; it moves to or from the player only through `Ledger`.
    - `cash0` and `flow`: opening money and the sum of all moves, read only by `Ledger.gaps` to report cash changed outside the ledger.
    - `led` (`AccountingLedger`): exact money moved per business, per week, for 104 weeks. `log` (`statement`): whole-number bank lines per day with the balance after, for all money, last 600 lines.
    - `Company.activity`: the results of one business, with costs that move no money (wear) or are paid later. `PlayerBooks`: the player's own results, with homes and buildings, without the past of a bought business; its stored week starts on day 0, a business week on that business's own day, so neither is shown as "this week": Home and the business cards show the last 7 days from `lastSevenDays(_:)` and `playerLastSevenDays` (sum of the live businesses, without homes and buildings).
    Rivals vs computer players is now one (done 20 Dec). Selling a business (Marketplace only) and renting out places (AirStay only) are now one each.
16. Trade files: `AppointmentServices`, `JobContracts`, `IndustrialItems` share the item set-up (`mix` identical); `RentalUnits`, `TransportItems`, `VenueItems` share season and history code; seasons read inline in seven more places.
17. Small: `SupplierActions.supplierEnd` has no caller (checked); about 11 save keys are raw strings outside `StateKey`; payback is worked out five ways (mostly on purpose).
Not a duplicate after checking: `PlayerGameOver.check` and `CreditorPressure.weekly` are called from `PlayerDebt` (a review said otherwise); day forecasts.

### App
1. Done 20 Dec (app not compiled): one number style. `Countries/Currency.swift` is the one money formatter (`amount`, `change`, `compact`, `unitPrice`, `amount(_:code:)`) and `Countries/Figures.swift` the one percent formatter (`percent`, `percentChange`, `percentPoints`). The old `format` ("GBP 1,200"), `percent` styles, `display`, `short`, `priced` and about 40 private percent and money helpers are deleted; the design guard fails on hand-built money or percent text. Still open: weeks text three; time-ago three; the compact variant is used at about 390 app sites that were not each checked as chip or list; static event and decision text in the JSON content still has hand-written "N%" (about 590 places).
2. Done 20 Dec: start a company has one flow (`Founding/FoundCompanyScreen`); the old first-run trade picker, company and sign steps are deleted; trade cards show a payback figure once its trial run ends (the card list now refreshes after every finished estimate, not every fourth).
3. Marketplace: one entry, but two buy sheets and two sets of listing cards (`MarketTrade` vs `Marketplace`).
4. Small: debt notice drawn twice (`HomeDebtCard`, `BankDebtNotice`); `MBTicker` used only by the gallery while the market draws its own; `AppleStartGate` builds its own full-screen notice; feedback form built in two places; project profit computed in two views.
5. Drawn parts (banners, rows, avatars, pop-ups, talk hosts, cards, statement lines): see the systems plan in IMPROVEMENT_ROADMAP.
Not a duplicate after checking: the feedback and friend-play files are reached through service protocols; welcome-back (one view, one host); settings screens cover different scopes.

## Supplier needs per trade (19 Dec)
Each trade signs suppliers for the goods in its own `goods_use.json` entry (weights) and the service lines in `overhead_shape.json`; nothing is decided in code. The same list drives the opening stock and the weekly restock. Dealers have no goods entry: their cars and vans are vehicle stock, not supplier goods, so they sign only service lines. Changed: cardealer (cars and vans removed), gym, pets, pcbang, photo, kiosk (cafe kitchen goods replaced by what that trade uses). `power` is bought only where the trade has an electricity share and the player does not run a power company.

Overhead services (legal, accounting, marketing, guards, temp staff) are hours, not things you can store, so they are better paid as used than held as stock. The one system stays: they are supplier contracts like goods, but the weekly restock only covers 1.15 to 1.8 weeks of hours (`GoodsFlow.coverWeeks`) and `OverheadShape.settle` takes used hours off stock, so little piles up.

Low cash: restock and opening stock are capped to cash left after owed bills, a week of wages and rent, and loan payments (`GoodsFlow.committedCash`, `restockBudget`, `openingBudget`). Opening keeps a floor of one quarter of what cash can cover so a shop can open; weekly restock has no floor and the missing goods are bought on the open market at the markup when sold.

| Trade | Goods (goods_use.json) | Service lines (overhead_shape.json) |
|---|---|---|
| acctfirm | none | legal, marketing, power |
| airline | fuel | legal, accounting, marketing, power |
| bakery | chocolate, flour, grain, milk | legal, accounting, marketing, power |
| bank | none | legal, accounting, marketing, guards, power |
| barber | fabric, soap | legal, accounting, marketing, power |
| boutique | clothes, fabric, furniture | legal, accounting, marketing, guards, power |
| brewery | grain, malt | legal, accounting, marketing, power |
| cafe | bread, cheese, chocolate, flour, grain, meat, milk, oliveOil, salmon | legal, accounting, marketing, tempstaff, power |
| carclean | fabric, soap | legal, accounting, marketing, power |
| cardealer | none | legal, accounting, marketing, guards, power |
| carrental | none | legal, accounting, marketing, power |
| carrepair | glass, pipes, steel, timber, wiring | legal, accounting, marketing, power |
| casino | bread, cheese, chocolate, flour, meat, milk, oliveOil, salmon, wine | legal, accounting, marketing, guards, power |
| cleaning | fabric, soap | legal, accounting, marketing, tempstaff, power |
| club | none | legal, accounting, marketing, power |
| comrent | none | legal, accounting, marketing, guards, power |
| cons | none | legal, accounting, marketing, power |
| construction | bricks, cement, glass, pipes, steel, timber, windows, wiring | legal, accounting, marketing, tempstaff, power |
| courier | fuel | legal, accounting, marketing |
| dental | fabric, medsupplies, soap | legal, accounting, marketing, power |
| drivsk | fuel | legal, accounting, marketing, power |
| electrician | pipes, steel, wiring | legal, accounting, marketing, power |
| engcons | none | legal, accounting, marketing, power |
| estate | none | legal, accounting, marketing, power |
| event | furniture, glass, paper, timber, wiring | legal, accounting, marketing, guards, tempstaff, power |
| factory | glass, pipes, steel, timber, wiring | legal, accounting, marketing, power |
| farm | grain, milk | legal, accounting, marketing, power |
| finbroker | none | legal, accounting, marketing, power |
| foodtruck | bread, cheese, chocolate, flour, grain, meat, milk, oliveOil, salmon | legal, accounting, marketing, tempstaff, power |
| fuelstation | bread, cheese, chocolate, flour, fuel, milk, oliveOil | legal, accounting, marketing, guards, power |
| fun | beer, bread, cheese, chocolate, flour, meat, milk, oliveOil, salmon | legal, accounting, marketing, tempstaff, power |
| fund | none | legal, accounting, marketing |
| furniture | fabric, steel, timber | legal, accounting, marketing, power |
| gamestudio | none | legal, accounting, marketing, power |
| grocery | beer, bread, cheese, chocolate, flour, grain, meat, milk, oliveOil, salmon, wine | legal, accounting, marketing, guards, power |
| gym | chocolate, fabric, milk, paper, soap | legal, accounting, marketing, tempstaff, power |
| handy | bricks, cement, glass, pipes, steel, timber, windows, wiring | legal, accounting, marketing, power |
| hardware | bricks, cement, furniture, glass, pipes, steel, timber, windows, wiring | legal, accounting, marketing, guards, power |
| hotel | beer, bread, cheese, chocolate, fabric, flour, grain, meat, milk, oliveOil, salmon, soap, wine | legal, accounting, marketing, guards, tempstaff, power |
| indoorski | bread, cheese, chocolate, flour, milk, oliveOil | legal, accounting, marketing, power |
| insbroker | none | legal, accounting, marketing, power |
| insco | none | legal, accounting, marketing, power |
| kiosk | beer, bread, cheese, chocolate, milk, paper, wine | legal, accounting, marketing, guards, power |
| laundry | fabric, soap | legal, accounting, marketing, power |
| law | none | accounting, marketing, power |
| mktg | none | legal, accounting, power |
| nightclub | beer, bread, cheese, chocolate, flour, meat, milk, oliveOil, salmon, wine | legal, accounting, marketing, guards, power |
| oilgas | none | legal, accounting, marketing |
| parking | none | legal, accounting, marketing, power |
| pcbang | beer, bread, chocolate, milk, paper | legal, accounting, marketing, power |
| pets | fabric, grain, meat, milk, soap | legal, accounting, marketing, power |
| photo | furniture, glass, paper | legal, accounting, marketing, power |
| physio | fabric, medsupplies, soap | legal, accounting, marketing, power |
| plumber | cement, pipes, steel, wiring | legal, accounting, marketing, power |
| power | none | legal, accounting, marketing |
| realdev | bricks, cement, glass, pipes, steel, timber, windows, wiring | legal, accounting, marketing, power |
| resrent | none | legal, accounting, marketing, guards, power |
| restaurant | beer, bread, cheese, chocolate, flour, grain, meat, milk, oliveOil, salmon, wine | legal, accounting, marketing, tempstaff, power |
| salmon | none | legal, accounting, marketing, power |
| security | none | legal, accounting, marketing, power |
| shipping | fuel | legal, accounting, marketing, power |
| skires | bread, cheese, chocolate, flour, milk, oliveOil | legal, accounting, marketing, tempstaff, power |
| staffing | none | legal, accounting, marketing, power |
| taxi | fuel | legal, accounting, marketing |
| travel | none | legal, accounting, marketing, power |
| trucking | fuel | legal, accounting, marketing |
| tutor | furniture, paper | legal, accounting, marketing, power |
| usedcar | none | legal, accounting, marketing, power |
| vineyard | glass, timber | legal, accounting, marketing, power |
| webdev | none | legal, accounting, marketing, power |
| webshop | clothes, furniture, paper | legal, accounting, marketing, power |
| wh3pl | paper, timber | legal, accounting, marketing, guards, power |
| wholesale | bread, bricks, cement, clothes, flour, furniture, milk, steel | legal, accounting, marketing, guards, power |

## Event system (21 Dec)

Owner rules: events come after the day report, one at a time, no cap; serious events use the existing full-screen stage, normal ones the decision card; nothing appears after a choice; unanswered events wait in Inbox and, when they expire, apply their own ignore outcome (never "the first option").

Built: `GameCore/EventQueue.swift` (queue on `rest["evq"]`, `postEvent`), `Events/EventCatalogue.swift` (one definition shape: id, trigger, severity, choices, `ignoreOutcome`, expiry days), `Events/CodeEvents.swift` (code-defined entries), `Events/EventTrigger.swift` (one filter), `Events/EventQueueRunner.swift` and `Simulation/EventExpiry.swift` (expiry). Resource JSON entries carry `ign` and `serious` keys; `native/tools/ops/event_ignore.py` writes them. Save version 23 converts open questions into the queue.

Inventory before the change (all now post through `postEvent` and are in the catalogue):

| Source file | How it fires | Shown before | Class | Ignore outcome before |
|---|---|---|---|---|
| `Events/EventEngine.swift` + `Resources/events.json` (240) | weekly roll per company, filters by family/trade/country/premises | Home slot, popup, Inbox | normal; 13 serious (lawsuit, malpractice, licence, AML, bank run, FSA, no-pay, anchor loss, chain breach and licence, gig, late pay) | passive option guess; not stated |
| `Events/EventPack.swift` + `Resources/events_pack.json` (207) | weekly roll with the same filters, severity 1 to 3 | Home slot, popup, Inbox | normal; sev 3 serious (ransomware, fire, covid) | passive option guess |
| `Events/DataDecisions.swift` + `Resources/decisions.json` (43) | strategic funnel per company | Home slot, popup, Inbox | normal; crisis class serious | `def` index |
| `Events/StrategicDecisions*.swift` (code defs, about 22) | funnel with cooldowns and class caps | Home slot, popup, Inbox | normal; crisis, big customer gone, executive leaves serious | `def` index, two overridden (audit, claim) |
| `Events/Aftermath.swift` (10 follow-ups) | queued from an earlier answer | popup, Inbox | normal | none |
| `Events/Shareholders.swift` | board questions | Inbox | normal | handler (`Shareholders.expired`) |
| `Businesses/*` (about 25 files: Cyber, Lawsuits, EnergyModel, FixedTerm, ContractTalk, Appointments, ManagerPeople and others) | rule in the weekly or daily sim | Inbox, popup, alarm for lawsuit and cyber | lawsuit, cyber, tax due, payment due serious; rest normal | lawsuit default judgement; others none |
| `Finance/PersonalFinance.swift`, `Simulation/Payday.swift`, `DailyOrders.swift`, `DayMoves.swift` | bills, payday, orders, moves | Inbox, popup | tax due and bills serious | lapse |
| Manager "asks you" proposals (`ManagerPeople`, `Businesses/Manager*`) | manager rule | Inbox, popup | normal | choice or lapse per event |
| App `Features/Decisions/{DecisionCards,DecisionPanel,DecisionPopup,HomeDecisionSlot}.swift` | reads the open messages | Home slot, popup | n/a | n/a |

After: every catalogue entry has a severity and an ignore outcome (`EventSystemTests`). Expiry still runs weekly on day 3; `expiryDays` is stored in weeks (rounded up).
