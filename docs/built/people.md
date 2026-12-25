# People: what is built

Branch `claude/w-m-people`. Engine tests run on Linux. App code and app tests are not compiled or run. No screen was looked at. In no build.

## Screens of part one

| Screen | State | Where |
|---|---|---|
| Person on the team | built | `WorkerProfileSheet.swift` |
| How he or she is doing | built | `WorkerDoingStep` |
| Extra duty | built, with the switch to Course | `WorkerExtraStep` |
| Course | built, no picture | `WorkerExtraStep` |
| Contract and warnings | built; Details is one tap away | `WorkerRecordStep`, `WorkerDetailsStep` |
| Manager before hiring | built, says goods are ordered by themselves only with a manager | `ManagerPage.swift` |
| Candidates | built, swipe or "1 of 4" | `ManagerPage.swift` |
| Pay offer | built, one tap on a wage makes the offer | `HireOfferPage` |
| Talk to the manager | built | `ManagerPage.swift` |
| The manager's page | built | `ManagerPage.swift` |

Behind "More" (the pictures forgot them): on a person, where they live, talk about the problem and the full report; on the offer, the pay slider, chance of a yes, monthly cost, staff flat and Change the terms. On the manager page: meet, report, dismiss or vote, and the help rows while behind target.

## Differs from the pictures
- The bottom bar is not forced to Group. The company part was ruled "the tab you came from stays lit" and these pages are opened from company pages, so they follow the same rule.
- The page backdrop is the company's own room, not always the library.
- Talk to the manager uses game icons; there are no pictures of scales, bell, abacus, star and chest. A tap shows the figures, then "Go for ..." sets it.
- No picture on a course and none on extra duties (none exist).
- The claim after being let go is named after the country's own waiting time, not always 26 weeks.
- Large face cut-outs are soft: the face pictures are small. Art is needed.
- The manager's figure reads "Fine" where the picture says "Content" (an earlier wording ruling, with its test).

## Rules changed in the engine
- A manager's usual pay is at least 110% of the best paid worker; candidates ask above that worker. `ManagerPeopleBuildTests`.
- The default profit target of a losing company is half the loss. A new manager at a poorly rated company gets a rating target one step up. Same file.
- "Profit" on the manager page is the company's last seven days. Same file.
- No trade jargon in manager words; "Restaurant and kitchen manager" is "Guest manager". Same file.
- The course "Pedagogy certificate" is "Teaching certificate".

## Faults
- CLICKER "people" 1 (no buttons to give support or time): done, `testABehindManagerGetsButtonsToHelpOnTheMainPage`.
- CLICKER "people" 2 (meet, report, questions, notice, vote): done, `testMeetingAndReportAndTheVoteHaveARow`.
- Owner shots 132 (small buttons): done, the page buttons are large and full width. No test.
- Owner shots 133 ("Manager" title repeated): done, the headline no longer repeats it. No test.
- Owner shots 147 (soft manager portrait): not fixed, needs larger art; the approved pictures ask for a large cut-out.
- talks-managers-loans 67, 94: done, `testProfitAWeekIsTheCompanysLastSevenDays`. 68, 69: done, `testTheBudgetStepperShowsTheMoneyOfTheCountry`. 184, 253: done, `testNoManagerWordsUseTradeJargonOrSayCoversIs`.
- talks-managers-loans 71 to 75, 116 to 124, 143 to 147, 169, 173, 179 to 182, 194, 254 to 258: done, tests in `PayTalkFaultTests`, `ChatFaultTests`, `LoanTalkFaultTests`, `FriendsFaultTests`, `LoanWordsTests`. The tap on "Not sent. Tap to retry" has no test.
- trade-figures-team 25, 28, 65, 66, 70, 78, 79, 80, 128, 183, 234, 265: done, `TeamFactsTests` and `TeamPagesTests`. 60 was already fixed. 22, 26, 29, 30, 48, 64, 131, 189, 270 belong to the company and figures builders.

## Where a compile error is most likely
`PeoplePageKit.swift`, `ManagerPage.swift`, `WorkerProfileSheet.swift`, `HireOfferPage`, `MBChatBubble.swift`, `BankLoanApply.swift`, the new app tests.

## Not checked
No app compile, no app or UI test run, no screenshot, no large-text look, no iPhone 17e fit. The golden save was regenerated for the new sold-out count.

## Second stage: staff-supply-person-more
Built in place: course list with pictures and "Pay" after a tap, the four course results and "hired away", extra duty with a sentence per job and who already has it, how someone is doing with one button, how the work goes, full report and "how well they could lead". The raise that keeps a leaver and the report figures come from the engine (`PersonStepsBuildTests`). Not built: the pictures of a new manager without a full month beyond the words "No full month yet"; the warning face on a leaver (no mood art for every face).

## Where 24 Dec and 25 Dec both drew a page (D121)
The 24 Dec picture is followed:
- One person (company-pages-1, 5): name as the headline, mood bar (it opens "How he is doing"), bubble, Talk and Give a raise, rows course, contract, full report. A pay request shows the thirteen-screens team page instead.
- Manager (suppliers-equipment-manager): a large portrait, verdict and questions, "runs since", figures and rows; no main button. Pay and bonus, meet, report, dismiss and the help rows are kept (not drawn there). The direction talk is the row "What he goes for".
- Offer (hiring-stores-buying-homes, 3): pay, slider, average, three quick wages, staff flat and terms, chance of a yes, Send the offer.
- Candidates for manager: face chips to switch person, "Talk to <name>".
Not in the pictures' way: extra chips "Extra day off" and "Barista course" on the offer (the game has no such offer), "can start Monday" (no start date in the game).
Team, Perks, Pay less: see the team note below.

## Worker hiring (hiring-stores-buying-homes.html, city-life/job-market.jpg)
- [x] N people a day give up waiting, with what a hire would change (`hiring-stores-buying-homes.html`).
- [x] N people applied: face chips, one person at a time, Talk to them (same file).
- [x] Name starts today: the payoff page after a yes (same file).
- [x] Why the wage is up: the third figure is the rise from prices and demand (`city-life/job-market.jpg` 1).
Differs: the red on the chart spreads the day's total by the shape of the served bars (no hourly record), "can start" is always today, the backdrop is the company room. Tests in `TeamFactsTests`, `CityJobsTests`, `TeamPagesTests` (app tests not run).

## Older mockup list, heading "people" (docs/qa/OLDER_MOCKUPS.md)
- [x] Gaps: the three hiring rows above.
- [x] One person (`company-pages-1.jpg` 5): `WorkerProfileSheet.swift`.
- [x] Your offer (`hiring-stores-buying-homes.html`): `HireOfferPage`.
- [x] Your manager (`suppliers-equipment-manager.html`): `ManagerPage.swift`.
- [x] A person asking for more pay (`thirteen-screens.html` 2): the person page's request state.
- [ ] Team (`company-pages-1.jpg` 4): see the team note.

