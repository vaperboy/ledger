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
- `native/App/Ledger/Resources/Content/art/building.brick.*`: the four test cut-outs, replaced by the full sprite set (building.<country>.<style>.<look>); owner approved picture buildings, 24 Dec 2026, sent through the coordinator.
- `native/Engine/Sources/Property/Resources/people.json:/reasons/best`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/reasons/shortQueue`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/regulars/distanceScale`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/regulars/friendChance`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/regulars/most`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/shopping/distanceScale`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/shopping/queueWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/family/priceWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/family/qualityWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/older/priceWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/older/qualityWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/student/priceWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/student/qualityWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/worker/priceWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
- `native/Engine/Sources/Property/Resources/people.json:/stages/worker/qualityWeight`: swarm manager, 25 Dec 2026, the person card uses the same rules that decide sales. An unreleased own weight, replaced by CityFootfall and Satisfaction.word.
