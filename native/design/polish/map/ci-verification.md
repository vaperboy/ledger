# CI and verification map (no Mac here, CI is the compiler)

Read in full: `.github/workflows/{native-ios,native-tours,native-ipa,native-testflight,supabase-migrate}.yml`, `origin/main:.github/workflows/main.yml` (header only, web game), every file in `native/App/LedgerUITests` (10 files) and `native/App/LedgerTests` (15 files), `native/App/project.yml`, `CLAUDE.md`, `native/README.md`, `git log --oneline -40`, `git show fa01927b`. Run data from `gh run list` / `gh api .../jobs` (read only). Nothing was built or run.

## 1. What runs today

### Push to `native-swiftui` touching `native/**` (`native-ios.yml:12-14`)
| Job | Runs on push? | Why |
|---|---|---|
| `engine-tests` (macOS) | **No** | `if: github.event_name == 'pull_request'` (`native-ios.yml:24`), since fa01927b. Engine tests are now Linux-only and manual. |
| `app-build` | **Yes** | `if: github.event_name != 'workflow_dispatch'` (`:100`). Runner label `xcode-27`, asserts Xcode 27 (`:107-113`), `xcodegen generate`, then `xcodebuild build -scheme Ledger -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO` (`:122-124`). On failure prints sorted `error:` lines, crash/`.swift:N` lines, last 25 lines (`:125-128`); on success prints up to 30 app warnings (`:130`). Debug config. Builds only the app target (scheme `build.targets: Ledger: all`, `project.yml:160-162`); test targets are **not** compiled. |
| `release` (AltStore) | **No, unless a repo variable is set** | `vars.ALTSTORE_RELEASE == 'on'` (`:346`). See section 3. |
| `launch-smoke`, `popup-shots`, `screen-shots` | No | dispatch only. |

`pull_request` touching `native/**` or `native-ios.yml` runs **both** `app-build` and `engine-tests`; engine tests on macOS took 85-89 min in recent runs (run 43877906068: 13:39-15:08; run 43970683274: 22:30-23:54) at the 10x Mac rate the comment at `:23` complains about. A PR is therefore an expensive way to get a compile.

### Manual: `workflow_dispatch` on `native-ios.yml` (`:4-11`)
- `which=launch` -> `launch-smoke` (`:133-173`): builds for the simulator with its own derived data, prints the count and kinds of app warnings, boots the first available iPhone, installs, launches, sleeps 20 s, checks `launchctl list`, dumps 3 min of logs and any `.ips` crash report, fails if not running. **This is the only way to compile a branch other than `native-swiftui` without opening a PR**, because `app-build` is skipped on dispatch (`:100`).
- `which=popup` (the default) -> `popup-shots` (`:175-231`): `PopupShotsTests` on "iPhone SE (3rd generation)" and "iPhone 16 Pro Max", with fallbacks (`:201-210`); attachments exported per device into artifact `popup-shots`.
- `which=screens` -> `screen-shots` (`:233-342`): `ScreenShotsTests` on one large iPhone, artifact `screen-shots`, and a force-push of JPEG copies plus `full/` PNGs to the `screens` branch.
- `which=tours`: **dead option.** Described in the input text (`:7`) but no job in this file has `inputs.which == 'tours'`. The `only` input (`:9-11`) is not read by any job here either. Tours live in `native-tours.yml`.
- Any other `which` value runs nothing and still reports success.

### Other workflows
- `native-tours.yml`: push to `ui-tours` / `ui-tours-*`, or dispatch with `only` (one method name). Six shards (`:25-37`), each up to 100 min on `xcode-27`, on "iPhone 16 Pro" or fallback. Each `step()` takes a screenshot (`FeatureToursKit.swift:160-164`); shards upload `tour-shots-<x>` and `tour-result-<x>`, a Linux `summary` job merges shots into `tour-shots` and prints one PASS/FAIL/SKIP block (`:152-178`). Last run: 2026-11-07, branches `ui-tours-*` (none on the remote now). Three weeks stale.
- `native-ipa.yml`: push to `ipa-build` or dispatch with `ref`: Release build, unsigned IPA, **GitHub Release and an AltStore `apps.json` commit on `native-swiftui`, with no variable gate** (`:68-143`). A footgun: this ships to AltStore players regardless of `ALTSTORE_RELEASE`. Version comes from `github.run_number` (`:48`), a different counter from `release` in `native-ios.yml` (which reads the max version from `apps.json`, `:361`); mixing the two can collide or go backwards.
- `native-testflight.yml`: push to `testflight-build` or dispatch with `ref`: archive with the ASC key, flips `aps-environment` to production (`:41`), uploads to App Store Connect. Last run 2026-11-29 17:23 (push to `testflight-build`), success, 22 min. This is now the real route to testers.
- `supabase-migrate.yml`: dispatch only; SQL tests on Postgres 16, `apply=yes` pushes the DB and deploys functions, `functions=yes` deploys functions alone. Unrelated to polish.
- `origin/main:.github/workflows/main.yml` ("Build IPA and Publish Web Game"): dispatch only, web build, unrelated.

## 2. How long things take (from run data, not comments)
| Job | Runner | Time |
|---|---|---|
| `app-build` on push | macos-15 (before 95f04e75) | 9.5-10.5 min (11-16 runs); 2.8 min once (run 45020813478, 11-22) |
| `launch-smoke` build step | xcode-27, Xcode 27.2 | 4.5 min build (17:50:30-17:55:00), 9.5 min whole job, run 46291797867 |
| `screen-shots` | macos-15 | 75 min (run 43879773110) |
| `release` (AltStore) | macos-15 | 21 min |
| TestFlight | xcode-27 | 22 min |
| engine tests (macOS) | macos-15 | 85-89 min |

No push to `native-swiftui` has run on the `xcode-27` runner yet: 95f04e75 (switch of every job to `xcode-27`) is only on `claude/sleepy-albattani-bibb6n`; `origin/native-swiftui` tip is 5cdde8e3. The Xcode 27 launch check found 13 warnings in app code, none blocking (Sendable closure in `SeriesShape`, deprecated `clearStack`, unused values).

Launch cost inside UI tests: the showcase game is simulated at launch in a Debug build. `NOTE-launch-B.txt` on the `screens` branch: "launch call 32 s, Home shown after 308 s"; `NOTE-launch-D.txt`: "Home not shown after 333 s". `ScreenShotsTests` relaunches per test method (8 methods), so about 40 of the 75 minutes are launches.

## 3. Does a push still publish to players?
No, not to AltStore, as of the last evidence. fa01927b added `&& vars.ALTSTORE_RELEASE == 'on'` to `release` (`native-ios.yml:346`, comment "AltStore needs a public repo"). The variable cannot be read from here (`gh variable list` -> 403 from the proxy). Indirect evidence: the last `AltStore source: build v163` commit is f9a6d78a (2026-11-16 14:11); the 2026-11-22 push run (45020813478) shows `release skipped`. So pushes compile only.

Stale docs: `CLAUDE.md` ("A green app-build on a push touching `native/**` ... auto-publishes the AltStore build") and `native/README.md:28-29` ("Pushing to `native-swiftui` runs the engine tests and the app build"; "publishes an unsigned IPA") are both wrong since fa01927b. Players are reached through `testflight-build` (TestFlight) and `ipa-build` (AltStore, ungated). For a polish pass the risk is not `native-swiftui` but someone pushing `testflight-build` or `ipa-build` from a half-finished state.

## 4. Screenshots: how they are made and fetched

### `ScreenShotsTests` (dispatch `which=screens`)
- Class: `ScreenShotsTests: FeatureTourCase` (`ScreenShotsTests.swift:3`), overrides `setUp` (`:33-61`). Launch arguments: every `firstRun.tour.*` / `firstRun.appHelp.*` flag set to YES so coach tours do not dim the screen (`:4-7`, `:13-21`), plus `-showcase -showcase-rich -showcase-board -showcase-gold -showcase-level 25`.
- `testA_FirstLaunch` launches with no arguments and walks terms -> start -> avatar -> country -> trade -> name -> options -> first Home -> tutorial -> first day report -> Phone/Inbox tutorial -> fresh company tabs -> fresh tabs (`:382-531`). It only runs when `SCREENS_FIRST_RUN=1` (`:24`), which the workflow sets only after it has pointed the Supabase host at 127.0.0.1 in `/etc/hosts` and confirmed it cannot reach it (`native-ios.yml:256-273`), so accepting the terms does not create real accounts.
- B: Home, goals, new company, Startups (Browse, Your shares), Group (Overview, People, Suppliers), group company (Overview, Management, Boardroom, Money), group add menu, Store tab, Phone grid (`:533-587`).
- C: company Overview/Team/Manage/Sales/Stats with "-lower" scrolled shots, hire page, perks, worker, stock, suppliers, equipment, licences, sales item, marketing, stats customers, JV invite, company customise (name, logo, banner), second company (`:589-637`).
- D: Bank (+lower, Statements), Stats (Reports, Money, Annual), Insurance, Market (Invest, Exchange), Luxury (showroom, vault) (`ScreenShotsApps.swift:5-28`).
- E: Marketplace, Auctions, AirStay, TechPro, Reviews, Rankings (+ second board), World (Countries, People) (`:30-51`).
- F: Inbox (+message), News (players, government, weather), Desk, Settings (+lower, save slots), Profile (+lower, trophies) (`:53-68`).
- G: plays one day, Store top + 8 scrolled pages, redeem code, odds, buy confirm, plan options, save slots, Goals (Weekly, Season, Long-term), Season pass (Collection, claimed), loot box (page, confirm, opening at 0.2 s, opened at 6 s, not enough gold), profile collection (`:81-168`).
- H: customise card, character (hair, outfit), backdrop, flair, friends (`:170-198`).
- Each shot is an `XCTAttachment(screenshot:)` named `<Letter><NN>-<name>` (`:94-101`); a miss writes `SKIPPED-<label>.txt` with the reason (`:103-108`); diagnostics write `NOTE-*.txt` (`:65-70`). The workflow renames exported files to the human names via `manifest.json` (`native-ios.yml:299-313`).
- Output: artifact `screen-shots` (full PNGs, about 194 MB) and branch `screens` (JPEG 1100 px q60 at the root, full PNGs under `full/`), force-pushed from a fresh `git init` each run (`:324-342`). Any branch's dispatch overwrites `screens`; there is one shared slot.
- Last `screens` commit: "Screens from 75336e1b" (2026-11-16). 128 full PNGs, 21 SKIPPED. The **whole D set is missing** (Bank, Stats, Insurance, Market, Luxury): `NOTE-stuck-D.txt` "state 4, 14 elements, popup true: celebration-dismiss|Claim" - a reward popup covered Home for 333 s and `reachHome` never cleared it. Also skipped: B13 group Management ("no group-tab-Management"), G10 redeem, G12 buy confirm, G14 save slots, G21 season claimed, G26 not enough gold, H07 friends.

### `PopupShotsTests` (dispatch `which=popup`)
- Class chain `PopupShotsTests -> CompanyBatchTourCase -> FinanceTourCase -> TourCase`; launches with `-showcase` only (`TourCase.swift:11`) and gives Home 20 s (`TourCase.swift:34-35`). With launches taking about 300 s in the screens run, this budget looks too short; I have not seen a recent popup run to confirm.
- Sites: daily report, week report pages 1-4, celebration, unlock, notice, ambition (`PopupShotsTests.swift:57-99`); settings, save slots, store plans (`:101-115`); found startup, launch price (`:117-128`); loan apply/choose/agreement/confirmation, pay-off confirm (`:130-155`); luxury showroom/purchase/inspect (`:157-173`); sales item (`:175-181`); hire list, terms, offer (`:183-195`); info popup (`:197-204`). Missing sites write `MISSING <site>` text attachments.
- Devices: SE 3rd gen and 16 Pro Max by name. The Xcode 27 runner's first iPhone is "iPhone 18 Pro" (launch-smoke log); the SE and 16-series names will probably fall back (`native-ios.yml:203-210`), so small-screen coverage is not guaranteed.

### Feature tours (screens as a side effect)
- 21 test methods (`FeatureToursTests.swift`, `FeatureToursCompany.swift`, `FeatureToursFlows.swift`): tabs/Home shortcuts, 16 Phone apps, Group/entity tabs/boardroom, ownership/sell routes, Startups, swipe-back, company sections, hiring, suppliers/premises, sales item/slider/typed price/marketing, info popups, day and week reports, Inbox decisions, Marketplace/AirStay/TechPro/Atlas confirms, Bank tabs/moves/loan, Market invest, new company steps, Luxury/News/weather. Checks: raw text (NaN, nil, `%@`, "TODO") (`FeatureToursKit.swift:558-587`), empty header titles, clipping under the tab bar or at the side (`:594-641`), tap targets under 44 pt (`:137-145`, `:291-295`), popup round trips that must leave the screen unchanged (`:655-684`).
- Broken step: `testT03_PhoneAppsB` and `testT05_SwipeBack` ask for `phone-app-Competition` (`FeatureToursTests.swift:108`, `:251`), but the tile id is `phone-app-\(app.title)` (`PhoneAppScreen.swift:39`) and `.competition` is titled "Reviews" (`PhoneApps.swift:31`). Those steps can never open the app.
- `testT99_Summary` is in no shard; the summary is still written by the class `tearDown` (`FeatureToursKit.swift:147-150`).
- `LedgerUITests/tour-only.txt` is read by the workflow (`native-tours.yml:60`) but does not exist.

### Fetching from here
```sh
gh run list -R vaperboy/ledger -w native-ios.yml -e workflow_dispatch -L 5 --json databaseId,headBranch,conclusion
gh api repos/vaperboy/ledger/actions/runs/<run>/artifacts --jq '.artifacts[] | "\(.id) \(.name) \(.size_in_bytes)"'
gh api repos/vaperboy/ledger/actions/artifacts/<artifact-id>/zip > shots.zip   # tested: 194 MB in under 20 s
# or, for the screens job only, without the zip:
git fetch origin screens && git show origin/screens:full/C01-company-overview.png > c01.png
```
Unzip into a fresh scratch directory; the Read tool can then view PNG/JPEG frames directly. `ffmpeg` and `unzip` are installed here (`/usr/bin/ffmpeg`).

## 5. Screens with no screenshot coverage
From the Features tree against the three suites above:
- Game over (`Features/Root/GameOverView.swift`): the app has `-showcase-gameover` (`RootView.swift:14,21`) but no test uses it.
- Week report pages and the morning briefing/day close (`Features/Reports/*`) are only in `PopupShotsTests` (which may not reach Home in time); Reports/tax views (`ReportsView`, `TaxViews`) only via Stats in set D, which failed.
- Everything in set D on the last run: Bank, Stats, Insurance (Atlas), Market (Invest, Exchange), Luxury.
- World sub-screens: Election, President, Donate, Record, Shadow, Government news (`Features/World/*`); only the World home and two tabs are shot.
- Online: Friends, other player profile (`PlayerProfileView`), player groups and deals (`PlayerGroupsScreen`, `PlayerDealsViews`), sign-in/link banner, Admin app (`AdminApp` and five section files; needs `-mock-admin`, `MockOnlineService.swift:28`, unused by tests).
- Company depth: chain and franchise views, car dealer and used-car yard, projects/timelines, joint-venture meetings and partner shares, contracts, document/paper sign sheets, sell company sheet, executive posts, staffing plan, supplier profile, equipment detail, expand abroad (`Features/Companies/*`, `Features/Phone/ExpandAbroadView.swift`).
- Phone: Activity, Desk detail, Marketplace listing, AirStay listing, TechPro product/checkout (tours only, 900 px screenshots), Startup flows (found/IPO), Paywall (`Features/Paywall/PaywallView.swift`), Auctions item and bidding.
- Store: box opening is caught at 0.2 s and 6 s only (`ScreenShotsApps.swift:160-161`); cabinet and collection cards; redeem; save slots (skipped last run).
- `PopupGallery` (`-popupGallery`, `LedgerApp.swift:45`): a ready-made popup showcase that no test launches.
- iPad: none. `TARGETED_DEVICE_FAMILY: "1"` (`project.yml:112`) builds iPhone only, although `native/README.md:3` and the app-build step name (`native-ios.yml:119`, "iPhone and iPad") say iPad.
- Small iPhone: only through `popup-shots`, with the device-name fallback risk above.

## 6. Can animation be verified on CI?
What exists:
- `TabSwitchTimer` (`Design/PerfLog.swift`): Debug-only `OSSignposter` interval "TabSwitch" (subsystem "Ledger", category "Navigation") plus a log line in ms, begun in `GameStore.swift:844`, ended in `TabPager.swift:22`. The only signpost in the app. Nothing records or reads it in CI.
- Every motion helper checks Reduce Motion and Low Power (`Design/Motion.swift:25-41`); `TimelineView` drives the loot reveal at 60 or 20 fps (`LootReveal.swift:144`, `:297` at 30 fps), the cabinet at 20 fps (`CabinetView.swift:334`), and celebration (`Celebration.swift:60`).
- No `CADisableMinimumFrameDuration` anywhere (`grep` over `native/App`), and the Info.plist is generated from `project.yml:48-107` without it. On ProMotion iPhones, app-driven Core Animation/CADisplayLink content is held to 60 Hz without this key, so "fluid 120 fps" for custom animation is likely capped today. Hand-picked `TimelineView` rates also cap at 60/30/20.

What CI can do (macOS runner, simulator):
- Video: `xcrun simctl io booted recordVideo --codec=h264 --force out.mp4 &` started before `xcodebuild test`, stopped with `kill -INT`, uploaded as an artifact. Not used anywhere today. Here: `ffmpeg -i out.mp4 -vf fps=30 f%04d.png` and look at frames. Shows choreography, ordering, overlap, flashes and layout jumps; it does not prove frame rate (the simulator renders on the host GPU and records at its own rate).
- Frame sequences without video: a test can take `XCUIScreen.main.screenshot()` in a tight loop after a tap (as `loot-box-opening` / `loot-box-opened` do at two points). Each screenshot costs tens to hundreds of ms, so it is a coarse storyboard, not a frame capture.
- Metrics: `measure(metrics: [XCTOSSignpostMetric.navigationTransitionMetric, .scrollDecelerationMetric, .scrollDraggingMetric, XCTOSSignpostMetric(subsystem: "Ledger", category: "Navigation", name: "TabSwitch")])`, `XCTApplicationLaunchMetric()`, and `XCTHitchMetric` on newer Xcode. These run in XCUITest on the simulator and give regression numbers (durations, hitch ratios) usable as a relative gate between two commits on the same runner. They do not measure 120 Hz on hardware, and the debug-build showcase launch (about 300 s) makes the launch metric meaningless until a faster fixture exists.
- Real 120 fps evidence needs a ProMotion device: Instruments (Animation Hitches) on a Mac with the phone, or MetricKit `MXAnimationMetric` (scroll hitch time ratio) from TestFlight devices, which the app does not collect today. Neither is reachable from here.

## 7. Launch arguments and debug hooks already in the app
| Argument | Effect | Where |
|---|---|---|
| `-showcase` | Builds `GameEngine.showcase(...)` instead of loading a save; skips terms (`RootView.swift:13,19`), the launch splash (`AppLaunchSplash.swift:12`) and the online stand-in (`OnlineSession.swift:11`, also when `XCTestCase` exists) | `GameStore.swift:235,253` |
| `-showcase-rich`, `-showcase-board` | wealthy player, leaderboard content | `GameStore.swift:253` |
| `-showcase-trades a,b,c` | extra trades in the showcase | `GameStore.swift:236-240` |
| `-showcase-level N` | raises player level so late features unlock | `GameStore.swift:241-246,256` |
| `-showcase-gold` | tops the gold wallet up to 1,000 so boxes can be opened | `StoreSession.swift:108-109` |
| `-showcase-gameover` | shows `GameOverView` | `RootView.swift:14,21` |
| `-popupGallery` | replaces the app with `PopupGallery` | `LedgerApp.swift:45-46`, `Design/PopupGallery.swift` |
| `-mock-admin` | stand-in service reports admin | `MockOnlineService.swift:28` |
| `-firstRun.tour.* YES`, `-firstRun.appHelp.* YES` | UserDefaults argument domain; marks coach tours seen | used by `ScreenShotsTests.swift:4-21` |
| env `SCREENS_FIRST_RUN`, `TOUR_OUT` | test-side only (via `TEST_RUNNER_` prefix) | `ScreenShotsTests.swift:24`, `FeatureToursKit.swift:21` |
There is no `UITEST` flag, no `CommandLine` use, no hook to jump to a screen or fire a game event (level up, box open, day report) directly, and no switch to slow or freeze animations. For animation review the missing hooks are: open a named screen at launch, trigger a named event, set `UIView.setAnimationsEnabled`/a global animation speed, and force Reduce Motion on or off.

## 8. Branch strategy for a multi-week polish pass
Facts that shape it: a push to `native-swiftui` compiles only (AltStore gated off, engine tests off); pushes to any other branch run nothing in `native-ios.yml`; dispatch skips `app-build`; `ipa-build` and `testflight-build` pushes ship.
- Work on `polish/<area>` branches cut from `native-swiftui`. Compile each with `gh workflow run native-ios.yml --ref polish/<area> -f which=launch` (about 10 min, also proves the app launches). Screens with `-f which=screens` (about 75 min; overwrites the shared `screens` branch, so download the artifact by run id instead of relying on the branch).
- Merge finished areas into one long-lived `polish` integration branch, not into `native-swiftui`, until a whole screen family is done. Use a draft PR into `native-swiftui` only when an engine-touching change needs the macOS engine run; otherwise run engine tests on Linux.
- Keep half-finished screens off player builds by branch, not by flags: never push `testflight-build` or `ipa-build` from `polish*`. If an area must land early, gate it behind a launch argument such as `-polish` read once in `GameStore`, defaulting off.
- Before relying on CI, merge 95f04e75 (Xcode 27 runners) into `native-swiftui`; the push path has not yet run on `xcode-27`.
- Fix the documented release rule in `CLAUDE.md` and `native/README.md` so nobody pushes expecting (or fearing) an AltStore build.

## 9. What can be checked on Linux
- **No Swift toolchain is installed here.** `/opt/swift` does not exist and `swift`/`swiftc` are not on PATH, so the `CLAUDE.md` engine command fails as written in this container. `download.swift.org` answers 200 for `swift-6.0.3-RELEASE-ubuntu24.04.tar.gz`; Ubuntu 24.04, 58 GB free. Installing it is a setup step, not done here.
- With a toolchain: `swiftc -parse <files>` is syntax-only, needs no SDK and no imports, and works on every app file including SwiftUI ones. It catches unbalanced braces, bad `#if`, malformed result builders at the syntax level. It does not catch type errors, which are most SwiftUI failures (and the "type-check slowly" class that bdfbed2d had to split for).
- `swiftc -typecheck` needs the imported modules. 71 of 433 app files do not import SwiftUI; about 50 import only Foundation and engine modules (`Core/Online/*Supabase*`, mocks, services, `ProfileRules`, `SaveWriter`, `FirstRunTutorial`), but many extend `GameStore` or use app types defined in SwiftUI files, so they cannot be type-checked alone without stubs. None of them is animation or view code, so this does not help a polish pass.
- The engine package (`native/Engine`) builds and tests on Linux (`swift test --skip BalanceProbe`, about 30 min); engine-only changes such as event data that drives animations can be verified here.
- The app unit tests (`LedgerTests`, 15 files: popup queue/host/sizing, navigation stack collapse, Supabase wire/auth/auctions/supply/boards, profile visibility, usernames, push tokens, X-ray, remembered details) import `@testable import Ledger` and SwiftUI; they need the app and **are run by no workflow** (every `xcodebuild test` call uses `-only-testing:LedgerUITests/...`). `PopupSizingTests` covers popup drag-dismiss, dim factor and confetti timing (`PopupSizingTests.swift:48-81`), which polish will change.
- `swift-format` or SwiftLint (Linux builds exist) could lint style; nothing is configured in the repo.
