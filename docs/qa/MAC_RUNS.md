# Mac test runs

## Build 76 candidate 9f51607cf

- Compile: **9f51607cf does not compile as it is.** `native/App/Ledger/Features/Build/SupplyContractPage.swift:80` `cannot find 'Figures' in scope`. One line added: `import Countries` at the top of that file. With it the app and both test targets build. Everything below is 9f51607cf plus that line (commit "Candidate 9f51607cf: import for SupplyContractPage").
- Start, five tabs, Next day x3 (upgraded game): **pass**. Home date turned after every day (8, 9, 10 Oct). Group is locked below level 7. No crash.
- Upgrade from a build 74 save (main b19506a26): **pass**. Same player, company and money (net worth £7,596, bank £2,238), then three days.
- Upgrade from a build 75 save (1269ab0b0): **pass**. Same player, company and money (net worth £7,103, bank £6,213). Build 75 itself still showed 5 Oct after two days (the old fault); the candidate opens on 7 Oct and turns to 8, 9, 10.
- Fresh install as a guest, founding a first company: **pass**. Bakery, loan £40,216, grant £1,883, £3,714 from savings, £3,286 left; three days, date 6, 7, 8 Oct.
  - Smaller flaw: the first-company page says the bakery costs £94,250, the signing page totals £45,813 for the default choices.
- Map, debug build on this Mac, measured on video (release is much faster):
  - Small game: ground and plots first, buildings about 5 s later. No blank or black seen.
  - Large game (test setup, `-showcase-rich`): a complete drawn map appears within a second of the skeleton, **but about 8 s later the whole map turns into a blur for about 9 s**, then redraws as ground and plots, buildings about 6 s after that (about 24 s from the tap). Nothing turns black on the Map. The first picture is a different state from the second (no home or business on it), so the scene is replaced, and replacing a scene throws away every drawn tile. **This is a fault against "the map never goes blank once shown"; I have not changed the candidate for it.**
  - The black screen of about 20 s is at app launch of the large test game, before the splash, not on the Map.
  - A release build of an earlier commit (f7232ba74) showed a new player's map fully drawn by the first picture after the tap. Release ignores the test setups, so the large game is not measured in release.

## Status, 25 Dec, about 11:00 (Mac clock)

- Engine suite on `1269ab0b0`: running, one process per test class, three at a time (both "one process per test" and "one process for all" were too slow: tests slow down on state left by earlier ones). Group (b) follows.
- Group (a) on `1269ab0b0` (finished earlier): 205 tests, 1 red (`LateGameBalanceTests`, corrected in `17db01ebb`), no crashes.
- App test targets: `build-for-testing` of `next-build` + `mac-map` + `mac-films` **succeeds, unit and UI test targets included**, after two fixes in the app itself. No test file needed a change. Unit tests finished: 6 red, listed below.

## App unit tests: 1,049 run, 6 tests red (87 failed assertions), no crash, 24 min

Tree: `next-build` 885e6c8f4 + `mac-map` + `mac-films` + the two app fixes. Simulator iPhone 18 Pro, iOS 27. UI tests compiled, not run.

| Class | Test | Failed checks | First message | At |
|---|---|---|---|---|
| CompactPageTests | testAManageTileStaysCompact | 1 | XCTAssertLessThanOrEqual failed: ("96.0") is greater than ("92.0") | LookTests.swift:195 |
| CompanySettingsPagesTests | testSetupSummaryCountsWhatIsStillNeeded | 1 | XCTUnwrap failed: expected non-nil value of type "Company" | CompanySettingsPagesTests.swift:46 |
| ListingPictureTests | testAPlayersVehicleShowsAVehicleOfItsKind | 12 | XCTAssertTrue failed - boat | ListingPictureTests.swift:68 |
| ListingPictureTests | testEveryTradeGoodAndMaterialHasAPicture | 15 | XCTAssertTrue failed - good potatoes | ListingPictureTests.swift:96 |
| MBEventFamilyTests | testEveryLibraryEventHasAFamilyIcon | 57 | XCTAssertNotNil failed - vet_outbreak | MBEventFamilyTests.swift:15 |
| PageWidthTests | testHomeFits | 1 | XCTAssertLessThanOrEqual failed: ("365.0") is greater than ("320.5") - home header at 320.0 | PageWidthTests.swift:119 |

## App compile fixes (both were broken on `next-build` itself)

- `MB.Space.card` used by nine Group cards but never defined: added as 14.
- `NavRoute.cityStreet` missing from `homeTab`: added with the other city pages under Build.

## Decisions

- Only the two fix commits are on `claude/mac-fixes`, on top of `next-build`; the `mac-map` and `mac-films` merges stay in my local work branch.
- This session cannot send messages to the coordinator; this file is the report.
