# The 32 engine tests that fail on build 77, run on build 75 and on 99cd42ad8

Build 75 is commit `1175b06f79fd61cea73c934b1fd7a9fc57853a67`. Each commit ran in its own folder on the Mac mini with `swift test` (debug), filtered to these tests only.

| | pass | fail | not there |
|---|---|---|---|
| build 75 | 20 | 5 | 7 |
| 99cd42ad8 | 0 | 32 | 0 |

The column asked for as "77 result" is the 99cd42ad8 run. Build 77 itself was not rerun here.
The message is the first one from the 99cd42ad8 run. Where 75 failed with a different message, it is listed below the table.

| Test | 75 | 99cd42ad8 | First message |
|---|---|---|---|
| BalanceGuardTests.testCapitalHeavyTradesEarnModestReturns | pass | fail | BalanceProbeTests.swift:214 XCTAssertLessThanOrEqual failed: ("1") is greater than ("0") - a capital-heavy trade loses over a tenth a year: [0.21558980402155156, 0.43674229941765247, 0.39610795705418417, 0.17277723018650… |
| CountedOneWayTests.testAnItemRowUsesOnePace | not there | fail | CountedOneWayTests.swift:122 XCTAssertEqualWithAccuracy failed: ("12.142857142857142") is not equal to ("0.0") +/- ("0.001") - Espresso drinks |
| EmploymentTests.testNoProbabilitiesOrScoresInPlayerVisibleEngineText | pass | fail | EmploymentTests.swift:448 XCTAssertFalse failed - feedback has no figures |
| FailureAndGrowthTests.testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed | fail | fail | FailureAndGrowthTests.swift:85 XCTAssertTrue failed - careless play that did not end in bankruptcy within 5 weeks of the account going red: NO taxIgnored; LT taxIgnored |
| FoodRecipesTests.testCapacityLeadTimeAndHarvestNotes | pass | fail | FoodRecipesTests.swift:98 XCTAssertGreaterThan failed: ("0") is not greater than ("0") - wine is ageing in barrels, status open, units [0.0, 0.0, 0.0, 0.0, 0.0] |
| GoldenSaveGeneratorTests.testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites | fail | fail | GoldenSaveGenerator.swift:49 XCTAssertEqual failed: ("object(["state": GameCore.JSONValue.object(["cash0": GameCore.JSONValue.number(148987.3418), "overdraft": GameCore.JSONValue.number(0.0), "ms26": GameCore.JSONValue.o… |
| HireOnePathTests.testOnlyHiringHireCreatesStaffFromACandidate | pass | fail | HireOnePathTests.swift:126 XCTAssertEqual failed: ("["CustomerHours.swift", "Hiring.swift", "GameState+StaffContracts.swift"]") is not equal to ("["Hiring.swift", "GameState+StaffContracts.swift"]") - a staff record from… |
| ItemModelsTests.testACompanysColoursComeFromTheBannerItWears | not there | fail | ItemModelsTests.swift:232 XCTAssertEqual failed: ("refused("That backdrop is for your player card.")") is not equal to ("applied") |
| MissionPaceTests.testAGoalSavedBeforeTakingsCountedDailyKeepsItsOldCount | not there | fail | MissionPaceTests.swift:102 XCTAssertGreaterThan failed: ("4903.58") is not greater than ("4903.58") |
| MissionPaceTests.testEveryDailyMoneyGoalOfAMidGameGroupIsFinishedWithinSevenPlayedDays | not there | fail | MissionPaceTests.swift:83 XCTAssertEqual failed: ("["d.h.rev.trade-cafe.big 2844 of 3200", "d.h.rev.family-venue.famh 2844 of 3200"]") is not equal to ("[]") - seed 7 |
| MissionPaceTests.testEveryDailyMoneyGoalOfAStarterShopIsFinishedWithinSevenPlayedDays | not there | fail | MissionPaceTests.swift:71 XCTAssertEqual failed: ("["d.h.profit.trade-cafe.79 0 of 350", "d.h.profit.all.g0 0 of 350", "d.h.profit.all.g1 0 of 350"]") is not equal to ("[]") - cafe after 35 days |
| MoneyLiteralLintTests.testNoUnscaledMoneyLiteralsInTheEngine | fail | fail | MoneyScalingTests.swift:299 XCTAssertTrue failed - Unscaled money-sized literal(s). Scale them with Currency.scaledPrice / Country.medianMonthlyWage, or list them in MoneyLiteralLintTests.allowed with the reason: |
| OwnerAttentionTests.testAShopNobodyTouchesRunsOutOfMoneyAndGoesUnder | pass | fail | OwnerAttentionTests.swift:53 XCTAssertLessThanOrEqual failed: ("12.0") is greater than ("10.0") - NO: median red week 12.0 |
| PriceCeilingTests.testTheValueStepAtWeek26IsTheProfitRecordTimesTheMultiple | pass | fail | PriceCeilingTests.swift:54 XCTAssertGreaterThan failed: ("-50894.57692307691") is not greater than ("0.0") - the median tended barber has a profit record at week 26: [-75842, -65101, -50894, -40816, -40533] |
| PricingDividendsDelegationTests.testStartingACompanyFillsInNoDocumentsAndBuysNothing | pass | fail | PricingDividendsDelegationTests.swift:104 XCTAssertTrue failed - no document is applied for the player: ["fire_safety", "food_registration", "registration"] |
| PricingTests.testEveryPlanAndPackIsPricedAndMatchesStoreKit | pass | fail | PricingTests.swift:60 XCTAssertEqual failed: ("nil") is not equal to ("Optional(3999)") - com.ledger.pro.yearly |
| PricingTests.testGoldPacksStayNearOneGoldPerNokAndNeverBeatTheBestPackRate | pass | fail | PricingTests.swift:71 XCTAssertLessThanOrEqual failed: ("15.001500150015003") is greater than ("15.0") - gold.crate |
| PricingTests.testTheTableLoads | pass | fail | PricingTests.swift:26 XCTAssertEqual failed: ("6") is not equal to ("5") |
| PrimeTimeChannelTests.testEveryCountryGetsTheChannelNamedFromItsOwnMedia | pass | fail | PrimeTimeChannelTests.swift:20 XCTAssertTrue failed - NO |
| ProductArtTests.testEveryGoodHasAPictureAndNewGoodsHaveTheirOwnFile | pass | fail | ProductArtTests.swift:79 XCTAssertEqual failed: ("19") is not equal to ("16") |
| SalesRulesTests.testAShopWithNoStockStillSellsAndPaysTheOpenMarketForItsGoods | pass | fail | SalesRulesTests.swift:45 XCTAssertGreaterThan failed: ("0.0") is not greater than ("0.0") - shops no longer lose sales for missing stock |
| SalesRulesTests.testAnAddedItemIsListedWithItsOwnSwitch | pass | fail | SalesRulesTests.swift:137 XCTAssertEqual failed: ("refused("Your team can run 3 at once. Hire one more person to run more.")") is not equal to ("applied") |
| SalesRulesTests.testNoTradeEarnsWhileSettingUp | pass | fail | SalesRulesTests.swift:125 XCTAssertEqual failed: ("1137.72") is not equal to ("0.0") - cafe |
| ScenarioTests.testFranchisorGetsUnitsAndRoyalties | fail | fail | ScenarioTests.swift:137 XCTAssertTrue failed - an applicant should sign within three years |
| StoreForecastTests.testTheBadYearCoversAnUnluckyRealYear | not there | fail | StoreForecastTests.swift:82 XCTAssertLessThanOrEqual failed: ("-702893.7153476522") is greater than ("-784637.2708816528") - oslo\|4 |
| StoreForecastTests.testTheForecastStaysWithinTheBandOfTheRealYear | fail | fail | StoreForecastTests.swift:71 XCTAssertEqualWithAccuracy failed: ("-453320.08909495664") is not equal to ("-134398.6651687622") +/- ("197593.02420696925") - kiosk 7 trondheim\|0 |
| StoreOldSaveTests.testOldSavesEarnWhatTheyEarnedBeforeStoresHadTheirOwnTeams | pass | fail | StoreOldSaveTests.swift:27 XCTAssertEqualWithAccuracy failed: ("508.0") is not equal to ("406.0") +/- ("8.120000000000001") - save_native_v17_cafe |
| StoreOldSaveTests.testStoresFromBeforeKeepSellingAsTheyDid | pass | fail | StoreOldSaveTests.swift:52 XCTAssertEqualWithAccuracy failed: ("311.9610292394602") is not equal to ("281.9") +/- ("5.638") |
| TransportItemsTests.testTwoYearProbePerTrade | pass | fail | TransportItemsTests.swift:134 XCTAssertEqualWithAccuracy failed: ("30217591.702067252") is not equal to ("-3174321.152283569") +/- ("63486.42304567138") - airline: the withItems must not change what the trade earns at de… |
| TypedMoneyTests.testEveryPlaceThatTakesATypedAmountChangesItIntoTheGamesMoney | not there | fail | TypedMoneyTests.swift:89 XCTAssertTrue failed - Marketplace/MarketplacePlayers.swift no longer has MarketPriceField(symbol: e.homeCurrency |
| UsedCarDealerTests.testASaleShowsItsRealProfitInTheBooks | pass | fail | UsedCarDealerTests.swift:370 XCTAssertEqualWithAccuracy failed: ("271542.86") is not equal to ("237600.0") +/- ("2.0") |
| VenueItemsTests.testTwoYearProbePerTrade | pass | fail | VenueItemsTests.swift:166 XCTAssertEqualWithAccuracy failed: ("-1473112.5017034558") is not equal to ("-2145484.786066653") +/- ("42909.69572133307") - nightclub: the withItems must not change what the trade earns at def… |

## First message on build 75

- `FailureAndGrowthTests.testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed` on 75: FailureAndGrowthTests.swift:85 XCTAssertTrue failed - careless play that did not end in bankruptcy within 5 weeks of the account going red: LT taxIgnored
- `GoldenSaveGeneratorTests.testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites` on 75: GoldenSaveGenerator.swift:49 XCTAssertEqual failed: ("object(["format": GameCore.JSONValue.string("ledger-native"), "version": GameCore.JSONValue.number(26.0), "state": GameCore.JSONValue.object(["ms26": GameCore.JSONVal…
- `MoneyLiteralLintTests.testNoUnscaledMoneyLiteralsInTheEngine` on 75: MoneyScalingTests.swift:289 XCTAssertTrue failed - Unscaled money-sized literal(s). Scale them with Currency.scaledPrice / Country.medianMonthlyWage, or list them in MoneyLiteralLintTests.allowed with the reason:
- `ScenarioTests.testFranchisorGetsUnitsAndRoyalties` on 75: ScenarioTests.swift:136 XCTAssertTrue failed - an applicant should sign within three years
- `StoreForecastTests.testTheForecastStaysWithinTheBandOfTheRealYear` on 75: StoreForecastTests.swift:71 XCTAssertEqualWithAccuracy failed: ("-583178.5509843505") is not equal to ("-1386985.0410881042") +/- ("379600.50763897994") - kiosk 7 oslo\|4
