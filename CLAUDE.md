# Ledger (native SwiftUI business simulation)
- Required reading before any work: `native/plans/GAME_MAP.md` (every feature and its one home) and `native/plans/OWNER_REQUESTS.md` (what the owner asked for and what is in a build).
- Required reading: `native/plans/FILE_MAP.md` (every feature and the files that implement it, orphans, duplicates, dead code). Before changing a feature, look it up there; after adding or moving files, run `python3 native/tools/ops/file_map.py` and commit the result (CI runs `--check`).
- iOS 18+, SwiftUI app `native/App/Ledger`, Swift package engine `native/Engine`. See `native/README.md`.
- Architecture: engine (pure Swift, double-entry ledger, all rules) + thin SwiftUI views over `GameStore`.
- Live state, decisions, test levels and agent rules: `context/` (start with `context/PROJECT_CONTEXT.md`). Read only the files a task needs.

# Branches (three only)
- `main` is the live game: the state that is on TestFlight. Every session starts here. Only compiled, reviewed work is merged into it.
- Work happens on one session branch cut from `main` and goes back into `main`.
- `backup` holds every older branch as a parent of one commit (names and commits are in its message). The old `engine/*`, `night/*`, `ui-*` and other branches are history: never build on them or push to them. To reuse old work, take the commit from `backup`.

# Working rules
- Short answers, verified results only. Say a thing works only after a test or CI run showed it.
- Code only: no comments, helper text or prompts inside code; names carry the meaning.
- Rewrite whole screens and files when a redesign calls for it; delete the code a redesign replaces.
- Before adding any feature, check whether it already exists (FILE_MAP.md, GAME_MAP.md, a search). If it exists, build on it; if not, put it where it belongs in the system grouping, never in a new parallel place.
- Agents run on the cheapest model that can do the job: `haiku` for searches, log reading and CI waits, `sonnet` for coding and fixes. A costlier model only when the user asks for it.

# Build and test (no Mac here: CI is the compiler)
- The app compiles only on macOS CI (runner `xcode-27`, Xcode 27). The repository is public, so CI minutes are free.
- Nothing reaches players from a push; TestFlight runs only when asked.
- Compile a branch: `gh workflow run native-ios.yml --ref <branch> -f which=build`. Other jobs: `which=launch`, `which=proof` (`-f only="<FilmTests methods>"`), `which=screens`, `which=popup`; tours: `native-tours.yml -f only=<method>`.
- Run the compile once per stage, and tests only for what the stage touched or what touches it.
- Level 3 (full proof, screens, popup, perf, launch, all tours) runs only on refs in `native/tools/ci/level3-refs.txt`, dispatched by the integration owner (`context/HANDOFF.md`). Feature branches: `which=build` and targeted `only=` runs.
- Never poll CI in a loop: one background watcher, then end the turn.
- Usage: `python3 native/tools/ops/usage_report.py <transcripts dir>`; CI waste: `python3 native/tools/ops/ci_report.py --since <date>`.
- Failed job: `gh api repos/vaperboy/ledger/actions/jobs/<id>/logs | grep "error:"`.
- Screenshots and videos come from the run artifacts (`gh api repos/vaperboy/ledger/actions/runs/<run>/artifacts`). Frame strips: `native/tools/filmstrip.sh <run-id> <dir>`.
- Before a push: `native/tools/parse-check.sh`. Toolchain: `native/tools/install-swift.sh`.
- Before every push touching native/App: python3 native/tools/ci/design-guard.py (the CI job design-guard runs it first; every Mac job waits for it).
- Engine tests (Linux): `cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --skip BalanceProbe` (about 30 min: run in background, `--filter <Suite>` for quick checks).
- `RELEASE_NOTES.md` is written only when a build is about to go to players.

# Owner rules (13 Dec)
- Update native/plans/OWNER_REQUESTS.md on every merge, decision and bug report.
- Every bug the owner reports gets a test that fails before the fix.
- Before saying a build has something: check the commit is in it, and look at the every-screen pictures of that build.
