# Ledger (native SwiftUI business simulation)
- iOS 18+, SwiftUI app `native/App/Ledger`, Swift package engine `native/Engine`. See `native/README.md`.
- Architecture: engine (pure Swift, double-entry ledger, all rules) + thin SwiftUI views over `GameStore`.

# Working rules
- Short answers, verified results only. Say a thing works only after a test or CI run showed it.
- Comments say what and why in one or two lines. No request, brief, stage or process references in code.
- Rewrite whole screens and files when a redesign calls for it; remove UI that a redesign replaces.
- Agents: as many as useful, each on its own files, local commits only; the lead integrates and pushes.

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
