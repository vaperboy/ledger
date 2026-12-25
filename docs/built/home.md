# Home package (claude/w-m-home)

Not compiled and not seen on a screen: there is no Mac here. No screenshot was compared with the mockups.

## Screens
| Mockup | State |
|---|---|
| home-top | replaced by the older top (D121), see below |
| more | second row opens in place; now holds only Records and Feedback |
| home-today | built; Today sits under the companies with tighter spacing |
| results | built (new page, `Features/Home/HomeResultsPage.swift`) |
| day-report | reshaped to thirteen-screens 1 (D121), see below |
| whole-day | built |
| choice | built |
| offer | built |
| company | not this package; only the rows that lead to it |

Next day, the date turning and the report closing are unchanged; "Day report" reopens the last report without moving the day or closing the week again.

## Differs from the picture, and why
- Offer: no landlord row (the game has no landlord).
- Choice: each card shows the option's own sentence, not a separate "+390 kr today" figure.
- Company banner line: the existing plain reason or the payback countdown; "21% booked this week" is not made.
- Delivery and weather rows use icons, not the drawn pictures. "?" is the info mark.
- Season row keeps "Next reward: ... N real days left".
- "Day report" shows only for a report seen since the app started (reports are not saved).
- The offer is also a row in the Inbox, so "waits in your Inbox" is true.
- The team row is the newest message a hired person handled today.

## D121 and D122 (older top, one way in)
First screen follows docs/mockups/round2-home-group-profile-company-store-1.jpg: header (face, name, level and date, gold, brush, bell), net worth large with the change over the month, large bank card with its picture and balance, Bank/Invest/Goals/More, "Profit this month" with its line, company cards side by side. Scrolling gives approved-2026-12-25/home/home-today.jpg (Today, deliveries, weather, team, city, Goals). Not compiled, not run, not seen on a screen; not measured that the cards sit above the bar on a small phone.

Differs from the older picture: the gold amount is added (asked); the company card also says "7 days" and one plain line (kept facts); the card logo is the company's own on its banner, not a drawn object; the end of the row has "See all" and "Start a business" cards; the profit line draws months (days until two months exist) and is missing until there are two points; with a debt, its title stands above the net worth and the debt card above the circles.

The earlier "Today a little higher, first row without scrolling" no longer holds: the older top fills the first screen (D121).

One way in: see native/plans/REMOVALS.md. "N things need you" is the bell number. The day offer row is the bell and the Inbox. Rivals, your moves, cash changes and tax are on The whole day.

Left for the coordinator: Results (from the profit line) and Records (Profile) both show results over time; merging them needs the Records page's builder. The gold amount and the bell are shortcuts to the Store's gold page and the Inbox, both drawn, so kept. docs/qa/ONE_WAY_IN.md did not exist when this was built.

## Day report first page (thirteen-screens.html, screen 1)
- [x] Back arrow and date on top, reason headline, figure with its word, seven bars, plain rows with the amount, one button at the bottom. Not compiled, not seen.
- Kept: paid-off stamp (green line on the company's row), bank line under the figure, "Next day" line, The whole day (lines open there, D107), the day animation and what follows (unchanged).
- Differs: colours stay the app's own, not the cream of that sheet; rows are one per company (name, reason, that company's result) because the game does not price each reason; the button is the report's next step, with Continue on the arrow; with no next step the button is Continue and there is no arrow; bars appear from three days.

## Player walk faults (docs/qa/CLICKER.md, seen on b549e491e)
- 1 fixed. The first trading day compares with the money and net worth after opening, in the report and on Home. Test testTheFirstDayComparesWithTheMoneyAfterOpening (failed before).
- 14 fixed. A choice taken from the day report is asked over the page the player is on, not in the Inbox; its button says Decide. Tests testAChoiceFromTheDayReportIsAskedWhereThePlayerIs (app, not run), testAnOpenDecisionIsTheNextStepAndIsDecidedFromTheReport. After closing it you are on Home, not back on the report. The cut answer cards: already gone (the Inbox question card was rebuilt after that build).
- 15 fixed. The weather line opens News on Weather. Test testTheWeatherLineOpensTheWeatherPage (app, not run).
- 16 "More" jumping to Phone: already gone (More opens a row on Home). Bell against Phone badge: the Phone now shows a dot for something new, the bell counts what waits for an answer; already changed. "step 0" fixed: Home says "Season N, 50 steps" before the first step; test testASeasonNotYetBegunNeverSaysStepZero (app, not run). "Tier" wording: the one left (wardrobe source line) now says step. "Premium: No reward" on empty steps: not done (season contents, not this package).
- 20 two ways in: Home's own are done (D122, above). The bell, the face and the Bank and Invest circles stay as drawn; the matching Phone tiles belong to the Phone package.

Engine checks for these: 106 report and history tests pass. ReportsTests/testWeeklyReportsAddUpToTheBooks fails (8 checks) here and the same way on claude/next-build (batch 40); not this package, not fixed.

## ONE_WAY_IN.md, home rows (D123)
| Row | State |
|---|---|
| Records into Results (Q2) | not done: the owner keeps both |
| Net worth tap, More > Records | done; Records opens from the Profile |
| Today's figure plain, unused trading case | done |
| Bank card and money line plain | done |
| Goal and season rows | removed |
| Gold in header | removed |
| All apps | done |
| Brush, Change look, More circle (Q3) | removed; feedback is Home's last line |
| See all, `.allCompanies`, HomeCompaniesRoute | removed; every company has a card |
| Start a business (Q4) | stays on Home |
| "All N companies" on the day report | removed; The whole day row names the count |
| `endLines` | removed |
| GoalsPassStrip | removed |
| Top goal listed twice | done; Claim all and counts still include it |
| Second "next unlock" line | not done (optional) |
| One answer page (Q6) | partly: `store.ask(id)` opens an open question on the day report's page (Home bell, report step); the Inbox rows are the Phone package's. Answered or expired messages and fact links are not on that page, so the Inbox message page must not be deleted yet |
| GoalRowFrame | removed |

The crash split of claude/w-m-crash is merged and kept (HomePanel is its own view). Not compiled, not run, not seen on a screen.

## Faults (docs/qa/screens34/home-goals-pass.md)
Fixed with a test: 5/232, 6/248, 15/245, 132/149, 158, 244, 7/157 (word "step"; SeasonPassTests, MBSkinCatalogTests). 8, 9, 10, 235, 275/281 have source checks in HomeInboxFaultTests, not measured layouts.
Fixed without a test: 230 (banner stacks at large text; covered only by the width test), 160 (tiles print the reward title).
Already fixed by w-p-design-kit: 12/20 (LookPanel hands the bar its colour).
Not done: 160 the portrait at step 3 is still a photo on white (art). The pass name (Battle Pass or Season Pass) is the owner's choice.

## Tests
Engine: HomeWordsTests, DayReport, DayPayoff, DayMoves, DayLoop, Season and Cosmetic suites on Linux. next-build (batch 37) is merged in; a loss whose biggest line was "Last week's final count" had no words there (DayReportExplainsTests failed), now it has. The full engine suite was not run on the merged code. App tests and UI tours are edited and not run.

## Likeliest compile errors
`Features/Home/HomeCards.swift`, `HomeToday.swift`, `HomeResultsPage.swift`, `Features/Reports/DayReportScreen.swift`, `Features/Decisions/DecisionPopup.swift`, `Design/Charts/MBDayBars.swift`.

## Player testers' list (CLICKER_DESIGNS "home")
1. What runs out and when to order: done. First row of Today, and the company banner's second line. Uses supplyAlerts(); the engine commit 2e70968c of claude/w-m-supplies is cherry-picked here. Tap opens the company's Suppliers page (the order step itself is that package's). Test testHomeSaysWhatToOrderAndWhen.
2. Money line: done ("Bank: ... in, ... out. ... was contracts, not part of the loss."). Test testBankFiguresSayWhatTheyAre.
3. Losers first among the four companies: done. Test testTheWorstLoserIsNeverPushedOffHomeByWinners.
4. Home currency: done for Home cards and day report company rows (rows add up to the day total; test testCompanyRowsOfTheDayReportAddUpInHomeMoney). The company list already used home currency. For the money builder: with a company abroad the day report total converts each company's money and the 7-day Home total does not; not changed here.
5. Back on the choice and offer pages: replaced by sheet home-day-turn, which has no back arrow and no "?" (Decide later and Open inbox are the ways out).
6. More than four companies on the day report: done (worst three, best one, All N companies). Test testTheDayReportShowsTheWorstThreeAndTheBestOfManyCompanies.

## Owner screenshot leftovers (OWNER_SHOTS_LEFT, day report and Home)
- 38 values on the week chart: done. No test.
- 41 running costs breakdown: taken from the base's named money lines; not checked on a screen.
- 45 "Profit today" rows gone: done. "Running costs" keeps its name.
- 47 report fits one page: the first page is short by design; not measured.
- 50 "In N hours" line on the first page: done. No test.
- 103 header fade and walk picture n32-home-low: the list is cut off at the header's lower edge and the header's ground is solid once scrolled, so nothing is drawn behind the name and date on any backdrop. A soft fade stays just below the edge. Test testNothingScrolledCanBeReadThroughTheHomeTopBar (checks the code, not pixels). Not seen on a screen.
- 109 money against loss: done with tester item 2.
- 126 Phone tab count: now a dot. No test.
- 281 bell opens the Inbox itself, not the remembered News tab: done. No test. News still sits among the filter chips (Phone package).
- 282 white Inbox: not done, needs the owner's answer.

## Second stage (D118)

### home-first-days
| Picture | State |
|---|---|
| 1 no business yet, m1 last one closed | built (the line under the headline says what is in the bank, not the start loan) |
| 2 first goal | built |
| 2b list open, m2 folded | built |
| 3 overdrawn, 3b bank selling | built |
| 4 reminders, m3 | built as a full page; examples have no names, no city picture; m3 is the iPhone's own page |

### home-day-turn
| Picture | State |
|---|---|
| 1 next day | not changed, on purpose (today's date animation stays; no harbour film) |
| day report | already the approved page |
| 2, 2c question and answer | built. The answer line is the game's own result lines; the price is shown only where the game has one |
| 2b sure | built with a normal "Pay ..." button (owner: plain buttons, no holds) |
| offer | built (from the first sheet), footer as here |
| 3 to 3c big moment, "Also won"/"Also today" | built as full pages (`Design/Events/MBMoment.swift`); the flying object and old card drawing are deleted (REMOVALS.md). Contract start/end stay as the game's own two words under the term capsules |
| 4 alarm extra rows | built: "The bank sells first/last" (overdraft and forced sale), "Two weeks cost in all" and "They are back" (strike; the daily cost is the game's estimate). "Open the team" leads on the strike, "Open the company" added to the last warning. Vote choices, "Your bank", "Your group" and the sold price rows are not made: the sold and board messages do not carry those numbers |
| 4 alarm priced choice | the card and Choose; the confirm is the game's own dialog, not the opened card with "has / left after" |
| 5, 5b reward | full page with "Not now"; "Which company?" rows come from the existing use bar |
| 6 marks | Beat, Met, Missed are seals |
| order after the day | questions first, then alarms, then moments (test testQuestionsComeBeforeAlarmsAndMomentsAndNothingShowsTwice). An alarm still comes before a moment, as before. Rewards and the review open as before |
| "Hold to buy" | plain Pay button (owner: no holds) |
