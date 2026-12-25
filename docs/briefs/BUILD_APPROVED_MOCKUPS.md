# Building the approved mockups (D115)

You are one of twelve builders working at the same time. Each owns one part of the game: its approved mockup and the confirmed faults on the same screens. Nobody else edits your screens, so finish them completely.

## Start
1. Work on the branch you were started with (cut from `claude/next-build`). Push only there. Never push to `main`, `claude/next-build` or another helper's branch. No force pushes, no pull requests.
2. `git fetch origin` and make a reading copy: `git worktree add ../ref origin/claude/ecstatic-brahmagupta-454xy4`. In it: `docs/mockups/approved-2026-12-25/<part>/` (one picture per phone screen, plus `notes.md` with what moved where, sizes, words and rules), `MOTION.md`, `docs/qa/screens34/<package>.md` (faults with file, cause, fix and test) and `docs/DESIGN_DECISIONS.md` (D107 to D115 are the newest).
3. Merge the unjoined branches named in your task first. They hold finished work on your screens. Build on them, do not write the same thing twice. Before your last push, merge the newest state of those branches and of `origin/claude/next-build` again.
4. Read `CLAUDE.md`, and look up your screens in `native/plans/GAME_MAP.md` and `native/plans/FILE_MAP.md`.

## Build
- Open every picture of your part and copy it: layout, order, sizes, words, colours. The advised choice in every "you decide" box is approved. If a picture shows something the game has no true number for, never fake it: build the rule if it is small, otherwise leave the line out and list it.
- No feature may disappear. Everything the old screen could do has a place in the notes (often behind "More"). If the notes forgot something, put it behind "More" and list it. `keep-guard` must pass without new removal entries, except for removals the owner already approved.
- Replace the old screen and delete the code it leaves unused. Reuse the parts in `native/App/Ledger/Design` before making new ones; a new shared part goes there with a plain name. Another builder makes the shared movement (what you tap grows into what it opens): use the existing open and close helpers and leave timing to that builder.
- The whole page fits on an iPhone 17e and an iPhone 18 Pro Max without sideways scrolling, also with large text. One main button per page. Text never sits on a busy picture without a calm ground behind it. Only real data. Simple words a ten-year-old understands. Every money figure in the player's currency.
- Then fix every fault in your fault package that your rebuild did not already remove. Each gets its test, written so it fails before the fix. A fault that no longer exists is listed as such with the reason.
- Rules belong in the engine (`native/Engine`), never in a view. Old saves must keep loading; anything new in a save has a safe default.
- Code only: no comments or helper text in code. Real brands, real people and the owner's name or address never appear anywhere. The repository is public: describe a cheat in general words only.

- The day-to-day animation on Next day (the date turning from one day to the next) stays exactly as it is. The owner asked for it again on 25 Dec 2026. No rebuild and no shared movement may remove, shorten or replace it.

## Check
- Engine: `native/tools/install-swift.sh`, then `swift test --filter <Suite>` for what you touched, in parts that run side by side.
- App: `native/tools/parse-check.sh`, `python3 native/tools/ci/design-guard.py`, keep-guard, and `python3 native/tools/ops/file_map.py` after adding or moving files. You cannot compile the app here: read every signature you call. Do not start Mac runs; the join does that for everyone.
- Never touch the live server. New migrations are allowed only when your task says so.

## Finish
- Small commits, pushed often (at least every 30 minutes), so nothing is lost if you are stopped. End commit messages with:
  `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`
- Your work is read from your branch. Write `docs/built/<part>.md`: per screen built or not, per fault fixed (test name) or not and why, what differs from the picture and why, places where a compile error is most likely. Say plainly what you did not check.
- Do not wait for answers. When a choice is yours, take the simplest one that fits the pictures and note it.

## Second stage: the eighteen further sheets (D118)
Pictures and notes: `docs/mockups/approved-2026-12-25-more/<sheet>/`. Same rules as above. Start a sheet when your first part is pushed and noted in `docs/built/<part>.md`; add the sheet's screens to the same file. Before you build, look the screen up in FILE_MAP.md: most exist and are rebuilt in place, never beside the old one.

| Builder | Sheets |
|---|---|
| home | home-first-days, home-day-turn (not the harbour film: today's date animation stays; everything after it as drawn) |
| company | company-page-moments, company-people-places |
| people | staff-supply-person-more, staff-supply-team-money |
| start | group-start-a-company |
| map | map-city-tapping-places |
| places | map-city-your-place-and-theirs, map-property-your-places |
| build | map-property-homes-market |
| phone | phone-money-inbox-pages |
| money | phone-money-bank-loan, group-small-group-and-board |
| supplies | phone-trade-selling, phone-trade-player-deals |
| store | store-opening-boxes, store-popups |
| motion | the shared moves on all of them, after the builders have pushed |

## Older mockups count too (D120)
A screen of your part with no picture in the two approved-2026-12-25 folders: look in the older files of `docs/mockups` first and build that. If there is none, follow the nearest approved mockup of its kind. For a page drawn twice, see the next section.

## Drawn twice: 24 Dec wins (D121)
The owner prefers the 24 Dec pictures. Page by page, `docs/mockups/`:

| Page | Build this one | Today's picture is only for |
|---|---|---|
| Company Today, Manage, Results, Team, One person, Customers, Licences, Growth, Franchise, Settings, Closing, Selling, trade pages | company-pages-1, -2, -3 | states not drawn there (approved-2026-12-25/company, people, approved-2026-12-25-more/company-*, staff-*) |
| Company look | company-customize, without the Colour tab | drawn logos and states |
| Group, board, owners, votes, dividends | group-pages-1, -2 | states not drawn there |
| Hiring, one more store, buying goods, Homes app | hiring-stores-buying-homes.html | states not drawn there |
| Suppliers, equipment, manager | suppliers-equipment-manager.html | states not drawn there, and the ordering rule of D115 |
| Day report, team, reviews, stock, money trouble, levels, deals, friend, factory, building, abroad, club | thirteen-screens.html | states not drawn there |
| Own buildings, deliveries, market prices, service jobs, people of the city, landmarks, funding | city-life/ | states not drawn there; plot pages keep D116 |
| Homes: listing, parking, plots | homes-listing-photos, homes-parking-rooms, homes-natural-plots | states not drawn there |
| Home | round2 sheet 1 on top, approved-2026-12-25/home below it | |
| Store | round2 sheets 5 and 6 for the front page, approved-2026-12-25/store for the pages behind it | |
| Map | map-first-open for the opening view, approved-2026-12-25/map for search, tags, zoomed out | |
| Profile, My look, name card | approved-2026-12-25/my-look | |

Keep every fact, fault fix and rule already built: this changes how a page looks and is laid out, not what it can do. No Colour tab, no arranging on Home, no hold buttons. Reuse the parts already built where they fit; delete a replaced view in the same commit.

## One page and one way in (D122)
Each feature has one page and one permanent way in. A message or alarm may point at that page. Before adding a button or row that opens something, search for the entry that exists. When two pages do the same job, move what only the losing one could do into the winner, then delete the loser and list it in native/plans/REMOVALS.md with its new home. The table for the whole game is docs/qa/ONE_WAY_IN.md: part 2 lists what each builder removes or moves, part 3b holds the owner's answers (D123), which win over the recommendations.
