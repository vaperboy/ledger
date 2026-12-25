# Engine tests on the code of build 77

GitHub run 51850076341, 25 Dec 2026. The job failed: its own count is 34 failures, none of them on the known list; the 32 test cases named in the log are below with their first message.
Sorted by reading the messages only. No cause is proven yet, and it is not known which of them also failed in build 75.

The app test run 51853117949 was cancelled by the coordinator to free a Mac for the upload. It has no result.

Look at first, a player may notice: daily goals that cannot be finished, a used car's profit in the books, old saves earning more than before, a cafe earning while setting up, airline and nightclub figures, a company banner refused, wine units at zero, documents when starting a company.

- `BalanceGuardTests.testCapitalHeavyTradesEarnModestReturns` line 214: XCTAssertLessThanOrEqual failed: ("1") is greater than ("0") - a capital-heavy trade loses over a tenth a year: [0.21558980402155156, 0.43674229941765247, 0.39610795705418417, 0.17277723018650482, 0.1
- `CountedOneWayTests.testAnItemRowUsesOnePace` line 122: XCTAssertEqual failed: ("12.142857142857142") is not equal to ("0.0") +/- ("0.001") - Espresso drinks
- `EmploymentTests.testNoProbabilitiesOrScoresInPlayerVisibleEngineText` line 448: XCTAssertFalse failed - feedback has no figures
- `FailureAndGrowthTests.testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed` line 85: XCTAssertTrue failed - careless play that did not end in bankruptcy within 5 weeks of the account going red: NO taxIgnored; LT taxIgnored
- `FoodRecipesTests.testCapacityLeadTimeAndHarvestNotes` line 98: XCTAssertGreaterThan failed: ("0") is not greater than ("0") - wine is ageing in barrels, status open, units [0.0, 0.0, 0.0, 0.0, 0.0]
- `GoldenSaveGeneratorTests.testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites` line 49: XCTAssertEqual failed: ("object(["state": GameCore.JSONValue.object(["flow": GameCore.JSONValue.object(["me": GameCore.JSONValue.number(20001440773.54663)]), "taxEst": GameCore.JSONValue.object(["prof
- `HireOnePathTests.testOnlyHiringHireCreatesStaffFromACandidate` line 126: XCTAssertEqual failed: ("["CustomerHours.swift", "Hiring.swift", "GameState+StaffContracts.swift"]") is not equal to ("["Hiring.swift", "GameState+StaffContracts.swift"]") - a staff record from a cand
- `ItemModelsTests.testACompanysColoursComeFromTheBannerItWears` line 232: XCTAssertEqual failed: ("refused("That backdrop is for your player card.")") is not equal to ("applied") - 
- `MissionPaceTests.testAGoalSavedBeforeTakingsCountedDailyKeepsItsOldCount` line 102: XCTAssertGreaterThan failed: ("4903.58") is not greater than ("4903.58") - 
- `MissionPaceTests.testEveryDailyMoneyGoalOfAMidGameGroupIsFinishedWithinSevenPlayedDays` line 83: XCTAssertEqual failed: ("["d.h.rev.trade-cafe.big 2844 of 3200", "d.h.rev.family-venue.famh 2844 of 3200"]") is not equal to ("[]") - seed 7
- `MissionPaceTests.testEveryDailyMoneyGoalOfAStarterShopIsFinishedWithinSevenPlayedDays` line 71: XCTAssertEqual failed: ("["d.h.profit.trade-cafe.79 0 of 350", "d.h.profit.all.g0 0 of 350", "d.h.profit.all.g1 0 of 350"]") is not equal to ("[]") - cafe after 35 days
- `MoneyLiteralLintTests.testNoUnscaledMoneyLiteralsInTheEngine` line 299: XCTAssertTrue failed - Unscaled money-sized literal(s). Scale them with Currency.scaledPrice / Country.medianMonthlyWage, or list them in MoneyLiteralLintTests.allowed with the reason:
- `OwnerAttentionTests.testAShopNobodyTouchesRunsOutOfMoneyAndGoesUnder` line 53: XCTAssertLessThanOrEqual failed: ("12.0") is greater than ("10.0") - NO: median red week 12.0
- `PriceCeilingTests.testTheValueStepAtWeek26IsTheProfitRecordTimesTheMultiple` line 54: XCTAssertGreaterThan failed: ("-50894.57692307691") is not greater than ("0.0") - the median tended barber has a profit record at week 26: [-75842, -65101, -50894, -40816, -40533]
- `PricingDividendsDelegationTests.testStartingACompanyFillsInNoDocumentsAndBuysNothing` line 104: XCTAssertTrue failed - no document is applied for the player: ["fire_safety", "food_registration", "registration"]
- `PricingTests.testEveryPlanAndPackIsPricedAndMatchesStoreKit` line 60: XCTAssertEqual failed: ("nil") is not equal to ("Optional(3999)") - com.ledger.pro.yearly
- `PricingTests.testGoldPacksStayNearOneGoldPerNokAndNeverBeatTheBestPackRate` line 71: XCTAssertLessThanOrEqual failed: ("15.001500150015003") is greater than ("15.0") - gold.crate
- `PricingTests.testTheTableLoads` line 26: XCTAssertEqual failed: ("6") is not equal to ("5") - 
- `PrimeTimeChannelTests.testEveryCountryGetsTheChannelNamedFromItsOwnMedia` line 20: XCTAssertTrue failed - NO
- `ProductArtTests.testEveryGoodHasAPictureAndNewGoodsHaveTheirOwnFile` line 79: XCTAssertEqual failed: ("19") is not equal to ("16") - 
- `SalesRulesTests.testAShopWithNoStockStillSellsAndPaysTheOpenMarketForItsGoods` line 45: XCTAssertGreaterThan failed: ("0.0") is not greater than ("0.0") - shops no longer lose sales for missing stock
- `SalesRulesTests.testAnAddedItemIsListedWithItsOwnSwitch` line 137: XCTAssertEqual failed: ("refused("Your team can run 3 at once. Hire one more person to run more.")") is not equal to ("applied") - 
- `SalesRulesTests.testNoTradeEarnsWhileSettingUp` line 125: XCTAssertEqual failed: ("1137.72") is not equal to ("0.0") - cafe
- `ScenarioTests.testFranchisorGetsUnitsAndRoyalties` line 137: XCTAssertTrue failed - an applicant should sign within three years
- `StoreForecastTests.testTheBadYearCoversAnUnluckyRealYear` line 82: XCTAssertLessThanOrEqual failed: ("-702893.7153476522") is greater than ("-784637.2708816528") - oslo|4
- `StoreForecastTests.testTheForecastStaysWithinTheBandOfTheRealYear` line 71: XCTAssertEqual failed: ("-453320.08909495664") is not equal to ("-134398.6651687622") +/- ("197593.02420696925") - kiosk 7 trondheim|0
- `StoreOldSaveTests.testOldSavesEarnWhatTheyEarnedBeforeStoresHadTheirOwnTeams` line 27: XCTAssertEqual failed: ("508.0") is not equal to ("406.0") +/- ("8.120000000000001") - save_native_v17_cafe
- `StoreOldSaveTests.testStoresFromBeforeKeepSellingAsTheyDid` line 52: XCTAssertEqual failed: ("311.9610292394602") is not equal to ("281.9") +/- ("5.638") - 
- `TransportItemsTests.testTwoYearProbePerTrade` line 134: XCTAssertEqual failed: ("30217591.702067252") is not equal to ("-3174321.152283569") +/- ("63486.42304567138") - airline: the withItems must not change what the trade earns at default prices
- `TypedMoneyTests.testEveryPlaceThatTakesATypedAmountChangesItIntoTheGamesMoney` line 89: XCTAssertTrue failed - Marketplace/MarketplacePlayers.swift no longer has MarketPriceField(symbol: e.homeCurrency
- `UsedCarDealerTests.testASaleShowsItsRealProfitInTheBooks` line 370: XCTAssertEqual failed: ("271542.86") is not equal to ("237600.0") +/- ("2.0") - 
- `VenueItemsTests.testTwoYearProbePerTrade` line 166: XCTAssertEqual failed: ("-1473112.5017034558") is not equal to ("-2145484.786066653") +/- ("42909.69572133307") - nightclub: the withItems must not change what the trade earns at default prices
