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
A screen of your part with no picture in the two approved-2026-12-25 folders: look in the older files of `docs/mockups` first and build that. If there is none, follow the nearest approved mockup of its kind. The newer picture wins over an older one of the same page.
