# Mac test runs

## A new player CAN reach the first Home (the tour was wrong, not the game)

- Stopped at: founding, step 5 of 5 "Sign". The button stayed "Sign above first".
- Why: the test helper `signFounding()` drew on the signature box without scrolling to it. The box is below the first screen on a 6.3 inch phone; XCUI reported it "hittable" anyway, so the stroke landed outside the visible page.
- Proof: with the helper scrolling until the box is clear of the bottom bar, the same walk on an erased simulator founds the cafe and reaches Home (pictures A12, A13). Tree `9f51607cf` + the `import Countries` line (already on newer heads) with `OnlineConfig.useServer = false` (stand-in server, nothing touches the live one).
- Fixed in `LedgerUITests/LoopTourKit.swift`, committed here. A person has to scroll to sign; the yellow "Scroll down." coach line says so.
- Still skipped after Home in the same walk (under study with the pictures): tutorial price, hire, equipment, suppliers.
- Also seen: founding, face step, hair tab is 3 pt wider than the phone on each side (Back, STYLE, the swatches and Next run from -3 to 405 on a 402 wide screen).

## Engine suite on `1269ab0b0` (group b): 3,975 tests ran, 42 skipped, 7 red, 6 classes cut off at 15 minutes

| Class | Test | Reason from the log | Group |
|---|---|---|---|
| DayLoopTests | testTheBestMoveByExpectationEarnsMoreThanTheWorstOverManyDays | top -63 is not greater than bottom 511 | balance |
| FailureAndGrowthTests | testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed | LT taxIgnored: no bankruptcy within 5 weeks of the account going red | balance |
| ScenarioTests | testFranchisorGetsUnitsAndRoyalties | no applicant signed within three years | balance |
| StoreForecastTests | testTheForecastStaysWithinTheBandOfTheRealYear | kiosk 7 oslo/4: -583,179 against -1,386,985, band 379,601 | setup |
| MoneyLiteralLintTests | testNoUnscaledMoneyLiteralsInTheEngine | `BoardQuestions.swift:15` 1_000, `:16` 2_000 (money, to scale); `GroupYearGoals.swift:86` "2009" is the thin space `\u{2009}`, not money | lint |
| GoldenSaveGeneratorTests | testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites | saved golden file differs from the generator | golden save, last |
| LateGameBalanceTests | testNewPlayerRulesNeverCostAndStopAfterSixtyDays | 60,300 < 62,847: the old test, already corrected in `17db01ebb` | done |

Cut off at 900 s with three classes at a time (not known red or green, rerunning one at a time with an hour each): BalanceGuardCityTradesTests, BalanceGuardTests, CityInsightTests, PlaytestTests, StartChoicesTests. PriceCeilingTests too; CI leaves it out, so it is not rerun. BalanceProbe not run.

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
