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

| 27 Price | Built | No right price (D133): no Fair button, no Cheap or Premium, no verdict. Slider, how many would buy, up to two shops of real players nearby (nothing shown when there are none), "Use this price" at the bottom, everything else on "More". With a manager or adviser setting the price the same page shows with the switch "Let the manager set the price". |

## After the coordinator's pictures (SHOTS79)

- Company page: the header picture fades and scrolls away with the page; the name in the bar is centred.
- Today: no staff row or line legend under the hours chart; values under the manager's daily bars; no "From X" line when the title already names them.
- State pill is back ("No staff yet", "New", "Closed", "Shut down", "Sold"). `CompanyStatePagesTests` opens the closed, shut down and sold pages; app tests are not run by the build.
- Manage: the Customers tile is left out because Customers lives on Phone (D131). Licences shows only when there is something to get. Stock always says days left. "Jobs and offers" only for trades that have jobs.
- What you sell: items on sale have pictures, the headline names what runs out, days left on rows, one Order button, extras behind "Add something new". The game only knows what goods a trade needs, not what each item needs, so the count is of the trade's ingredients.
- Licences: the picture is framed from the top. It is still the same picture.
- Ratings use one format on Today and Manage.
- "You need 1072 a week" was a fault, not only wages: the figure used today's price of one item, so a price change rewrote it (85 became 1826 in the test). It now uses what the last 7 days of sales actually brought in. Test: `SalesNeedTests`.

## After the pictures at 5b7252b0a

- "4,780 lost" against "-2 in 7 days" was the manager's hiring fee: it was in the manager page's figure and not in Today's daily figures. Today, the manager's page, Home and Group now show the same 7 day total, and Today and the manager's page name the one-off amount on its own line. "You need" leaves one-off costs out. Tests: `OneOffWeekTests`.
- Price page: larger bold price; with a manager only the controls are off.
- What you sell: the headline names the best seller and its pace; items that cannot be switched on yet are listed behind "Add something new".
- Rent letters come from "City of <city>". A real player as landlord still reads "Your landlord": the save holds no name for them.
- Licences: documents and licences are one list with one count.
- Car showroom profit in whole pounds; optional extras behind one row; machine page draws the chosen action against doing nothing, and the gear is now a row on the page; "Room for one more?" shows the company's own place.
- Tour steps `testT55_closed/bust/sold/gone` picture the four stopped states. Not run yet.
- Not done: the cream bottom bar on "Room for one more?" (the page already has the company colours; the bar is the app's), and the headline near the top bar on a scrolled list.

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

1. "Auction" is a fixed-price sale in Bargains, not bidding. The server's auctions hold only collectible pieces (an item definition, a serial number in the server's collection, rarity limits), so they cannot carry closing lots. Missing for bidding on machines, vehicles and stock: auction rows with lot kind, good or asset, quantity and seller company; server holding of the lot while bidding runs; minimum and top price rules for these kinds; and paying the winning bid into the closing sale. Computer buyers were not added (D127).
2. Debts larger than the sale still come out of the player's account. Should they?
3. Posting a sale to Bargains was not tried against the server. If the server refuses a lot, the city buys it at the end.
4. A player offline at the end gets the city price; if another player had bought in the last minutes, only the difference is added later.

## Engine tests (Linux)

- Every test group was run one by one. After the fixes, no test was found that fails with these changes and passes without them.
- These fail both with and without them (already broken on the base commit 1744e8b5, not touched here): CountedOneWay, Employment, FailureAndGrowth, GoldenSaveGenerator, HireOnePath, FoodRecipes, ItemModels, MileageAndCommissionFloor, MissionPace, MoneyLiteralLint, MoneyLoopMarket (crashes), PlayerMarketScreenReads, PricingDividendsDelegation, Pricing, PrimeTimeChannel, ProductArt, SalesRules, Scenario, StoreOldSave, OwnerAttention, StoreForecast, UsedCarDealer, TransportItems, VenueItems. Compared by test name, not by each assertion.
- After the last changes only the groups they touch were run again (NearbyShopPrices, NothingOnSale, Tutorial, LaterFeatures, ClosingAuction, SalesNeed, CompanyToday, StorePlans): all passed.
- Not finished within 55 minutes, with or without the changes, so not checked: BalanceGuard, BalanceGuardCityTrades, Playtest (2 tests passed), PriceCeiling. BalanceProbe was skipped.

## Tests changed because the rule changed

Closing: CompanyEnd, DayAccrual, TogetherPhone, WindUpAndFigures, OneAccountLimitedCompany now settle the closing sale before checking money. Nothing on sale: FirstDaySale, MacShotFault, Tutorial, FoundingPlace now pick a product first. Settings page: the app tests that named it were pointed at the new places; its own tests are logged in REMOVALS.md.

## Not checked

- The app compiles at 514b9f75 (CI run 51974364323). App unit tests were edited but not run.
- No screen pictures, films or UI tests. UI tours that used the removed settings page or the old switches on goods on sale were only partly updated (`FeatureToursCompany`, `FeatureToursNavCompany`).
