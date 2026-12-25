# Magnate (Ledger): QA baseline

Checked 25 Dec 2026 (about 08:30 UTC). Code under test: `claude/next-build` at `a78b6f174` (batch 11). Last shipped: TestFlight build 74 = `main` `b19506a26` (upload run 51614559134).

**The next build has no baseline yet.** No CI run exists for `a78b6f174` itself.

## Last known results
| Check | Last result | Commit | Run |
|---|---|---|---|
| Engine tests and SQL tests, both green | pass, 24 Dec 15:26 | `e03853662` (session branch, near build 74) | 51614629869 |
| Same, last green on `next-build` | pass, 24 Dec 07:31 | `2132cd38f` | 51536612970 |
| Engine tests, `mac-map` | **fail**: test target did not compile (`StartChoicesTests.swift:121`) | `c7c20d8fb` | 51749240469 |
| Fix for that compile error (in `next-build`) | SQL pass, engine still running when written | `4aac394ea` | 51748665820 |
| SQL tests, city tests branch (joined in batch 9) | **fail**: `new_feature_pushes` | `18550be82` | 51749657458 |
| Engine and SQL, notifications branch (joined in batch 8) | **fail** | `856d6d32f` | 51749276045 |
| App compile (Mac), `next-build` | pass, 24 Dec 17:52; later runs up to 04:05 on 25 Dec failed | `877cf922d` | 51638293170 |
| Launch check | pass, 24 Dec 13:49 | `32b61388b` | 51598301495 |
| Every-screen pictures | jobs passed, 24 Dec 13:49 (before build 74) | `32b61388b` | 51598297666 |
| Tutorial tour | pass, 24 Dec | `d03387ee6` | 51629597061 |
| Feature tours on `next-build` | **fail** (two runs) | `247451d66`, `fa4cea264` | 51642913306, 51657325263 |
| Proof (unit tests, accessibility audit, films) | **fail** | `d08df7096` | 51606527374 |
| Pop-up pictures, large iPhone | pass, 23 Dec (owner log) | `34deea7cf` | 51277734764 |
| Performance | no passing run recorded; run 51181435981 found the app stopping under a moment screen | | |
| Server upgrade rehearsal and all SQL tests on a joined branch | pass, 24 Dec (owner log, no run id) | `cityjoin` | |

`native/tools/ci/known-balance-failures.txt` is empty: every engine failure counts as new.

The rented Mac reported that batch 6 compiles (commit message of `c7c20d8fb`). Batches 7 to 11 have no compile record.

## Which checks exist and how to run them
| Check | What it is | How |
|---|---|---|
| Engine tests | 576 files, 609 classes | Runs on every push to `claude/**` that touches the engine or server (`checks.yml`). Locally: `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --skip BalanceProbe` (about 30 min; `--filter <Suite>` for one) |
| SQL tests | 138 files, each on a fresh copy of all migrations | Job `sql` of `checks.yml`; the four commands in that file work on any PostgreSQL 16 |
| App unit tests | 162 files, `native/App/LedgerTests` | `gh workflow run native-ios.yml --ref <branch> -f which=proof` (or `-f units=<classes>`) |
| App compile | | `-f which=build` |
| Launch check | starts the app on a simulator | `-f which=launch` |
| UI tours | `LedgerUITests/FeatureTours*` | `gh workflow run native-tours.yml --ref <branch> -f only=<method>` |
| Screen pictures | every screen | `-f which=screens`; pop-ups `-f which=popup` |
| Films | screen recordings of moments and fixes | `-f which=proof -f only="<FilmTests methods>"`; frame strips `native/tools/filmstrip.sh <run-id> <dir>` |
| Performance | frame and hang measures | `-f which=perf` |
| Quick checks before a push | parse, design rules, removals, file map, feature levels | `native/tools/parse-check.sh`; `python3 native/tools/ci/design-guard.py`; `python3 native/tools/ci/keep-guard.py`; `python3 native/tools/ops/file_map.py --check`; `python3 native/tools/ops/feature_levels.py --check` |
| Web dashboard | | `node native/tools/dashboard/check.js` |

Full suites (proof, screens, pop-ups, performance, launch, all tours) run only on refs listed in `native/tools/ci/level3-refs.txt`. `-f runner=ledger-mac` uses the rented Mac (build and test only).

## Before the next upload (owner rule, D074 and D089)
1. The app compiles on a Mac.
2. It starts.
3. A save from build 74 loads.
4. Engine and SQL tests green on the exact commit.
5. Server: backup, tests, then apply. Check first that build 74 keeps working: migration `0240` drops a function it calls.

## Never tested, or no record of it
- Any screen added after build 74, on a real iPhone.
- A build 74 save upgraded on a phone to the new city, farms and homes.
- Migrations `0192` to `0422` against the live server.
- A real or sandbox purchase, restore, and guest purchase moving to an account.
- Sign in with Apple, device check and push delivery on a device (no result recorded).
- Two real players trading, renting, bidding or building together.
- A city with 3,000 to 4,000 places on an older phone; download size.
- Load: many players on the server at once.
- Accessibility: the audit has not passed; largest text and contrast on the new screens.
- Sound and haptics on a device.
- The Belgium and Netherlands box restriction on a real storefront.

## Owner's open faults on build 74
Each counts as open until a picture or film of a build shows it fixed: company pages against the mockups, Store looks unfinished, jumpy or missing tab transitions, Next day looping, two white lines at the top of Home and Group, Home feels empty, map far from the mockups (25 Dec). Fixes are coded for most; none is confirmed. The cause of the white lines is not proven.
