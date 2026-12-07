# Decisions

Newest first. One line each; link the commit or file that carries it.

- 2026-12-07 Full Mac suites (proof, screens, popup, perf, launch, full tours) run only on refs listed in `native/tools/ci/level3-refs.txt`. Feature branches get `which=build` and targeted runs (`only=`). Gate: `native/tools/ci/level3_gate.py`.
- 2026-12-07 At most 3 coding agents at a time; one integration owner runs level 3 (`context/HANDOFF.md`).
- 2026-12-07 Ledger Pro does not include the season pass premium track; Plus, a bought pass, or Founder (season 1) does. Server `private.has_premium` is the source of truth (night/access).
- 2026-12-07 Founder badge shows only for a StoreKit purchase of `com.ledger.founder`; admin powers never add it (night/access).
- 2026-12-07 Season pass keeps its timer; finishing it opens a bonus track (0090, `season/bonus_track.json`).
- 2026-12-07 Supply contracts: buyer picks order generosity in the offer, supplier sets price in its own management, quantity is automatic, no time limit, "Stock" removed from company management (night/supply, migration 0093).
- 2026-12-07 Home: banking-style layout (net worth card; Bank, Market, Goals, More; profit-by-day chart). Tab bar: Companies, Group | Home (round, brand gold, holds Next day) | Phone, Store (night/home).
- 2026-12-07 Company: Dashboard tab replaces Overview; compact header band, no repeated company card (night/dashboard).
- 2026-12-07 Must-read cards and sheets are opaque paper; each screen leads with one headline figure (night/cards).
- 2026-12-07 Every sellable product and service has a picture, cut from generated sprite sheets (night/productart).
- Money packs stay. Real gold only for allow-listed testers.
- Security fixes ship separately from balance changes. Never run destructive tests against production.
