# Ledger (native SwiftUI business simulation)
- iOS 18+, SwiftUI app `native/App/Ledger`, Swift package engine `native/Engine`. See `native/README.md`.
- Architecture: engine (pure Swift, double-entry ledger, all rules) + thin SwiftUI views over `GameStore`.

# Working rules
- Short answers, verified results only. Say a thing works only after a test or CI run showed it.
- Comments say what and why in one or two lines.
- Rewrite whole screens and files when a redesign calls for it; delete the code a redesign replaces.

# Build and test (no Mac here: CI is the compiler)
- The app compiles only on macOS CI (runner `xcode-27`, Xcode 27). The repository is public, so CI minutes are free.
- Nothing reaches players from a push: the AltStore release and `native-ipa.yml` run only when the repository variable `ALTSTORE_RELEASE` is `on`; TestFlight runs only when asked.
- Compile a branch: `gh workflow run native-ios.yml --ref <branch> -f which=build`. Other jobs: `which=launch`, `which=proof` (`-f only="<FilmTests methods>"`), `which=screens`, `which=popup`; tours: `native-tours.yml -f only=<method>`.
- Run the compile once per stage, and tests only for what the stage touched or what touches it.
- Failed job: `gh api repos/vaperboy/ledger/actions/jobs/<id>/logs | grep "error:"`.
- Screenshots and videos come from the run artifacts (`gh api repos/vaperboy/ledger/actions/runs/<run>/artifacts`). Frame strips: `native/tools/filmstrip.sh <run-id> <dir>`.
- Before a push: `native/tools/parse-check.sh`. Toolchain: `native/tools/install-swift.sh`.
- Engine tests (Linux): `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --skip BalanceProbe` (about 30 min: run in background, `--filter <Suite>` for quick checks).
- `RELEASE_NOTES.md` is written only when a build is about to go to players.
