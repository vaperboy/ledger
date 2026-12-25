# Home package (claude/w-m-home)

Not compiled and not seen on a screen: there is no Mac here. No screenshot was compared with the mockups.

## Screens
| Mockup | State |
|---|---|
| home-top | built |
| more | built (second row opens in place) |
| home-today | built; Today sits under the companies with tighter spacing |
| results | built (new page, `Features/Home/HomeResultsPage.swift`) |
| day-report | built |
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
- The Phone badge on the bottom bar is unchanged.
- The offer is also a row in the Inbox, so "waits in your Inbox" is true.
- The team row is the newest message a hired person handled today.

## Behind More or moved
Change look, Records, Feedback (only when feedback can be sent), All apps. "N things need you" is the bell number. The day offer row is the bell and the Inbox. Profit chart is on Results. Rivals, "Also today", your moves, cash changes and tax are on The whole day. "Around town" is one row in Today with the count of the rest. "Mostly <company>" on the old trading line is gone.

## Faults (docs/qa/screens34/home-goals-pass.md)
Fixed with a test: 5/232, 6/248, 15/245, 132/149, 158, 244, 7/157 (word "step"; SeasonPassTests, MBSkinCatalogTests). 8, 9, 10, 235, 275/281 have source checks in HomeInboxFaultTests, not measured layouts.
Fixed without a test: 230 (banner stacks at large text; covered only by the width test), 160 (tiles print the reward title).
Already fixed by w-p-design-kit: 12/20 (LookPanel hands the bar its colour).
Not done: 160 the portrait at step 3 is still a photo on white (art). The pass name (Battle Pass or Season Pass) is the owner's choice.

## Tests
Engine: HomeWordsTests, DayReport, DayPayoff, DayMoves, DayLoop, Season and Cosmetic suites on Linux. next-build (batch 37) is merged in; a loss whose biggest line was "Last week's final count" had no words there (DayReportExplainsTests failed), now it has. The full engine suite was not run on the merged code. App tests and UI tours are edited and not run.

## Likeliest compile errors
`Features/Home/HomeCards.swift`, `HomeToday.swift`, `HomeResultsPage.swift`, `Features/Reports/DayReportScreen.swift`, `Features/Decisions/DecisionPopup.swift`, `Design/Charts/MBDayBars.swift`.
