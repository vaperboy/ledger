# Approved removals

A feature, rule, picture, file or test may only leave the game when it is listed here with who asked and when. `native/tools/ci/keep-guard.py` stops the commit and every Mac build otherwise. A replaced thing is listed with what replaced it. An asterisk at the end covers everything below that name.

- `native/App/Ledger/Features/Group/OwnerSquares.swift`: owner, 24 Dec 2026, "The 100 squares are stupid". Ownership is one slim bar.
- `native/App/Ledger/Features/Inbox/InboxKindChips.swift`: owner, 24 Dec 2026, "Everything should be much smaller". Topics are in the filter's options.
- `feature Build`: owner, 24 Dec 2026, renamed to Map, same content.
- `feature Build: plots, construction, buildings, letting empty land`: owner, 24 Dec 2026, renamed to Map, same content.
- `test testANewCompanyOpensAtLevelNineBeforeGroupAtTen`: levels moved by the owner, 24 Dec 2026. Now testANewCompanyOpensAtLevelFiveBeforeGroupAtSeven.
- `test testBoardNeedsTheManagerLevelAndASeat`: managers open from the start, owner 24 Dec 2026. Now testBoardNeedsOnlyASeat.
- `test testLevelOneToSeven`: levels moved by the owner, 24 Dec 2026. Now testLevelOneToFive.
- `test testCafeShowsEveryStepOfAnOpenCompany`: longer tutorial, owner 24 Dec 2026. Now testCafeShowsTheWholeStoryOfAnOpenCompany.
- `test testNextDayEndsTheTutorial`: longer tutorial, owner 24 Dec 2026. Now testNextDayMovesOnToTheCustomers and testTheLastStepEndsTheTutorial.
- `test testEveryStepShowsAndCompletesAtLevelOne`: longer tutorial, owner 24 Dec 2026. Now testTheWholeTutorialByDoingWhatItSays and testTheWholeTutorialWithWrongTurns.
- `test testPhoneTileCountsReadPlainly`: owner, 24 Dec 2026, "revert to app icons on phone". Now testPhoneAppsAreSmallIconsFourARow.
- `test testClampsWhenBarIsOutsideFrame`: fade under the bar rewritten for speed, owner 24 Dec 2026. Now testOnlyTheStripUnderTheBarIsRedrawn.
- `test testStopsAreOrderedAndInsideUnitRange`: same rewrite. Now testTheFadeStartsAboveTheBarAndEndsAtItsMiddle.
- `native/Engine/Sources/Businesses/LocationDemand.swift`: owner, 24 Dec 2026, opening a new store follows the same principle as buying or renting a place. Replaced by Stores.swift.
- `test testOneBusinessHoldsThreeLocationsAndCapacitySumsPerBuilding`: same request, a store now sells only when fitted out, staffed and equipped. Now testOneBusinessHoldsThreeLocationsAndEachStoreKeepsItsOwnSpace.
- `native/Engine/Sources/Production/TownWholesale.swift`: owner 22 Dec 2026, one goods market: auto-sell at the market price replaces the town buyer. Now GoodsSales.swift.
- `native/Engine/Sources/PlayerMarket/MissingOfferFiller.swift`: owner 22 Dec 2026, one goods market: government imports and the computer players replace the filler. Now import buying in GoodsMarketReads.swift.
- `native/Engine/Sources/Property/Resources/buildings.json:/materialPrices`: owner 22 Dec 2026, one price per good and country. Build materials use the goods price from production.json and the market.
- `supabase/tests/shared_land.sql`: owner 23 Dec 2026, one addressable city: migrations 0200-0204 replace the land claims. Now the city SQL tests.
- `test testConstructionMaterialPricesMatchBuildModule`: owner 22 Dec 2026, one price per good and country. There is no second price table left to compare.
- `test testEveryChartPointHasADateAndTheCurrentWeekIsNow`: owner 23 Dec 2026 approved the candle chart with the Invest mockup (commit 32d1d8603). The dated axis is PriceWords.axis in PriceChart.swift, now tested by testTheDatedAxisRunsFromTheFirstToTheLatestBarWithoutRepeats.
- `test testExpiredOfferCountsAsMissing`: owner 22 Dec 2026, one goods market: government imports and the computer players replace the filler.
- `test testFillerCreatesFairPriceListingsAndSkipsUnknownBase`: owner 22 Dec 2026, one goods market: government imports and the computer players replace the filler.
- `test testFillerIsIdempotent`: owner 22 Dec 2026, one goods market: government imports and the computer players replace the filler.
- `test testFillerListsOnlyGoodsWithoutLiveOffer`: owner 22 Dec 2026, one goods market: government imports and the computer players replace the filler.
- `test testFillerPriceFollowsMarketMedian`: owner 22 Dec 2026, one goods market: government imports and the computer players replace the filler.
- `test testOpenMarketMarkupMatchesTheFiller`: owner 22 Dec 2026, one goods market: government imports and the computer players replace the filler.
- `test testSoldLeftoversLeaveTheBooksAtCostAndComeBackAtTheTownPrice`: owner 22 Dec 2026, one goods market: auto-sell at the market price replaces the town buyer.
- `test testTheTownBuysLeftoversAtFortyPercentOfTheBasePrice`: owner 22 Dec 2026, one goods market: auto-sell at the market price replaces the town buyer.
- `test testTownBuysLeftoversAtFortyPercent`: owner 22 Dec 2026, one goods market: auto-sell at the market price replaces the town buyer.
- `test testTownPurchaseWithTinyOrNegativeQuantityIsNotFreeStock`: owner 22 Dec 2026, one goods market: auto-sell at the market price replaces the town buyer.
- `test testTradesMoveTheBandForLaterListings`: owner 22 Dec 2026, one price per good and country. Player trades still move the price of goods, through the hourly market job on the server, which also sets the band; the engine no longer takes a median of the last trades itself. Now testTradesDoNotMoveTheGoodsBand and market_trades_move_prices.sql.
- `test testWeeklyRunWithdrawsLiveGoodsListingsAndTheStockIsFreeAgain`: owner 22 Dec 2026, one goods market: auto-sell at the market price replaces the town buyer.
