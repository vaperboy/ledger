# Ledger: improvement roadmap

From the audit of 19 Dec 2026 (`GAME_SYSTEMS_AUDIT.md`). Nothing here is built until the owner picks a direction in `DESIGN_DECISIONS.md`.

## The five, ranked
1. The business you can see. The business page and the day result show causes, people, stock and customers instead of a bare figure. Status: three directions drawn, waiting for the owner.
2. Decisions that matter. Replace the ranked 5 percent day move with a weekly plan of two or three real trade-offs; one cover per week by default with a day-by-day option; tending must beat skipping.
3. A fair shared economy. Remove or wall off gold-to-cash, tie accepted cash to real time on the server, confirm the live migration level, apply the money-pack credit on the server.
4. A game after level 22. Stage goals tied to net worth (shop, chain, group, tycoon), each changing what the player does; a legacy step at the top.
5. Finish quality. Sound, app icon, largest-text layouts, contrast audit, purchase and retention events, the two failing tests, the screenshot test that skips the business pages.

## Order of work
- Stage 0 (no design choice needed): fix the two failing engine tests and the screenshot test so every later stage has a full baseline.
- Then improvement 1 in the direction chosen, in stages of one screen each.
- Each stage: build, touched engine suites, one targeted picture run, compare with `QA_BASELINE.md`, save compatibility check (no renamed or removed save keys).

## Not planned
New feature areas from `native/plans/UPDATE_ROADMAP.md` (casino, politics, racing, media, family, live city).

## Systems clean-up (owner, 19 Dec 2026)
Shared parts are drawn once and used everywhere; each system has one folder.
1. Folders per system, no visual change. Done 19 Dec (moves only).
2. Identity: one company banner, crest, row; one player avatar, plate, row, profile banner. Mockup first.
3. One card style family and one statement line, with the daily report. Mockup first.
4. One event system: cards, full screen when serious; local pop-ups folded in or deleted. Mockup first.
5. One talk system with branches per kind. Mockup first.
Then: design-guard rules that fail a screen drawing its own banner, row, pop-up, card or statement line. Engine folders split as each system is reworked.


## Backend: analytics and push (owner decisions 22 Dec 2026)
1. Analytics on our own server: `analytics_events` table (player id hashed, session id, name, small JSON props, app build, time), batched inserts through one rate-limited RPC, 180-day retention, daily rollup tables for the dashboard. No third party.
2. Events: first-session funnel steps, session start/end and day 1/7/30 return, weekly economy snapshot (profit, cash, level, trade, bankruptcies, events answered vs skipped), store views and purchases, failed server calls, slow screens and Next day timings.
3. Dashboard: private web page with charts (players, funnel, retention, economy, store, errors, crashes), reading only admin-only aggregate RPCs after admin sign-in; never the raw tables or a service key in the page.
4. Push: categories for serious event waiting, Marketplace sale or bid, rival overtook you, daily reminder at a chosen time, and one category per away action (sales, hires, quits, supplier deliveries, contracts, friend actions); every push opens the right screen; per-category switches in Settings.
5. Privacy: App Store privacy answers updated for first-party analytics (usage data and diagnostics, linked to the account, not used for tracking).
6. Server changes are written as migration files and functions; the owner applies them.

### Built 22 Dec 2026 (items 1, 2 and the data side of 3; not applied, not compiled)
- Server: `supabase/migrations/0177_analytics.sql`. Tables `private.analytics_*`, client RPC `track_events(batch)` (50 events a call, 10 calls a minute, 500 a day), rollup job `analytics` every 6 hours over the last 8 days, raw events deleted after 180 days, everything of a deleted account removed. `heartbeat` also counts the player as active that day.
- Admin reads: `admin_analytics_overview`, `_funnel`, `_retention`, `_economy`, `_store`, `_errors` (errors also returns daily crash counts from `report_crash`). The crash list stays `admin_crash_list`.
- App: `Core/Diagnostics/Analytics.swift` (queue in memory and on disk, sends every 60 s, at 20 events and on leaving the app; off in debug, test, showcase and tour launches), `Core/GameStore+Analytics.swift`. Privacy manifest updated; the App Store privacy answers still have to be changed by the owner.
- Web dashboard: `docs/dashboard/` (static, not hosted), steps in `docs/DASHBOARD_SETUP.md`, checks `node native/tools/dashboard/check.js`.
- Still to do: push (4).

## Build order (owner, 22 Dec 2026: no questions, code the full plan)
1. Payment contracts in the engine; one goods market in the engine; server prices (0178); server land (0179).
2. Factory and farm companies merged with production lines; contractor buys on the market; land claims from the server in the plot purchase.
3. Screens: contract flow, materials in Marketplace, one material, production plan, factory line.
4. Motion pass, event family icons, speed pass.
5. Push categories, friends play, web dashboard, crash and error reports, balance from real play.
6. Full check, release notes, merge into main, TestFlight once the server changes are live.

### Open points from the server market (0178), to close in step 2
- A listing near the edge of the price band can become unbuyable after a small price move: accept a purchase with tolerance around the band the listing was made in.
- Computer companies do not stock ten goods (livestock, meat, salmon, soap, medical supplies, paper, fuel, car, van, truck).
- Class table and base prices must match the engine; rerun `native/tools/ops/market_base_prices.py` if `production.json` changes before 0178 is applied.
- The app sends `report_goods_week` without Marketplace purchases; the server counts those itself.

### Open points from shared land (0179), to close in step 2
- The app calls `land_confirm` after buying, `land_relink` when a plot becomes a building or back, `land_give_back` when a plot is lost outside Marketplace.
- Engine reads the server's new asset ids (`assetIDs`) after a Marketplace purchase.
- Selling a whole business (`buy_company_listing`) must move its land to the buyer.

### World economy (22 Dec, after the contract and market screens)
1. Audit every place that reads `Economy`, `ExchangeRates` or a computer company, then server economy per country (next free migration number) fed by the goods market, wages, building and lending reports.
2. Chain costs, fuel in deliveries, world events that change supply or demand.
3. Trade between countries.
4. Households with budgets.
5. Fake players as the only non-human companies: they build, hire, list and close by profit.
6. Shared job market.
7. Economy page and price reasons, mockup first.
Each step has a balance run: 10 to 15% fewer sales in a recession, no sensibly run business bankrupt from it.

- AirStay: computer landlords list in random cities, so a player may find nothing to rent near their business. Make fake players list where players have companies (market work, step 2).
- Luxury purchases: a full-screen "Acquired" moment is drawn (`luxuryAcquired`) but nothing sends it; today the receipt shows. Decide with the sound and motion work: send it for the dearest items or delete it.
- Crash and error reports: checked 22 Dec, already complete in code. CrashReporter (crash, hang, cpu, disk) -> report_crash (0150); failed server calls, slow screens and day timings -> track_events (0177); both on the web dashboard. Nothing more to build. Works for players once 0177 is applied.
- Balance from real play: the weekly economy numbers (0177) are the data source. The tuning itself waits until real players have sent some weeks of numbers.

### Late game (23 Dec, after goods market, world economy, agencies, one place for business money, speed work)
Stages, rules and limits in `docs/LATE_GAME_PLAN.md`. Order: fairness, City view, landmarks, city projects, hosted events, own museum.
