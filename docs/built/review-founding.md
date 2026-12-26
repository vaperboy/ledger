# Starting a company (D131, D133): what was built

Branch claude/w-80-founding, from claude/w-80-company. Drawings founding-1 and founding-2. In no build.

## Page by page
1. Choose a business: as drawn. Each card shows "X now" and "then about Y" from the game's own figures. The full trade list keeps the old one-figure "to open" price.
2. Name it: as drawn, with three suggested names from the game. The picture is the trade's own scene.
3. Sign the papers: as drawn. Paper names are the game's real names, not the plain ones in the drawing. Any paper that approves a room (fire safety) is listed as paid later. Share capital is not asked for (open question 1 in the drawing notes, built as drawn).
4. Registered: certificate and the player's own portrait. No company number (the game has none), no confetti, and the portrait is smaller than drawn.
5 to 7. The company page: header, progress bar, the list with one lit step for the first company, bank offer, Open the doors, and the ready state. The ready state shows the company's picture, not the person in work clothes.
8. Later companies: the same list, every step open in any order.

## How it differs from the drawing
- The loan is paid in when the player taps "Take the loan". The drawing shows no button; borrowing without a tap was not done.
- The goods step opens the supplies page, which has "Order the first goods" at the top while the company is not open.
- How you sell (customers or businesses), for trades that have both, is asked on the What you sell page, still only before opening.

## Rules
- A registered company has no place, equipment, goods, staff or loan, and never opens by itself.
- Before opening the only money that moves by itself is the weekly bookkeeping fee the game already charges every company. Rent starts when a place is rented.
- The start-up grant is paid when the first company opens, worked out as before (three weeks of costs, at most 30% of savings).
- There is no start difficulty setting in the game. The affordability test covers every country and every starter trade.
- Found while testing: a café and other food trades swapped their item list on opening, so the picked item went off sale. The real list is now installed at registration.

## Tests
- Engine, on Linux: CompanyRegistrationTests, TutorialTests, NothingOnSaleTests, founding, first-run funding, start choices and setup affordability suites passed.
- Golden and old save suites: the full engine run was compared with claude/w-80-join as it was then. GoldenSaveGenerator and two StoreOldSave tests failed on both. Not re-run against the latest join.
- App and every test target compile on Xcode 27 (run 51996148146).
- App unit tests, six classes in that run: 67 passed, 4 failed. One was this part (guide set-up marks), fixed in 11a087af8; CoachDirectorTests then passed 28 of 28 (run 52005691377).
- Still failing: three CompanyPagesBuild75Tests (company bar, price footer, price page). That test file and the source it reads match claude/w-80-join.
- Screen tours testF69_StartCompany and testF70_SecondCompany: each hit the 600 second limit with an empty log, so they are not verified. In the no-video mode a failing tour ends its lane without printing FAIL.
- The other app unit and UI tests have not been run.

## Removed
The old founding pages and the founding moment. Listed in native/plans/REMOVALS.md.

## Left in the code
The engine's old "found and open at once" path (used by the family café start, the loan start and tests) and the app's contract page for buying a place while founding, which nothing opens now.

## Open questions
1. Should the loan be taken by itself when the player pays for the place, instead of by a button?
2. Should later companies be offered a normal bank loan on the list? Today they have none there.
3. The UI tours that play days after founding use a test shortcut (setup.finish) instead of walking the list. Is that enough?
4. The pictures of these pages have not been looked at on a phone.

## Second pass, from the coordinator's pictures (build 79)
1. No supply warnings for a company that is not open and has nothing picked. Engine test.
2. Before the first opening Home shows no profit line or "Today you lost", and the card says "Not open yet". The ledger is unchanged.
3. The day report's reminder names only what is missing; its button is the next step. Engine test.
4. The tutorial bubble has its own strip under the header on Home, the start pages and the set-up list, so it covers nothing there. Other pages keep the floating bubble. Not looked at on a screen.
5. The chosen name is filled into a light name box. The "..." button is off the founding and set-up pages.
6. The bank offer uses the page's card, with body-size text.
7. New films testF69_StartCompany and testF70_SecondCompany, and the screenshot tour now goes through Registered and the set-up list. See Tests.
