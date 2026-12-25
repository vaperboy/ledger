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
- `native/Engine/Sources/Businesses/Resources/marketing_insurance.json:/INSP/prop`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Replaced by the Fire and damage cover.
- `native/Engine/Sources/Businesses/Resources/marketing_insurance.json:/INSP/liab`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Replaced by the Customer claims cover.
- `native/Engine/Sources/Businesses/Resources/marketing_insurance.json:/INSP/prof`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Replaced by the Customer claims cover.
- `native/Engine/Sources/Businesses/Resources/marketing_insurance.json:/INSP/bi`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Replaced by the Lost income cover.
- `native/Engine/Sources/Businesses/Resources/marketing_insurance.json:/INSP/key`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Replaced by the Staff injury cover.
- `native/Engine/Sources/Events/StockInsurance.swift`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". The old stock policy; stock is part of Fire and damage and Theft. Its random stock losses were never switched on in the game.
- `test testEveryPolicyHasAnInsuredAmountFromRealValues`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testEveryCoverHasAnInsuredAmountFromRealValues.
- `test testAnOldSavePolicyHasNoStartDateAndGetsARenewalDate`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testASaveWithOldPoliciesAndOpenClaimsOpensRefundsSettlesAndForgetsThem.
- `test testRenewalSendsOneNoteOnlyWhenThePriceMovedNoticeably`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testThePriceIsFixedUntilTheRenewalWhichSendsOneReminderAndThenReprices.
- `test testUninsuredLossIsBookedDirectly`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testWithoutCoverThePlayerPaysAllOfIt.
- `test testInsuredLossPaysOutMinusExcess`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testAnInsuredLossPaysTheLossLessTheOwnShareAndOnlyOnce.
- `test testPremiumIsBookedAsInsuranceCost`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testBuyingPaysTheFirstWeekOnceAndTheWeekRunDoesNotChargeItAgain.
- `test testRandomStockLossesOnlyRollWhenSwitchedOnAndKeepBooksBalanced`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testAccidentsHappenOverTheYearsOnceInsuranceIsOpen.
- `test testStockInsuranceClaimLargerThanTheLossPaysOnlyTheStockLost`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testAnInsuranceClaimNeverPaysMoreThanTheDamage.
- `test testStockInsuranceClaimForStockThatWasNeverHeldPaysNothing`: owner, 24 Dec 2026, "old insurance policies can be removed and only use the simple ones". Now testAnInsuranceClaimNeverPaysMoreThanTheDamage.
- `native/Engine/Sources/Businesses/LocationDemand.swift`: owner, 24 Dec 2026, opening a new store follows the same principle as buying or renting a place. Replaced by Stores.swift.
- `test testOneBusinessHoldsThreeLocationsAndCapacitySumsPerBuilding`: same request, a store now sells only when fitted out, staffed and equipped. Now testOneBusinessHoldsThreeLocationsAndEachStoreKeepsItsOwnSpace.
- `test testForecastIsLowerInABadYearAndStartsWithWhatYouPay`: coordinator review, 24 Dec 2026, the forecast was not close enough to what is played, so the page shows only sure figures. Now testSalesNeededCoversTheMonthlyCostsOfTheStore.
- 25 Dec 2026, owner (D110): the Inbox question "What do you want to build? Pick an ambition" and the promise of it in the first-profit goal are removed; the page for answering it was taken out in November. The six long paths stay in the rules.
- 25 Dec 2026, owner (D111): the product "Magnate Pro, yearly" (com.ledger.pro.yearly, 39.99) is removed; Pro once becomes Plus for life. The full-screen Pro offer after the first profitable month is replaced by the starter pack offer. The lock on the three Stats charts is removed (they are free).
- 25 Dec 2026, owner (D114): "Colors can be removed fully I think unless you can figure out a way to make them sexy even with custom colors." The Colour tab of the company look editor and its flat colour choices are removed; a company's colours come from the banner or backdrop it wears. All colours were free, so nothing bought is lost; a company that had picked a colour keeps its banner and takes that banner's colours.
- 25 Dec 2026, owner (D114): "when doing reallistic logos they don't need to be company specific since they are mostly unlockables and purchasable." The symbol-in-a-rounded-square marks (one per kind of business) are no longer offered as logo choices; the drawn logo pictures are the logos, and a company that wore a symbol mark gets a free drawn logo in its place. The symbols themselves stay where they mark a kind of business in lists and on the map.
- 25 Dec 2026, owner (D114): "old unused code needs to be deleted." Code that nothing calls and that is no feature may be deleted, each item checked by a second reader first.

