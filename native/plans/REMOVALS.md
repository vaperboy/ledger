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
- `test testForecastIsLowerInABadYearAndStartsWithWhatYouPay`: coordinator review, 24 Dec 2026, the forecast was not close enough to what is played, so the page shows only sure figures. Now testSalesNeededCoversTheMonthlyCostsOfTheStore.
