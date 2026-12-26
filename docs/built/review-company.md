# Owner review of build 79, part "company"

Branch `claude/w-80-company`. Nothing here has been seen on a phone: no picture, film or UI test was run. The app is compiled by CI only; engine rules are tested on Linux.

## Pages

| Page | State | What differs from the drawing, and why |
|---|---|---|
| 22 Company Today | Built | Money says "This month" with rating and reviews beside it, one reason line, one card, one chart. A company with a manager that has traded shows the headline, three figures, daily bars and the manager with Talk. Sold state says the business is still open and shows the buyer. The picture on "This company no longer exists" was not changed (optional in the gap list). |
| 23 Manage | Built | One goods box "Stock" with days left. Team box outlined when places are empty and says "filled". Below the drawn boxes: a Licences box (D131), Jobs for project trades, a "Jobs and offers" row, and contract and software rows when the company has them. |
| 24 Results | Built | "Profit, last 30 days, estimated", graph, then the build 75 cost and sales parts. |
| 25 Settings page | Removed | See the table below. |
| 26 What you sell | Built | New companies sell nothing until one is switched on; older companies keep what they sell. The tutorial waits for a pick before the price step. Items not on sale are listed with a switch under the drawn rows, because picking has to happen somewhere. The "More" line stays (who sets prices, sales, marketing shortcuts). "Order <item>" shows only when the player orders by hand and something runs out within 3 days. |
| 30 Brand | Built | Group Brand shows the drawn headline, names and "One name for all?". Tapping a name opens that company's brand page (known by area, new look, train everyone), so those actions are kept. |
| 33 Licences | Built | Held rows say "Held" and the date; only required ones are marked; no renewal line on the paper. Documents and permits are listed under the licences. |
| 42 Sell | Built | "Put it up for sale", company card, "Whole business / A part of it", one worth line, loan, what you get, Details on its own page, "List for <price>". Once listed, the sell page shows the players who want it, Deal with, Renew and Withdraw. The friend choice for a part stays. The listed-on date is not shown (the server row does not carry it). |
| 43 Close | Built | See the rules below. |
| New company Today / Manage | Built | "New" pill in the first two weeks and the first-day box. Manage follows the page 23 drawing. The build 75 question and Partners cards were not added back. |

Page 27 (price of one item) was left alone.

## Where everything from the settings page went

| Was on settings | Now |
|---|---|
| Name, look | Company look (brush on the company page, now also for closed companies) |
| Papers and licences | Licences box on Manage |
| Owners and dividends, board | Group > the company > Owners. While Group is still locked: a "Sell or close" row on the company |
| Let the manager decide | Manager's page (`ManagerDecidesRow.swift`, one line in `ManagerPage.swift`) |
| Close for a while | Hidden (`LaterFeature.closeForAWhile`). "Open again" stays for companies already closed |
| Close for good | Group > Owners, next to Sell |
| Places, here and abroad | Group > the company (places) and Grow (abroad) |
| Brand | Group > Brand, tap the name |
| Jobs and offers | Row on Manage |
| Contracts, software | Rows on Manage |
| Partners | Group > Board (was there already) |
| Feedback | The feedback rows that are elsewhere |
| Stock exchange (from the sell page) | Group > Owners > More |

## Closing a company (money)

- Machines, vehicles, goods and stock become a sale that lasts 3 real days (`ClosingAuction.swift`).
- While signed in they are put in Bargains at half their usual price; a player who buys one pays into the sale.
- At the end the city buys what is left for a fifth of its value. Debts are paid first; debts left over are taken from the account, as before.
- Deposits, receivables, last takings and company-held luxury pieces are lost. Buildings the player owns stay.
- Other owners' share is taken from what is left over.
- Old saves: things kept from an earlier closing can still be listed as before.
- Stock that has no item of its own (the plain stock value of a business, dealer cars) cannot be put in Bargains; the city buys it.
- Tests: `ClosingAuctionTests`, `WindUpAndFiguresTests`, `CompanyEndTests`, `DayAccrualTests`, `TogetherPhoneTests`.

## Open questions for the owner or coordinator

1. "Auction" is a fixed-price sale in Bargains, not bidding. A bidding auction needs a new server table and functions; say if you want it. Computer buyers were not added (D127).
2. Debts larger than the sale still come out of the player's account. Should they?
3. Posting a sale to Bargains was not tried against the server. If the server refuses a lot, the city buys it at the end.
4. A player offline at the end gets the city price; if another player had bought in the last minutes, only the difference is added later.

## Engine tests (Linux)

- Every test group was run one by one. After the fixes, no test was found that fails with these changes and passes without them.
- These fail both with and without them (already broken on the base commit 1744e8b5, not touched here): CountedOneWay, Employment, FailureAndGrowth, GoldenSaveGenerator, HireOnePath, FoodRecipes, ItemModels, MileageAndCommissionFloor, MissionPace, MoneyLiteralLint, MoneyLoopMarket (crashes), PlayerMarketScreenReads, PricingDividendsDelegation, Pricing, PrimeTimeChannel, ProductArt, SalesRules, Scenario, StoreOldSave, OwnerAttention, StoreForecast, UsedCarDealer, TransportItems, VenueItems. Compared by test name, not by each assertion.
- Not finished within 55 minutes, with or without the changes, so not checked: BalanceGuard, BalanceGuardCityTrades, Playtest (2 tests passed), PriceCeiling. BalanceProbe was skipped.

## Tests changed because the rule changed

Closing: CompanyEnd, DayAccrual, TogetherPhone, WindUpAndFigures, OneAccountLimitedCompany now settle the closing sale before checking money. Nothing on sale: FirstDaySale, MacShotFault, Tutorial, FoundingPlace now pick a product first. Settings page: the app tests that named it were pointed at the new places; its own tests are logged in REMOVALS.md.

## Not checked

- The app compiles (CI run 51928283061). App unit tests were edited but not run.
- No screen pictures, films or UI tests. UI tours that used the removed settings page or the old switches on goods on sale were only partly updated (`FeatureToursCompany`, `FeatureToursNavCompany`).
