# Ledger handover (14 Dec 2026, 10:20 Oslo)

Read this first, then `native/plans/OWNER_REQUESTS.md` (the tracker: every request, decision and bug report), then `CLAUDE.md`. Read only the code a task needs.

## The owner
- Matas, Norway (Europe/Oslo). iPhone only, no Mac. Cannot code: never ask him to run anything; do the technical work.
- Short answers. No walls of text, no formulas. Never say "Good catch".
- **Every comment or bug report from him gets multiple-choice choices (AskUserQuestion) before you change anything**, unless it is unmistakable. Design choices are his. Keep working on other things while a question is open.
- Never say something is done or in a build without proof: `git merge-base --is-ancestor <commit> <build sha>` and looking at the screenshots (and for motion, the video frames).
- Every bug he reports gets a test that fails before the fix. One home per feature; no duplicate menus or patches. Code must not need recoding later.
- Check every change against his earlier decisions in the tracker before merging. Overnight this was missed (suppliers, buttons, animations).

## Token and CI rules (he is angry about waste; follow strictly)
- At most 2–3 helpers at a time, each on separate files, on the cheapest model that can do it (`haiku` for searches and CI reading, `sonnet` for coding). The lead does merges and reviews itself.
- The Apple CI queue fits about 4–5 runs. Never more than one run per branch in the queue; cancel superseded runs; batch tour steps into one run.
- No polling loops. One background watcher per run, then end the turn. No 15-minute self-check chain: it cost tokens and did little.
- Don't run the full engine suite casually (30+ min); run the suites a change touches.
- The full app unit suite no longer fits the 140-min proof job; the proof job has a `units` input to run chosen classes.

## Regressions to fix first (owner, 10:12 today)
1. **Screen transitions are jumpy again.** Navigation fixes (build 51/52) removed zoom/grow transitions and added a tap lock; one of this morning's merges (fix-popups, private-deals, fix-numbers, tester-feedback, products-real, all in build 55) or fix-layout (build 54) likely brought motion back. Compare builds 52→55 with a filmed tour, find the change, fix, prove with video frames.
2. **Suppliers screen is ugly and wrong.** Owner: one-time purchases ("Order once") are not needed; "Pick the cheapest" must go; power comes from the main market, so no separate power supplier; the old supplier list (before the economy-circle merge 02:15, merge commit of engine/economy-circle 822568227) looked better and was better organised: bring that layout back. Ask him with choices before redesigning.
3. **Buttons are "just tinted", not glass.** Owner chose (09:20) "lighter glass with bold white text and a soft shadow, keep 4.5:1 contrast". Branch engine/fix-perf (8c533c1dd, not merged) made them flat colour (underlay 0, tint 0.6). Needs real glass (iOS 26 glassEffect / material visible through) with a light tint and bold white text with a halo. Show him pictures and ask before merging.

## State
- Integration branch: `engine/player-company` (worktree /home/claude/wt-plan). Builds on TestFlight: 51, 52, 53, 54, **55** (newest, run 49246881335, commit 0b192fef0).
- Build 55 contains: navigation fixes, economy circle + suppliers, bankruptcy restart screen, layout fixes, pop-ups/Wardrobe/boxes (Elite never Common, pass tier 20 = Premium box, save slots removed), private deals (+7% counter, facts on every decision card), numbers fixes, products (main product only at start, extras by team, stop selling with reason, real top sellers), feedback + Reward game tester (hidden until the server update).
- Unmerged branches (stopped mid-work, nothing running):
  - `engine/fix-perf` 8c533c1dd: tinted buttons (see regression 3), baked wallpaper, an attempted fix for the 2.3 s delay after answering in the tutorial day (did not help). Temporary tracing may be uncommitted in /home/claude/wt-perf*.
  - `engine/art-pack` 0d8fa7935: 84 themed-box item pictures, 6 Mythic living wallpapers + loop player, 21 icons, 12 Mia tutorial stills + 3 clips (files only), migration 0156 (Mythic roll, off by default). Was mid-merge of player-company and adding a Mythic rarity; check the branch compiles.
  - `engine/finish-popups` ef1c760f5: merge of polish-owner + fix-layout follow-ups; compile green (49247785835); pop-up steps/pay talk/large-text/films unfinished.
  - `engine/fix-merged-tests`: not pushed. Post-merge engine failures to fix: SalesRulesTests (3), ProductsRealTests lost-cook case, EconomyCircle construction goods, BalanceGuard limits (owner: keep "main product only", retune limits).
  - `engine/playtest-film` 62a2e3065: 9 film tours + `native/tools/film_analyze.py`, never run.
  - `engine/secure-accounts` 621234f26: all security work; DO NOT merge until the server deploy.
- Known failing engine tests on main before the merges: LadderTests M7, MarketOnlyRestock, MoneyLiteralLint, PlaytestTests, PriceCeiling (webdev; foodtruck growth is company valuation, owner kept it), SaveVersion, Stage6HomeBank, PassExclusivity springlux, SeasonTwo rewards, ProfessionalServices.

## Waiting on the owner
- Supabase database password: he resets it (Supabase > Project settings > Database > Reset password) and saves it as GitHub secret `SUPABASE_DB_PASSWORD`. Never type passwords yourself. Then: status check, deploy (`supabase-migrate.yml` apply=yes), world reset dry run, his go, reset commit, merge secure-accounts, TestFlight. Public Reddit beta only after this.
- Later with the beta: Discord webhook into Supabase Vault secret `ledger_feedback_webhook`.

## Server and secret rules
- Never run anything against production except the approved deploy and world reset, with him awake. Forward-only migrations with SQL tests; never edit deployed ones. Keep his email and personal details out of code and posts. Never commit secrets. No App Store submission without his go.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` and `Claude-Session: https://claude.ai/code/session_01NCfzHXeFcuAbHcMq9v3mg3` (use the new session's link).
- Before any push touching native/App: `python3 native/tools/ci/design-guard.py`, `native/tools/parse-check.sh --all`, `python3 native/tools/ops/file_map.py` then `--check`.

## Art
OpenArt project "Ledger assets"; about 8,850 credits left. Brief him in stages with choices and a sample before spending; no remakes; assets no bigger than on screen; small items as sprite sheets.
