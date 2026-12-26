# Night faults 79

Branch `claude/w-79-faults`, cut from `claude/w-79-join` (985b23243) as the coordinating session asked. Fault list: `docs/qa/CLICKER.md` on `claude/mac-map`. Simulator: iPhone 18 Pro, iOS 27, debug build. Pictures: `docs/qa/night79/faults/`.

## Fixed here

| Fault | Cause | Fix | Proof | Picture |
|---|---|---|---|---|
| A swipe to scroll signs the founding paper | Any stroke longer than a quarter of the box counted as a signature | A signature must also run across a quarter of the box width (all signature boxes) | `testASwipeToScrollDoesNotSign` failed, then passed; swipe on screen leaves "Sign the paper first" | sign-before, sign-swipe-after |
| Price details: "You have £61,211 now" to a player with £7,000 | The page showed an internal padded figure | Show the real savings | `testTheFirstFoundingSaysTheMoneyThePlayerReallyHas` | details-before, details-after |
| Price details: rows under "To open" add to £52,491, total says £37,491 | £15,000 "keep ready" money listed although the first founding does not pay it | Leave that group out of the first founding's list | `testTheFirstFoundingRowsAddUpToToOpenToo` | details-before, details-after |
| "Low cost" badge on a £28,148 trade while £983 ones exist | Badge used another price than the card shows | Badge uses the shown price | `testNoTradeMarkedLowCostCostsMoreThanOneThatIsNot` | lowcost-before |
| Customers: "Open the Map tab to place this business" for a placed café | Regulars need a map spot that is only given when the map opens | Read them from a copy with the spot given, as "Who lives nearby" already does | `testACafeHasItsRegularsBeforeTheMapWasEverOpened` | regulars-before |
| Choosing a lawn removes the plot's trees | A chosen lawn replaced the whole default dressing | Choosing only the ground keeps the default trees | `testChoosingOnlyTheGroundKeepsTheTrees` | lawn-before |
| AirStay: "This is a office in London" | The sentence always used "a" | "an" before a vowel | `testAnOfficeTakesAn` | office-grammar-before |
| "1 are yours" on the map list and Store headlines | No singular form | "1 is yours" | `testOnePlaceIsYoursAndTwoAre` | - |
| A store icon drawn behind "More locations" runs into its progress ring | The locked card was given a picture that sits under its own words | No picture on this card | `testNothingIsDrawnBehindTheMoreLocationsWords` | places-before, places-after |
| Scrolled Inbox turns black behind its title, which cannot be read | The header used the dark game colour on a light phone page | It takes the page's own colour | `testTheScrolledHeaderTakesThePageColourSoItsTitleStaysReadable` | inbox-header-before, inbox-header-after |

## Checked, already right on this base

| Fault in CLICKER.md | Seen now |
|---|---|
| "Cash changed today −£4,173" on the first report | Report reads +£63 sales, −£17 supplies, +£46 total, cash changed +£63 |
| Team paid at founding never hired; wages left out of the monthly cost | Founding says "You do the work yourself"; monthly cost has no wages; Team says no staff |
| "£711 more than yesterday" | £63, equal to the net worth change |
| "Run out tomorrow" against "in 7 days" | Today and Suppliers tile both say 6 days |
| Plot buttons white on white after leaving and coming back | Readable |
| "SIGNED" stamp over the text | Clear of the text |
| Bank bill without a minus sign | Today's list shows minus signs (the old £347 bill itself was not reproduced) |
| Level 30 player coached like a beginner | No first-steps card on Home with several companies |
| Rent greyed with no reason | Tapping the greyed button gives the reason |
| Weather line on Home does not open the weather | Opens News on the weather |
| Swipe on the price slider / from the left edge | Edge swipe goes back and the price stays |
| Job ad gives no answer | "Ad for barista, 28 days left" and "Your search is out" |
| Jobs and offers is empty with no button | Says why and offers sign-in |
| Locked Luxury gives no answer | Notice: "Luxury is locked. Unlocks at level 22" (Rankings was open in this game) |

## Questions for the owner

1. The signing page says "£1 of it is still yours". £1 is the share capital a UK company is registered with. Should the line stay, show a different amount, or go?
2. The opening loan repayment is counted in the company's monthly cost, but the loan is recorded as yours. So "Sell" shows Debts £0 and closing pays you £20,435 while you still owe about £32,000. Whose debt is it?
3. The marketing page suggests spending £4,500 when the bank has £2,687. What should it suggest when money is short?
4. Group shows "Up £45.6k in 30 days" (value) and "Results −£8.3k in 30 days" (profit). Should the words tell them apart?
5. One office reads "Few people pass by" on the map and "Passing trade: Normal" in AirStay. The two come from different measures. Which one is true?
6. Choosing a fence, flowers or benches on a plot still removes the default trees. An existing test says so on purpose. Should the trees stay?
7. On the first day report the arrow at the top left means "Continue": the report closes and the waiting question opens. Should it go to Home instead, with the question left for later?

## Seen, not fixed

| Seen | Note |
|---|---|
| The map page of a rented floor unit (17 Williams Row) has an empty area where the picture should be | Fixed by another helper on `claude/w-79-join` (251b414ae); I did not look at it after. Picture before: place-picture-blank |
| "6 609 people pass a day" uses a space, money uses a comma | The figure follows the phone's region setting |
| The top news story opens with its headline and no text | That story has no text to show; whether it should is not known |
| "Soil found 104%" | Still shown; the right rule is not known |
| Menu list "about 9 a day", price page "10 buy a day" | Not a fault: one is last week's sales, the other today's forecast |

## Not checked

- Old saves: company looks and places were compared in the save data, and only the Home page was compared on screen.
- An Inbox message with a bill in build 77 was not photographed (see `claude/mac-night`).

- Supplier pages, My look and characters, research, franchise, assistant manager, football, trophies, building style and movement between pages: left to the other helpers, as asked.
- "Cor fo..." cut sign choices: not looked for on the sign step.
- A reserved shop you cannot afford: no reserved offer came up.
- An American court on licences, and the same picture for House and Mansion: art, not checked.
- A wrong coach hint: the runs had the coach turned off.
- Larger and smaller iPhones: one size only.
- The full app test suite and the full engine suite: only the tests named above and their neighbours were run.
- After-pictures for the regulars, lawn, "an office", "1 is yours" and "Low cost" fixes: their proof is the tests.

## Old saves opened in build 77: differences only

Build 77 is 99cd42ad8. Two sources: a save made by build 75 (1175b06f79) on the simulator, with 77 installed over it; and the golden saves in the engine tests, opened by the 77 engine and compared record by record. Pictures: `docs/qa/night79/saves/`.

| Difference | How big | Why |
|---|---|---|
| Money in the bank is higher, goods in stock are fewer | 75 save: £16,119,006 to £16,119,295; net worth the same | 77 pays back unused bought hours as money when it opens a save |
| Bought stock is counted in other units | Stock records change; no other kind of record does | Same change to goods |
| Last week's profit reads differently | Same save: £941 in 75, £277 in 77 (gym £986 to £325, café −£45 to −£48) | 77 works the figure out differently (after tax, day by day). Which is right was not established |
| Companies with no chosen logo show a leaf | Both companies in the 75 save: dumbbell and croissant became the same leaf | 77 gives a default logo by kind of trade where 75 showed the trade picture |
| Very old web-format sample only: two companies go and money changes | 14 companies to 12 (a holding company and "Furuly", a start-up); cash up by about 9.6 million | Not established, and not compared with 75 |

Nothing else differed in companies, staff, buildings or the player's look. Saves older than format 17 are refused by both 75 and 77.

8. Should a company that never chose a logo keep its trade picture, as in build 75?

