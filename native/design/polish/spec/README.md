# Ledger polish: how to run the project

This is the hand-over for the model that builds the polish. Read this file first, then `PLAN.md` (the 49 decisions are final), then `DESIGN.md` (the one design system, sections 1 to 16), then only the stage file of the package you were given. Everything in these documents was checked against the code on 30 Nov 2026; a name marked NEW does not exist yet.

## 1. The documents

| File | What it holds |
|---|---|
| `../PLAN.md` | The plan of record: findings, fixed work per stage, the 49 decisions (the later look rulings are inside decision 1.1; the change log lists them). Never edit a decision. |
| `../DESIGN.md` | Midnight Brass on liquid glass: tokens, type, surfaces (5), components (6), motion (7), haptics (8), sound (9), events (10), paintings (11), icons (12), accessibility (13), performance (14), code layout (15), resolutions and the register of extra names (16). It is one document with no override sections. |
| `stage-*.md` (15 files) | The build instructions, one file per stage (stage 7, 8 have three files each). Each ends with a surface-coverage table, risks and "Deliberately not done". |
| `checks/coverage_check.py`, `checks/ownership_check.py`, `checks/vocabulary_check.py` | The lead runs these three scripts after any edit of the documents (`python3 native/design/polish/spec/checks/<name>.py`). They must print `0 problems`. Coverage: all 496 map entries (434 screens, 62 events) have a row with a package id. |
| `../map/`, `../board/`, `../mockups/` | The code map, the owner's mock-ups (look: `board/world-brass.html`; surface treatment: `mockups/home-glass.png`). |

## 2. Rules for every agent

1. One agent per package (or per part of a split package). The agent reads this file, `DESIGN.md` and the one stage file section of its package, and nothing else is needed. It may not ask questions: where a document is silent it stops and reports to the lead.
2. Branch: `polish/s<stage>-<package id>` cut from `claude/sleepy-albattani-bibb6n`, local commits only. The lead merges and is the only one who pushes the integration branch. Never push `native-swiftui`, `testflight-build`, `ipa-build` or `main`; open no pull request; do not edit `RELEASE_NOTES.md` (decision 0.2; the one drop happens in 10-H).
3. File ownership and deletion. Each file is created by exactly one package (`checks/ownership_check.py` proves it), and each replaced file or type is deleted by exactly one package, the one `DESIGN.md` 15.3 names. A later package may add a defaulted parameter, a case or a modifier to a component an earlier stage created, only where its Build steps say so and DESIGN.md 16 names it as the extension owner; it never re-creates the file or changes an existing signature. Where a package of a later stage lists a file under Create that an earlier stage created, it is a Change: its step 0 says so. Two packages never edit the same file at the same time: the wave tables below decide the order, and the stage file's "Order and parallel work" lists the files that collide.
4. Shared append-only files (`GalleryCatalog.swift`, `TestHookRunner.swift`, `FilmTests.swift`, `film-list.txt`): each package adds its own lines at the end of its section and changes no other line.
5. Shared pieces are built once, by the stage that owns them: the toast and event center (4-C), the chat kit and talk model (4-P), the bank card (1-S), the sheet and confirm (2-F), the moment card (5-E), the alarm (5-F), the image loader (3-E1, with `MBArt` from 1-E), the haptic and sound players (1-F, 1-G), the router (5-R), the order ticket (7c-K), the receipt (8b-A), the gold pill (9-A), the glass wrapper `mbGlass` (1-E), the button styles (1-H, 1-S). Every other package only uses them: a conversation is always `MBChatScreen`, a worth is always `MBBankCard`, a button is always one of the five outline styles.
6. Before every commit: `native/tools/parse-check.sh` (Swift 6.0.3 on Linux, syntax only). The compiler of record is the macOS CI job; engine tests run on Linux (`cd native/Engine && swift test --filter <Suite>`).
7. Code comments say what and why in one or two lines and never name a stage, package, plan or decision. No request, brief or process word in code.
8. The look is `DESIGN.md` 1.3 (Liquid: glass only on the floating layer, content flat; `mbGlass` never on a card): translucent glass through `mbGlass` only, gold is the flat colour `MB.brass` used as outline, line, text and tint (no solid gold fill on any button, chip, seal, bar or card; the one gold gradient is `MBBankCard`), glow on one thing per screen. The scale is the zoomed-out one of `DESIGN.md` 3.2 and 4: nothing is sized by hand. Never write `glassEffect`, `Material`, a gold gradient, an inner glow or a bevel by hand; never a flying coin, receipt or ink; never a stock iOS control.
9. No overrides and no patches. A package that introduces a replacement migrates every call site and deletes the old type in the same package. A temporary forwarding shim may live at most until the end of the stage that introduced it, and that stage must contain the package that deletes it (stage 1: 1-T; stage 2: 2-L; stage 4: 4-O; stage 5: 5-X; stage 6: 6-O; stage 7: 7a-Z, 7b-J, 7c-K; stage 8: 8a-P, 8b-H, 8c-N; stage 9: 9-J). The CI design guard (package 10-F1) fails on any file or type of the `DESIGN.md` 15.3 deletion list that still exists. A package whose Proof does not show its own deletions (`grep` prints nothing) is not closed. A rule that changes is rewritten where it lives; no document carries a section that ranks above another.

## 3. Order of stages and packages

Stages run in this numbered sequence. A package starts when every package in its "Depends on" cell is merged on the integration branch. Packages of one wave run in parallel, each on its own files.

1. Stage 0 Groundwork (`stage-0-groundwork.md`): W1 0-A; W2 0-B, 0-C1, 0-F; W3 0-C2; W4 0-D, 0-E; W5 0-G.
2. Stage 1 Identity (`stage-1-identity.md`): W1 1-A, 1-P; W2 1-B, 1-C, 1-D, 1-F; W3 1-E, 1-G, 1-I, 1-L; W4 1-H; W5 1-J, 1-K, 1-N; W6 1-M, 1-O; W7 1-Q, 1-R, 1-S; W8 1-T.
3. Stage 2 Motion and feel (`stage-2-motion.md`): W1 2-A, 2-B; W2 2-C alone; W3 2-D alone; W4 2-E, 2-F; W5 2-G1 to 2-G4; W6 2-H; W7 2-I; W8 2-J; W9 2-K; W10 2-L.
4. Stage 3 Fluidity (`stage-3-fluidity.md`): W1 3-A, 3-B, 3-L1; W2 3-C, 3-E1, 3-H, 3-K; W3 3-D; W4 3-E2, 3-F, 3-G, 3-I; W5 3-E3; W6 3-J; W7 3-L2.
5. Stage 4 The day loop (`stage-4-day-loop.md`): W1 4-A, 4-B, 4-C, 4-D; W2 4-E, 4-K, 4-P; W3 4-F, 4-G, 4-J, 4-L; W4 4-H, 4-N; W5 4-I, 4-M; W6 4-O.
6. Stage 5 Events (`stage-5-events.md`): W1 5-A1; W2 5-A2 (both engine only, Linux tests; may run while stage 4 runs); W3 5-B; W4 5-C to 5-G, 5-1 to 5-15; W5 5-R; W6 5-W; W7 5-K, 5-X; W8 5-Q.
7. Stage 6 First impression (`stage-6-first-impression.md`): W1 6-A, 6-G, 6-J, 6-L, 6-M; W2 6-B, 6-C, 6-I, 6-K; W3 6-D, 6-N; W4 6-E, 6-F, 6-H; W5 6-O.
8. Stage 7a Company page (`stage-7a-company-page.md`): W1 7a-A, 7a-B; W2 7a-C; W3 7a-D, 7a-E, 7a-F1, 7a-F2, 7a-G1, 7a-G2, 7a-H, 7a-I1 to 7a-I4, 7a-J1, 7a-J2, 7a-K; W4 7a-Z.
9. Stage 7b People (`stage-7b-people.md`): W1 7b-A; W2 7b-B, 7b-C, 7b-E, 7b-G, 7b-I; W3 7b-D, 7b-F, 7b-H; W4 7b-J.
10. Stage 7c Group and empire (`stage-7c-group-empire.md`): W1 7c-A; W2 7c-B, 7c-C, 7c-G, 7c-I, 7c-J; W3 7c-D, 7c-E, 7c-F, 7c-H, 7c-K.
11. Stage 8a Phone and bank (`stage-8a-phone-bank.md`): W1 8a-A; W2 8a-C, 8a-E to 8a-M; W3 8a-B; W4 8a-D; W5 8a-P.
12. Stage 8b Brand apps (`stage-8b-brand-apps.md`): W1 8b-A; W2 8b-B to 8b-G; W3 8b-H.
13. Stage 8c Market and World (`stage-8c-market-world.md`): W1 8c-A; W2 8c-B, 8c-G, 8c-K, 8c-L, 8c-M; W3 8c-C, 8c-H, 8c-I, 8c-J; W4 8c-D, 8c-E, 8c-F; W5 8c-N.
14. Stage 9 Rewards and store (`stage-9-rewards-store.md`): W1 9-A; W2 9-B (part 1 alone, then part 2); W3 9-C, 9-D, 9-E1, 9-E2, 9-F, 9-G, 9-H, 9-I; W4 9-J.
15. Stage 10 Finish (`stage-10-finish.md`): P1 10-A, 10-E2, 10-F1; P2 10-B, 10-C1 to 10-C5; P3 10-D1 to 10-D5; P4 10-E1; P5 10-F2; P6 10-G1, 10-G2; P7 10-H.
16. Stage 11 Online feel and server (`stage-11-online.md`, added after stage 10): W1 11-A.1, 11-C.1; W2 11-A.2, 11-B.1, 11-C.2; W3 11-B.2, 11-D.1, 11-L; W4 11-D.2, 11-E.1, 11-M.1; W5 11-E.2, 11-F.1; W6 11-F.2, 11-J.1; W7 11-G.1, 11-G.2, 11-H, 11-I, 11-K; W8 11-J.2; W9 11-M.2.

What may run in parallel across stages (and nothing else): 5-A1 and 5-A2 (engine only) during stage 4; 7b and 7c together after 7a-C; 8b and 8c together after 8a-A. All other stages run one after the other, as `PLAN.md` says. Dependencies between stages are acyclic: a stage uses only what stages with a lower number built (the ones that mention a later stage say what is built there "until" it arrives, and the earlier stage never waits for it).

Packages that are bulk mechanical edits, fifteen in all (a script does the work, not judgement): 0-C2 (48 files), 2-C (925 haptic calls in 221 files), 2-E, 2-G1 to 2-G4 (about 200 sheet and confirm sites), 3-B (375 observation sites in 222 files, one atomic commit), 3-E2, 10-D1 to 10-D5, 10-E1. Each is written with a codemod or `sed` script that is committed under `native/tools/codemods/` and run twice (a second run must change nothing); the package's grep proof must print nothing.

Split packages: 16 packages were too long for one agent (more than 17,000 characters of steps). Each is two parts, `<id>.1` then `<id>.2` (three parts for none); the stage file has a "Split" line naming the Build steps and files of each part. The second part starts after the first is committed on the same branch. `5-A2.2` is still long (one 45-row table in step 7): when the agent stalls, the lead splits it by table section.

## 4. Proof required to close a package

A package is closed only when all of these exist; code written is not enough (`PLAN.md` stage rules):

1. `native/tools/parse-check.sh` prints OK for the changed files.
2. The package's own "Proof" line is met: unit tests green (engine tests on Linux; app tests in the `LedgerTests` CI job), the `grep` or script it names prints what it says, the gallery entries it lists exist.
3. The wave's `which=build` (or `which=launch` at the end of a stage) run is green. Read only whether the job failed, then its `error:` lines: `gh api repos/vaperboy/ledger/actions/jobs/<id>/logs | grep "error:"`. A failed build shows only those lines.
4. For any package with beats (motion, haptic, sound): the filmstrip or screenshot named in its Proof line was fetched and read, and the frames show what the beats table says. Reduce Motion clips show cross-fades only.
5. The owner's checks (feel, haptics, sound, paintings) are listed in the stage's TestFlight checklist; the owner asks for the build, the lead never starts one unasked.
6. Every surface the package covers appears in the stage's coverage table with its id, and the three checks in section 1 print `0 problems`.

## 5. How to compile and fetch filmstrips (there is no Mac)

- Compile a branch: `gh workflow run native-ios.yml --ref <branch> -f which=build` (about 7 minutes). Build and launch check: `-f which=launch` (about 10). Unit tests and filmstrips: `-f which=proof [-f only="<FilmTests methods>"]`. Screenshots: `-f which=screens`. Popups: `-f which=popup`. Tours: `gh workflow run native-tours.yml --ref <branch> -f only=<method>`. Perf: `-f which=perf` (3-L2).
- Find the run: `gh api repos/vaperboy/ledger/actions/runs --jq '.workflow_runs[0].id'` after the dispatch, then poll `gh api repos/vaperboy/ledger/actions/runs/<id> --jq .status` until it reads `completed`.
- Fetch screenshots by run id from the artifact, never from the shared `screens` branch: `gh api repos/vaperboy/ledger/actions/runs/<run>/artifacts`.
- Cut frame strips: `native/tools/filmstrip.sh <run-id> native/design/polish/proof/stage-<n>` writes `<clip>-01.jpg` onward; open them with the Read tool and compare with the package's beats table. Clips are `FilmTests` methods listed in `native/App/LedgerUITests/film-list.txt` (method, window seconds, slow factor).
- Test hooks (stage 0): `-showcase`, `-ui-open <route>`, `-ui-event <name>`, `-ui-slow <1..20>`, `-ui-reduce-motion YES|NO`, `-ui-calm`, `-ui-flat-glass` (forces the below-iOS-26 glass branch; the CI simulator runs iOS 27).
- TestFlight: `gh workflow run native-testflight.yml -R vaperboy/ledger --ref claude/sleepy-albattani-bibb6n -f ref=claude/sleepy-albattani-bibb6n`, only when the owner asks.

## 6. Mac-minute budget (replaces the per-stage rows of stage 0's table)

Mac minutes are billed tenfold. Builds are one per wave, not one per package: where a stage file says "one CI run per package", read "one run per wave". Wall minutes: build 7, launch 10, proof batch 30, screenshots 50, popup 40, one tour 25, all tours 360, TestFlight upload 22. Owner-requested TestFlight builds come on top.

| Stage | Build runs | Launch | Proof | Screens | Other | Wall cap (min) |
|---|---|---|---|---|---|---|
| 0 | 3 | 2 | 3 | 2 | +1 popup, 1 one-tour | 300 |
| 1 | 3 | 1 | 2 | 1 | - | 150 |
| 2 | 10 | 1 | 1 | 1 | - | 170 |
| 3 | 7 | 1 | 1 | 1 | proof run is `which=perf` | 150 |
| 4 | 6 | 1 | 2 | 1 | - | 170 |
| 5 | 6 | 1 | 1 | 1 | - | 140 |
| 6 | 5 | 1 | 2 | 1 | - | 160 |
| 7a | 3 | 1 | 1 | 1 | - | 100 |
| 7b | 3 | 0 | 1 | 0 | - | 60 |
| 7c | 4 | 0 | 1 | 0 | - | 70 |
| 8a | 4 | 1 | 1 | 1 | - | 130 |
| 8b | 3 | 0 | 1 | 0 | - | 60 |
| 8c | 5 | 0 | 1 | 0 | - | 70 |
| 9 | 5 | 1 | 1 | 1 | - | 130 |
| 10 | 2 | 1 | 3 | 2 | +1 popup, all tours once | 800 |
| Total | | | | | | 2660 wall = 26,600 billed |

When a stage reaches its cap the lead stops starting runs and asks the owner. Fix compile errors with `parse-check.sh` and one `which=build`, never by adding a screens run.

## 7. Where each decision is carried out

| Decision | Packages |
|---|---|
| 0.1 | 0-A (deploymentTarget 18.0, 120 Hz key), 0-B (`minOSVersion` 18.0) |
| 0.2 | 0-G (rules into CLAUDE.md), 0-B (the AltStore workflows stay gated), 10-H (the only merge and release) |
| 0.3 | 0-D (gallery), 0-E (filmstrips), 0-F (shots), every package Proof line |
| 1.1 (world, surface, buttons, scale) | 1-A (tokens), 1-B (type), 1-E (`mbGlass`, flat cards), 1-H and 1-S (the five outline buttons), 1-I (charts), 1-J (tabs, controls), 1-S (old kits deleted); DESIGN.md 1 to 6 |
| 1.1 (bank card) | 1-S (`MBBankCard`), 4-H (Home), 7c-K (Group), 8a-B (Bank) |
| 1.1 (welcome back, cosmetics) | 6-Q (`MBWelcomeBack`), 9-E3 (card skins, backgrounds, customise screen) |
| 1.1 (one chat system) | 4-P (kit), 4-F (decisions), 7b (people talks), 7c (board, tender, supplier, franchise, joint venture, sale), 8a (banker, accountant), 8b (Marketplace), 8c (friends, player deals) |
| 1.1 (colours, rarity, the Store) | 1-A, 1-E, 1-M, 1-N |
| 1.2 | 1-B (font, type, money), 1-H |
| 1.3 | 1-R (the 30 paintings; owner yes on cost first) |
| 1.4 | 1-F (haptics), 1-G (sound kit), 1-Q (the 34 sound files) |
| 2.1 | 2-A |
| 2.2 | 2-I (tabs), 2-J (grow) |
| 2.3 | 2-D |
| 2.4 | 2-E (rolling digits, delta label, no chip); every later package follows it |
| 2.5 | 2-K |
| 3.1 | 3-B, 3-C |
| 3.2 | 3-A, 3-D |
| 3.3 | 3-E1, 3-E2, 3-E3, 3-F, 3-G |
| 3.4 | 3-L1, 3-L2 |
| 4.1 | 4-E, 4-I |
| 4.2 | 4-G |
| 4.3 | 4-J |
| 4.4 | 4-B, 4-H |
| 4.5 | 4-F, 4-N |
| 5.1 | 5-B, 5-C, 5-D, 5-R, 5-W (4-C builds the toast host first) |
| 5.2 | 5-1, 5-2, 5-C |
| 5.3 | 5-3, 5-4, 5-D |
| 5.4 | 5-E, 5-5, 5-6, 5-13 |
| 5.5 | 5-F, 5-7, 5-14, 5-K |
| 6.1 | 6-B, 6-C, 6-M |
| 6.2 | 6-E |
| 6.3 | 6-D, 6-F, 6-G |
| 6.4 | 6-H |
| 6.5 | 6-I, 6-J, 6-K, 6-L |
| 7.1 | 7a-A, 7a-B, 7a-C |
| 7.2 | 7b-A to 7b-F |
| 7.3 | 7a-F1, 7a-H, 7a-I1 to 7a-I4, 7a-J1, 7a-J2 |
| 7.4 | 7c-B, 7c-C, 7c-D |
| 7.5 | 7c-G, 7c-H, 7c-I |
| 8.1 | 8a-A |
| 8.2 | 8a-B to 8a-E |
| 8.3 | 8b-A to 8b-G |
| 8.4 | 8c-B, 8c-C, 8c-D (with 7c-K for the shared ticket) |
| 8.5 | 8a-I, 8a-K, 8c-G, 8c-H, 8c-K |
| 9.1 | 9-C, 9-D |
| 9.2 | 9-B |
| 9.3 | 9-E1, 9-E2, 9-F |
| 9.4 | 9-G, 9-H, 9-I |
| 10.1 | 10-A, 10-B, 10-C1 to 10-C5 |
| 10.2 | 10-G1, 10-G2 |
| 10.3 | 10-D1 to 10-D5, 10-E1, 10-E2, 10-F1, 10-F2 |
| 10.4 | 10-H |

## 8. Index of every package

Size: S is under 5,500 characters of Build steps, M up to 12,500, L above (or declared L for a bulk mechanical package). Stage file is in this folder.

| Id | Title | Size | Stage file | Depends on |
|---|---|---|---|---|
| 0-A | Toolchain, deployment target and 120 Hz | S | stage-0-groundwork.md | none |
| 0-B | CI workflows | M | stage-0-groundwork.md | 0-A |
| 0-C1 | Fast showcase launch, calm launch and a fuller showcase | M | stage-0-groundwork.md | 0-A |
| 0-F | Screenshot runs: wait, popups, new coverage, tour fix | M | stage-0-groundwork.md | 0-A |
| 0-C2 | Test hooks: open, fire, slow, force Reduce Motion | L | stage-0-groundwork.md | 0-C1 |
| 0-D | Hidden gallery | M | stage-0-groundwork.md | 0-C2 |
| 0-E | Filmstrip pipeline | M | stage-0-groundwork.md | 0-C2 |
| 0-G | Documentation | S | stage-0-groundwork.md | all of stage 0 |
| 1-A | Tokens | M | stage-1-identity.md | stage 0 |
| 1-P | Art repairs | L | stage-1-identity.md | stage 0 |
| 1-B | Font and type | M | stage-1-identity.md | 1-A |
| 1-C | Motion curves | S | stage-1-identity.md | 1-A |
| 1-D | Icons | M | stage-1-identity.md | 1-A |
| 1-F | Haptic kit | M | stage-1-identity.md | 1-A |
| 1-E | Surfaces, ground and the art seam | L | stage-1-identity.md | 1-D |
| 1-G | Sound kit | M | stage-1-identity.md | 1-F |
| 1-I | Charts and gauges | M | stage-1-identity.md | 1-B, 1-C |
| 1-L | Old names forward: tokens, type and glass | M | stage-1-identity.md | 1-B |
| 1-H | Buttons, chips and money | L | stage-1-identity.md | 1-E, 1-G |
| 1-J | Screen, tabs and controls | L | stage-1-identity.md | 1-H, 1-I |
| 1-K | People, rows and pictures | M | stage-1-identity.md | 1-H, 1-I |
| 1-N | One rarity, one gold, and the Store in the same world | M | stage-1-identity.md | 1-H, 1-I |
| 1-M | Old names forward: chrome, cards, buttons, ground | L | stage-1-identity.md | 1-J, 1-K |
| 1-O | Gallery pages and proof shots | M | stage-1-identity.md | 1-J, 1-K |
| 1-Q | The sound files | L | stage-1-identity.md | 1-G, 1-O |
| 1-R | The paintings | L | stage-1-identity.md | 1-O, owner yes on cost |
| 1-S | Retune what stage 1 built: scale, outline buttons, bank card | L | stage-1-identity.md | 1-M, 1-O |
| 1-T | Migrate every call site of the stage 1 shims and delete the old kits (DESIGN.md 15.3) | L | stage-1-identity.md | 1-S |
| 2-A | The motion kit: named curves, one Reduce Motion and Low Power source | M | stage-2-motion.md | stage 1 |
| 2-B | The haptic engine | M | stage-2-motion.md | stage 1 |
| 2-C | Haptic call sites: 925 calls mapped onto the feels | L | stage-2-motion.md | 2-A, 2-B |
| 2-D | Press tiers and hold to confirm | M | stage-2-motion.md | 2-C |
| 2-E | Rolling figures, the delta label, and no more money chip | L | stage-2-motion.md | 2-D |
| 2-F | The popup host, the new sheet and the new confirm | L | stage-2-motion.md | 2-D |
| 2-G1 | Move sheet and confirm call sites: Design, Home, Inbox, Market, Online, Root, Reports, Stats files | M | stage-2-motion.md | 2-E |
| 2-G2 | Move sheet and confirm call sites: Features/Phone | M | stage-2-motion.md | 2-E |
| 2-G3 | Move sheet and confirm call sites: Features/Companies (first set) | L | stage-2-motion.md | 2-E |
| 2-G4 | Move sheet and confirm call sites: Features/Companies (second set) | L | stage-2-motion.md | 2-E |
| 2-H | Remove the old sheet and confirm API | S | stage-2-motion.md | 2-G1, 2-G2, 2-G3, 2-G4 |
| 2-I | Tabs that stay alive, a gliding pill and a cross-zoom | M | stage-2-motion.md | 2-H |
| 2-J | Grow from what you touched | L | stage-2-motion.md | 2-I |
| 2-K | Ambient life | M | stage-2-motion.md | 2-J |
| 2-L | Dead helpers out, gallery entries and film clips in | M | stage-2-motion.md | 2-K |
| 3-A | Engine: safe to run a day off the main thread, content parsed once | M | stage-3-fluidity.md | stage 2 |
| 3-B | Observation: one store, watched per field | L | stage-3-fluidity.md | stage 2 |
| 3-L1 | Signpost API | S | stage-3-fluidity.md | stage 2 |
| 3-C | Quiet store: write only when something changed | M | stage-3-fluidity.md | 3-B |
| 3-E1 | The image loader | L | stage-3-fluidity.md | 3-B |
| 3-H | Lazy pages and long lists | S | stage-3-fluidity.md | 3-B |
| 3-K | Popups register on the frame they are asked for | M | stage-3-fluidity.md | 3-B |
| 3-D | The day in the background | L | stage-3-fluidity.md | 3-A, 3-C |
| 3-E2 | Every other picture through the loader | M | stage-3-fluidity.md | 3-E1 |
| 3-F | Flattened avatars | M | stage-3-fluidity.md | 3-E1 |
| 3-G | Smaller, cleaner art files | M | stage-3-fluidity.md | 3-E1, 1-P |
| 3-I | No live blur, no window colour flip | S | stage-3-fluidity.md | 3-E1 |
| 3-E3 | Remove the main-thread decoders | S | stage-3-fluidity.md | 3-E2, 3-F, 3-I |
| 3-J | Launch hand-off and save on leaving | M | stage-3-fluidity.md | 3-D, 3-I |
| 3-L2 | Screen-open timers, the CI metric test and the on-device meter | M | stage-3-fluidity.md | 3-J |
| 4-A | Charts: glow chart, sparkline, ring gauge, day slots | M | stage-4-day-loop.md | stage 3 |
| 4-B | Grid, people, crests and the three shared states | M | stage-4-day-loop.md | stage 3 |
| 4-C | Events and toasts: nothing is dropped any more | M | stage-4-day-loop.md | stage 3 |
| 4-D | Engine: an answer says whether it went well and what it cost | S | stage-4-day-loop.md | stage 3 |
| 4-E | The day turn: state, timing and the gate | L | stage-4-day-loop.md | 4-C |
| 4-K | Reports: the overview | L | stage-4-day-loop.md | 4-A, 4-B |
| 4-P | The chat system kit | L | stage-4-day-loop.md | 4-B, 4-C |
| 4-F | Decision cards | M | stage-4-day-loop.md | 4-A, 4-B, 4-D |
| 4-G | The morning card | M | stage-4-day-loop.md | 4-E |
| 4-J | The recap: week, month, year | L | stage-4-day-loop.md | 4-E |
| 4-L | Reports: detail pages and tax | M | stage-4-day-loop.md | 4-K |
| 4-H.1 | Home: the card grid (build step 1) | M | stage-4-day-loop.md | 4-A, 4-B, 4-C, 4-E, 4-F, 4-G |
| 4-H.2 | Home: the card grid (build steps 2 to 9) | M | stage-4-day-loop.md | 4-H.1 |
| 4-N | The Inbox: history in cards, answers in place | L | stage-4-day-loop.md | 4-C, 4-F |
| 4-I | The Next day bar and the day playing on Home | L | stage-4-day-loop.md | 4-H |
| 4-M | Stats, Insights and the quarterly review | L | stage-4-day-loop.md | 4-H, 4-K |
| 4-O | Remove what the day loop replaced | S | stage-4-day-loop.md | every other stage 4 package |
| 5-A1 | Engine: a journal of what happened | M | stage-5-events.md | none (engine only; may run during stage 4) |
| 5-A2.1 | Engine: one classifier from message to event row (build steps 1 to 6) | M | stage-5-events.md | 5-A1 (engine only; may run during stage 4) |
| 5-A2.2 | Engine: one classifier from message to event row (build steps 7 to 8) | L | stage-5-events.md | 5-A2.1 |
| 5-B.1 | The event core: catalogue, kit and the full queue (build steps 1 to 3) | M | stage-5-events.md | 5-A2, all of stage 4 |
| 5-B.2 | The event core: catalogue, kit and the full queue (build steps 4 to 6) | M | stage-5-events.md | 5-B.1 |
| 5-C | The toast: the amount large, faces and crests, and the second cash beat | S | stage-5-events.md | 5-B |
| 5-D | The event card: leads, bands, seals, pills and the team strip | M | stage-5-events.md | 5-B |
| 5-E | The moment | L | stage-5-events.md | 5-B |
| 5-F | The alarm | M | stage-5-events.md | 5-B |
| 5-G | Home grid reactions | S | stage-5-events.md | 5-B |
| 5-1 | Money in | M | stage-5-events.md | 5-B |
| 5-2 | Money out, and cash running low | M | stage-5-events.md | 5-B |
| 5-3 | A person joins | M | stage-5-events.md | 5-B |
| 5-4 | A person leaves | M | stage-5-events.md | 5-B |
| 5-5 | Deal signed | L | stage-5-events.md | 5-B |
| 5-6 | Deal lost | S | stage-5-events.md | 5-B |
| 5-7 | Something breaks | M | stage-5-events.md | 5-B |
| 5-8 | Law and authorities | M | stage-5-events.md | 5-B |
| 5-9 | A rival moves | S | stage-5-events.md | 5-B |
| 5-10 | Weather | S | stage-5-events.md | 5-B |
| 5-11 | Economy | S | stage-5-events.md | 5-B |
| 5-12 | Board and vote | S | stage-5-events.md | 5-B |
| 5-13 | Rank and reward | L | stage-5-events.md | 5-B |
| 5-14 | Debt and the end | M | stage-5-events.md | 5-B |
| 5-15 | Decisions, outcomes and plain notices | L | stage-5-events.md | 5-B |
| 5-R | The router | M | stage-5-events.md | 5-1 to 5-15 |
| 5-W | Wiring: the store posts everything through the router | L | stage-5-events.md | 5-R, 5-C to 5-G |
| 5-K | Game over | M | stage-5-events.md | 5-W |
| 5-X | Remove what the four levels replaced | M | stage-5-events.md | 5-W |
| 5-Q | Gallery rows, test hooks and the proof clips | M | stage-5-events.md | 5-K, 5-X |
| 6-A | Async game switches and fuller save summaries | M | stage-6-first-impression.md | stage 5 |
| 6-G | Company set-up after founding, and the first product | M | stage-6-first-impression.md | stage 5 |
| 6-J | Account cards | M | stage-6-first-impression.md | stage 5 |
| 6-L | The paywall as a gold membership card | M | stage-6-first-impression.md | stage 5 |
| 6-M | The game's icon | S | stage-6-first-impression.md | stage 5 |
| 6-B | Launch: the gold line and the arrival | M | stage-6-first-impression.md | 6-A |
| 6-C | Title screen and terms | M | stage-6-first-impression.md | 6-A |
| 6-I | Settings as cards that demonstrate themselves | L | stage-6-first-impression.md | 6-A |
| 6-K | Saved careers | M | stage-6-first-impression.md | 6-A |
| 6-D.1 | Founding kit and the founding moment (build steps 1 to 4) | M | stage-6-first-impression.md | 6-B |
| 6-D.2 | Founding kit and the founding moment (build steps 5 to 10) | S | stage-6-first-impression.md | 6-D.1 |
| 6-N | Online startup actions: the success cue after the server answers | S | stage-6-first-impression.md | 6-B |
| 6-E | The founder card and the new career | L | stage-6-first-impression.md | 6-C, 6-D |
| 6-F | One founding flow for every later company | L | stage-6-first-impression.md | 6-C, 6-D |
| 6-H | The tutorial: light the way, and the first-week card | L | stage-6-first-impression.md | 6-C, 6-D |
| 6-O | Gallery entries, test hooks, films and tests | M | stage-6-first-impression.md | all of stage 6 |
| 7a-A | Engine: the trade gauge | M | stage-7a-company-page.md | stage 6 |
| 7a-B | Components: trade hero, object card, trade art | M | stage-7a-company-page.md | stage 6 |
| 7a-C | The company page shell | L | stage-7a-company-page.md | 7a-A, 7a-B |
| 7a-D | Overview tab | M | stage-7a-company-page.md | 7a-C |
| 7a-E | Manage tab | L | stage-7a-company-page.md | 7a-C |
| 7a-F1 | Sales tab and the price slider | L | stage-7a-company-page.md | 7a-C |
| 7a-F2 | Sales sheets: new product, marketing, supplier | M | stage-7a-company-page.md | 7a-C |
| 7a-G1 | Stats: finances and company settings | M | stage-7a-company-page.md | 7a-C |
| 7a-G2 | Stats: customers, the finance book and the leaf pages | M | stage-7a-company-page.md | 7a-C |
| 7a-H | Equipment | M | stage-7a-company-page.md | 7a-C |
| 7a-I1 | Properties | M | stage-7a-company-page.md | 7a-C |
| 7a-I2 | Plant, fields, fish farm and software | M | stage-7a-company-page.md | 7a-C |
| 7a-I3 | Football club | M | stage-7a-company-page.md | 7a-C |
| 7a-I4 | Protection: insurance, law firm and cyber | S | stage-7a-company-page.md | 7a-C |
| 7a-J1 | New-car dealer | M | stage-7a-company-page.md | 7a-C |
| 7a-J2 | Used-car yard | M | stage-7a-company-page.md | 7a-C |
| 7a-K | Customise and rename | M | stage-7a-company-page.md | 7a-C |
| 7a-Z | Integration sweep | S | stage-7a-company-page.md | all of 7a |
| 7b-A | People kit | M | stage-7b-people.md | 7a-C |
| 7b-B.1 | The team wall (build steps 1 to 2) | S | stage-7b-people.md | 7b-A |
| 7b-B.2 | The team wall (build steps 3 to 7) | M | stage-7b-people.md | 7b-B.1 |
| 7b-C.1 | One hire talk (build step 1) | S | stage-7b-people.md | 7b-A |
| 7b-C.2 | One hire talk (build steps 2 to 3) | M | stage-7b-people.md | 7b-C.1 |
| 7b-E.1 | Worker profile and the contract talk (build steps 1 to 7) | M | stage-7b-people.md | 7b-A |
| 7b-E.2 | Worker profile and the contract talk (build steps 8 to 9) | M | stage-7b-people.md | 7b-E.1 |
| 7b-G | Volume contracts and the one tender bid sheet | M | stage-7b-people.md | 7b-A |
| 7b-I | Licences | S | stage-7b-people.md | 7b-A |
| 7b-D | Hire screen and applicants | M | stage-7b-people.md | 7b-C |
| 7b-F | Management posts | L | stage-7b-people.md | 7b-C |
| 7b-H | Projects | M | stage-7b-people.md | 7b-G |
| 7b-J | Remove what the stage replaced | S | stage-7b-people.md | 7b-B to 7b-I |
| 7c-A | Groundwork: routes, test hooks, empire art and the shared ownership bar | M | stage-7c-group-empire.md | 7a-B |
| 7c-B.1 | The boardroom table: Boardroom tab, board meeting and quarterly reviews (build steps 1 to 3) | M | stage-7c-group-empire.md | 7c-A |
| 7c-B.2 | The boardroom table: Boardroom tab, board meeting and quarterly reviews (build steps 4 to 5) | M | stage-7c-group-empire.md | 7c-B.1 |
| 7c-C.1 | Selling: the bid ladder and the Sold moment (build steps 1 to 4) | M | stage-7c-group-empire.md | 7c-A |
| 7c-C.2 | Selling: the bid ladder and the Sold moment (build steps 5 to 11) | M | stage-7c-group-empire.md | 7c-C.1 |
| 7c-G.1 | The network map and the chain screens (build steps 1 to 2) | M | stage-7c-group-empire.md | 7c-A |
| 7c-G.2 | The network map and the chain screens (build steps 3 to 7) | M | stage-7c-group-empire.md | 7c-G.1 |
| 7c-I | Supply: suppliers, orders and shipments | M | stage-7c-group-empire.md | 7c-A |
| 7c-J | The Startups tab: your startups | L | stage-7c-group-empire.md | 7c-A |
| 7c-D | Owners and dividends | M | stage-7c-group-empire.md | 7c-B |
| 7c-F | Joint ventures, partner shares and player groups | L | stage-7c-group-empire.md | 7c-B |
| 7c-E | The Group tab and the entity pages | L | stage-7c-group-empire.md | 7c-G |
| 7c-H | Franchising: out and in | L | stage-7c-group-empire.md | 7c-G |
| 7c-K | Backing startups: the startup page, the order ticket and your shares | L | stage-7c-group-empire.md | 7c-J |
| 8a-A.1 | Phone home, the icon family and opening an app (build steps 1 to 2) | M | stage-8a-phone-bank.md | stage 7 |
| 8a-A.2 | Phone home, the icon family and opening an app (build steps 3 to 12) | M | stage-8a-phone-bank.md | 8a-A.1 |
| 8a-C | Bank: loans as cards, the loan sheet and paying back | L | stage-8a-phone-bank.md | 8a-A |
| 8a-E | Bank: statements as a clean ledger, the costs donut and the transaction page | M | stage-8a-phone-bank.md | 8a-A |
| 8a-F | Money people: fund manager, hosting a deal, lending a piece | M | stage-8a-phone-bank.md | 8a-A |
| 8a-G | Activity: where the money went | M | stage-8a-phone-bank.md | 8a-A |
| 8a-H | Desk: today's question, the weekly plan and the notebook | M | stage-8a-phone-bank.md | 8a-A |
| 8a-I | News: the front page, the paper's archive and player news | L | stage-8a-phone-bank.md | 8a-A |
| 8a-J | Weather: a living sky over the now card | M | stage-8a-phone-bank.md | 8a-A |
| 8a-K | Rankings: your row climbs past the players you overtook | M | stage-8a-phone-bank.md | 8a-A |
| 8a-L | Reviews: stars that fill one by one | M | stage-8a-phone-bank.md | 8a-A |
| 8a-M | Expand abroad: choosing a country | S | stage-8a-phone-bank.md | 8a-A |
| 8a-B | Bank: the private bank shell, balance hero and accounts | M | stage-8a-phone-bank.md | 8a-C, 8a-E |
| 8a-D | Bank: applying for a loan and the Approved moment | L | stage-8a-phone-bank.md | 8a-B |
| 8a-P | Proof: shots and filmstrips for this stage | M | stage-8a-phone-bank.md | all of 8a |
| 8b-A | The shared purchase ending and the brand kit | M | stage-8b-brand-apps.md | 8a-A |
| 8b-B | AirStay: a photo opens into its listing | L | stage-8b-brand-apps.md | 8b-A |
| 8b-C.1 | TechPro: a basket that fills, three steps to paid (build steps 1 to 6) | M | stage-8b-brand-apps.md | 8b-A |
| 8b-C.2 | TechPro: a basket that fills, three steps to paid (build steps 7 to 14) | M | stage-8b-brand-apps.md | 8b-C.1 |
| 8b-D | Atlas: shield segments that lock | M | stage-8b-brand-apps.md | 8b-A |
| 8b-E | Luxury: a slow showroom with sheen | L | stage-8b-brand-apps.md | 8b-A |
| 8b-F | Marketplace: haggling face to face | L | stage-8b-brand-apps.md | 8b-A |
| 8b-G | Auctions: a live bid ladder | L | stage-8b-brand-apps.md | 8b-A |
| 8b-H | Removal, tours and the film list | S | stage-8b-brand-apps.md | 8b-B to 8b-G, stage 8a |
| 8c-A | Design additions this stage needs | M | stage-8c-market-world.md | 8a-A |
| 8c-B | Market shell, five tabs and the ticker | M | stage-8c-market-world.md | 8c-A |
| 8c-G | World shell, rooms that grow, the Government overview and the civic kit | L | stage-8c-market-world.md | 8c-A |
| 8c-K | Friends, races, gifts, invites, the online kit and the link reward | L | stage-8c-market-world.md | 8c-A |
| 8c-L | Player profile, the report sheet and a friend's companies | M | stage-8c-market-world.md | 8c-A |
| 8c-M | Admin screens: tokens only | M | stage-8c-market-world.md | 8c-A |
| 8c-C.1 | The one order ticket and the share page (build steps 1 to 2) | M | stage-8c-market-world.md | 8c-B |
| 8c-C.2 | The one order ticket and the share page (build steps 3 to 6) | S | stage-8c-market-world.md | 8c-C.1 |
| 8c-H.1 | One election and one president's desk (build step 1) | S | stage-8c-market-world.md | 8c-G |
| 8c-H.2 | One election and one president's desk (build steps 2 to 6) | M | stage-8c-market-world.md | 8c-H.1 |
| 8c-I | Donate, Record and Off the books | M | stage-8c-market-world.md | 8c-G |
| 8c-J | Countries, the country page, People and government news | M | stage-8c-market-world.md | 8c-G |
| 8c-D | Exchange board, closing bell, prices and the players' exchange | L | stage-8c-market-world.md | 8c-C |
| 8c-E | Overview, your company in its market, the analyst and competing players | M | stage-8c-market-world.md | 8c-C |
| 8c-F | Invest, positions, fund offers and the meeting stake | M | stage-8c-market-world.md | 8c-C |
| 8c-N | Clean-up, gallery entries and the stage proof | M | stage-8c-market-world.md | all of 8c |
| 9-A | Foundations: the gold pill, the reward flight, hold phases | M | stage-9-rewards-store.md | stages 6, 7 and 8 |
| 9-B.1 | The box opening: stage, hold, burst, flip, repeat, fan (build steps 1 to 4) | M | stage-9-rewards-store.md | 9-A |
| 9-B.2 | The box opening: stage, hold, burst, flip, repeat, fan (build steps 5 to 11) | M | stage-9-rewards-store.md | 9-B.1 |
| 9-C.1 | The Store tab: louder, the same game (build steps 1 to 3) | S | stage-9-rewards-store.md | 9-B |
| 9-C.2 | The Store tab: louder, the same game (build steps 4 to 10) | M | stage-9-rewards-store.md | 9-C.1 |
| 9-D | Paying: confirms, receipts, packs, codes, plans, ads | M | stage-9-rewards-store.md | 9-B |
| 9-E1 | Profile: the founder card, alive | L | stage-9-rewards-store.md | 9-B |
| 9-E2 | Cabinet and trophies: a wall of lit niches | L | stage-9-rewards-store.md | 9-B |
| 9-F | The wardrobe: a tall avatar you dress by swiping | L | stage-9-rewards-store.md | 9-B |
| 9-G | The reward kit: thumbnails, preview and claim | M | stage-9-rewards-store.md | 9-B |
| 9-H | Goals and missions: rings that fill, stamps that fold | L | stage-9-rewards-store.md | 9-B |
| 9-I | The Season Pass: a gold track you travel | L | stage-9-rewards-store.md | 9-B |
| 9-J | Proof: routes, gallery entries, clips | M | stage-9-rewards-store.md | all of stage 9 |
| 10-A | The shared states kit: one empty state, the 40 drawings, first time | M | stage-10-finish.md | stage 9 |
| 10-E2 | Remove the art nothing shows | S | stage-10-finish.md | stage 9 |
| 10-F1 | The guard script (written first, wired into CI last) | M | stage-10-finish.md | stage 9 |
| 10-B | Locked features: frosted cards that say what opens them | S | stage-10-finish.md | 10-A |
| 10-C1 | Empty states: Home, Inbox, Reports, Season Pass, Cabinet | M | stage-10-finish.md | 10-A |
| 10-C2 | Empty states: the company page | M | stage-10-finish.md | 10-A |
| 10-C3 | Empty states: group, boardroom, chains, franchises, supply, startups, partners | M | stage-10-finish.md | 10-A |
| 10-C4 | Empty states: Bank, Activity, Desk, News, Reviews | M | stage-10-finish.md | 10-A |
| 10-C5 | Empty states: brand apps, Market, Friends | M | stage-10-finish.md | 10-A |
| 10-D1 | Sweep and dead code: `Features/Companies` | L | stage-10-finish.md | 10-B, 10-C1 to 10-C5 |
| 10-D2 | Sweep and dead code: `Features/Phone` | L | stage-10-finish.md | 10-B, 10-C1 to 10-C5 |
| 10-D3 | Sweep and dead code: `Features/Market`, `Features/World`, `Features/Online` | L | stage-10-finish.md | 10-B, 10-C1 to 10-C5 |
| 10-D4 | Sweep and dead code: Store, Profile, Cosmetics, Season, Goals, Reports, Home, Inbox, Root, Start, Stats, Paywall, Gallery | L | stage-10-finish.md | 10-B, 10-C1 to 10-C5 |
| 10-D5 | Sweep and dead code: `Core` and `LedgerApp.swift` | M | stage-10-finish.md | 10-B, 10-C1 to 10-C5 |
| 10-E1 | Retire the old design kit | L | stage-10-finish.md | 10-D1 to 10-D5 |
| 10-F2 | The guard in CI | S | stage-10-finish.md | 10-E1, 10-F1 |
| 10-G1 | Accessibility checks that run on CI | M | stage-10-finish.md | 10-F2 |
| 10-G2 | Accessibility fixes | M | stage-10-finish.md | 10-G1 |
| 10-H | Final proof, the owner's sign-off, release | L | stage-10-finish.md | 10-G2 |

## 9. Totals

235 packages (parts of split packages counted as packages): S 34, M 138, L 63.

| Stage | Packages | S | M | L |
|---|---|---|---|---|
| 0 | 8 | 2 | 5 | 1 |
| 1 | 18 | 1 | 10 | 7 |
| 2 | 15 | 1 | 8 | 6 |
| 3 | 15 | 4 | 8 | 3 |
| 4 | 16 | 2 | 8 | 6 |
| 5 | 30 | 7 | 17 | 6 |
| 6 | 16 | 3 | 9 | 4 |
| 7a | 18 | 2 | 13 | 3 |
| 7b | 13 | 4 | 8 | 1 |
| 7c | 14 | 0 | 9 | 5 |
| 8a | 15 | 1 | 11 | 3 |
| 8b | 9 | 1 | 4 | 4 |
| 8c | 16 | 2 | 11 | 3 |
| 9 | 13 | 1 | 7 | 5 |
| 10 | 19 | 3 | 10 | 6 |

Surfaces: 496 map entries (434 screens, popups and components, 62 game events); uncovered before this review 0 by name, after 0; 2 coverage rows named package ids that did not exist (`2-G1`, `2-G3`; now real packages).

## 10. Unresolved for the owner

- Mac budget: the stage files disagreed (one run per package against three builds per stage). Section 6 sets one build per wave; the caps add up to 2660 wall minutes (26,600 billed minutes) plus 22 per TestFlight build. Confirm or cut before stage 2 starts.
- Decision 2.4 forbids flying coins, receipts and ink, while 6.3, 8.3, 8.5 and 9.4 move things. Read as follows in the documents; confirm: the founding company card travels into the Home grid by matched geometry (6.3); the purchase receipt is a glass card that fades in place and the place that holds the purchase flashes once (8.3); a gift piece travels to the friend's avatar (8.5); a claimed item travels to the Store tab or the cabinet, while gold and cash never travel and only the figure rolls (9.4).
- Decision 1.1b needs the owner's eyes: glass over pictures and gold text on glass cannot be judged from CI. The first TestFlight build after stage 1 carries a checklist line for it. On iOS 18 to 25 phones the look is the flat translucent fill; the CI simulator shows it only through `-ui-flat-glass`.
- PLAN.md says 49 decisions; it has 50 Chosen lines (0.1 to 10.4 and 1.1b). All 50 are carried out (section 7). PLAN's stage 1 heading still says 4 decisions (it has 5).
- The 30 paintings are generated only after the owner confirms the tool and the cost (1-R). The 34 sounds are approved by ear (1-Q). Both wait on the owner's TestFlight round.
- Retired token names (`MB.lit1` to `lit4`, `feat1` to `feat4`, `thumbTop`, `thumbBottom`, `glowChip`, `glowSelected`, `glowFeature`, `glowWide`, `glowGain`, `glowLoss`, `cardGlow`) exist as flat values so old steps resolve; stage 10 deletes them with the guard. No decision changes.
- Sixteen packages are split in two parts and fifteen bulk-edit packages need codemod scripts (section 3). If an agent still stalls on a package of size L, the lead splits it by its Build steps; the owner need not act.
- The build in review at Apple (1.0.0, build 3) against this update: the owner decides at the 10-H sign-off (PLAN open point). Nothing ships before.

## 8. Stage 11 added

Stage 11 (`stage-11-online.md`) makes online play feel instant and carries the server work. It needs stages 1 to 10 merged (after the 10-H sign-off). It changes no decision of `PLAN.md`. Its server files (`supabase/migrations/0067` to `0070` and four tests under `supabase/tests`) are written, never applied or run from here; the lead hands the owner the list. Section 9's totals above are not recounted: stage 11 adds 22 package parts (S 0, M 14, L 8; 13 package ids).

| Id | Title | Size | Stage file | Depends on |
|---|---|---|---|---|
| 11-A.1 | OnlineLogic: backoff, link state, clock, request key (build steps 1 to 5) | M | stage-11-online.md | stage 10 |
| 11-A.2 | OnlineLogic: queue, overlays, conflict words, live cadence, frames (build steps 6 to 10) | M | stage-11-online.md | 11-A.1 |
| 11-B.1 | OnlineLink and the retrying transport (build steps 1 to 6) | M | stage-11-online.md | 11-A.1 |
| 11-B.2 | The link mark, header and states wording (build steps 7 to 10) | M | stage-11-online.md | 11-B.1 |
| 11-C.1 | Server: live feed, migration 0067 and its test (build steps 1 to 3) | M | stage-11-online.md | stage 10 |
| 11-C.2 | Server: device lease, save version, settlement reservation, migration 0068 (build steps 4 to 6) | M | stage-11-online.md | 11-C.1 |
| 11-D.1 | Server: run once and versions, migration 0069 (build steps 1 to 3) | M | stage-11-online.md | 11-C.2 |
| 11-D.2 | Server: chat table and presence, migration 0070 (build steps 4 to 6) | M | stage-11-online.md | 11-D.1 |
| 11-E.1 | The write pipeline and the waiting list (build steps 1 to 6) | L | stage-11-online.md | 11-A.2, 11-B.1, 11-L |
| 11-E.2 | Pending look, auction keys, hold rename (build steps 7 to 10) | M | stage-11-online.md | 11-E.1 |
| 11-F.1 | The live manager and the socket (build steps 1 to 5) | L | stage-11-online.md | 11-E.1 |
| 11-F.2 | Live pulse, cadence wiring, poll loops removed (build steps 6 to 9) | M | stage-11-online.md | 11-F.1 |
| 11-G.1 | Auctions and exchange: instant bids and orders (build steps 1 to 4) | M | stage-11-online.md | 11-F.2, 11-J.1 |
| 11-G.2 | Marketplace and company sales: hold first, requests, sales (build steps 5 to 8) | M | stage-11-online.md | 11-F.2, 11-J.1 |
| 11-H | Friends, presence and every conversation on the one chat system | L | stage-11-online.md | 11-F.2, 11-D.2, chat packages |
| 11-I | Votes, shared companies, startups and supply | M | stage-11-online.md | 11-F.2, 11-J.1 |
| 11-J.1 | Stale stamp and the online screen state kit (build steps 1 to 3) | M | stage-11-online.md | 11-F.1 |
| 11-J.2 | Loading, empty, error and stale states on every online screen (build steps 4 to 6) | L | stage-11-online.md | 11-G, 11-H, 11-I, 11-K |
| 11-K | Conflict and fairness: the case table, the lease sheet, clocks | M | stage-11-online.md | 11-F.2, 11-C.2 |
| 11-L | Real clients, honest fallbacks | M | stage-11-online.md | 11-B.1 |
| 11-M.1 | The unreliable-network harness (build steps 1 to 4) | M | stage-11-online.md | 11-B.1, 11-L |
| 11-M.2 | Gallery entries, clips, shots and runs (build steps 5 to 8) | L | stage-11-online.md | all of stage 11 |

Waves: W1 11-A.1, 11-C.1; W2 11-A.2, 11-B.1, 11-C.2; W3 11-B.2, 11-D.1, 11-L; W4 11-D.2, 11-E.1, 11-M.1; W5 11-E.2, 11-F.1; W6 11-F.2, 11-J.1; W7 11-G.1, 11-G.2, 11-H, 11-I, 11-K; W8 11-J.2; W9 11-M.2. Two things run without a Mac: the Linux engine tests of 11-A and `11-E.2`'s `RenameHoldTests`, and the SQL, which the owner runs.

Mac-minute budget row (table of section 6):

| Stage | Build runs | Launch | Proof | Screens | Other | Wall cap (min) |
|---|---|---|---|---|---|---|
| 11 | 5 | 1 | 2 | 1 | - | 160 |

Adds 160 wall minutes (1,600 billed) to section 6's total (2660 becomes 2820 wall, 28,200 billed).
