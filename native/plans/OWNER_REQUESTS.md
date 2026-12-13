# Owner requests: one list, always current

Rule (owner, 13 Dec 16:50): update this file on EVERY merge, decision and bug report, before replying to the owner. Read it before every reply. A thing is "in a build" only after `git merge-base --is-ancestor <branch head> <build commit>`.

## Builds on TestFlight (contents checked)
- 40 = 8319ec8e: UI patch 3, Wardrobe, animations, balance part 1
- 41 = a27cb444: + text visibility
- 42 = f154d237: + approved part 1 (level gold, one Confirm in hiring, mood words), regressions, Luxury/AirStay/Marketplace/Insurance, leftovers (gift codes, machine finance and lease, Admin Computers)
- 43 = 7b599a65: + badges on top, applicant rows
- 44 = a8a91eac: + Store front page, one store catalogue 0155
- 45 = 92924d85: + Inbox and News, cut-off text fixes, Store text fixes
- 46 = 6d7189ba: + Goals and Season pass
- 47: failed at Apple (timeout), nothing uploaded
- 49 = 68297138 (uploaded, checked): 48 + combined box opening (picture, build-up by price, video, rarity burst, clean counter)
- 50 (started 19:33, check before saying): 49 + plain Found button, glass buttons and Wardrobe pickers, sheet black band fix, Inbox badge fix, leaderboard fixes, cleanup (save slots removed)
- 48 = 62550420 (uploaded, checked): + Founding and Day report (no Cash moved), Rankings and Friends (Block and Report everywhere), Bank detail, Invest real data, rank-up card, milestone gold (local until the server update)

## Art (13 Dec 18:10)
- 21 legendary themed-box pictures made with the owner's 192 OpenArt credits, checked against store art, being added on engine/themed-boxes. 63 item pictures and ~40 seller portraits still need ~900 credits.

## Owner bug reports on build 46 (13 Dec 14:17), being fixed
- Boxes: picture first, opening animation hides it, no dark square or jump, smoke in rarity colour, slower build-up for expensive boxes, "0 1" counter glitch (engine/fix-boxes)
- Pop-up sheets end early with a black band below (Username sheet and others) (engine/fix-owner-bugs)
- Inbox badge never reaches zero (engine/fix-owner-bugs)
- Leaderboard: rows open wrong players; taps leak after leaving; chosen backgrounds missing; wrong or missing players (engine/fix-owner-bugs)
- Leaderboard shows the owner's old account as creator: live server data, goes with the world reset (waits for the password fix)
- Every bug above gets a test so it cannot come back (owner, 16:50)

## Owner report 13 Dec 17:07 (build 48)
- Buttons: Apple-style glass instead of black, tinted to match each chosen wallpaper, still readable
- Wardrobe: backdrop must not merge into the wallpaper (show the background only); previews far too large, pickers show too few choices
- Home: assistant hidden below the tab bar; profit card too large, companies must show without scrolling
- Decisions in Inbox and pop-ups must use the same system as Home's decision cards
- Day progression animation stutters while scrolling
- Spamming apps crashed the game; apps still take taps after leaving them; navigation still draggable from anywhere (must be Apple swipe-back only)

## Owner report 13 Dec 17:13
- The maximum of products and services still gets added automatically; the player should choose
- "Top services/products" does not count actual sales; it must count every day
- Offering more products or services needs more equipment or more workers: realistic requirements per product

## Decided 13 Dec 17:20
- Art: generate all missing art with OpenArt (themed-box items, seller portraits, assembly line, paper); check style before use
- Age rating 18+; subtitle "Found it. Grow it. Own it all."; privacy/terms/support pages merged (owner uploads to ledger.vitoma.no)
- Founding: plain Found button (no hold)
- Glass buttons: subtle wallpaper tint
- Products without required equipment or staff: blocked with a plain reason
- Private customer deals: decisions on Home and in Inbox
- World reset: from GitHub with the backup locked and kept 90 days (owner's explicit OK); add the workflow job before the password fix
- Code field: gift codes only
- TestFlight: a build after every green merge
- In progress (engine/glass-look): glass buttons tinted per wallpaper, Wardrobe previews smaller, backdrop shown framed on its own

## Skipped or lost (found in review 13 Dec 17:10)
- Navigation: screens close with the Apple swipe-back only (asked several times, never built)
- Big customer deals for private customers (decided 02:25, never started)
- Film of the first 15 minutes (never done)
- Every-screen photo check of a full build + large text and VoiceOver check (runs stalled or were cancelled; never completed)
- Full engine test suite (never completed; old failures on main: ProfessionalServicesTests catalogue order, SaveVersionTests v15 fixture clash)
- gift-code per-device limit lost when 0140 replaced 0138 (needs one combined migration)
- Bankruptcy restart screen and "no business holds money" (balance parts 6 and 7, not started)
- Shared companies and board meetings (waiting for the server update)
- Seller portraits for computer suppliers (owner leaning yes)
- App Attest and Sign in with Apple never tried on a real device

## In progress on branches
- Polish (engine/polish-owner): dark confirm pop-ups with item picture; pop-up test reaching all 18 pop-ups; luxury items on the profile; one Insurance list; Ledger Pro = no ads + monthly gold + exclusive outfit and background
- Suppliers (engine/suppliers): Manage > Suppliers; one supplier per good at the seller's own product price; coverage and capacity; full sellers refuse; computer players pick by price and capacity, real players by hand; renew with Inbox note; pay on order; auto refill below level 6; +50% open market when no or full supplier; first-open tutorial; farm and factory goods priced in their own product list. Not done: real players as suppliers (server), seller portraits (owner leaning yes)
- Economy circle (engine/economy-circle, ECONOMY_CIRCLE.md): fuel from oil and gas; cars, vans, trucks from factories (assembly line) for dealers, taxi, rental, courier, trucking; meat and salmon; soap and medical supplies for care trades; paper and office goods for photo, tutor, webshop, warehouse, gym; building materials for building trades and hardware; service contracts replace part of made-up business customers. RELEASE 1.0 WAITS FOR THIS.
- Balance (engine/stage10-balance): flat 2.5 company value; bankruptcy from week 1 with weekly warnings; idle shops lose customers, good managers grow them, weak or no managers slide; less money after founding; untouched new shop bankrupt about week 8; restart screen; businesses show no money of their own
- Themed boxes (engine/themed-boxes, THEMED_BOXES.md): 54 boxes, 3 tiers per theme, 40/110/260 gold, items exclusive, all launch together after all missing art (art generation needs owner OK for credits)
- Security, all in one branch (engine/secure-accounts 621234f2): waits for the server update

## Integration notes (for whoever merges)
- LIVE SERVER STATE (read 13 Dec 03:10 with the workflow's status option, read only): the newest change on the live server is 0088_skin_catalogue. Nothing from 0089 on is deployed (30 older changes plus everything from tonight). Every TestFlight build so far has run against that old server.
- DEPLOY IS BLOCKED: the database password saved in GitHub (secret SUPABASE_DB_PASSWORD) is rejected by Supabase, so the migrate workflow cannot apply anything. Only the owner can fix it (reset the database password in Supabase, save it as that GitHub secret). No deploy and no world reset tonight.
- Until the deploy, main must keep working against the old server: do NOT merge secure-accounts or secure-money (online only, no fallbacks). Store, gift codes and admin tabs must hide what the old server cannot do.
- Server migrations deploy in number order and cannot be inserted below the newest deployed one. Deploy everything in one go.
- Numbers in use on branches: 0119 and 0150 accounts, 0126 main, 0127-0128 Store, 0130-0138 and 0142 secure money, 0140-0141 leftovers, 0145-0146 shared companies, 0160-0169 suppliers. Clash: patch-approved also has a 0140 (level gold).
- Store catalogue: 0128 (Store) and 0140_level_gold (approved) are both full generated catalogues. After both merge, generate ONE new catalogue (`python3 supabase/tools/store_catalog.py`) with the highest number, delete the two undeployed ones, run ServerCatalogTests.
- redeem_code is defined twice: 0138 (per-device limit) and 0140 (gift codes only). The later one wins and drops the device limit. After both merge, add one migration with gift codes only AND the device limit, with an SQL test for both.
- pitch_back and pitch_convert are defined in 0137 (secure money) and again in 0146 (shared companies, written before 0137 existed). Shared companies must merge secure-money first and keep what 0137 changed.
- patch-oldfour already contains patch-leftovers (9128d57f) and an older patch-regress.
- Release configuration compiles: TestFlight builds 39 and 40 are Release archives.

## Merged today, afternoon
- File map (native/plans/FILE_MAP.md), kept current by CI; duplicates found: store shelf (unused), save slots (two entries), selling a business (3 types), AirStay places vs Marketplace leases, made-up rivals vs computer players, business money vs one account, two company-start flows, Marketplace Buy vs Trade, Admin Bots vs computer players; 5 unreachable files; 13 dead engine functions. Cleanup helper to remove them (one home per feature).

## Open with the owner
- SERVER: reset the database password in Supabase, save it as GitHub secret SUPABASE_DB_PASSWORD. Unlocks security, Sign in with Apple, Store deals, world reset, old account removal
- Where the reset runs: owner's PC or GitHub with a locked backup
- Age rating 18+ (recommended)
- Pages on engine/listing-pages: read, then upload to ledger.vitoma.no
- Seller portraits for computer suppliers (generate, recommended)
- Art credits for the themed-box pictures
- AdMob payment details; EU trader status; Paid Apps agreement, bank and tax forms
- Codes field takes gift codes only (admin and beta keys removed there)

## Decided today (13 Dec, afternoon)
- Suppliers: as above. Economy circle before 1.0. Themed boxes as above. Ledger Pro as above. Idle shops earn less; managers decide growth. TestFlight keeps going on the old server. Fix confirm pop-ups, pop-up test, profile collection, Insurance list.
- Working rules: tracker updated on every merge and decision; file map kept current by CI; every owner bug gets a test; every build all screens photographed and looked at before saying done.
- 13 Dec 17:07 Decisions use ONE card everywhere (DecisionPanel: Home, Inbox, pop-up). DONE: merged 661273b9c (compile 49148106731, tour T21c 49149561343 green, pictures checked). Not in build 50; goes in 51.
