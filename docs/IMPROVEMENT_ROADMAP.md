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
