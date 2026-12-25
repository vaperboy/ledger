# Phone: what is built

The app was not compiled: there is no Mac here. No screen below has been seen running. Checks run: design-guard, keep-guard, file_map, parse-check, and engine tests for the engine changes (WorldLife, event queue, daily orders, real rules). App tests were written and not run.

## First stage (folder phone)

| Screen | State | Differs from the picture, and why |
|---|---|---|
| Home, Home open | built | Phone tab count unchanged (it counts badges, not questions). A saved icon order is kept, so Inbox comes first only for new saves |
| Inbox, filter, menu | built | Opens on Needs you, not All (owner screenshot fault 278 and its test). The card keeps the line of facts above the answers: in the game the question is often only a title, and the price and the date are in that line. The three dots open a small sheet, not a dropdown |
| Rankings, all states | built | Opens on Whole world. The reviews average is of the first company with reviews pages. With companies in several cities the city chip says Your cities |
| AirStay, search | built | "normal price" is a rule: price per square metre within 10% of the middle one in that city and kind, shown from three listings. The floating section bar is gone; the sections are on top. NOT BUILT: the drawn street corner with the outlined empty shop; cards keep the premises photos |
| Maison, filter, menu | built | The menu is the game's usual help and feedback menu. Brand headings stay only when one category is chosen |

## Second stage (phone-money-inbox-pages)

| Screen | State | Not as drawn |
|---|---|---|
| 1, 1b, 1d message | built | The menu is a small sheet. The bill page shows money in the player's account. No banner picture and no term rows on the rent offer: the message does not carry them |
| 1c are you sure | not rebuilt | The game's usual confirm box is used, without the face |
| 1e handled | partly | Green outcome line and "Handled by"; no chat bubbles, no picture of the thing |
| 1f contest | partly | Buttons as drawn; no guest numbers: the message has only text |
| 2 to 2e reports | built | Issuer icon instead of the falcon. No button to the page the report is about. Lines are now plain words, written by the engine |
| 3 to 3d pay requests | partly | A page with a headline; the first card is open, the others are rows that open as a page. No faces above the headline, no yearly pay rows, no cost of yes to both |
| 4, 4b, 4c | built in the first stage | |
| 5, 5b to 5n private offers | partly | Own page with Back, headline and who else is waited for, the first waiting offer as a card with See the offer, rows, Finished offers row, one page per offer titled Offer, real days left, confirm. Initials stand for faces. No company picture, value, fee, tax, share bar, price slider, day marks or progress steps: the server sends none of value, fee, tax, trade, share, face or logo, and no new migration was allowed |
| 0 inbox lines | built | One full card, then one-line rows; pay requests and private offers as one row with two discs and time left. Offers that wait are counted in the Inbox and Home headlines |

## Second reader's points
Fixed: app enum renamed PrivateOfferWords (it hid the engine's OfferWords); the old InboxHeader assertion; a filter chosen on Needs you now lists what it counts; new messages are counted on Needs you; one full card; group and offers rows; offers pages; Rankings own row while loading, pale last place, ten best in every view, counting rules back, city and country chips, review average, primary Try again; AirStay homes counted, "for company" headline, no chips above the cards; menu icons; Home and Inbox count the same way. Tests: PhoneReaderFaultTests.
Not changed: see the table (opening tab, facts line, dropdown, street corner, saved icon order).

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
RankingsBoards.swift and RankHeroView.swift (rewritten), AirStayApp.swift and AirStayChrome.swift, LuxuryShowroom.swift, MessageDetail in InboxMailRow.swift, InboxView.swift message page, InboxMailRow.swift group and offers rows, PrivateOffersView.swift, PhoneFaultTests.swift.

## Not checked
Large text, iPhone 17e and 18 Pro Max widths, the screen tours, every app test, the full engine suite.
