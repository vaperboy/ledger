# Owner requests tracker

Rule: an item is "in a build" only after the build's commit is checked to contain it (git merge-base --is-ancestor <branch head> <build commit>).
Update this file at every merge and every TestFlight build.

Builds on TestFlight:
- 41 = a27cb444, upload run 49058496455 succeeded 13 Dec 04:13. Checked: build 40 plus text visibility (d37b55c1). Nothing else.
- 42 = f154d237, upload run 49059982419 succeeded 13 Dec 04:35. Checked by merge commit: 41 plus approved decisions first part (d83d9309), regressions (994083b4), the four old apps and the leftovers (9d200375). It starts and runs: the pop-up run on the same code launched the app and took pictures (run 49060059922). The every-screen run stalled once (49060178705) and is running again (49064246240).
- 44 = a8a91eac, upload run 49065600036 succeeded 13 Dec 05:50. Checked by merge commit: 43 plus the Store (55d534d9) and the final store catalogue. Engine on this code: catalogue, spring and money-pack tests pass (11 tests).
- 43 = 7b599a65, upload run 49064286969 succeeded 13 Dec 05:30. Checked: 42 plus the regressions follow-up: badges on the Home round buttons and Phone app icons sit on top (seen in pictures), applicant rows show their full text with one Hire button (seen), founding pictures taken after the step settles.
Builds confirmed:
- 38 = 5926dd4 (first upload that worked)
- 39 = d71c5c5f (app-server link, backer profit share, cleanup, old Startups removed)
- 40 = 8319ec8e, upload run 49049570690 succeeded 13 Dec 02:30. Checked by merge commit: UI patch 3 (013e4a93), Wardrobe (8ac4347b), animations (da111601), balance first part (fd0a44e0), plus everything in 39. NOT in 40: regressions, Store, old four apps, text visibility, skipped approvals, leftovers, balance second part, security, shared companies, suppliers.

## In build 40 (checked)
- UI patch 3: compact buttons, Bank opens on the account, insurance only in the Insurance app, apps never redirect into a business, only Apple swipe back, Inbox opens on All (engine/patch-ux3)
- Wardrobe as the one place for customization, trophy shelf on Profile, backgrounds on every screen with solid cards (engine/patch-wardrobe)
- Animations: numbers count up, bars fill, pulse (engine/patch-motion)
- Balance: hiring fee 6 weeks, sensible Marketplace listing sizes (engine/stage10-balance, first part)

## In main, waiting for the next TestFlight build
- Text visibility (merged 03:50, d37b55c1): every card, row and sheet is solid; faint text measures 4.64 to 4.75 to 1 on all 12 backgrounds; tours green on the brightest background. Not checked one by one yet: phone apps, decision sheets, founding step 5 (the every-screen photo check covers them). Text-field placeholders are still dimmer.
- Approved decisions, first part (merged 03:58): levels 23 to 30 pay more gold, the level-up pop-up shows the reward, one Confirm button in hiring and pay talks (no hold-to-sign), mood words instead of rings. Compiled on its own branch (run 49050346436); the merged main is compiled by the next TestFlight run. Still to do on engine/patch-approved: bank transaction detail, milestone moments, Invest real data.
- Regressions (merged 04:02, 994083b4; tours run 49055952658 green). Seen in screenshots: one list of products or services with a switch per row; Home header on one line; phone app titles in full (Marketplace, Luxury); compact answer rows in hiring talks; compact manager candidates. In code, pictures not looked at yet: Marketplace pictures for goods and machines. Follow-up merged 04:57 (7b599a65): badges fixed and seen; applicant rows fixed and seen; founding step 5 is clean once the step has settled. STILL OPEN, with the helper (round 3): the "Post the ad" bar lies over the third applicant; Phone launcher cuts "Marketpla…" and the Bank balance figure; the Insurance company chip is cut ("Albionstone Part…"); the founder trade tile text is cut ("wholesal…"). Pop-ups: the pop-up test reaches only 6 of 18 pop-ups (its steps are older than the screens); the 6 look fine except the rank-up moment, whose card is almost empty (sent to the approved-items helper). A helper must bring the pop-up test up to date and look at every pop-up.
- Luxury, AirStay, Marketplace trade, Insurance in the new look (merged 04:05, 9d200375; tours 49051216738 and 49055260244 green): Luxury opens by net worth with no application; picture cards, thin rows, plain words; cash pill gone from headers. Not done: owned luxury items on the profile for other players; Insurance still shows a chip per company; Marketplace Buy and Deals sections unchanged.
- Leftovers (came in with the old-four merge): Settings > Redeem code and the Admin gift maker, Admin Computers tab, Support link, machine financing and leasing (MachineFinanceTests 9 of 9), AirStay on Marketplace buildings, Game Mode. Against the old live server: finance, lease, AirStay and Luxury work; the Computers tab says "Not available yet"; making gifts needs the server deploy. Still to do: remove save slots, finance and lease on the server.
- Store (merged 05:12, 55d534d9 and a8a91eac; tours run 49061369296 green; pictures seen by me): one scrolling front page with banner, event row, Battle Pass row, your boxes, gold packs with real tags, plans; purchase celebration with "Use now"; rolling gold counter; box opening videos (not seen: tours skip them); no Redeem row and no Save slots row in the Store; the old shelf is gone. AGAINST THE OLD LIVE SERVER the owner sees all of that, but daily deals, deal of the day, season picks, bundles, the starter pack and the Home offer card stay hidden until the server deploy (read from code and a decode test, not tried on a phone). Follow-up with the helper: "Pass + 10 tiers" price is cut off; Home offer card line is cut off; confirm sheets are light while the rest of the game is dark. NOT DONE: themed boxes with their own loot (18 box pictures exist, but there is no loot data for them: owner question); spring items are defined (32 pictures) but only come from collections, not from the Store or an event box.

## In progress on a branch (not in main)
- Balance (engine/stage10-balance, head 3151cb1b), NOT merged, engine only: company value rule (26 weeks, 2.5 times); bankruptcy possible from week 1 with a warning each week of the 4-week grace (137 tests pass; overhiring bankrupt 4 weeks after going red, biggest loan spent 3 to 7 weeks, overpricing and ignoring tax about 20 to 29 weeks, before never); boutique tuned down. Idle player measured: nobody goes bankrupt, three options with numbers for the owner in OVERNIGHT_CHOICES.md. Open: growth cap still slightly over for car cleaning (0.51), NO cleaning dies on its defaults, engine value still has a reputation factor (being made a flat 2.5), long guard tests still running, no CI compile yet. Then: restart screen, no business holds money
- Security, all on ONE branch now: engine/secure-accounts (621234f2) holds the money work, Sign in with Apple at first launch (Apple only, no offline play), device check, action limits, the Update required, Back soon and No connection screens and crash reports. Shown: local dry run 122 migrations and 52 of 52 server tests; compile green; tours for No connection, Update required and Back soon passed. NOT shown on any real device: Apple sign-in in the new first launch, the device check, crash report upload. NOT merged: it cannot work against the old live server. Waits for the deploy. After the deploy all three switches are ON; build 40 and older can then read but not write. The branch still needs tonight's main merged in, and one fix so gift codes keep the per-device limit.
- Shared companies on the server, daily payout by share, board votes and meetings in Group, pitch escrow wired (engine/shared-companies)

## Queue (start as helper slots free up, at most 6 at once)
0. SUPPLIERS COME BACK (engine/suppliers 23a46b35, NOT merged and not in the morning build: the engine rules are built, SupplierContractTests 25 of 25 pass, one 2-year restock test still fails for the factory; no screens yet, so merging would leave players with no way to pick a supplier. Helper a9f5edb409e87e6c5 continues: fix, screens, Goods tab; server migrations 0160-0169 reserved): per-business suppliers who are players, negotiated terms and contracts, group buying discount, own farm or factory supplies own companies; raw goods leave the Marketplace. Old code: git history before commit 150ee50 and the stage 4b removal
0a. Big customer deals for private customers only (business customers are always players); build with the suppliers work or right after
0b. Stopped by the restart, resume when a slot frees: leftovers a78df9bb62898133e, shared companies a84e8425708551688, skipped approvals ad37c5b637989d968, first-15-minutes film ab009e8104d3c60b9
1. Company money reads: no business holds money (after balance finishes)
2. Bankruptcy restart screen, keep level, gold and cosmetics (balance helper)
3. Remove save slots everywhere (leftovers helper)
4. Bank transaction detail opens on tap
5. Inbox and News: one-line cards answered on the card, grouped
6. Founding (one total price) and Day report in the new look
7. Rankings and Friends in the new look
8. Goals and Season pass in the new look
9. Milestone moments at 1M, 10M, 100M, 1 billion
10. Invest: always real data, no dead ends
11. Every-screen photo check for cut-off text; large-text and VoiceOver check
12. Security go-live with world reset and matching build: NOT possible tonight (deploy blocked by the wrong database password; live server is at 0088). Prepared so it is a short supervised run in the morning.
13. App Store listing: text, age rating answers, privacy answers, review notes and screenshot list are written in APP_STORE_LISTING.md (13 Dec). Still to do: screenshots from the final build, update the three pages in docs/ after the accounts work is final. No submission.
14. Morning report and test checklist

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

## Not started
- Code that contradicts the plan (GAME_MAP.md section 8): businesses still carry money in some reads (AccountingLedger, CompanyFigures, companyPays, ownerNetFlow); save slots have two entry points (Settings and Store > Plans); Insurance unlock text says "cover your companies"
- FEATURE FREEZE after this list (owner, 13 Dec): only fixes until launch
- Film of the current first 15 minutes for the owner to judge
- Other old screens from OLD_SCREENS_REVIEW.md (Rankings, Friends, Season pass screen, Goals, News, Founding, Day report, Settings, Invest, Competition, Start, Paywall, Atlas, Expand abroad, Stats, World): the owner picks from the picture sheet
- App Store listing: description, keywords, screenshots, privacy, age rating (update for online only, no Startups)
- Full engine suite in batches; full tours on the final build
- Release: backup, live world reset, final TestFlight, App Store submission (only when everything is green and the critical holes are closed)
- Cleanup second pass on files the patches touched; delete merged helper branches and worktrees

## Open with the owner
- Themed boxes: 18 box pictures exist but no loot lists. What should each themed box contain, or should they wait for an update?
- Codes: the in-app code field now takes gift codes only; admin and beta keys no longer work there (admins are set by the owner). Say if you want them back.
- WHERE THE RESET RUNS: from the owner's PC (needs the PostgreSQL tools installed there), or from GitHub with the backup kept as a locked file. The GitHub way was written but not added: the safety check blocked it because a copy of player data, even locked, would sit on a public repository. Owner picks.
- SERVER DEPLOY NEEDS YOU: the database password saved in GitHub is wrong, so nothing can be put on the live server. Steps for you are in the morning report. The security go-live and the world reset wait for that.
- Age rating: the game makes every player confirm 18 or older; recommended to set 18+ on the store page (APP_STORE_LISTING.md, decision 1)
- Ledger Pro: its main benefit was 3 save slots, and save slots are being removed. What does Pro give now besides no ads?
- Privacy, terms and support pages: new text is on branch engine/listing-pages (e31b9de5) for you to read: Apple sign-in, device check, crash reports, 18 or older, boxes with shown odds. Say yes and it is merged. The pages must then be uploaded to ledger.vitoma.no (could not open the site to check)
- EU trader status, Paid Apps agreement, bank and tax forms in App Store Connect: only the account holder can do these
- AdMob: payment details needed before Google reviews the account
- World (elections) stays admin-only for now
- Support page on ledger.vitoma.no: not confirmed live
