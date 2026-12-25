# Mac test runs

## Build 76 candidate 9f51607cf

- Compile: **9f51607cf does not compile as it is.** `native/App/Ledger/Features/Build/SupplyContractPage.swift:80` `cannot find 'Figures' in scope`. One line added: `import Countries` at the top of that file. With it the app and both test targets build. Everything below is 9f51607cf plus that line (commit "Candidate 9f51607cf: import for SupplyContractPage").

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
