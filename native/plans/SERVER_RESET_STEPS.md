# Fresh world: steps for the owner

## Where things stand (13 Dec, night)
- The live server is old: its newest change is number 0088, from mid-November. About 55 newer changes are waiting, including everything for "the player is the company", the security work and the Store.
- Nothing could be put on the live server tonight. The "Supabase migrate" workflow cannot sign in to the database (the saved database sign-in is rejected). Checked with a read-only status run; nothing was changed.
- Everything is tested on a local copy: all changes apply, all server tests pass, the reset and the undo both work.
- So the security go-live and the world reset wait for the owner. Claude sets out the choices in the morning report and runs the steps with the owner awake.

## What the reset does
Starts a new world for everyone and keeps what people paid for or earned outside the game.

**Kept (not touched)**
- Every account and sign-in, user names, friends, blocks, chat.
- Gold: balances, the gold history, purchases, packs bought.
- Cosmetics, collection pieces, the season pass (purchases, claims, progress), store records, gift and redeem codes.
- The real-gold allow-list (the testers who may buy with real gold) and the store switches.
- Administrators, auctions as they are (collector accounts stay), push tokens, price lists and all game catalogue data.

**Wiped**
- Every saved game on the server and its history.
- The marketplace (offers, trades, leases), supply deals, startups, ventures, the exchange, elections, the treasury, convictions.
- News, activity, the leaderboard, company cards, player clubs, franchise offers, pending money transfers between players.
- Each player's level, game week and trade count go back to the start.
- The old fake players, supplier bots and bot companies (gone for good; they are not restored by the undo step).

**Created**
- 46 computer players (two per country, ids `cp-NO-1`, `cp-NO-2` and so on). They look like real players, are ranked like everyone and follow the same market rules.
- Their first week of offers: every essential good in every country has an offer at a fair price, plus used machines and buildings for rent.

## Before you say go
1. The new app build with the account sync is out to testers (the server rule "sellers must own what they list" is switched on in step 6, after that).
2. No cash auction is running (the reset refuses to start while one is live).
3. Pick a quiet time and tell the testers.

## The steps (in this order)
1. **Apply the new database changes** (everything after 0088). The helper starts the "Supabase migrate" workflow with apply = yes. It runs every test first and stops if one fails. From this moment the old fake players are retired. Players notice nothing else yet.
2. **Dry run.** The helper runs `native/tools/ops/world_reset.sh <database address>`. It saves a backup folder, runs the whole reset and every check, then rolls back. You read the preview: how many rows go, how many players stay, "ALL CHECKS PASSED".
3. **You say go.**
4. **Real run.** The helper runs the same command with `--commit`. It is one single step: if any check fails nothing changes. It prints the backup folder.
5. **Look at the result.** The helper shows: 46 computer players, about 1,840 live offers, players kept, gold total unchanged, testers unchanged. You open the app and check the market and your own gold.
6. **Switch on the ownership rule.** After the new build is live, the helper sets the market rule `holdings.enforce` to 1. From then on a seller can only list goods and things the game has reported as owned.
7. **The daily job keeps the computer players working.** Each computer player plans its offers once a week (renews, takes down overpriced offers, restocks, lists surplus a bit cheaper). Nothing to do.

## If something is wrong
- **Before step 4:** nothing has changed. Stop.
- **After step 4, before players come back:** the helper runs `native/tools/ops/world_restore.sh <database address> <backup folder>`. Saves, market, supply, startups, ventures, exchange, elections, news, leaderboard, levels and weeks come back. The computer players are removed again. The old fake players do not come back.
- **Later:** use the Supabase backup from the dashboard (the helper can point you to the right day). Players who played after the reset would lose that play.

## Two things the reset does not do
- An old save still on a player's phone can upload again. The app must refuse old saves (version stamp, stage 10).
- Businesses run by computer players (cafés, gyms) and their production run only inside the game engine. The server side only lists their stock, machines and buildings. The engine worker is a later piece.

## Do not use
`supabase/admin/2026-12-reset.sql` deletes every account except yours, including gold and purchases. It is kept only because an old test reads it. Use `2026-12-world-reset.sql` through `world_reset.sh`.

## Cost check (stage 5)
One full weekly run of all 46 computer players took about 5 seconds of database time on a shared 2-core test machine, about 40 offers each. The daily job runs each player at most once a week, so the load is small. Re-measure on the live project after step 4.
