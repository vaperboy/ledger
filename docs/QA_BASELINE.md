# Ledger: QA baseline

Baseline commit: `main` 187ecdec (build 68). Date: 19 Dec 2026.

## Tested
| What | Where | Result |
|---|---|---|
| Engine tests, 462 classes | CI run 49753534981 (Linux) | 18 failing: 16 known balance failures (`native/tools/ci/known-balance-failures.txt`), 2 new: `GoldenSaveGeneratorTests.testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites`, `MoneyLiteralLintTests.testNoUnscaledMoneyLiteralsInTheEngine` |
| SQL tests | same run, job sql | pass |
| App compile | CI run 49753534775 | pass |
| Every-screen pictures, build 63 (23c68ce0) | CI run 49446979561, artifact `screen-shots` | 114 pictures; viewed as contact sheets |
| Every-screen pictures, build 68 | CI run 50431442223 | success after 1 h 56 min; artifact 17291093344: 127 pictures, 97 skipped; Home, Goals, Founding, Group and Phone viewed |

## Screenshot baseline
- Full-size pictures: artifact `screen-shots` of the runs above. Small copies: branch `screens`.
- Picture groups: D bank, insurance, invest, luxury; E marketplace, auctions, AirStay, rankings; F inbox, news, notebook, settings, profile; G store, goals, season; H wardrobe; J locations, joint venture, car dealer; K game over; M phone, bank, loans; P first run; S offline and error states; X normal text; Y largest text; Z empty states.

## Existing failures seen in the build 63 pictures
- All company pictures C01 to C28 skipped: the demo game showed no company row on Home when the test looked.
- Home at normal size (B group) missing: `testB_HomeAndTabs` ended with a failure attachment.
- 60 further pictures skipped (world, trophies, box opening, gallery, most empty states).
- Largest text (Y group): Home name and date cut off at the left edge, Phone launcher labels broken one letter per line, Bank tab strip clipped.

## Seen in the build 68 pictures (run 50431442223)
- Home and tab pictures (B group, 13) are now taken; they were missing in build 63.
- All company pictures C01 to C28 are still skipped with "no company row on Home": on the level 30 demo game the First steps card fills the screen and the business list sits below it. The owner asked on 13 Dec for businesses to show without scrolling.
- Founding, step 1: every trade card reads "Working out payback" in the picture; no payback figure shown.
- Group: both demo businesses lose money (-£381 and -£3,548 this week) while one is marked Healthy.
- Skipped by group: C 28, Z 21, M 17, G 8, I 6, E 3, S 3, others 11.

## Blocked, not tested
| Test | Why |
|---|---|
| Purchases in the sandbox | Needs a device or a Mac with the StoreKit file; the CI screenshot job cuts the runner off from the server |
| Online functions (friends, marketplace, auctions, chat) against the live server | Never contact production from tests; live migration level unknown |
| Save and load on a device, cloud save conflict | No device; engine save tests cover the format |
| Performance and crashes | `which=perf` and `which=launch` not run in this audit to avoid parallel Mac jobs |
| Sound | No audio files exist |
| Accessibility audit | Part of `which=proof`, takes over 90 minutes; last known result: fails on 32 screens |

## Rule for later stages
After each stage: one `which=build`, the engine suites touched, one targeted tour or `which=screens`, then compare with the pictures named here.

## Engine test fixes (19 Dec, test files only)
- `MoneyLiteralLintTests`: allowlist entry for the id range in `GovernmentMachineShop.swift`.
- `GoldenSaveGeneratorTests`: the golden save depended on the real date (mission day number 739965 on 15 Dec, 739969 on 19 Dec). Commit c9e08c44 (clock pinned, golden regenerated) existed on `claude/gracious-bohr-jvu823` but was not on `main`; it is now on this branch.
- Run locally on Linux with both changes: GoldenSaveGeneratorTests 1/0, MoneyLiteralLintTests 1/0, SaveVersionTests 8/0.
