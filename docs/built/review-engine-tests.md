# Engine tests of build 77 (part "engine-tests")

Proof is `swift test` on Linux unless said otherwise. "Cause" is the commit that changed the behaviour, found by running older copies of the engine.

## Settled

| Case | Cause | What was done | Proof |
|---|---|---|---|
| UsedCarDealer: a sale's real profit | Daily booking (35f0e3ad5) spread last week's car sale over the next days again | **Engine fixed** (`DayAccrual`): one-off car sales are not spread | test passes |
| ItemModels: company colours from the banner | c14743864 put "Harbour at dusk" back to player card only, against D114 | **Engine fixed** (cosmetic data) | test passes |
| Employment: no figures in feedback | be0ec3511 put "4 weeks" into the wait message | **Engine wording** "four weeks"; StaffFacts test expects the same sentence | both suites pass |
| StoreOldSave: old saves earn what they did | Weather now moves each day's sales (a8e92db20) | Week figure for v17/v18 re-recorded (406 to 508), same 2% band. Over 4 weeks +7%, over 12 weeks -4%, cash slightly lower | test passes |
| StoreOldSave: stores keep selling as they did | D110 (second location at level 6) and batch 34 (9a1ac1e0a) shifting the computer rival's random draw | Test sets level 17 as recorded and takes the rival factor out; same band | test passes |
| MissionPace: goal saved before daily takings | Daily booking: both counts now start level | Test follows | test passes |
| SalesRules: no trade earns while setting up | Daily booking: a shop that opens during a day books that day | Test checks setup days, plus a shop that stays shut for 14 days | test passes |
| SalesRules: shop with no stock | D115: goods are ordered by hand without a manager | Test: sells nothing until ordered, then sells | test passes |
| SalesRules: added item has its own switch | The real price list is installed at opening (88262a745); the test helper switches all six on | Test makes room first. Real founding offers only the core item | test passes |
| CountedOneWay: one pace on an item row | Fresh food shows no days left (29a60d91) | Test allows that for made-fresh items only | suite passes |
| FoodRecipes: wine is ageing | D115: the test never ordered | Test orders by hand | test passes |
| PriceCeiling: value step at week 26 | D115: the test never ordered | Test orders by hand | test passes |
| Scenario: franchisor gets units | The untended cafe lost its margin (0.18 to 0.02), so applicants refused | Test tends the shop | test passes |
| Pricing: plans match StoreKit | D111 removed Pro yearly | Test: sold plans match, Pro yearly absent | suite passes |
| Pricing: table loads | D111 added a sixth gold pack | Count 6 | suite passes |
| Pricing: gold per NOK | D111's 99.99 pack for 1,500 is 15.0015 a dollar | That pack is pinned exactly; the others keep the limit of 15 | suite passes |
| ProductArt: new goods have pictures | 3b5089c52 added three | Count 19 | suite passes |
| PrimeTime: channel per country | Plain channel words (4b2942a71) | Test reads the new words | suite passes |
| HireOnePath: one place creates staff | A "what if I hire" preview works on a copy of the game | Test allows it and checks it cannot write to the game | suite passes |
| PricingDividends: no documents at founding | D115 founding: the free police paper goes with the signature (47ad40f58) | Test: no paid paper is bought | suite passes |
| MoneyLiteralLint | Seconds in a day and character canvas sizes | Added to the allowed list with reasons | suite passes |
| GoldenSave: fixture equals generator | Rules changed since it was written | Regenerated. Other branches that change engine rules will need to regenerate it again after joining | passes in the last run |
| TransportItems and VenueItems two-year probes, TypedMoney | Not reproduced on this code | Nothing | passed in the first run |

## Open: needs the owner

| Case | What happens | Choice to make |
|---|---|---|
| MissionPace: daily money goals of a starter shop and of a mid-game group (2 cases) | Takings are counted day by day since 25 Dec. A one-person shop selling a few jobs a week can have two empty weeks, and a shop losing customers can miss a goal it was on pace for. A car wash sold nothing for 14 days, so its goal of 1,100 could not be met. Touching the shop every day does not remove these misses | Offer no money goals to businesses with only a few sales a week, or keep a missed goal open, or accept that goals can be missed (the note of 25 Dec in OWNER_REQUESTS says they can) |
| OwnerAttention: a shop nobody touches | Goes into the red in week 12 (test: by week 10) because nothing is ordered without a manager (D115). It still goes bankrupt in time | Accept week 12, or make an untouched shop lose money faster |

## Open: not fixed

| Case | What is known |
|---|---|
| FailureAndGrowth: careless play ends in bankruptcy within 5 weeks | Norway passes this case at the weekly balance but the test counts the first one-day dip. In Lithuania the cafe does go bankrupt (week 17), but the bank's weekly check comes before the month-end bills, so it sees the account recovered and starts its 4 weeks late (first under the limit at week 8). Broke between 6d4e109e5 and 6814da73b. Needs work in the debt rules |
| StoreForecast: forecast stays near the real year | Cafe in Trondheim: forecast -950,893, real -1,430,934. Kiosk in Trondheim: forecast -453,320, real -161,469. Failing since before 25 Dec 10:49 |
| StoreForecast: the bad year covers an unlucky year | Kiosk in Oslo: bad case -712,931, real -836,799 |
| BalanceGuard: capital-heavy trades | The boutique loses about 12% a year (limit 10%). Cause not traced |
| FailureAndGrowth: a sensible active player grows | Not on the list of 32. Lithuania, seed 3 goes bankrupt in week 39. Fails the same way on the untouched base (6b8686b65) |

## Last run

281 tests in every touched suite plus golden and old saves, after merging `claude/next-build` (3 commits): the only failures are the two open MissionPace cases.

## Not checked

The app was not run and no screen was looked at. BalanceGuard was run once, at the start, not after the changes.

## App tests (17 failures on 5cfea6859)

Proof: run 51985002089 (143 of 145), then run 51996535363 at fd5b7f554 for the two classes that failed (28 of 28). The other classes were not rerun after that commit.

| Test | Verdict | What was done |
|---|---|---|
| NavigationStack: market opens once | Game fault | Opening the market while it is already open keeps the asked company |
| TeamPages: missing people | Game fault | "Salespeople", not "SalesPeople" |
| CityMapCalm: far district says how many match | Game fault | No price tags when zoomed right out, so district counts show |
| PictureLoad: nothing decoded while drawing | Game fault | Eight screens decoded pictures on the main thread; they use the normal loader |
| MarketPages: short sheets (3) | Game fault and stale list | Map city picker, map person, inbox message menu and AirStay search are full pages. Card list follows the code: rules card added, two removed |
| HomeSummary: company in trouble moves up | Test out of date | Companies have no cash of their own (one account); the test raises an alert for the company |
| InboxSummary: unread count | Test out of date | A handled info message goes to News, not the Inbox; the test counts an unread document and checks the info one is in News |
| RouteHit: top bar icons | Test out of date | Feedback moved into the header menu, so two picture buttons |
| AirStayWords: search stays on top | Test out of date | `explorePage` is a function |
| ManagerHiring: saved shortlist | Test out of date | The one binding left belongs to the hidden assistant manager |
| CityMapCalm: street names | Test set-up | Its made-up districts were packed so tightly no street name could fit |
| UnfinishedFounding | Test set-up | Uses story `.fresh`, as the app does |
| OneFloorHouse | Test set-up | "UK", not "GB" (the mock server already turns GB into UK) |
| CityMapMenu and TeamPages: percent words | Test set-up | Number style pinned to English |

Run 51985002089 (attempt 2): 143 of 145 passed. The two left:

| Test | Cause | Done |
|---|---|---|
| AirStayWords: the listing shows the premises | 702a58b72 put the building of the place on the cards, falling back to the premises photo (docs/built/review-home.md, "AirStay"). It replaces the photo-only card of item 245/246 | Test now expects that card line |
| CityMapCalm: a search tags the matches | Game fault from c45685678: it removed price tags far away to make room for the district counts | Tags are back; the district counts are placed before them |

## Two more cases from the coordinator

| Test | Cause | Done | Proof |
|---|---|---|---|
| MileageAndCommissionFloor: commission only, mix and fix keep the minimum wage | Whether a worker accepts a pay basis depends on a hash of the person's id, and the ids changed | The test picks a worker who agrees; the rule is unchanged | Suite 3 of 3 on Linux |
| FailureAndGrowth: a sensible active player grows but not too fast | The test's player never ordered goods, and D115 has goods ordered by hand without a manager. Hiding the weekly plan and day offers is not the cause: all six results are identical before and after | The player orders what is short each day; no bankruptcy | Passes on Linux |
| FailureAndGrowth: careless play, taxIgnored | Open. It fails for NO as well as LT (the table above named only LT), also at 7df127419, so not from the later merges. NO first under the limit week 12, bankrupt week 21; LT week 8 and 17 | Nothing changed | Still fails |
