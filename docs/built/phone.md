# Phone: what is built

The app was not compiled: there is no Mac here. No screen below has been seen running. Checks run: design-guard, keep-guard, file_map, parse-check, and engine tests for the engine changes (WorldLife, event queue, daily orders, real rules). App tests were written and not run.

## First stage (folder phone)

| Screen | State | Differs from the picture, and why |
|---|---|---|
| Home, Home open | built | Phone tab count unchanged (it counts badges, not questions) |
| Inbox, filter, menu | built | Opens on Needs you, not All: an existing test fixes the opening tab |
| Rankings, all states | built | The review average on the reviews row is left out |
| AirStay, search | built | "normal price" is a rule: price per square metre within 10% of the middle one in that city and kind, shown from three listings. The floating section bar is gone; the sections are on top |
| Maison, filter, menu | built | The menu is the game's usual help and feedback menu. Brand headings stay only when one category is chosen |

## Second stage (phone-money-inbox-pages)

| Screen | State | Not as drawn |
|---|---|---|
| 1, 1b, 1d message | built | The menu is a small sheet. The bill page shows money in the player's account. No banner picture and no term rows on the rent offer: the message does not carry them |
| 1c are you sure | not rebuilt | The game's usual confirm box is used, without the face |
| 1e handled | partly | Green outcome line and "Handled by"; no chat bubbles, no picture of the thing |
| 1f contest | partly | Buttons as drawn; no guest numbers: the message has only text |
| 2 to 2e reports | built | Issuer icon instead of the falcon. No button to the page the report is about. Lines are now plain words, written by the engine |
| 3 to 3d pay requests | partly | A page with a headline; every card is open, no "1 of 2", no yearly pay rows, no cost of yes to both |
| 4, 4b, 4c | built in the first stage | |
| 5, 5b to 5n private offers | partly | Headline, rows, one page per offer, real days left, confirm. No company picture, value, fee, tax, share bar, price slider, day marks or progress steps: the server sends none of value, fee, tax, trade, share or logo, and no new migration was allowed. The offer list is still a sheet |
| 0 inbox lines | partly | The private offers row is the old row, not "Private offers, 2" with a sentence |

## Fault package inbox-news-tours

| Fault | State | Test |
|---|---|---|
| 133 old top story | fixed | PhoneNewsTests.testAFrontPageOlderThanLastWeekIsNotTheTopStory |
| 134 customer faces | fixed | PhoneFaultTests.testAMadeUpCustomerHasTheSameFaceEveryTimeAndCountsAsAPerson |
| 137 order words | fixed | WorldLifeTests.testACafeOrGrocerOrderIsCountedInItsOwnWord |
| 138 lapsed order shown as warning | fixed | WorldLifeTests.testAnOrderThatLapsesIsNotAWarningAndALawsuitStillIs |
| 139, 269 news pictures | fixed | PhoneNewsTests.testAStoryAboutNoCompanyStillHasAPicture |
| 142, 151 developer notes | fixed | no test: removed text |
| 140 settings under the clock | fixed | no test: layout |
| 135, 136, 150, 190, 191, 228, 238, 239, 240, 267, 268 | gone with the rebuilt cards and headline | |
| 204, 225 save warning only in Settings | fixed, sheet is on the root | no test |
| 152 abroad page covered | fixed in the test route | |
| 177, 203 tour pictures | partly: the Rankings board picture only | |
| 195, 196, 202 tour faults | not fixed: they need runs of the screen tour | |
| 198 AirStay note | fixed | PhoneStayWordsTests |
| 271 same picture twice | fixed | PhoneStayWordsTests |

## Clicker designs, phone
Find friends opens the Friends page at once; the filtered inbox says so; "All" with three or more companies; Delete account row on the Account page. The currency on the Richest list was already there (Currency.compact writes it).

## Owner screenshot list, phone part
248 gone with the new AirStay sections. 256 the loading hero now uses the hero's own layout. Not changed: 126 (tab count), 238 (jet art), 281 (News tab is remembered), 282 (white inbox: an owner question). 103 is not a Phone page. 261 concerns migrations; none added here.

## Where a compile could fail
RankingsBoards.swift and RankHeroView.swift (rewritten), AirStayApp.swift and AirStayChrome.swift, LuxuryShowroom.swift, MessageDetail in InboxMailRow.swift, InboxView.swift message page, PrivateOffersView.swift, PhoneFaultTests.swift.

## Not checked
Large text, iPhone 17e and 18 Pro Max widths, the screen tours, every app test, the full engine suite.
