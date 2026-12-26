# Review pages 59 to 61 and 64 to 68

Not seen on a phone yet: no pictures or film were taken. What compiled is in the last section.

## 59 Suppliers and stock
Done: titled Supplies; days left or "runs out" on the right with an arrow, no bar and no price; "From the government, <city>"; bought hours are in the main list; the line under the headline says which goods are fine.
Differs:
- The button stays "Order all three". The order is not one week: the engine orders up to the cover the company keeps (1.15 to 1.8 weeks above this week's use), so "1 week of" would be untrue.
- Bought hours say "Paid, as used" instead of days left: hours are not stored, so they never run out.
- When no good is fine the line still says the last day to order.

## 60 Choose a seller for one good
Done: picture, headline, seller note, three figures, Cheapest first, selectable rows with the cheapest preselected, above or below average, "Buy from <seller>", weekly difference, "See the seller", subtitle "Suppliers for <company>", no More row and no feedback row.
Differs:
- A player's offer shows no distance when the game has none.
- Without a manager, the order button from your own seller stays under "Buy from" so it is always there. It is missing only while an order is already on the way and you are not short.
- "Use my own" and "Stop using my own" stay as one row at the bottom.

## 61 One supplier and your deal
Done: your current supplier opens the deal layout (face or crest, good card, market price, fact rows, End the deal). A deal with a player opens the deal page from the good too. Delivery speed and Local or imported are two rows (D132). "More about them" is gone from this view.
Differs:
- No "Message" button anywhere. The server's deal chat only covers marketplace offers, not supply deals, and text messages only work between friends.
- The price of a player deal reads "a kg, at most", not "delivery included": the server buys from the seller's listing at that price or lower, and the page claims nothing about delivery.
- Sellers you do not buy from keep their old page, with "More about them".

## 64 Equipment
Done: no count line, no "Machines" heading when there are only machines, Optional extras under the machine list.

## 65 One machine
Done: titled with the machine; "If you do nothing for N weeks" with the chance of breaking; three cards with name and price and one sentence; main button pinned at the bottom; one sell action.
Differs:
- The menu at the top right is a settings icon. It holds selling, Take out of use, Sell all, the details (value, condition, built, warranty) and the manager switch.
- "List for sale" shows only when the machine cannot go to the inventory.
- Vehicles keep their details on the page, since they have no three cards.
- The manager sentence stays "Within the weekly budget, listed under what <name> did": the game has no limit per service.

## 66 to 68 Company look
Done: opens on Logo, Banner and Name, titled Company look; no start page, no Switch company; "You are trying" bar with Use it; "N more to win" row; the banner colour sentence; banner in use first; names no longer touch the scroll edge; "People find you by this sign." on Name; three picture tiles for the kind of sign; name rule unchanged.
Hidden: Where seen and Share the company card, through LaterFeatures.companyShowcase.
Kept: building rows show only for saves that already have a decorated building or an owned roof style.
Not checked: whether the clipped banner letters are gone, and the three sign tiles at large text.

## Open questions
1. Should supply deals get their own message thread (a new server migration)?
2. Should "1 week" ordering be a real rule, so the button can say it?

## Seen but not fixed
`SupplierListModelTests.testTheContractSaysWhatAndHowMuchInOneLine` reads `SupplierMoreScreen.swift`, which did not exist before this work either.

`StoreOldSaveTests` fails three checks (508 against 406 for the v17 and v18 cafe saves, 312 against 282 for stores). The numbers are the same on the starting commit 1744e8b5.

## Engine tests on Linux
LaterFeaturesTests, ClockScanTests, LegacySaveTests, StoreOldSaveTests and SaveRoundTripTests: 29 tests, only the three failures above.

## What compiled
GitHub run 51925377673 (which=build) passed design-guard and app-build on commit 1f7a7e50. Later commits change only this file. The app's own tests and the screen tours were not run.

## D134: own goods need a manager
Done:
- Without a manager, goods from your own farm or factory no longer reach your shops by themselves. With a manager they still do.
- Old saves without a manager switch those goods to "Your own production" once, at the next day. Player deals and your own supplier companies are kept. The usual runs out warning and the Home line cover them.
- On a good's sellers page your own production is the first row and preselected, with its Order button. It shows "No charge"; freight is paid when the order leaves, as before.
Differs:
- Farm goods still reach your factory without a manager. The owner's answer was about your own shops, factory lines buy their inputs by themselves, and `GroupChainTests` covers that flow.
- If your farm holds nothing, the order says so and you pick another seller.
Tests: `OwnGoodsByHandTests` (the no-manager test failed with 450 units before the change).

Engine tests on Linux (golden, old save, supplier, market, manager and farm suites): 907 run, 8 skipped, 11 failures. The same 11 fail on `claude/w-80-join` without this change (GoldenSaveGenerator, MissionPace, PlayerMarketScreenReads, PricingDividendsDelegation, SalesRules, StoreOldSave). When the golden save is next written it also needs the new "mog" key.

## Fixes after the coordinator's pictures
- A company that never chose a logo gets a free one by trade and number, different from the player's other companies while free ones last. It is saved at the next day and when any logo is chosen; chosen logos never change. `StartingLogoTests` covers it; `CompanyLookTests` now expects a free logo, not the trade's fixed one.
- The selected sign tile's frame hugs the sign; "more to win" shows three whole logos; the gold pill is on its own line under "Company look".
- Tabs on company pages use the page's accent colour for the chosen part, as Today, Manage and Results do.
- Engine tests (golden, old save, player save, look suites): 151 run, 4 failures, the GoldenSaveGenerator and StoreOldSave ones noted above. The golden save will also need the saved logo when next written.
- Not seen in pictures.

## Failing app tests and the car distributor
- "No banner" first: already fixed by the company look work. The settings test: already removed by the join branch.
- Profile pill: the page was wrong, it now has the extra 4 points at large text. My look and Store tests searched for old code and old words; the tests now name the current ones.
- A car dealer without a brand contract now orders from the "Government import". Its margin is unchanged (10%), lower than every brand, so it stays dearer. Old saves keep money and stock (`CarImportTests`). The car brands themselves are still invented names.
- `UsedCarDealerTests.testASaleShowsItsRealProfitInTheBooks` fails with and without these changes.

GitHub run 51951558647 (which=build) passed design-guard and app-build on 18513f4a. The app's own tests and pictures were not run.

For the coordinator: `claude/w-80-join` fails keep-guard since f70e2e35 renamed `testAShopWithNoStockStillSellsAndPaysTheOpenMarketForItsGoods`. a7d2bc08 adds the line to `native/plans/REMOVALS.md`; merge it before compiling the join branch.

## Coordinator's list after joining
- Harbour at dusk is card-only again, as the server has it (d3c7fadb had made it "both", which left the night set with no card piece). `ItemModelsTests` wears another company backdrop instead. No server change.
- A current seller reads "You buy here", not "Yours".
- Bought hours are their own part at the end of Supplies.
- Name tab has "Save the sign" again; "Use it" shows in the bar while trying. The screen tour treated the three tabs as pages; it now checks that each tab shows its part.
- Film `testF90_SuppliesRunOut` with `-showcase-supplies`: the café's shelves are empty, no manager, two "Showcase player" sellers beside the Government import (`ShowcaseSuppliesTests`).

## Film run 51973311743
`testF90_SuppliesRunOut` passed, so the Order button and the seller list were reached, but the recording was empty. The same job ran the app tests: 34 failed. No other branch ran them since `claude/next-build` (5 listed), so there is no like-for-like baseline. From the messages none points at this part's changes, except the known `testTheContractSaysWhatAndHowMuchInOneLine` (reads a file that does not exist); this was judged by reading, not by a test run without the changes.

Two re-runs of the film job ended without a new recording (no Mac runner took the job the first time). The film still has to be shot: `which=proof`, `only=testF90_SuppliesRunOut`.
