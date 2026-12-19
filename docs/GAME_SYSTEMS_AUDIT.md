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
| Rivals, computer players, real players | Three overlapping competitor sources; rivals still unlock at level 8 |
| Marketplace | Two buying entries (Buy and Deals for personal items, Trade for the player market) |
| Founding | Two flows (`FounderSetupScreen`, `FoundCompanyScreen`) |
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
