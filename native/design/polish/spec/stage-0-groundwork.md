# Stage 0. Groundwork

## What the player gets (five lines at most)
Nothing visible yet, apart from smoother motion on ProMotion iPhones (the 120 Hz key) and a minimum of iOS 18.
Every later stage gets hooks to open any screen, fire any event, slow every animation and force Reduce Motion.
Each animation can be recorded on CI and cut into frame strips here, and a hidden gallery plays every moment on demand.
Screenshot runs no longer spend 40 of their 75 minutes waiting for Home, and they no longer lose whole sets to a reward popup.
Unit tests run in CI, the docs describe how CI really behaves, and nothing reaches players until the whole polish is done.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)
- 0.1 Oldest iOS the game supports. Chosen: **iOS 18** (same phones as iOS 17: iPhone XR and later). Set `deploymentTarget.iOS: "18.0"` in `native/App/project.yml` for the polished update; the build in review stays as it is. One code path: `.navigationTransition(.zoom)`, `MeshGradient`, `TextRenderer`, `onGeometryChange`. Not chosen: iOS 17, 26, 27.
- 0.2 How polish reaches players. Chosen: **One finished drop**. Nothing is public until all stages are done and proven. All work stays on polish branches; the owner gets private TestFlight builds as stages finish (run `native-testflight.yml` by hand with `ref` set to the polish branch, only when the owner asks for a build). Do not merge to `native-swiftui` before the end. Not chosen: two waves, stage by stage, behind a switch.
- 0.3 How each stage is proven without a Mac. Chosen: **Filmstrips, the owner's phone and an in-game gallery**. (a) CI records each animation with `simctl io recordVideo` during a UI test and the video is cut into frame strips with ffmpeg and inspected; (b) each stage goes to the owner on TestFlight with a short checklist for feel, haptics and sound; (c) a hidden gallery screen inside the game (extend the existing `-popupGallery`) plays every animation, event moment, sound and haptic on demand, with a slow-motion switch. Mac minutes are billed tenfold on this private repository: batch proof runs per stage, not per commit.

## Depends on, and what depends on it (stage and package ids)
- Depends on: nothing. Commit `95f04e75` (every job on the `xcode-27` runner) is already on the integration branch `claude/sleepy-albattani-bibb6n`. `DESIGN.md` is not needed.
- Every later stage depends on 0-C2 (launch arguments and test URLs), 0-D (gallery: each stage adds its entries to `GalleryCatalog`), 0-E (filmstrips) and 0-B (the `which=build` and `which=proof` jobs). Stage 3 (3.4) adds the frame meter section to the gallery built in 0-D and the signpost metrics test to the `proof` job built in 0-B. Stage 2 (2.2) removes `ZoomSwitch`, whose `#available` guard 0-D removes first. Stage 5 adds one `TestEvent` case per event family to the registry made in 0-C2. Stage 6 (6.5) rewrites Settings and must keep the gallery entry made in 0-D. Stage 10 (10.4) uses every hook and job made here.

## Branch and release rules (decision 0.2, applies to every stage)
These rules go into `CLAUDE.md` (package 0-G) and every agent follows them from the first commit of this stage.
1. Integration branch: `claude/sleepy-albattani-bibb6n`. Only the lead pushes to it.
2. Each implementing agent works on a local branch `polish/s<stage>-<package id>` (for example `polish/s0-0C1`), cut from the integration branch, with local commits only. The lead merges it into the integration branch and pushes.
3. Never push to `native-swiftui`, `testflight-build`, `ipa-build` or `main`. Never open a pull request into `native-swiftui` before stage 10 is signed off: a PR starts the macOS `engine-tests` job (85 to 89 minutes, billed tenfold).
4. A TestFlight build is made only when the owner asks for one: `gh workflow run native-testflight.yml -R vaperboy/ledger --ref claude/sleepy-albattani-bibb6n -f ref=claude/sleepy-albattani-bibb6n`. It goes to private testers only.
5. Do not edit root `RELEASE_NOTES.md` during the polish pass. Release notes are written once, after the owner's sign-off (decision 10.4).
6. The `screens` branch is one shared slot that every screenshot run overwrites. Always fetch screenshots from the run's artifact by run id, never from the `screens` branch.

## Cost of each kind of run (Mac minutes)
Wall minutes are measured where a run id is given, otherwise estimated from those runs. Billed minutes are wall minutes times 10.

| Run | Command | Wall min | Billed min | Source |
|---|---|---|---|---|
| Compile only | `gh workflow run native-ios.yml --ref <branch> -f which=build` | 7 | 70 | estimate: 4.5 min build in run 46291797867 plus setup |
| Build and launch check | `-f which=launch` | 10 | 100 | measured: run 46291797867 (9.5 min) |
| Proof batch (unit tests and up to 8 filmstrip clips) | `-f which=proof [-f only="<methods>"]` | 30 | 300 | estimate: 7 build, 6 warm-up, 2 unit, 2 per clip |
| Screenshots (sets A to L) | `-f which=screens` | 50 | 500 | estimate after 0-C1 and 0-F; was 75 (run 43879773110) |
| Popup screenshots (2 devices) | `-f which=popup` | 40 | 400 | estimate |
| One feature tour | `gh workflow run native-tours.yml --ref <branch> -f only=testT01_TabsAndHome` | 25 | 250 | estimate, after 0-B stops the 5 idle shards |
| All feature tours (6 shards) | push to `ui-tours-<name>` or dispatch with empty `only` | 6 x 60 = 360 | 3,600 | estimate from the 100-minute shard cap |
| TestFlight upload | `native-testflight.yml` with `ref` | 22 | 220 | measured: 2026-11-29 run |
| macOS engine tests | any pull request into `native-swiftui` | 89 | 890 | measured: run 43877906068; do not trigger |

Budget per stage (wall minutes, owner-requested TestFlight builds come on top at 22 each):

| Stage | Allowed runs | Wall min cap |
|---|---|---|
| 0 | 3 build, 2 launch, 3 proof, 2 screens, 1 popup, 1 one-tour | 300 |
| 1 to 9 | the table "Mac-minute budget" in `native/design/polish/spec/README.md` (builds are one per wave, not one per package) | per that table |
| 10 | 2 build, 1 launch, 3 proof, 2 screens, 1 popup, all tours once | 800 |

When a stage reaches its cap, the lead stops starting runs and asks the owner before the next one.

## Work packages

### 0-A. Toolchain, deployment target and 120 Hz
- Goal: animation on ProMotion iPhones can run at 120 Hz, the game targets iOS 18, and every app file can be syntax-checked here before a push.
- Files:
  - Create: `native/tools/install-swift.sh`, `native/tools/parse-check.sh`
  - Change: `native/App/project.yml`
  - Delete: none
- Build:
  1. In `native/App/project.yml` line 5, change `iOS: "17.0"` to `iOS: "18.0"`.
  2. In `native/App/project.yml`, under `targets.Ledger.info.properties` (after the `CFBundleURLTypes` block, line 53), add the line `        CADisableMinimumFrameDurationOnPhone: true` (8 spaces, same level as `GADApplicationIdentifier`).
  3. Leave `native/Engine/Package.swift` at `.iOS(.v17)`: its `swift-tools-version:5.9` has no `.v18`, and a package minimum below the app's minimum is valid.
  4. Write `native/tools/install-swift.sh` (executable, `#!/bin/bash`, `set -euo pipefail`). Its first comment line: `# Installs the Swift 6.0.3 toolchain for Ubuntu 24.04 at the path CLAUDE.md uses; does nothing when it is already there.` Body, in order:
     - `T=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04`
     - `if [ -x "$T/usr/bin/swift" ]; then "$T/usr/bin/swift" --version; exit 0; fi`
     - `apt-get update -q && apt-get install -y -q binutils git gnupg2 libc6-dev libcurl4-openssl-dev libedit2 libgcc-13-dev libpython3-dev libsqlite3-0 libstdc++-13-dev libxml2-dev libncurses-dev libz3-dev pkg-config tzdata unzip zlib1g-dev`
     - `mkdir -p /opt/swift && curl -fsSL https://download.swift.org/swift-6.0.3-release/ubuntu2404/swift-6.0.3-RELEASE/swift-6.0.3-RELEASE-ubuntu24.04.tar.gz | tar xz -C /opt/swift`
     - `"$T/usr/bin/swift" --version`
  5. Run `sudo bash native/tools/install-swift.sh` (or without `sudo` when already root) in this cloud container. Then save the same commands as the cloud environment's setup script: call `get_environment`, then `update_environment` (or `create_environment` where `get_environment` says so) with `setup_script` set to `if [ -f ledger/native/tools/install-swift.sh ]; then bash ledger/native/tools/install-swift.sh; fi` and `script_change: "adds a setup script"`. The owner approves the prompt; if declined, the toolchain is reinstalled by hand in each new session with the same command.
  6. Write `native/tools/parse-check.sh` (executable). First comment line: `# Syntax-checks the app's Swift files changed since the integration branch; catches unbalanced braces and bad #if without a Mac.` Body:
     - `SWIFTC=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin/swiftc`; if not executable, print `no Swift toolchain: run native/tools/install-swift.sh` and exit 2.
     - `BASE=${1:-origin/claude/sleepy-albattani-bibb6n}`
     - `FILES=$( { git diff --name-only --diff-filter=d "$BASE"...HEAD; git diff --name-only --diff-filter=d; git diff --name-only --cached --diff-filter=d; } | grep -E '^native/App/.*\.swift$' | sort -u)`
     - If `FILES` is empty, print `no changed app files` and exit 0.
     - Run `"$SWIFTC" -parse -swift-version 5 $FILES` from the repository root; print `parse-check: N files, OK` on success (N is the file count) and exit with swiftc's status on failure.
     - Accept `--all` as the first argument: then `FILES` is every `native/App/**/*.swift` file (`git ls-files 'native/App/*.swift'`).
  7. Run `native/tools/parse-check.sh --all` once after installing. Every file that fails only because it uses syntax newer than Swift 6.0 (the message names an unknown attribute or keyword, and CI compiles the file) is listed in `native/tools/parse-skip.txt` (NEW, one repository path per line, with a one-line comment above each saying which syntax). `parse-check.sh` removes the paths in `parse-skip.txt` from `FILES`. Any other failure is a real syntax error: report it to the lead, do not fix it in this package.
- Beats: not timed.
- Reduce Motion: not applicable (no motion).
- Do not: change `SWIFT_VERSION: "5.9"`; change `TARGETED_DEVICE_FAMILY: "1"`; add the 120 Hz key to `settings` as an `INFOPLIST_KEY_` build setting (it is not a supported generated key; it must go in `info.properties`); install the toolchain anywhere but `/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04` (CLAUDE.md and README name that path).
- Bugs to fix in passing:
  - `native/App/project.yml:48-107`: no `CADisableMinimumFrameDurationOnPhone`, so app-driven animation is held to 60 Hz on ProMotion iPhones.
  - `CLAUDE.md` engine command: `/opt/swift` does not exist in this container (the install in step 5 makes the path true).
- Proof:
  - Here: `/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin/swift --version` prints `Swift version 6.0.3`; `native/tools/parse-check.sh --all` prints `parse-check: <N> files, OK`.
  - Here: `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift build` succeeds.
  - CI: the `which=launch` run in the stage-0 batch prints `CADisableMinimumFrameDurationOnPhone = true` and `MinimumOSVersion = 18.0` (the check is added to `launch-smoke` by 0-B).
- Size: S

### 0-B. CI workflows
- Goal: any branch can be compiled, unit-tested and filmed by hand without shipping anything, and every job runs on Xcode 27 with a simulator it can find.
- Files:
  - Create: `native/tools/ci/pick-sim.py`
  - Change: `.github/workflows/native-ios.yml`, `.github/workflows/native-tours.yml`, `.github/workflows/native-ipa.yml`; `native/App/LedgerTests/*.swift` only where a file fails to compile in the first `which=proof` run
  - Delete: none
- Build:
  1. `native/tools/ci/pick-sim.py` (python3, first comment line `# Prints "<name>\t<udid>" of an available iPhone simulator for a CI job; creates a small iPhone when the runner has none.`). Argument: `small`, `large` or `pro`. Steps:
     - Read `xcrun simctl list devices available -j`. Keep runtimes whose key contains `SimRuntime.iOS-`; pick the newest by version number in the key (`iOS-27-2` > `iOS-27-0`).
     - `large`: name matches `^iPhone (\d+) Pro Max$`, highest number. `pro`: `^iPhone (\d+) Pro$`, highest number. `small`: `^iPhone (SE \(3rd generation\)|\d+e|\d+ mini)$`, highest number, SE last.
     - `small` with no match: read `xcrun simctl list devicetypes -j`, take the first device type whose `name` matches the same pattern, run `xcrun simctl create "Ledger Small" <identifier> <runtime identifier>` and use the returned UDID. With no such device type: print `no small iPhone on this runner, using large` to stderr and fall back to `large`.
     - Any kind with no match: use the first iPhone in the newest runtime and print `<kind> not available, using <name>` to stderr.
     - Print `<name>\t<udid>` on stdout and nothing else.
  2. `native-ios.yml`, `workflow_dispatch.inputs`:
     - `which.description`: `'Manual job: build (compile only), launch (build and launch check), proof (unit tests and filmstrips), popup (popup screenshots), screens (screenshot of every main screen)'`. Default stays `popup`.
     - `only.description`: `'proof only: FilmTests methods to film, separated by spaces (empty films every line of LedgerUITests/film-list.txt)'`.
  3. `native-ios.yml`, job `app-build`: change `if:` (line 100) to `github.event_name != 'workflow_dispatch' || inputs.which == 'build'`. Rename the step `Build for the iOS simulator (iPhone and iPad)` to `Build for the iOS simulator (iPhone)`.
  4. `native-ios.yml`, job `launch-smoke`: replace the device line `DEV=$(xcrun simctl list devices available | grep -m1 "iPhone" | ...)` with `DEV=$(python3 native/tools/ci/pick-sim.py pro | cut -f2)`. After `BID=...` add:
     - `echo "CADisableMinimumFrameDurationOnPhone = $(/usr/libexec/PlistBuddy -c 'Print :CADisableMinimumFrameDurationOnPhone' "$APP/Info.plist")"`
     - `echo "MinimumOSVersion = $(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$APP/Info.plist")"`
     - `/usr/libexec/PlistBuddy -c 'Print :CADisableMinimumFrameDurationOnPhone' "$APP/Info.plist" | grep -q true || { echo "120 Hz key missing"; exit 1; }`
  5. `native-ios.yml`, job `popup-shots`: replace the `for WANT in ...` device block (lines 201-211) with a loop over `small large`: `LINE=$(python3 "$GITHUB_WORKSPACE/native/tools/ci/pick-sim.py" $KIND)`, `DEV=$(echo "$LINE" | cut -f1)`, `UDID=$(echo "$LINE" | cut -f2)`, `SAFE=$(echo "$DEV" | tr -c 'A-Za-z0-9' '_')`, destination `platform=iOS Simulator,id=$UDID`. When `small` fell back to the same UDID as `large`, run once only.
  6. `native-ios.yml`, job `screen-shots`: replace lines 280-287 with `LINE=$(python3 "$GITHUB_WORKSPACE/native/tools/ci/pick-sim.py" large)` and the destination `platform=iOS Simulator,id=$(echo "$LINE" | cut -f2)`. Keep `-only-testing:LedgerUITests/ScreenShotsTests` unchanged: the new sets I to L are methods of `ScreenShotsTests` (package 0-F) and run with it. Raise `timeout-minutes` from 90 to 110.
  7. `native-ios.yml`, NEW job `proof` (place after `screen-shots`): `if: github.event_name == 'workflow_dispatch' && inputs.which == 'proof'`, `runs-on: xcode-27`, `timeout-minutes: 100`, `concurrency: { group: proof-${{ github.ref }}, cancel-in-progress: true }`. Steps:
     1. `actions/checkout@v4`; the `Use the newest released Xcode 27` step copied from `app-build` (lines 107-113); `brew install xcodegen`; `xcodegen generate` in `native/App`.
     2. `Pick and boot the simulator`: `LINE=$(python3 native/tools/ci/pick-sim.py pro)`; write `UDID=<udid>` and `DEV=<name>` to `$GITHUB_ENV`; `xcrun simctl boot "$UDID" || true; xcrun simctl bootstatus "$UDID" -b`.
     3. `Build for testing` (working-directory `native/App`): `xcodebuild build-for-testing -project Ledger.xcodeproj -scheme Ledger -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$RUNNER_TEMP/dd" CODE_SIGNING_ALLOWED=NO > "$RUNNER_TEMP/build.log" 2>&1 || { grep -E "error:" "$RUNNER_TEMP/build.log" | sort -u | head -80; exit 1; }`.
     4. `Unit tests`: `xcodebuild test-without-building -project Ledger.xcodeproj -scheme Ledger -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$RUNNER_TEMP/dd" -only-testing:LedgerTests -parallel-testing-enabled NO -resultBundlePath "$RUNNER_TEMP/unit.xcresult" > "$RUNNER_TEMP/unit.log" 2>&1 || echo "UNIT_FAILED=1" >> "$GITHUB_ENV"`; then print `grep -E "Executed [0-9]+ tests|error: -\[" "$RUNNER_TEMP/unit.log" | head -60`.
     5. `Warm the showcase game`: `xcodebuild test-without-building ... -only-testing:LedgerUITests/FilmTests/testF00_Warm -parallel-testing-enabled NO > "$RUNNER_TEMP/warm.log" 2>&1 || true` (same destination and derived data). This builds the showcase cache (package 0-C1) so the filmed clips launch in seconds.
     6. `Film the clips` (env `ONLY: ${{ inputs.only }}`): `mkdir -p "$GITHUB_WORKSPACE/film"`; `cp native/App/LedgerUITests/film-list.txt "$GITHUB_WORKSPACE/film/"`; the list of clips is `$ONLY` when set, else the first column of every non-comment line of `film-list.txt`. For each method `M`:
        - `xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$GITHUB_WORKSPACE/film/$M.mp4" & REC=$!`; `sleep 2`
        - `xcodebuild test-without-building ... -only-testing:LedgerUITests/FilmTests/$M -parallel-testing-enabled NO -resultBundlePath "$RUNNER_TEMP/$M.xcresult" > "$GITHUB_WORKSPACE/film/$M.log" 2>&1 || echo "film $M: test failed"`
        - `kill -INT $REC; wait $REC || true`
        - `xcrun xcresulttool export attachments --path "$RUNNER_TEMP/$M.xcresult" --output-path "$GITHUB_WORKSPACE/film/$M-att" || true`
        - `tail -n 30 "$GITHUB_WORKSPACE/film/$M.log" > "$GITHUB_WORKSPACE/film/$M.tail.txt"; rm "$GITHUB_WORKSPACE/film/$M.log"`
     7. `Upload the clips`: `actions/upload-artifact@v4` with `name: filmstrips`, `path: film/`, `if: always()`, `retention-days: 30`.
     8. `Fail when unit tests failed`: `if: env.UNIT_FAILED == '1'`, `run: exit 1`.
  8. `native-ios.yml`, job `release`: line 455 `"minOSVersion": "17.0"` becomes `"minOSVersion": "18.0"`. Leave the `ALTSTORE_RELEASE` gate unchanged.
  9. `native-ipa.yml`: add `if: vars.ALTSTORE_RELEASE == 'on'` to job `ipa` (line 25 of the file, under `ipa:`), with the comment line `# Ships to AltStore players; held off with the same switch as the AltStore release in native-ios.yml.` Change its `"minOSVersion": "17.0"` to `"18.0"`.
  10. `native-tours.yml`, job `ui-tours`: add a first step after checkout, `Skip this shard when one test is asked`, env `ONLY: ${{ inputs.only }}`, `SHARD: ${{ matrix.shard }}`, run `if [ -n "$ONLY" ] && [ "$SHARD" != "a" ]; then echo "SKIP=1" >> "$GITHUB_ENV"; fi`. Add `if: env.SKIP != '1'` to every later step except the two `if: always()` upload steps, which become `if: always() && env.SKIP != '1'`. Replace the device lines 63-68 with `LINE=$(python3 "$GITHUB_WORKSPACE/native/tools/ci/pick-sim.py" pro)`, `DEV=$(echo "$LINE" | cut -f1)` and the destination `platform=iOS Simulator,id=$(echo "$LINE" | cut -f2)`. Rename the step `Run the feature tours on iPhone 16 Pro` to `Run the feature tours`.
  11. `LedgerTests`: after the first `which=proof` run, read only the `error:` lines of the `Build for testing` step. Fix each compile error inside the failing `native/App/LedgerTests/*.swift` file so it tests what its name says against the current app types (read the app type named in the error first). Never delete a test to make the build pass; a test that fails at run time is reported to the lead with its `error: -[` line and left in place.
- Verification of each job on Xcode 27 (the stage-0 batch, in this order; stop at the first failure and fix before going on):
  1. `which=build` on the integration branch: green.
  2. `which=launch`: `RUNNING`, the two plist lines from step 4, warnings count printed.
  3. `which=proof` with empty `only`: unit tests executed with 0 failures; one `.mp4` per line of `film-list.txt` in the `filmstrips` artifact.
  4. `which=screens`: every `NOTE-launch-*` after the first says Home shown in under 60 s; no `NOTE-stuck-*`.
  5. `which=popup`: two device folders in `popup-shots` (or one, with the `using large` line in the log).
  6. `native-tours.yml` with `only=testT01_TabsAndHome`: shard a runs, shards b to f end in under 1 minute, the summary prints a `=== TOUR RESULT ===` block.
  7. IPA and TestFlight: not run in stage 0. `native-ipa.yml` is gated off; the Release device build it uses is the same one `native-testflight.yml` archives, which is proven the first time the owner asks for a TestFlight build.
- If the Xcode 27 simulators break a tour (step 6 prints FAIL lines): read each `FAIL` line and sort it into exactly one of these, then act:
  - Simulator not found, not booted or wrong size: fix `pick-sim.py` (this package).
  - An element is not found or not hittable because iOS 27 system chrome differs (tab bar, navigation bar, alerts): fix the query in `native/App/LedgerUITests/FeatureToursKit.swift` (package 0-F owns that file; hand the FAIL line to it). Do not change app code for a test query.
  - The app crashed (`.ips` report, `Lost connection`) or a screen shows wrong content: an app bug. Record it in `native/design/polish/proof/stage-0/runs.txt` with the run id and FAIL line and hand it to the lead; it is fixed in the stage that owns the screen.
- Beats: not timed.
- Reduce Motion: not applicable.
- Do not: add a `push` trigger for `polish/**` or the integration branch (each push would bill a build); start ffmpeg on the Mac runner (frames are cut here, package 0-E); record while xcodebuild may clone simulators (always pass `-parallel-testing-enabled NO` and `id=$UDID`); touch the `release` gate or the TestFlight triggers; change `engine-tests`.
- Bugs to fix in passing:
  - `.github/workflows/native-ios.yml:100`: dispatch skips `app-build`, so compiling a branch costs a full launch check.
  - `.github/workflows/native-ios.yml:7-11`: dead `tours` option and unused `only` input; any unknown `which` runs nothing and reports success (now `only` drives `proof`).
  - `.github/workflows/native-ipa.yml:4-6`: a push to `ipa-build` ships to AltStore with no gate.
  - `.github/workflows/native-ios.yml:455` and the matching line in `native-ipa.yml`: `minOSVersion` `17.0` after the move to iOS 18.
  - `.github/workflows/native-ios.yml:119`: step name says iPad; the build is iPhone only (`project.yml:112`).
  - `.github/workflows/native-ios.yml:201-210`, `native-tours.yml:63-68`: hard-coded "iPhone SE (3rd generation)", "iPhone 16 Pro Max", "iPhone 16 Pro"; the Xcode 27 runner starts at "iPhone 18 Pro".
  - No workflow runs `LedgerTests` (every `xcodebuild test` uses `-only-testing:LedgerUITests/...`).
- Proof: the seven verification runs above, each listed in `native/design/polish/proof/stage-0/runs.txt` as `<run id> <workflow> <which/only> <result> <one line>`.
- Size: M

### 0-C1. Fast showcase launch, calm launch and a fuller showcase
- Goal: a test build reaches Home in seconds instead of five minutes, opens on a clear Home with no queued rewards, and can show chains, franchises, joint ventures, contracts and a car dealer.
- Files:
  - Create: `native/Engine/Tests/LedgerTests/ShowcaseEmpireTests.swift`
  - Change: `native/Engine/Sources/Simulation/Demo.swift`, `native/Engine/Sources/GameCore/Celebrations.swift`, `native/App/Ledger/Core/GameStore.swift`, `native/App/Ledger/Core/Online/OnlineSession.swift`
  - Delete: none
- Build:
  1. `Celebrations.swift`: add to `struct Celebration` a public memberwise init: `public init(id: Int, kind: String, title: String, detail: String, reward: String, week: Int, art: String = "", tier: Int = 1)` assigning every property. No other change.
  2. `Demo.swift`, in the `public extension GameEngine`: add `@discardableResult mutating func addShowcaseEmpire() -> [String]` (doc comment: `/// Adds a chain, a franchise, a joint venture, a volume contract and a car dealer to the showcase game; returns the parts that could not be made.`). Body:
     - `guard GameEngine.debugToolsEnabled else { return ["debug tools off"] }`; `var missing: [String] = []`.
     - `let city = state.player.cityID`.
     - Cafe: `let cafe = state.companies.first(where: { $0.type == "cafe" })?.id`. If found: `if startChain(companyID: cafe, name: "Alex Coffee") == nil { missing.append("chain") }`; `let terms = VolumeContracts.Terms(name: "Office coffee", customer: "Northgate Offices", units: 3, discount: 0.1, weeks: 13, paymentWeeks: 4, reliability: 0.95)`; `if signContract(companyID: cafe, terms: terms) == nil { missing.append("contract") }`. If not found: `missing.append("cafe")`.
     - Gym: `let gym = state.companies.first(where: { $0.type == "gym" })?.id`; `if gym == nil || startFranchise(companyID: gym!) == nil { missing.append("franchise") }` (write it with `if let` rather than `!`).
     - For each of `"cardealer"` and `"bakery"`: `if case .success(let id) = startCompany(tradeID: trade, cityID: city) { update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } } } else { missing.append(trade) }`.
     - Joint venture on the bakery: `if let bakery = state.companies.first(where: { $0.type == "bakery" })?.id { let price = jvFairPrice(companyID: bakery, pct: 30); if case .sent(let inv) = jvInvite(companyID: bakery, playerID: "pl-a", name: "Ingrid Solheim", linkKey: "pl-a", pct: 30, price: price, myLinkKeys: ["me-1"]) { if jvRespond(companyID: bakery, inviteID: inv, accept: true) != nil { missing.append("joint venture answer") } } else { missing.append("joint venture") } }`.
     - `for _ in 0..<14 { nextDay(); for m in openDecisions where m.actionID.hasPrefix("pay29") { answer(messageID: m.id, option: 0) } }` so the new companies have two weeks of figures (same loop shape as `showcase`).
     - `return missing`.
  3. `ShowcaseEmpireTests.swift` (`import XCTest`, `@testable import Simulation`, `import Businesses`, `import GameCore`), one test `testShowcaseEmpireMakesEveryPart`: `var e = try GameEngine.showcase(days: 30)`; `e.setShowcaseLevel(25)`; `XCTAssertEqual(e.addShowcaseEmpire(), [])`; `let cafe = try XCTUnwrap(e.state.companies.first { $0.type == "cafe" }?.id)`; `XCTAssertEqual(e.volumeContracts(companyID: cafe).count, 1)`; `XCTAssertNotNil(e.state.companies.first { $0.type == "cardealer" })`. Run it here: `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter ShowcaseEmpireTests`. If a part is missing, read the refusal in the engine function named above and choose the input that the engine accepts (for example a later city or a lower `pct`); do not change engine rules.
  4. `GameStore.swift`, NEW private static helpers next to `showcaseLevel` (line 242):
     - `private static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }`
     - `private static var showcaseKey: String`: `"sc-r\(has("-showcase-rich") ? 1 : 0)-b\(has("-showcase-board") ? 1 : 0)-e\(has("-showcase-empire") ? 1 : 0)-t\(showcaseTrades.joined(separator: "_"))-\(buildStamp)"` where `buildStamp` is `Int((try? FileManager.default.attributesOfItem(atPath: Bundle.main.executablePath ?? "")[.modificationDate] as? Date)??.timeIntervalSince1970 ?? 0)` (write it as a small `private static var buildStamp: Int` with a `guard let`).
     - `private static var showcaseCache: SaveStore?`: `try? SaveStore(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Ledger/ShowcaseCache", isDirectory: true))`.
  5. `GameStore.init`, replace the `if isShowcase, let e = try? GameEngine.showcase(...)` branch (lines 253-258) with a NEW `private static func makeShowcase() -> GameEngine?` called as `if isShowcase, let e = Self.makeShowcase() { engine = e }`. `makeShowcase`:
     - When `!has("-showcase-fresh")`, `let cache = showcaseCache`, `cache?.hasSave(slot: showcaseKey) == true`, `let state = try? cache!.load(slot: showcaseKey)` (written with `if let`) and `let (data, events, marketing) = try? GameEngine.loadResources()`: build `var e = GameEngine(state: state, data: data, events: events, marketing: marketing)`, `if e.state.rest["dayHist"] == nil { e.recordDay() }`, apply `showcaseLevel` with `e.setShowcaseLevel`, return `e`.
     - Otherwise: `guard var e = try? GameEngine.showcase(wealthy: has("-showcase-rich"), board: has("-showcase-board"), extraTrades: showcaseTrades) else { return nil }`. If `has("-showcase-empire")`: `e.setShowcaseLevel(max(showcaseLevel ?? 25, 20))`, then `let missing = e.addShowcaseEmpire()`, and when `missing` is not empty print `showcase empire missing: <joined>` with `print`. Save: `if let cache = showcaseCache { try? cache.save(e.state, slot: showcaseKey, summary: cache.summary(of: e.state, trades: e.data.catalog)) }`. Then apply `showcaseLevel` and return `e`.
     - Comment above `makeShowcase`: `/// The showcase game takes minutes to simulate in a debug build, so it is kept on disk per build and set of flags and read back on the next launch.`
  6. `GameStore.swift`: NEW `var isShowcaseGame: Bool { isShowcase }` next to `hasGame` (line 297).
  7. `GameStore.swift`, NEW methods in the main class body (they set `private(set)` properties, so they must be in this file), under the comment `// Test hooks: used by the launch arguments, test URLs and the hidden gallery.`:
     - `func calmDown()`: `if var e = engine { _ = e.takeCelebrations(); if let r = e.pendingReportPrompt() { e.dismissReportPrompt(r) }; engine = e }`; then `celebrationQueue = []; unlockQueue = []; rewardReveal = nil; rewardQueue = []; reportSheet = nil; dailySheet = nil; redAlerts = []; notices = []; outcomes = []; dayChip = nil`. It does not call `save()` (the showcase never saves; a real save is never calmed).
     - `func debugCelebrate(_ c: Celebration) { celebrationQueue.append(c) }`
     - `func debugAlert() -> Bool`: `guard let m = engine?.state.inbox.last(where: { $0.isAlert }) else { return false }; redAlerts.append(m); return true`.
  8. `GameStore.swift`, enum `AppRequest` (line 34): add `case world(WorldSection)` with the comment `/// World on one of its government pages.`
  9. `OnlineSession.swift`, `func start()` (line 118): first line `if ProcessInfo.processInfo.arguments.contains("-ui-signed-in"), let mock = service as? MockOnlineService { _ = try? await mock.signIn(with: .apple) }` with the comment `// Test runs: the stand-in service signs in so friends and online screens can be shown.` The rest of `start()` is unchanged (its `connect()` then adopts the mock account).
- Beats: not timed.
- Reduce Motion: not applicable.
- Do not: cache anything when `-showcase` is absent; apply `-ui-calm` inside `init` (the runner in 0-C2 calls `calmDown()` after Home appears); write the cache into `Ledger/Saves` (that directory is the player's); change `GameEngine.showcase` itself or any engine rule; let `addShowcaseEmpire` run outside debug tools.
- Bugs to fix in passing:
  - `native/App/LedgerUITests/TourCase.swift:34` and `ScreenShotsTests.swift:61` (wait side fixed in 0-F): the showcase game is simulated again on every launch, about 300 s each in Debug, eight times per screenshot run.
  - `origin/screens:NOTE-stuck-D.txt`: the showcase builds 120 days of celebrations that are never taken, so a queue of Claim popups covers Home for over 333 s (`GameStore.refreshPending` at `GameStore.swift:531`, called from `CompaniesView.swift:51`). `calmDown()` empties it.
  - `ScreenShotsApps.swift:194` (H07 friends skipped): the stand-in online service is never signed in, so `profile-add-friend` never shows.
- Proof:
  - Here: `swift test --filter ShowcaseEmpireTests` passes.
  - CI, `which=screens`: `NOTE-launch-B` shows Home within 420 s; `NOTE-launch-C` to `NOTE-launch-H` each show Home in under 60 s; no `NOTE-stuck-*`; `D01` to `D11` (Bank, Stats, Insurance, Market, Luxury) present.
- Size: M

### 0-C2. Test hooks: open, fire, slow, force Reduce Motion
- Goal: any screen and any current game moment can be put on screen on demand, at any speed, with Reduce Motion on or off, so CI can film it.
- Files:
  - Create: `native/App/Ledger/Core/TestHooks.swift`, `native/App/Ledger/Core/TestHookRunner.swift`, `native/App/Ledger/Design/ReduceMotionSource.swift`
  - Change: `native/App/Ledger/LedgerApp.swift`, `native/App/Ledger/Features/Root/RootView.swift`, `native/App/Ledger/Design/Motion.swift`, `native/App/Ledger/Design/Celebration.swift`, `native/App/Ledger/Features/World/WorldApp.swift`, and the line `@Environment(\.accessibilityReduceMotion) private var reduceMotion` in each of these 48 files (one mechanical replacement): `Design/AnimatedArt.swift`, `Design/AppLaunchSplash.swift`, `Design/ButtonSystem.swift`, `Design/Celebration.swift`, `Design/CenterSheet.swift`, `Design/CoachMarks.swift`, `Design/Components.swift`, `Design/CountedFigure.swift`, `Design/GuideMarks.swift`, `Design/HeldValue.swift`, `Design/LedgerSlider.swift`, `Design/LiveSparkline.swift`, `Design/Motion.swift`, `Design/MotionFinance.swift`, `Design/NewLook.swift`, `Design/NewMarker.swift`, `Design/OrgMotion.swift`, `Design/PopupHost.swift`, `Design/PopupSystem.swift`, `Design/SegmentPager.swift`, `Design/SystemKit.swift`, `Design/UnlockKit.swift`, `Features/Companies/CompaniesView.swift`, `Features/Companies/GrowthBrandResearch.swift`, `Features/Companies/HireOnePage.swift`, `Features/Goals/GoalsApp.swift`, `Features/Goals/GoalsFeed.swift`, `Features/Home/HomeInsights.swift`, `Features/Home/NextDayDock.swift`, `Features/Inbox/InboxView.swift`, `Features/Online/AdminApp.swift`, `Features/Online/AdminScreen.swift`, `Features/Online/LinkRewardBanner.swift`, `Features/Phone/BankLoanDetail.swift`, `Features/Phone/MarketplaceListing.swift`, `Features/Phone/PhoneAppScreen.swift`, `Features/Reports/DayCloseView.swift`, `Features/Reports/MorningBriefing.swift`, `Features/Reports/ReportPrompt.swift`, `Features/Reports/WeekReportShell.swift`, `Features/Root/CompanyRouteDestinations.swift`, `Features/Root/GameOverView.swift`, `Features/Root/RootView.swift`, `Features/Store/BoxView.swift`, `Features/Store/CabinetView.swift`, `Features/Store/LootReveal.swift`, `Features/Store/StoreFx.swift`, `Features/World/CivicHoldButton.swift` (all under `native/App/Ledger/`)
  - Delete: none
- Build:
  1. `ReduceMotionSource.swift` (NEW): `private struct LedgerReduceMotionKey: EnvironmentKey { static let defaultValue: Bool = UIAccessibility.isReduceMotionEnabled }`; `extension EnvironmentValues { var ledgerReduceMotion: Bool { get { self[LedgerReduceMotionKey.self] } set { self[LedgerReduceMotionKey.self] = newValue } } }`; `struct ReduceMotionSource: ViewModifier` with `@Environment(\.accessibilityReduceMotion) private var system` and `body(content:)` returning `content.environment(\.ledgerReduceMotion, TestHooks.shared.reduceMotion ?? system)`. Top comment: `/// The Reduce Motion value every view reads: the system setting, unless a test or the gallery forces it.` This is the only file that reads `\.accessibilityReduceMotion`.
  2. Replace, in each of the 48 files listed, `@Environment(\.accessibilityReduceMotion) private var reduceMotion` with `@Environment(\.ledgerReduceMotion) private var reduceMotion`. Command: `grep -rl 'accessibilityReduceMotion) private var reduceMotion' native/App/Ledger | xargs sed -i 's/@Environment(\\.accessibilityReduceMotion) private var reduceMotion/@Environment(\\.ledgerReduceMotion) private var reduceMotion/'`. Afterwards `grep -rn accessibilityReduceMotion native/App/Ledger` must list only `ReduceMotionSource.swift`.
  3. `TestHooks.swift` (NEW): `@MainActor @Observable final class TestHooks` with `static let shared = TestHooks()`. Stored properties, all read once from `ProcessInfo.processInfo.arguments` in `init` (index lookup, same style as `GameStore.showcaseLevel`):
     - `var slow: Double`: value after `-ui-slow`, clamped to 1...20, default 1.
     - `var reduceMotion: Bool?`: `-ui-reduce-motion YES` gives `true`, `NO` gives `false`, absent gives `nil`.
     - `let openRoute: String?`: value after `-ui-open`.
     - `let launchEvent: String?`: value after `-ui-event`.
     - `let eventDelay: Double`: value after `-ui-event-delay`, default 2.0.
     - `let calm: Bool`: `-ui-calm` present.
     - `var showGameOver: Bool`: `-showcase-gameover` present (moved here from `RootView`).
     - `var gallerySection: String?`: set by the `gallery:<section>` route.
     - `let urlsAllowed: Bool`: arguments contain `-showcase`.
     - `static var galleryAllowed: Bool`: `true` in `#if DEBUG`, otherwise `Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"` (TestFlight).
     - `func applyWindowSpeed()`: for every `UIWindow` of every `UIWindowScene` in `UIApplication.shared.connectedScenes`, set `layer.speed = Float(1 / slow)`.
     - Top comment: `/// Switches that let a test, or the hidden gallery, open a screen, fire an event, slow animation or force Reduce Motion.`
  4. `Motion.swift`: add `static func sleep(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * TestHooks.shared.slow * 1_000_000_000)) }` and `static func elapsed(_ now: Date, since start: Date) -> Double { now.timeIntervalSince(start) / TestHooks.shared.slow }`, each with a one-line comment (`/// A choreography pause that the slow-motion switch stretches.` and `/// Seconds of animation time, which the slow-motion switch stretches.`). Mark both `@MainActor`. Every later stage uses these two for every timed beat instead of `Task.sleep` and `timeline.date.timeIntervalSince`.
  5. `Celebration.swift`: in `ConfettiBurst.body` use `Motion.elapsed(timeline.date, since: start)` instead of `timeline.date.timeIntervalSince(start)` and `await Motion.sleep(ConfettiPiece.duration + 0.1)` instead of the `Task.sleep`; in `FullScreenCelebration.task` replace both `Task.sleep` calls with `await Motion.sleep(0.45)` and `await Motion.sleep(1.5)`. This makes the trophy moment the stage-0 proof subject for the slow switch.
  6. `TestHookRunner.swift` (NEW), `@MainActor enum TestHookRunner`:
     - `enum TestEvent: String, CaseIterable` with cases and raw values: `day = "day"`, `week = "week"`, `trophy = "celebration.trophy"`, `milestone = "celebration.milestone"`, `goal = "celebration.goal"`, `toastGood = "toast.good"`, `toastWarn = "toast.warn"`, `unlock = "unlock"`, `reward = "reward"`, `alert = "alert"`, `gameOver = "gameOver"`. Property `var changesGame: Bool` true for `day`, `week`, `alert`, `reward`. Comment above the enum: `/// Every moment a test or the gallery can fire. Each stage that adds a moment adds its case here.`
     - `static func fire(_ event: TestEvent, store: GameStore) -> Bool` (returns false when nothing could be shown):
       - `day`: `store.nextDay()`.
       - `week`: `_ = store.act { (e: inout GameEngine) -> Void in while e.state.day < 6 { _ = e.nextDay() } }`, then `store.nextDay()` (the closing day plays with its real week report).
       - `trophy`: `store.debugCelebrate(Celebration(id: -9001, kind: "trophy", title: "First million", detail: "Your net worth passed one million.", reward: "+250 gold", week: store.engine?.state.week ?? 0))`.
       - `milestone`: `Celebration(id: -9002, kind: "milestone", title: "Net worth 10 million", detail: "Ten million to your name.", reward: "+500 gold", week: ..., art: "milestone.networth")`.
       - `goal`: `Celebration(id: -9003, kind: "goal", title: "Hire a manager", detail: "Your first manager runs a company for you.", reward: "+40 XP", week: ...)`.
       - `toastGood`: `store.tell("Payment received", "£12,400 from Northgate Offices.", tone: "good")`. `toastWarn`: `store.tell("Cash is low", "Your cash covers four days of costs.", tone: "warn")`.
       - `unlock`: `store.unlockQueue.append(UnlockPrompt(id: "test.unlock", companyID: 0, featureID: "auctions", title: "Auctions", line: "Sell your artifacts.", target: ""))`.
       - `reward`: `guard let item = Unlockable(itemID: "outfit.blazer") else { return false }; store.showRewards("Sent to you", [item])`.
       - `alert`: `return store.debugAlert()`.
       - `gameOver`: `TestHooks.shared.showGameOver = true`.
     - `static func open(_ route: String, store: GameStore, ent: Entitlements) -> Bool`. Grammar (split on `:`):
       - `home`, `store`, `group`, `startups`, `phone`: `store.selectTab(.company)`, `.custom`, `.group`, `.projects`, `.phone`.
       - `app:<PhoneApp raw value>` (for example `app:bank`, `app:auctions`, `app:admin`): `store.selectTab(.phone)` then `store.openApp(app)`.
       - `world:<donate|election|president|record|shadow>`: map the word to `WorldSection`; `store.selectTab(.phone)`; `store.openApp(.world, request: .world(section))`.
       - `company:<trade id>[:<CompanySection case name>]` (for example `company:cafe:customers`, `company:cardealer:salesMarket`): find the first company in `store.engine!.state.companies` with `$0.type == trade && $0.status.isLive`; `store.selectTab(.company)`; `store.openCompany(id, section: CompanySection(key: name))`.
       - `hire:<trade id>`: same lookup, `store.selectTab(.company)`, `store.openHire(companyID: id)`.
       - `entity:<index>[:<overview|boardroom|money>]`: `let list = GroupEntities.cached(store) ?? GroupEntities.build(e)`; `store.selectTab(.group)`; `store.push(.entity(list[index].id, GroupSection.from(key: section ?? "overview")))`.
       - `newCompany`, `market`, `suppliers`, `cabinet`, `customise`, `seasonPass`: `store.push(.newCompany)`, `store.push(.market)`, `store.push(.suppliers)`, `store.push(.cabinet)`, `store.push(.customise)`, `store.push(.seasonPass)`, each on the current tab.
       - `paywall`: `ent.paywall = PaywallRequest(title: "Ledger Pro", feature: nil)`.
       - `gallery[:<section id>]`: `TestHooks.shared.gallerySection = section`; `store.selectTab(.phone)`; `store.push(.gallery)` (`NavRoute.gallery` is added by 0-D; until 0-D lands, this case returns false).
       - `gameOver`: `TestHooks.shared.showGameOver = true`.
       - Anything else: return false.
     - `static func runLaunchHooks(store: GameStore, ent: Entitlements) async`: return at once when `TestHooks.shared.urlsAllowed` is false. `TestHooks.shared.applyWindowSpeed()`. When `calm`: `store.calmDown()`, `await Motion.sleep(3 / TestHooks.shared.slow)`, `store.calmDown()` again (the second call catches `refreshPending` from `CompaniesView.onAppear`). When `openRoute` is set: `_ = open(route, ...)`. When `launchEvent` maps to a `TestEvent`: `try? await Task.sleep(nanoseconds: UInt64(TestHooks.shared.eventDelay * 1e9))` (real seconds, not stretched), then `_ = fire(event, store: store)`.
     - `static func handle(_ url: URL, store: GameStore, ent: Entitlements) -> Bool`: return false unless `TestHooks.shared.urlsAllowed` and `url.scheme == "ledger"` and `url.host == "test"`. Read the query items: path `/open` with `route=`; `/event` with `name=`; `/slow` with `factor=` (sets `TestHooks.shared.slow`, clamps 1...20, calls `applyWindowSpeed()`); `/reduce` with `motion=on|off|system` (sets `reduceMotion` to `true`, `false`, `nil`); `/calm` (calls `store.calmDown()`). Return true for every `ledger://test/...` URL, handled or not.
  7. `LedgerApp.swift`: remove the `if ProcessInfo.processInfo.arguments.contains("-popupGallery") { PopupGallery()... } else {` branch and its closing brace, so `RootView()` is always the window content (the popup gallery moves into the in-game gallery in 0-D, and `-popupGallery` becomes an alias in step 9). Add `.modifier(ReduceMotionSource())` directly after `RootView()`. Change `.onOpenURL { url in if online.receive(url: url) { store.openApp(.profile) } }` to `.onOpenURL { url in if TestHookRunner.handle(url, store: store, ent: entitlements) { return }; if online.receive(url: url) { store.openApp(.profile) } }`.
  8. `RootView.swift`: delete `private static let showsGameOver` and read `TestHooks.shared.showGameOver` in its place (line 23). Add `let slow: Double = TestHooks.shared.slow` as the first line of `RootView.body` (read on the main actor, so the closure captures a plain value), and, as the first modifier after `.background(...)`: `.transaction { t in if slow > 1, let a = t.animation { t.animation = a.speed(1 / slow) } }` with the comment `// The slow-motion switch stretches every SwiftUI animation; window layers are slowed for UIKit pushes and sheets.`. In `GameShell.body` add `.task { await TestHookRunner.runLaunchHooks(store: store, ent: ent) }` and the property `@Environment(Entitlements.self) private var ent`.
  9. `TestHooks.init`: when the arguments contain `-popupGallery` and no `-ui-open`, set `openRoute = "gallery:popups"`; when they contain `-gallery` and no `-ui-open`, set `openRoute = "gallery"`. Like every launch hook, these act only together with `-showcase` (`runLaunchHooks` returns at once without it). Outside the showcase the gallery is reached only by the Settings entry made in 0-D.
  10. `WorldApp.swift`: on the `Group` in `WorldApp.body` add `.task { if case .world(let p)? = store.appRequest { page = p } }` and `.onChange(of: store.appRequest) { _, r in if case .world(let p)? = r { page = p } }`.
- Beats: none of its own. The slow factor stretches every beat of every later stage: an animation of `d` ms plays in `d x slow` ms.
- Reduce Motion: `-ui-reduce-motion YES` makes every view that reads `reduceMotion` take its Reduce Motion path; `NO` forces full motion on a simulator that has Reduce Motion on.
- Do not: read `UIAccessibility.isReduceMotionEnabled` anywhere except as the env default; accept test URLs or `-ui-event` without `-showcase` (a player could otherwise fire game changes); stretch `-ui-event-delay` by the slow factor (tests rely on real seconds); add a second argument parser (one `TestHooks` holds all); call `TestHookRunner` from views other than `GameShell`, `LedgerApp` and the gallery.
- Bugs to fix in passing:
  - `native/App/Ledger/LedgerApp.swift:45-46`: `-popupGallery` replaces the whole app with a store-less screen that no test launches.
  - No hook exists to open a named screen, fire an event, slow animation or force Reduce Motion (map report section 7).
- Proof (in the stage-0 `which=proof` batch, package 0-E films them):
  - `testF03_Trophy` strip: at `-ui-slow 4` the Claim button appears in the frame labelled about 1,950 ms (real time), not before 1,800 ms.
  - `testF05_TrophyReduced` strip: with `-ui-reduce-motion YES` the compact trophy card (not the full-screen black stage) appears and no confetti pieces are drawn in any frame.
  - `testF07_OpenWorldElection`: the first frame after the URL shows the Election page heading.
- Size: L

### 0-D. Hidden gallery
- Goal: the owner, and CI, can play every moment, haptic and sound of the game on demand from one hidden screen, at normal speed or in slow motion.
- Files:
  - Create: `native/App/Ledger/Features/Gallery/GalleryScreen.swift`, `native/App/Ledger/Features/Gallery/GalleryCatalog.swift`, `native/App/Ledger/Features/Gallery/GalleryPopups.swift`
  - Change: `native/App/Ledger/Design/NavigationRoutes.swift`, `native/App/Ledger/Features/Root/CompanyRouteDestinations.swift`, `native/App/Ledger/Features/Phone/SettingsView.swift`, `native/App/Ledger/Design/SoundCues.swift`
  - Delete: `native/App/Ledger/Design/PopupGallery.swift` (its content moves to `GalleryPopups.swift`)
- Build:
  1. `NavigationRoutes.swift`: add `case gallery` to `NavRoute` (comment `/// The hidden gallery of every moment, haptic and sound.`) and `case .gallery: return "gallery"` to `key`.
  2. `CompanyRouteDestinations.swift`: add `case .gallery: GalleryScreen()` to the switch in `CompanyRouteDestination.body`. In `ZoomSource.body` and `ZoomDestination.body` (lines 85 and 106) remove `#available(iOS 18.0, *), ` from the two `if` conditions (decision 0.1, one code path); keep `ZoomSwitch.on` (stage 2 removes it).
  3. `GalleryCatalog.swift` (NEW): `struct GalleryEntry: Identifiable { let id: String; let title: String; let note: String; let changesGame: Bool; let run: @MainActor (GameStore, Entitlements) -> Void }` and `struct GallerySection: Identifiable { let id: String; let title: String; let entries: [GalleryEntry] }`. `@MainActor enum GalleryCatalog { static var sections: [GallerySection] }` returning, in this order:
     - `popups` "Popups": `gallery-compact-buy` "Compact: buy", `gallery-compact-hold` "Compact: let go", `gallery-medium` "Medium: supplier", `gallery-detail` "Detail: acquisition". These set state inside `GalleryPopups` (step 5), so their `run` closures post `GalleryPopups.request = <id>` (a NEW `@Observable` single-value holder in `GalleryPopups.swift`).
     - `events` "Moments": one entry per `TestHookRunner.TestEvent.allCases`, id `gallery-event-<rawValue>`, title from the raw value with the dot read as a space (`celebration.trophy` reads "Celebration trophy"), `changesGame: event.changesGame`, `run: { s, _ in _ = TestHookRunner.fire(event, store: s) }`.
     - `haptics` "Haptics": `gallery-haptic-nextDay` "Next day" `Haptics.nextDay()`, `countDone` "Count done" `Haptics.countDone()`, `goalDone` "Goal done" `Haptics.goalDone()`, `option` "Option" `Haptics.option()`, `cashWarning` "Cash warning" `Haptics.cashWarning()`, `tap` "Tap" `Haptics.tap()`, `choose` "Choose" `Haptics.choose()`, `success` "Success" `Haptics.success()`, `warning` "Warning" `Haptics.warning()`, `failure` "Failure" `Haptics.failure()`.
     - `sounds` "Sounds": one entry per `SoundCue` case (`dayClose`, `weekReport`, `goal`, `paymentOut`, `record`, `unlock`, `warning`), id `gallery-sound-<case>`, `run: { _, _ in SoundCues.preview(cue) }`.
     - `motion` "Motion": `gallery-motion-confetti` "Confetti burst" (shows `ConfettiBurst()` in a 340 by 300 frame for `ConfettiPiece.duration`), `gallery-motion-move` "Move spring", `gallery-motion-quick` "Quick ease", `gallery-motion-reveal` "Reveal", `gallery-motion-size` "Size spring" (each slides a 44 pt `Theme.gold` rounded square 160 pt right and back with `Motion.moveAnimation`, `Motion.quickAnimation`, `Motion.revealAnimation`, `Motion.sizeAnimation`), `gallery-motion-count` "Counted figure" (a `CountedFigure` from 0 to 48,000 with `duration: 0.9`).
     - `screens` "Screens": one entry per route string, id `gallery-open-<route with : as ->`: `home`, `phone`, `app:bank`, `app:market`, `app:auctions`, `world:election`, `world:president`, `world:donate`, `world:record`, `company:cafe`, `company:cafe:customers`, `company:cardealer:salesMarket`, `entity:0:boardroom`, `paywall`, `gameOver`; `run: { s, ent in _ = TestHookRunner.open(route, store: s, ent: ent) }`.
     - Comment above `sections`: `/// Each stage that adds a moment, haptic or sound adds its entry here, so the gallery always plays everything.`
  4. `GalleryScreen.swift` (NEW) `struct GalleryScreen: View`, `@EnvironmentObject var store: GameStore`, `@Environment(Entitlements.self) private var ent`, `@State private var section: String`, initialised from `TestHooks.shared.gallerySection ?? "events"`. Layout, top to bottom, inside `ScrollView` with `.padding(.horizontal, Theme.Space.page)`:
     - No title row of its own: the title comes from `.appScreen` (below).
     - Controls card: "Slow motion" with a `SegmentedPill` (`Design`, as used in `WorldTabBar`) over `[1, 2, 4, 10]`, labels `1x`, `2x`, `4x`, `10x`, identifier `gallery-slow-<n>`, bound to `TestHooks.shared.slow` (on change call `TestHooks.shared.applyWindowSpeed()`); "Reduce Motion" with a `SegmentedPill` over `System`, `On`, `Off`, identifier `gallery-reduce-<word>`, bound to `TestHooks.shared.reduceMotion` (`nil`, `true`, `false`).
     - Section strip: a `SegmentedPill` over `GalleryCatalog.sections`, identifier `gallery-section-<id>`.
     - Entries of the chosen section: one full-width `Button` per entry with `SecondaryButtonStyle(fullWidth: true)`, `.accessibilityIdentifier(entry.id)`, title and, under it, `entry.note` in caption style. When `entry.changesGame && !store.isShowcaseGame` the button is disabled and its note reads `Plays in the showcase game only.`
     - Empty state: when `store.engine == nil` show `EmptyState(glyph: Glyph.info, title: "Start or load a game to use the gallery")` (`Design/SystemKit.swift:239`, the other parameters have defaults).
     - Wrap with `.appScreen(title: "Gallery", subtitle: "Every moment, haptic and sound", tab: .phone)` (`Design/NewLook.swift:452`, the same modifier `CompanyRouteDestination` uses for `.seasonPass`) and `.accessibilityIdentifier("gallery-screen")`.
     - Attach `GalleryPopups()` as `.background(GalleryPopups())` so its popups have a host.
  5. `GalleryPopups.swift` (NEW): move `PopupGallery`'s state (`pending`, `medium`, `detail`), its `.confirmAction`, both `.centerSheet` calls, `mediumBody` and `detailBody` unchanged into `struct GalleryPopups: View` whose body is `Color.clear` with those modifiers; it watches `GalleryPopupRequest.shared.id` (NEW `@MainActor @Observable final class GalleryPopupRequest { static let shared = GalleryPopupRequest(); var id: String? }`) and opens the matching popup, then sets `id = nil`. Drop `PopupGallery`'s eight sample rows (they existed only to sit behind the popup).
  6. `SoundCues.swift`: add `static func preview(_ cue: SoundCue)` that does what `play` does without the `guard enabled` line (comment: `/// Plays a cue even with sounds off, for the gallery.`).
  7. `SettingsView.swift`, the `Version` row (line 152): add `.onTapGesture(count: 5) { if TestHooks.galleryAllowed && !embedded { Haptics.tap(); store.push(.gallery) } }` before the `#if DEBUG` long-press. Comment: `// Five taps on the version open the hidden gallery in debug and TestFlight builds.`
- Beats: each entry plays its own existing beats; the slow switch multiplies them all.
- Reduce Motion: the "Reduce Motion" control forces either path for every entry; with "System" the phone's setting applies.
- Do not: let any `changesGame` entry run on a real save; add the gallery to the Phone grid or any visible menu; put new visual styling here (it uses existing components until stage 1 restyles every screen); keep `PopupGallery.swift` or the `-popupGallery` replacement window.
- Bugs to fix in passing: `native/App/Ledger/Design/PopupGallery.swift`: ready-made popup showcase that no test launches and that runs without a game.
- Proof:
  - Screenshot `L01-gallery` (package 0-F, launch `-ui-open gallery`): title, both controls, the section strip with six sections, Moments entries.
  - Screenshot `L02-gallery-popups` (`-ui-open gallery:popups`): the four popup buttons.
  - Filmstrip `testF06_GallerySlowConfetti`: confetti from `gallery-motion-confetti` at 1x and then at 4x; the 4x half spans four times as many frames.
  - Owner checklist on TestFlight: five taps on Version open the gallery; every haptic row is felt; every sound row is heard with the ringer on.
- Size: M

### 0-E. Filmstrip pipeline
- Goal: every animation of every later stage can be inspected frame by frame from here, without a Mac.
- Files:
  - Create: `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`, `native/tools/filmstrip.sh`, `native/design/polish/proof/stage-0/runs.txt`
  - Change: none
  - Delete: none
- Build:
  1. `FilmTests.swift`: `final class FilmTests: XCTestCase`. Shared helpers:
     - `var app: XCUIApplication!`
     - `func launch(_ extra: [String])`: `app = XCUIApplication(); app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm"] + extra; app.launch()`; then wait for Home: up to 420 s for `app.buttons["next-day"]` or `app.staticTexts["Net worth"]` (poll every 1 s); `XCTFail("Home not shown")` when it never shows. (`ScreenShotsTests.showcaseArguments` is `static`; it already carries every `firstRun` flag, `-showcase`, `-showcase-rich`, `-showcase-board`, `-showcase-gold`, `-showcase-level 25`.)
     - `func url(_ s: String)`: `app.open(URL(string: "ledger://test/" + s)!)`; then if `XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]` exists within 2 s, tap it.
     - `func hold(_ seconds: Double)`: `Thread.sleep(forTimeInterval: seconds)`.
     - Every clip method: `launch([...])`, `hold(1.5)` (a still lead-in), the trigger, then `hold(window)` and return. The test ends exactly `window` seconds after the trigger, which is how `filmstrip.sh` finds the clip (it takes the last `window + 1` seconds of the video).
  2. Clip methods (window seconds in brackets, all with `-ui-slow 4` unless stated):
     - `testF00_Warm`: `launch([])` only (builds the showcase cache; not filmed).
     - `testF01_DayTurn` [8]: `url("event?name=day")`.
     - `testF02_WeekClose` [10]: `url("event?name=week")`.
     - `testF03_Trophy` [10]: `url("event?name=celebration.trophy")`.
     - `testF04_TabSwitch` [6]: tap `app.buttons["tab-Group"]`, `hold(2.5)`, tap `app.buttons["tab-Home"]`.
     - `testF05_TrophyReduced` [6]: launch with `-ui-reduce-motion YES`, `url("event?name=celebration.trophy")`.
     - `testF06_GallerySlowConfetti` [12], launched with `-ui-slow 1 -ui-open gallery:motion`: tap `gallery-motion-confetti`, `hold(2.5)`, tap `gallery-slow-4`, tap `gallery-motion-confetti`.
     - `testF07_OpenWorldElection` [4]: `url("open?route=world:election")`.
  3. `film-list.txt`: first line comment `# FilmTests method, window seconds, slow factor. The proof job films every line; filmstrip.sh reads the same file.` Then one line per filmed clip: `testF01_DayTurn 8 4`, `testF02_WeekClose 10 4`, `testF03_Trophy 10 4`, `testF04_TabSwitch 6 4`, `testF05_TrophyReduced 6 4`, `testF06_GallerySlowConfetti 12 1`, `testF07_OpenWorldElection 4 4`. Later stages append their clips and remove none of these until stage 10.
  4. `filmstrip.sh <run-id> <out-dir> [clip ...]` (bash, `set -euo pipefail`, first comment `# Downloads a proof run's videos and cuts them into labelled frame strips for review here.`):
     - `R=vaperboy/ledger`; `ID=$(gh api repos/$R/actions/runs/$1/artifacts --jq '.artifacts[] | select(.name=="filmstrips") | .id')`; exit 1 with `no filmstrips artifact in run $1` when empty.
     - `W=$(mktemp -d)`; `gh api repos/$R/actions/artifacts/$ID/zip > "$W/film.zip"`; `unzip -q "$W/film.zip" -d "$W/film"`.
     - For each line of `$W/film/film-list.txt` (skip `#` lines; when clip names are given, only those): `M W S` = method, window, slow. Skip with a message when `$W/film/$M.mp4` is missing.
     - `ffmpeg -loglevel error -sseof -$((W + 1)) -i "$W/film/$M.mp4" -vf "fps=12,scale=300:-2,drawtext=fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf:text='%{eif\:n*1000/(12*$S)\:d} ms':x=8:y=8:fontsize=20:fontcolor=white:box=1:boxcolor=black@0.6,tile=8x3:padding=4:color=black" -q:v 4 "$2/$M-%02d.jpg"`.
     - Each sheet holds 24 frames; with slow 4 a frame is 20.8 ms of real time and a sheet 500 ms; with slow 1 a frame is 83 ms and a sheet 2 s. The label is real (unslowed) time since the start of the cut.
     - Also copy `$W/film/$M.tail.txt` to `$2/$M.log.txt`. Print the list of written files. Remove `$W` at the end.
     - `chmod +x`. Run it with `out-dir` = `native/design/polish/proof/stage-<N>` for kept proof, or a scratch directory for a look.
  5. `native/design/polish/proof/stage-0/runs.txt`: one line per CI run of this stage, `<run id> <workflow> <which or only> <result> <one line>`; the lead appends a line after each run.
- Beats (`testF03_Trophy`, real time from the trigger, as recorded today; the strip must show these):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | Black stage at 82% fades in, confetti starts at 42% height | none | none |
  | 0 to 320 | Badge scales 0.6 to 1 on `Motion.moveAnimation` | none | none |
  | 450 | Kicker, title, detail and reward fade in over 600 ms | `Haptics.play(.success)` | none |
  | 950 | Reward figure starts counting (`CountedFigure`, 0.9 s, 0.5 s delay) | none | none |
  | 1,950 | Claim button fades in over 220 ms | none | none |
  | 1,900 to 2,000 | Confetti gone (`ConfettiPiece.duration` 1.9 s) | none | none |

- Reduce Motion: `testF05_TrophyReduced` is the Reduce Motion clip for the trophy; every later stage adds a `-ui-reduce-motion YES` clip for each moment it builds.
- Do not: install ffmpeg on the Mac runner; trim videos on CI; commit the `.mp4` files (only the JPEG sheets go into `proof/`); read the `screens` branch for film; keep sheets wider than 8 frames (they become unreadable in the Read tool).
- Bugs to fix in passing: none in these files (all new). The map gap "no video recording anywhere" (`map/ci-verification.md` section 6) closes here.
- Proof: `native/tools/filmstrip.sh <proof run id> native/design/polish/proof/stage-0` writes `testF01_DayTurn-01.jpg` onward; open `testF03_Trophy-01.jpg` to `-04.jpg` with the Read tool and confirm the beats table; open `testF05_TrophyReduced-01.jpg` and confirm no full-screen black stage and no confetti; open `testF06_GallerySlowConfetti-*.jpg` and confirm the second burst spans about four times as many frames as the first.
- Size: M

### 0-F. Screenshot runs: wait, popups, new coverage, tour fix
- Goal: one screenshot run shows every main screen, including the ones never shot before, without losing sets to slow launches or reward popups.
- Files:
  - Create: `native/App/LedgerUITests/ScreenShotsMore.swift`
  - Change: `native/App/LedgerUITests/ScreenShotsTests.swift`, `native/App/LedgerUITests/TourCase.swift`, `native/App/LedgerUITests/FeatureToursKit.swift`, `native/App/LedgerUITests/FeatureToursTests.swift`
  - Delete: none
- Build:
  1. `ScreenShotsTests.swift`:
     - `showcaseArguments` (line 13): append `"-ui-calm"` after `"25"`.
     - NEW `static func extraArguments(for letter: String) -> [String]`: `"I"` gives `["-ui-signed-in", "-mock-admin"]`; `"J"` gives `["-showcase-empire"]`; `"K"` gives `["-showcase-gameover"]`; `"L"` gives `["-ui-open", "gallery"]`; anything else `[]`.
     - `setUp` (line 44): `app.launchArguments = fresh ? [] : Self.showcaseArguments + Self.extraArguments(for: test)`.
     - `launchWait` (line 61): `420`. Comment above it: `// The first launch of a run simulates the showcase game (about 300 s in a debug build); later launches read it back in seconds.`
  2. `ScreenShotsMore.swift` (NEW), `extension ScreenShotsTests` with four methods, using only the helpers that exist in `ScreenShotsTests.swift` and `ScreenShotsApps.swift` (`screen`, `page`, `popup`, `phoneApp`, `openApp`, `seekText`, `seekID`, `tapID`, `ok`, `when`, `act`, `clearPopups`, `has`):
     - `testI_WorldAndOnline` (`letter = "I"`): for each of `election`, `president`, `donate`, `record`: `screen("world-" + page) { app.open(URL(string: "ledger://test/open?route=world:" + page)!); return ok(has("world-app", wait: 4), "the World app did not open") }`. Then `page("profile-friends") { guard openApp("Profile") == nil else { return "the Profile app did not open" }; return ok(seekID("profile-add-friend"), "no profile-add-friend link") }`. Then `phoneApp("Auctions", "app-auctions")`, `page("auctions-item") { inApp("no auction lot") { seek { (h: Hit) -> Bool in h.type == .button && h.id.hasPrefix("auction-") } } }` (lot buttons are `auction-<id>`, `AuctionsApp.swift:242`), and `phoneApp("Admin", "app-admin")`. Note: in the Home wait of set I, `reachHome` runs before the World URLs, so `world-app` is the first screen opened by URL.
     - `testJ_Empire` (`letter = "J"`): `screen("chain") { app.open(URL(string: "ledger://test/open?route=company:cafe")!); return ok(seekText("Open the chain"), "no chain card on the cafe") }`, `screen("franchise") { app.open(URL(string: "ledger://test/open?route=company:gym")!); return ok(seekText("Franchis"), "no franchise entry on the gym") }`, `screen("joint-venture") { app.open(URL(string: "ledger://test/open?route=company:bakery")!); return ok(seekText("Partners"), "no partners card on the bakery") }` (the card sits on the company page, `CompanyDetailView.swift:131`), `screen("contracts") { app.open(URL(string: "ledger://test/open?route=company:cafe:customers")!); return ok(seekText("Office coffee"), "no contract on the cafe") }`, `screen("car-dealer") { app.open(URL(string: "ledger://test/open?route=company:cardealer:salesMarket")!); return nil }`. Before each `app.open`, call `clearPopups()` and `_ = tapBack()` until no Back button is found (at most 4 times) so each opens from Home.
     - `testK_GameOver` (`letter = "K"`): `screen("game-over", settle: 3) { ok(onScreenText("The ledger is closed") || has("game-over-start", wait: 6), "the game over screen did not show") }` (heading at `GameOverView.swift:28`, button id at `:60`), then `lower("game-over-lower", on: true, why: "")`. In `setUp`, set K's launch wait the same as the others (the game-over flag does not change the showcase cache key).
     - `testL_GalleryAndPaywall` (`letter = "L"`): `screen("gallery") { ok(has("gallery-screen", wait: 6), "the gallery did not open") }`, `screen("gallery-popups") { ok(tapID("gallery-section-popups", wait: 2), "no Popups section") }`, `popup("paywall") { app.open(URL(string: "ledger://test/open?route=paywall")!); return nil }`.
  3. `TourCase.swift:34`: default `seconds` from `20` to `420`. Add the comment `// The first launch builds the showcase game; the wait ends as soon as Home shows.` Do not add `-ui-calm` to `TourCase`: its subclasses `PopupShotsTests`, `CompanyBatchTourCase` and `FinanceTourCase` shoot the launch celebration and reports.
  4. `FeatureToursKit.swift:120`: `Date().addingTimeInterval(30)` becomes `Date().addingTimeInterval(420)`, and the fail text `"no 'Net worth' text 30 s after launch"` becomes `"no 'Net worth' text 420 s after launch"`. Add `"-ui-calm"` to its `app.launchArguments` (line 117).
  5. `FeatureToursTests.swift:108` and `:251`: replace `"Competition"` with `"Reviews"` (the tile id is `phone-app-\(app.title)`, `PhoneAppScreen.swift:39`, and `.competition` is titled "Reviews", `PhoneApps.swift:31`).
  6. Fix any iOS 27 query failure handed over by 0-B from the one-tour run in `FeatureToursKit.swift` (only queries; never app code).
- Beats: not timed.
- Reduce Motion: not applicable.
- Do not: add `-ui-calm` to `PopupShotsTests` (it shoots the launch celebration); add per-screen `sleep` beyond the existing `settle` values; shoot by coordinates; change the shot names of sets A to H (the App Store listing uses `full/` names).
- Bugs to fix in passing:
  - `native/App/LedgerUITests/ScreenShotsTests.swift:61`: 300 s cap, hit by set D.
  - `origin/screens:NOTE-stuck-D.txt`: set D lost to a Claim popup (with 0-C1's `calmDown`).
  - `native/App/LedgerUITests/TourCase.swift:34`: 20 s Home wait, shorter than a cold showcase launch.
  - `native/App/LedgerUITests/FeatureToursKit.swift:120`: 30 s Home wait, same.
  - `native/App/LedgerUITests/FeatureToursTests.swift:108` and `:251`: `phone-app-Competition` never exists.
  - `ScreenShotsApps.swift:194` (H07 friends skipped): fixed by `-ui-signed-in` in set I.
- Proof (one `which=screens` run): files `I01-world-election` to `I04-world-record`, `I05-profile-friends`, `I06-app-auctions`, `I07-auctions-item`, `I08-app-admin`, `J01-chain`, `J02-franchise`, `J03-joint-venture`, `J04-contracts`, `J05-car-dealer`, `K01-game-over`, `K02-game-over-lower`, `L01-gallery`, `L02-gallery-popups`, `L03-paywall`, plus all of set D, with no `SKIPPED-` file for any of them. Copy these JPEGs (from the artifact, fetched by run id) to `native/design/polish/proof/stage-0/shots/`.
- Size: M

### 0-G. Documentation
- Goal: nobody pushes expecting, or fearing, a player build, and every agent knows the hooks and the proof steps.
- Files:
  - Create: none
  - Change: `CLAUDE.md`, `native/README.md`
  - Delete: none
- Build:
  1. `CLAUDE.md`, first section, line 2: `iOS 17+` becomes `iOS 18+`.
  2. `CLAUDE.md`: replace the whole `# Build and test (no Mac here: CI is the compiler)` section with exactly:
     ```
     # Build and test (no Mac here: CI is the compiler)
     - The app compiles only on macOS CI (runner `xcode-27`, Xcode 27). A push to `native-swiftui` runs app-build only. Nothing reaches players from a push: the AltStore release and `native-ipa.yml` run only when the repository variable `ALTSTORE_RELEASE` is `on`, and TestFlight runs only by hand.
     - Polish pass: never push `native-swiftui`, `testflight-build`, `ipa-build` or `main`, and open no pull request (a PR runs 89 minutes of macOS engine tests). Work on `polish/s<stage>-<package>` branches with local commits; the lead merges into `claude/sleepy-albattani-bibb6n` and pushes.
     - Compile a branch: `gh workflow run native-ios.yml --ref <branch> -f which=build`. Other jobs: `which=launch` (build and launch check), `which=proof` (unit tests and filmstrips; `-f only="<FilmTests methods>"`), `which=screens`, `which=popup`; tours: `native-tours.yml -f only=<method>`. Mac minutes are billed tenfold: batch runs per stage within the budget in `native/design/polish/spec/stage-0-groundwork.md`.
     - Read only whether a job failed, then its `error:` lines: `gh api repos/vaperboy/ledger/actions/jobs/<id>/logs | grep "error:"`. If a build fails, show only the `error:` lines.
     - Screenshots and videos: fetch the artifact by run id (`gh api repos/vaperboy/ledger/actions/runs/<run>/artifacts`), never from the `screens` branch. Frame strips: `native/tools/filmstrip.sh <run-id> <dir>`.
     - Before every push: `native/tools/parse-check.sh` (swiftc -parse on changed app files). Toolchain: `native/tools/install-swift.sh`.
     - Engine tests (Linux): `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --skip BalanceProbe` (about 30 min: run in background, filter with `--filter <Suite>` for quick checks).
     - `RELEASE_NOTES.md` is written only when a build is about to go to players.
     - On a Mac: `set -o pipefail && xcodebuild -scheme Ledger -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build | xcbeautify` (project from `xcodegen generate` in native/App).
     ```
  3. `native/README.md` line 3: `A native iPhone and iPad business simulation in SwiftUI.` becomes `A native iPhone business simulation in SwiftUI (iOS 18 and later).`
  4. `native/README.md` line 23: `iPhone 16 Pro` becomes `iPhone 18 Pro`.
  5. `native/README.md`, replace the `## CI and release` section (lines 26-31) with: a bullet saying a push to `native-swiftui` runs the app build only; a bullet saying the AltStore release (`native-ios.yml` job `release`) and `native-ipa.yml` run only with `ALTSTORE_RELEASE=on`; a bullet saying `native-testflight.yml` uploads to TestFlight when run by hand or on a push to `testflight-build`, and needs the App Store Connect secrets; a bullet listing the manual `which` values (`build`, `launch`, `proof`, `popup`, `screens`) and `native-tours.yml`.
  6. `native/README.md`, NEW section `## Test hooks` after `## CI and release`: a table with one row per launch argument: `-showcase`, `-showcase-rich`, `-showcase-board`, `-showcase-trades a,b`, `-showcase-level N`, `-showcase-gold`, `-showcase-gameover`, `-showcase-empire`, `-showcase-fresh`, `-mock-admin`, `-ui-calm`, `-ui-signed-in`, `-ui-open <route>`, `-ui-event <name>`, `-ui-event-delay <s>`, `-ui-slow <1-20>`, `-ui-reduce-motion YES|NO`, `-gallery`, `-popupGallery`, each with its effect in one line (taken from packages 0-C1, 0-C2, 0-D). Then the route grammar and event names from 0-C2 step 6, the four test URLs (`ledger://test/open?route=`, `/event?name=`, `/slow?factor=`, `/reduce?motion=`, `/calm`), and one line: `Gallery in a debug or TestFlight build: Settings, tap Version five times.`
- Beats: not timed.
- Reduce Motion: not applicable.
- Do not: keep any sentence that says a push publishes an IPA or runs the engine tests; mention iPad; add process or stage references to code comments (docs only).
- Bugs to fix in passing:
  - `CLAUDE.md` ("A green app-build on a push touching `native/**` ... auto-publishes the AltStore build"): wrong since fa01927b.
  - `native/README.md:28-29`: "runs the engine tests and the app build", "publishes an unsigned IPA": both wrong.
  - `native/README.md:3`: says iPad; `project.yml:112` builds iPhone only.
- Proof: `grep -n "auto-publishes\|iPad\|runs the engine tests" CLAUDE.md native/README.md` prints nothing; the lead reads both files once.
- Size: S

## Order and parallel work (which packages can run at the same time, which files collide)
1. 0-A first, alone (everyone needs `parse-check.sh` and the toolchain). Half a day.
2. Then in parallel: 0-B (workflows, `pick-sim.py`, `LedgerTests`), 0-C1 (engine `Demo.swift`, `Celebrations.swift`, new engine test, `GameStore.swift`, `OnlineSession.swift`), 0-F (UI test files only). They share no file.
3. 0-C2 after 0-C1 is merged: it calls `calmDown`, `debugCelebrate`, `debugAlert`, `isShowcaseGame` and `AppRequest.world` from `GameStore.swift`, and its 48-file replacement touches `RootView.swift`, `Celebration.swift`, `Motion.swift` and `CompanyRouteDestinations.swift`.
4. 0-D and 0-E in parallel after 0-C2 is merged. 0-D owns `CompanyRouteDestinations.swift` (after 0-C2's one-line replacement in it), `NavigationRoutes.swift`, `SettingsView.swift`, `SoundCues.swift` and the Gallery folder; 0-E owns `FilmTests.swift`, `film-list.txt`, `filmstrip.sh`, `proof/`. 0-E's `testF06` and 0-F's set L need 0-D in the same build, so the CI batch waits for both.
5. 0-G last, once the job names and hooks are final.
6. One CI batch for the whole stage, in the order of 0-B's verification list: build, launch, proof, screens, popup, one tour. Fix failures with `parse-check.sh` and one `which=build` before re-running the expensive job.

Collisions to watch: `GameStore.swift` (0-C1 only), `RootView.swift` and `Celebration.swift` (0-C2 only), `CompanyRouteDestinations.swift` (0-C2 one line, then 0-D), `native-ios.yml` (0-B only; 0-E and 0-F hand it the file names `film-list.txt`, `FilmTests`, set letters I to L), `FeatureToursKit.swift` (0-F only; 0-B hands over iOS 27 query failures).

## Surface coverage
Surfaces are the 21 items in `map/data/ci-verification.json`.

| surface | file | package id |
|---|---|---|
| Push compiles only; dispatch skips app-build | .github/workflows/native-ios.yml:100 | 0-B |
| AltStore release held back by a variable; docs out of date | .github/workflows/native-ios.yml:346 | 0-G (gate kept as is; docs corrected) |
| ipa-build push ships to AltStore with no gate | .github/workflows/native-ipa.yml:4-6 | 0-B |
| Xcode 27 runners not yet on native-swiftui | .github/workflows/native-ios.yml:104 | 0-B (verified by dispatch on the integration branch; merging to native-swiftui is stage 10 under decision 0.2) |
| PRs run 85-89 min macOS engine tests | .github/workflows/native-ios.yml:24 | 0-G (rule: no PR until stage 10; workflow unchanged) |
| Dead 'tours' dispatch option | .github/workflows/native-ios.yml:7-11 | 0-B |
| Screens run lost all of set D | origin/screens:NOTE-stuck-D.txt | 0-C1 and 0-F |
| Showcase launch takes about 300 s per test | native/App/LedgerUITests/TourCase.swift:34 | 0-C1 and 0-F |
| How to download shots from here | .github/workflows/native-ios.yml:317-342 | 0-E (filmstrip.sh) and 0-G (docs) |
| screens branch is one shared, force-pushed slot | .github/workflows/native-ios.yml:336-342 | 0-G (rule: fetch by run id; job unchanged) |
| Screens with no screenshot coverage | native/App/Ledger/Features | 0-F (with 0-C1 empire and sign-in, 0-C2 routes, 0-D gallery) |
| Tour steps target a tile that does not exist | native/App/LedgerUITests/FeatureToursTests.swift:108 | 0-F |
| 120 Hz probably capped: no CADisableMinimumFrameDuration | native/App/project.yml:48-107 | 0-A |
| Animation checks possible on CI, but not frame rate | native/App/LedgerUITests | 0-E (choreography); frame rate: stage 3 |
| Only one signpost exists: TabSwitch | native/App/Ledger/Design/PerfLog.swift:9 | stage 3 |
| Existing launch arguments | native/App/Ledger/Core/GameStore.swift:235-256 | 0-C2 (with 0-C1 flags, documented by 0-G) |
| LedgerTests run by no workflow | native/App/LedgerTests/PopupSizingTests.swift:48 | 0-B |
| No Swift toolchain in this container | CLAUDE.md | 0-A |
| Linux lint is limited to syntax | native/App/Ledger/Core/Online | 0-A (parse-check.sh; type-checking not done, see below) |
| Branch strategy for polish | .github/workflows | 0-G (rules section of this document) |
| Device and family mismatches | native/App/project.yml:112 | 0-B (pick-sim.py, step name) and 0-G (README) |

## Risks and how each is contained
- `XCUIApplication.open(_:)` with the `ledger://test/` scheme may show a system "Open in Ledger" alert on iOS 27. Contained: `FilmTests.url` taps the springboard `Open` button; if URLs fail entirely, every clip and set I to L also works with launch arguments (`-ui-open`, `-ui-event`), at one relaunch (seconds, thanks to the cache) per clip.
- A root `.transaction` may not reach animations inside sheets or separate windows, so slow motion could miss some popups. Contained: `applyWindowSpeed()` slows every window's layer as well; `testF06` and `testF03` prove both paths; any moment that does not slow is reported with its clip and the stage that owns it moves its timing onto `Motion.sleep` and `Motion.elapsed`.
- Swift 6.0.3 cannot parse syntax that Xcode 27 accepts, so `parse-check.sh` could fail on valid files. Contained: `parse-skip.txt` lists such files with the syntax named; CI's `which=build` stays the compiler of record.
- `simctl io recordVideo` records the host's render rate, not the device's, so strips cannot prove 120 Hz. Contained: strips judge order, overlap, timing and layout only; frame rate is proven by stage 3's signpost metrics and the owner's phone.
- Mac minutes: a careless loop of re-runs costs ten times its length. Contained: the budget table above, `which=build` (7 min) before any expensive re-run, and the lead's stop-and-ask rule at the cap.
- A cached showcase from an older build could hide engine changes. Contained: the cache key includes the app executable's modification time, CI simulators are fresh per job, and `-showcase-fresh` forces a rebuild.

## Deliberately not done
- Type-checking app files on Linux (`swiftc -typecheck`): needs SwiftUI and app-wide stubs; none of the files it could cover is view code (map section 9). CI's `which=build` is the type checker.
- Changing the `engine-tests` pull-request trigger: decision 0.2 means no PR is opened until stage 10, so the job never runs during the polish; changing it now would touch the release path for no saving.
- A `polish/**` push trigger for app-build: every push would bill a build; decision 0.3 asks for batched runs.
- Merging `95f04e75` (Xcode 27 runners) into `native-swiftui` now: decision 0.2 forbids merging to `native-swiftui` before the end. The same jobs are verified by dispatch on the integration branch.
- Proving the unsigned IPA path (`native-ipa.yml`): it is now gated off; the identical Release device build is proven by the first owner-requested TestFlight build.
- Real 120 fps measurement, `XCTOSSignpostMetric`, hitch metrics and the frame meter: stage 3 (decision 3.4).
- Screenshots of the remaining screens without coverage that PLAN stage 0 does not list (Marketplace, AirStay and TechPro listing pages, other player profile, player groups and deals, executive posts, staffing plan, supplier profile, equipment detail, expand abroad, document and paper sign sheets, sell company sheet, Activity, Desk detail, Startup flows, cabinet cards): stage 10 (decision 10.4) screenshots every screen, using the routes and URLs built here.
- iPad screenshots: the app builds for iPhone only (`TARGETED_DEVICE_FAMILY: "1"`); the docs now say so.
- `LedgerUITests/tour-only.txt` is read by `native-tours.yml:60` but does not exist: the read is optional by design (`[ -f ... ]`), so nothing breaks.
- Raising `native/Engine/Package.swift` to `.iOS(.v18)`: its tools version 5.9 has no `.v18`; a lower package minimum is valid.
