# Hand-over: the city map compile and proof session on the rented Mac (25 Dec)

Results of the last proof are in `MAC_RUNS.md` ("Build 76 candidate 9f51607cf"). Branch `claude/mac-map`.

## Working on this Mac without disturbing others

Never touch: `/Users/m1/ledger` (another session), `~/actions-runner*`, `~/ledger-ci` and the runner's simulators, `~/ledger-live` and the simulator "Live 18 Pro", other sessions' simulators and DerivedData (for example `~/ledger-films-dd`, `DerivedData-shots`). Check `ps -axo pid,command | grep "[x]codebuild"` and stop only your own process ids.

| What | This session used |
|---|---|
| Worktree | `~/ledger-map` (branch `mac-map`, pushes to `claude/mac-map`) |
| DerivedData | `~/ledger-map-dd` (debug), `~/ledger-map-rel-dd` (release) |
| Old builds for upgrade tests | `~/ledger-map-main` + `~/ledger-map-main-dd` (build 74, b19506a26), `~/ledger-map-75` + `~/ledger-map-75-dd` (build 75, 1269ab0b0) |
| Simulator | "Map 18 Pro", iOS 27.0, id `6D402397-C5DA-4BFC-A3E3-C8B1698E7A2E` |
| Pictures branch clone | `~/ledger-shots` (orphan `claude/mac-shots`, pictures only) |

Build (2 to 5 minutes):

    cd ~/ledger-map/native/App && xcodegen generate
    xcodebuild build-for-testing -project Ledger.xcodeproj -scheme Ledger -destination "platform=iOS Simulator,id=<sim>" -derivedDataPath ~/ledger-map-dd CODE_SIGNING_ALLOWED=NO

Run one UI test: the same command with `test-without-building` and `-only-testing:LedgerUITests/<Class> -parallel-testing-enabled NO`. xcodebuild often does not exit after the tests: wait for "Test Suite 'Selected tests'" in the log, then stop that pid. Put long tours in batches, each with its own `-resultBundlePath`, and export with `xcrun xcresulttool export attachments`.

Launch arguments (debug builds only; release ignores them):

- Large game, not saved: `-showcase -showcase-rich -showcase-board -showcase-gold -showcase-level 30 -showcase-unlock-all -ui-calm`
- Real saves without Sign in with Apple: `-showcase -showcase-no-game -ui-keep-saves -ui-no-prompts` (add `-ui-fresh-saves` to start empty; buttons `start-new`, `terms-accept`, `avatar-continue`, `founder-next-name`, `country-UK`, `founder-start`)
- New guest as a player sees it: no `-showcase`; tap "Play". `-ui-unused` keeps the what's-new sheet away.
- Founding a first company: `home-start-business`, `first-trade-open`, `new-company-start`, `new-company-review` three times, two upward drags (the signature), `new-company-pay`, `founding-continue`.

Upgrade test: uninstall, run the old build to make a save, then run the new build over it.

Driving: a temporary UI test (`MapShotsTemp.swift`) reads steps from a text file (launch, tap id, drag, shot, day). Copy it into `native/App/LedgerUITests` for a run, move it out before committing; it is not in the repository.

Filming:

    xcrun simctl io <sim> recordVideo --codec h264 -f run.mov &      (stop with kill -INT)
    ffmpeg -i run.mov -vf "fps=4,scale=150:-1,mpdecimate=hi=768:lo=320:frac=0.03" -fps_mode vfr -frame_pts 1 frames/%05d.png

The frame number divided by the fps is the time in seconds. A single frame: `ffmpeg -ss <s> -i run.mov -frames:v 1 t.png`.

Before a commit: `bash native/tools/parse-check.sh`, `python3 native/tools/ci/design-guard.py`, `python3 native/tools/ops/file_map.py` after adding or moving files. Never `--no-verify`.

## Open faults

Map:

1. **Large game: the whole map blurs for about 9 s, then redraws** (debug build). About 8 s after the first complete picture the scene is replaced. `CityMapScrollView.show` in `CityMapSurface.swift` calls `tiles.setNeedsDisplay()` for every new scene, which throws away every drawn tile; the new place may also move the camera (aim) and zoom. The first scene has no home or business on it: it was built before `settleCity()` / `cityRelink` in `CityMapView`'s `.task(id: key)` had run (likely cause, not proven by logging). The same replacement happens whenever the scene stamp changes (server town answer, hour, money, filter).
2. **Buildings arrive about 5 s after the ground** (debug, small game; about 6 s on the large one). The scene is built twice on purpose: a bare one (`CitySceneKeep.early`) and then the full one.
3. **The first scene can take 17 s to build in a fresh debug process.** A sample showed the time in `CityPlan` (`CityRiver.distance` and generic metadata lookups), which is engine code compiled without optimisation. Release showed a new player's map fully drawn right after the tap; the large game has not been measured in release.
4. **Plots do not match prebuilt houses** (owner). `CityMapScene.lotShape` picks one of a few fixed shapes from a hash of the place id, unrelated to the picture, and pictures named `f|` (farms) skip the size fitting (`CityMapScene.swift`, about line 595). A fix is being written on `claude/w-p-map-plots`.
5. Smaller, seen on screenshots: London Georgian places use the American `usbrick` set (`BuildingComposer.swift`), noisy ground textures, cream or white blank plots, the "Bad" legend uses a medical-kit icon.

Elsewhere:

6. **Large test game: about 20 s of black screen at app launch**, before the splash (debug, test setup only; it builds the large game at launch).
7. **First company price mismatch:** the first-company page says a London bakery costs £94,250; the signing page totals £45,813 for the default choices (loan £40,216, grant £1,883, savings £3,714).
8. Company pages say "No staff yet" while showing customers served.
9. Gold went from 0 to 274 and later about 1,200 within a day or two on the large test game; not traced (may be the test setup's rewards).
10. The terms page's "18 or older" line overlapped other text on an earlier build; not rechecked.

Not checked anywhere: Sign in with Apple, anything online, a real phone, the database migrations.

The every-screen tour of 9f51607cf was stopped on the coordinator's word; only `testB_HomeAndTabs` had finished, and its pictures were not reviewed.

## Next, in order

1. Keep the old picture on screen while a new scene draws (for example, leave the previous tile layer under the new one until the next swap), and test that the map is never blank after its first picture.
2. Build the first scene only after the city is settled, so it is not replaced at once; log the scene stamp to find every cause of a rebuild.
3. Measure the large game in a release build (needs a test route into a release build, or a phone).
4. Take the `claude/w-p-map-plots` fix and compare with `claude/mac-shots` `plots/before/`.
5. Fix the first-company price mismatch.
6. Run the every-screen tour on the next candidate.
