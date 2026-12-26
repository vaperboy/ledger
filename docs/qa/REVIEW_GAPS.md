# The owner's review against the game, 26 Dec 2026

Read-only comparison of every page the owner answered with version b969459cf, checked twice. The owner's words: docs/qa/OWNER_BOOK_ANSWERS.md. The picked drawings, side by side: docs/mockups/owner-review/pNN-picked-N.jpg. Decisions: D131 and D132 in docs/DESIGN_DECISIONS.md win over a question below.

## start-home

### 1 · Start menu and loading (matches, none)
Differences:
- The new-game and saved-game menus equal the picked pictures. The loading screen (logo, tip, gold line) was checked from code only.
Files: App/Ledger/Features/Root/StartView.swift, App/Ledger/Features/Root/LaunchLine.swift
Seen: p79/A01, P63, P64 against rev80/p01-picked-1.jpg. No picture of today's loading screen; LaunchLine.swift.

### 2 · What's new (matches, none)
Differences:
- From code: same pill, Skip, painting, label, title, text and Next / Start playing.
Files: App/Ledger/Features/WhatsNew/WhatsNewStage.swift, App/Ledger/Features/WhatsNew/WhatsNewData.swift
Seen: No picture of today. p02-picked-1.jpg; WhatsNewStage.swift.

### 3 · Sign in and keep your game (small-differences, small)
Differences:
- The full sign-in page and the 'Which game do you keep?' page match the drawings (from code).
- A second way in: a guest opening Rankings or Friends gets a small 'Sign in with Apple to use ...' card instead of the drawn full page. The drawing says the full page opens the first time a guest touches anything shared.
Work:
- Make Rankings, Friends and the other guest gates open the one full sign-in page and remove the small card.
Files: App/Ledger/Features/Account/AccountPage.swift, App/Ledger/Features/Account/ChooseGamePage.swift, App/Ledger/Features/Account/AppleGate.swift, App/Ledger/Features/Phone/PhoneTabHost.swift, App/Ledger/Features/Friends/FriendsScreen.swift
Seen: No picture of today. p03-picked-1.jpg; AccountPage.swift, ChooseGamePage.swift, AppleGate.swift:27, PhoneTabHost.swift:64-65, FriendsScreen.swift:47.

### 4 · Terms (small-differences, small)
Differences:
- Looks the same as 77.
- The 'Your profile' text still promises trophies, which are now hidden.
Work:
- Take 'and trophies' out of the profile sentence.
Files: App/Ledger/Features/Account/TermsView.swift
Seen: p79/A02-terms.jpg against book/new77/A02; TermsView.swift:14.

### 5 · Make your character (small-differences, small)
Differences:
- Layout of all five steps equals 77. The people are the new character drawings.
- To check: the darkest skin colour is ringed, but the face shown is clearly lighter than that swatch (in 77 it matched). The cause was not confirmed in code.
Work:
- Run the face step for each skin colour and check that the faces shown match the ringed swatch; fix the face mapping or the picture if not.
Files: App/Ledger/Features/Start/FounderSetupScreen.swift, App/Ledger/Features/Cosmetics/AvatarLook.swift, App/Ledger/Design/CharacterPictures.swift, App/Ledger/Resources/Content/art/character/characters.json
Seen: p79/A03-A07 against book/new77/A03-A07; AvatarLook.swift tones and characters.json faces.

### 11 · Allow reminders (small-differences, small)
Differences:
- The three examples are dark rows with line icons and general texts. The drawing has light notification cards with a company logo, an item picture and a face, with real names.
- Plain dark background; the drawing has the city behind.
Work:
- Draw the three examples as notification cards with logo, item picture and face, using names from the player's game.
- Put the city picture behind.
Files: App/Ledger/Features/Home/ReminderPromptSheet.swift
Seen: No picture of today. p11-picked-1.jpg; ReminderPromptSheet.swift; RootView.swift:54.

### 12 · Next day and day report (small-differences, medium)
Differences:
- The date film only changes 'day month'. The drawing has the weekday, the old date faded above, and a round play button with a seven-part ring 'Day 6 of 7'.
- The whole-day page has extra blocks the drawing lacks (a win line, what is yours, news, reasons, rivals, 'Cash changed today'); contract payments sit under 'Not in today's result'.
Work:
- Add weekday, faded old date and the 'Day N of 7' button to the Next day film.
- Bring the whole-day page to the drawing's order: 7-day bars, money rows, day result, contract payments, in the bank, the two coming lines.
Files: App/Ledger/Features/NextDay/NextDayCover.swift, App/Ledger/Features/NextDay/DayCover.swift, App/Ledger/Features/Reports/DayReportScreen.swift
Open question: The whole-day drawing has no rivals, news or reasons. Remove them, or keep them below what is drawn?
Seen: No picture of today's date film or whole-day page. p12-picked-1.jpg; NextDayCover.swift, DayCover.swift, DayReportWholeDay in DayReportScreen.swift.

### 13 · Results over time (matches, none)
Differences:
- From code: same title, 7 days / Month / Year, profit figure, daily bars, Best day, Net worth and change rows.
Files: App/Ledger/Features/Home/HomeResultsPage.swift
Seen: No picture of today. p13-picked-1.jpg; HomeResultsPage.swift.

### 14 · A question or offer (big-differences, large)
Differences:
- A question opened from the Inbox shows the after-Next-day page ('A question for you', Decide later, Open inbox), not the drawn 'Message' page with menu, date, days left and what happens if you do not answer.
- The message has no figure rows (pay now / with the raise / more each month) and no manager quote bubble.
- Paying a choice uses a tap button ('Pay X') with 'You have' / 'Left after you pay'. The drawing has a hold button, the company's money by name and the other choices dimmed.
- The result screen has no 'Next question 2 of 3' preview; its heading is just the choice name.
- An offer has no landlord row and no back or ? buttons, and the day's choice is not titled 'Today's choice'.
- 'Take the offer' acts at once. The drawing asks 'Take the cheaper rent?' with 'Pay X' / 'Not yet'.
- The 'Pay requests' group: the top card only has 'Answer' (drawing: the choices with costs and 'Open the message'), and there is no '1 of 2' flow that shows the next person after you answer.
Work:
- Open Inbox questions and offers as the drawn Message page; keep the other page for after Next day.
- Add figure rows, quote bubble, days left and the no-answer line.
- Add the hold confirm, the offer confirm pop-up and the next-question preview.
- Add the person row, back / ? and titles on offers and the day's choice.
- Rebuild the Pay requests group with choices on the card and the step-through flow.
Files: App/Ledger/Features/Decisions/DecisionPopup.swift, App/Ledger/Features/Decisions/DecisionCards.swift, App/Ledger/Features/Inbox/InboxView.swift, App/Ledger/Features/Inbox/InboxMailRow.swift, App/Ledger/Features/Inbox/InboxQuestionCard.swift, App/Ledger/Core/GameStore.swift
Seen: p79/F01, F02 against p14-picked-1 and 2; DecisionPopup.swift, InboxView.swift, InboxMailRow.swift (MessageDetail), GameStore.openMessage. No picture of the offer or result screens.

### 15 · Alarm (small-differences, medium)
Differences:
- Money alarm: a small ring gauge instead of the two large figures (you are short / time left), the four-part week bar and the 'Last warning' stamp.
- Board vote: only a ring. The drawing has time left and your vote as large figures, plus rows on what the board can choose and what happens if you do not vote.
- Company sold: stamp and vote bar exist, but not the money you got, what the buyer paid, or the 'Your bank' / 'Your group' rows.
- Fire: the footer 'Choose one to go on.' is missing.
- 'Choose' on a paid option acts at once. The drawing opens 'has / left after' with Back and hold.
Work:
- Give the money and board alarms the two-figure layout and rows.
- Add the money figures and rows to the sold alarm.
- Add the footer.
- Add the confirm step for paid choices.
Files: App/Ledger/Design/Events/MBAlarm.swift, App/Ledger/Design/Events/MBEventKit.swift, App/Ledger/Design/Events/Families/MBDebtEvents.swift, App/Ledger/Design/Events/Families/MBBoardEvents.swift, App/Ledger/Design/Events/Families/MBBreakEvents.swift
Seen: No picture of today. p15-picked-1.jpg; MBAlarm.swift, MBDebtEvents.swift, MBBoardEvents.outvoted. The strike alarm matches from code.

### 16 · Money trouble (small-differences, small)
Differences:
- Today adds a 'Ways out' heading, a 'The bank sells first' list and a 'Your loans' button.
- The footnote 'If nothing changes, the bank sells unused things first and your shops last.' is missing.
- 'Pause new hiring' in the drawing does not exist. The spare van row is hidden on purpose.
Work:
- Remove the heading, the sells-first list and the Your loans button.
- Add the footnote.
Files: App/Ledger/Features/Bank/MoneyTroublePage.swift
Open question: The drawing offers 'Pause new hiring, saves until June'. The game has no such choice. Should it be built?
Seen: No picture of today. p16-picked-1.jpg; MoneyTroublePage.swift.

### 17 · Big moments and rewards (big-differences, medium)
Differences:
- Reward card: the character does wear the item, but in a framed box under a gift icon and thumbnails, with 'Use now' and 'Not now'. The drawing has the character large, a close X, a gold 'Already added' row and 'Wear it now'.
- Choosing a company: small name chips after pressing 'Use now'. The drawing lists companies with what each wears now and 'Use here'.
- Level up: unlocks are titles with 'Now open', without pictures or what they give; the headline is 'Level N', not 'Big trades are open to you'.
- New rank: headline differs from 'Well done, NAME'.
- Contract signed: term capsules instead of the start-to-end timeline.
Work:
- Rebuild the reward card as drawn.
- Replace the chips with the company list.
- Give unlock rows pictures and descriptions and use the drawn headlines.
- Draw the contract timeline.
Files: App/Ledger/Design/RewardThumb.swift, App/Ledger/Design/Events/MBMoment.swift, App/Ledger/Design/Events/Families/MBRewardEvents.swift, App/Ledger/Design/Events/Families/MBDealSignedEvents.swift
Seen: No picture of today. p17-picked-1.jpg; RewardThumb.swift (RewardRevealCard, RewardStage, RewardUseBar), MBMoment.swift, MBRewardEvents.levelUp.

### 18 · Quarterly review (small-differences, small)
Differences:
- Target cards are four stacked lines. The drawing has title and 'now X' on one line and two columns.
- 'Not this quarter' and 'Later' are stacked, not side by side.
- Small wording differences ('Cash not below' for 'Never end below', 'Your targets for ...' for 'Your two targets').
Work:
- Lay out cards and buttons as drawn and align the wording.
Files: App/Ledger/Features/Stats/GroupReviewPopup.swift, Engine/Sources/Simulation/GroupReview.swift
Seen: No picture of today. p18-picked-1.jpg; GroupReviewPopup.swift; GroupReview.options.

### 19 · Goals, missions and levels (small-differences, small)
Differences:
- The Battle Pass card (avatar, tier, days left, next reward) between Level and Today is gone. The rest matches.
Work:
- Put the Battle Pass card back under the level card.
Files: App/Ledger/Features/Goals/MissionsPage.swift
Seen: p79/G13, B06 against p19-picked-1.jpg; MissionsPage.swift body.

### 20 · Battle Pass (big-differences, large)
Differences:
- The owner asked for a new design. Today's page is the old one, and no drawing exists.
Work:
- Draw new Battle Pass options, get the owner's pick, then rebuild the page and the collection.
Files: App/Ledger/Features/Season/BattlePassPage.swift
Open question: You asked for a new Battle Pass design and there is no drawing yet. Shall we draw a few for you to pick from?
Seen: p79/G14, G15; answers row 20.

### 21 · Trophies and collections (hidden-as-asked, none)
Differences:
- Trophy rows are gone; achievement pop-ups and cards stay. Only the Terms text still mentions trophies (page 4).
Files: Engine/Sources/GameCore/LaterFeatures.swift, App/Ledger/Features/Profile/ProfileBento.swift
Seen: p79/F08, F09, G22; docs/built/hide.md.

### note: Start page · Start page, like 75 (matches, none)
Files: App/Ledger/Features/Root/StartView.swift
Seen: p79/A01-start.jpg.

### note: Terms · Terms, like 77 (matches, none)
Differences:
- Same look; the trophy wording is under page 4.
Files: App/Ledger/Features/Account/TermsView.swift
Seen: p79/A02-terms.jpg.

### note: Your face · Your face, like 77 (matches, none)
Differences:
- Same layout; the skin colour check is under page 5.
Files: App/Ledger/Features/Start/FounderSetupScreen.swift
Seen: p79/A03 against 77.

### note: Your hair · Your hair, like 77 (matches, none)
Files: App/Ledger/Features/Start/FounderSetupScreen.swift
Seen: p79/A04 against 77.

### note: Your outfit · Your outfit, like 77 (matches, none)
Files: App/Ledger/Features/Start/FounderSetupScreen.swift
Seen: p79/A05 against 77.

### note: Your name · Your name, like 77 (matches, none)
Files: App/Ledger/Features/Start/FounderSetupScreen.swift
Seen: p79/A06 against 77.

### note: Your country · Your country, like 77 (matches, none)
Files: App/Ledger/Features/Start/FounderSetupScreen.swift
Seen: p79/A07 against 77.

### note: Home with nothing yet · Home with nothing yet, like 77, net worth inside the card, lower box slides over the card (small-differences, small)
Differences:
- Net worth is inside the card, as asked.
- The card is now a slim strip, much shorter than 77's full bank card.
- The lower box does not slide over the card; both scroll together.
Work:
- Restore the 77 card size with net worth inside it.
- Hold the card still so the lower box moves up over it.
Files: App/Ledger/Features/Home/HomeView.swift, App/Ledger/Features/Home/HomeCards.swift
Seen: p79/A08 against book/new77/A08; HomeView.swift MBScroll holds worthCard then LookPanel.

### note: Choose a business · Choose a business, like 75 (small-differences, small)
Differences:
- Same grid. The tutorial bubble now sits at the top and covers the 'New York needs these' heading; in 75 it was at the bottom.
Work:
- Move the bubble off the heading.
Files: App/Ledger/Features/Founding/FirstTradePage.swift
Seen: p79/A09 against shots34/j/A09.

### note: The business you chose · The business you chose, new design (big-differences, medium)
Differences:
- Still the old page (Step 1 of 4, picture, short text, cost, 'Open my own').
Work:
- Draw a new design, get the owner's yes, rebuild.
Files: App/Ledger/Features/Founding/FoundCompanyScreen.swift, App/Ledger/Features/Founding/FoundCompanySteps.swift
Open question: There is no drawing for this page. Shall we draw options first?
Seen: p79/A10.

### note: Set it up · Set it up, new design, help after registering the idea (big-differences, large)
Differences:
- Place and name are chosen before anything is registered; there is no guided setup after registering.
Work:
- Reorder founding: register first, then a guided setup.
- Draw the new pages, get the owner's yes, build.
Files: App/Ledger/Features/Founding/FoundCompanyScreen.swift, App/Ledger/Features/Founding/FoundCompanySteps.swift
Open question: After registering, which things should the game help you set up, and in what order (place, equipment, goods, staff, prices)?
Seen: p79/A11; FoundCompanyScreen.swift primary button steps.

### note: Sign and open · Sign and open, only apply and register (big-differences, large)
Differences:
- The page sells the whole start: Small / Standard / All in, Change parts, 'You pay now' for everything, then 'Open'. The owner wants only the application and the company registration.
Work:
- Show only the two documents, their fees and the signature.
- Move place, equipment, goods and the loan into the guided setup (engine founding changes).
Files: App/Ledger/Features/Founding/FoundCompanySteps.swift, App/Ledger/Features/Founding/FoundingTotalCard.swift, App/Ledger/Features/Founding/FoundCompanyScreen.swift, Engine/Sources/Businesses/CompanySetup.swift
Open question: If signing costs only the two papers, should the bank loan be offered later, when you buy equipment and goods?
Seen: p79/A12; readyStep in FoundCompanySteps.swift; CompanySetup.swift already has documents and registration fee.

### note: First Home, day 1 · First Home day 1 like any regular day (big-differences, medium)
Differences:
- A large First steps card, a Claim row and a tutorial bubble come first; the profit line is missing and the order differs from a regular day.
- This layout can last up to four weeks, until the first steps are done.
Work:
- Use the regular Home order once a company exists, with First steps folded at the bottom.
- Show the profit line from day 1.
Files: App/Ledger/Features/Home/HomeView.swift, App/Ledger/Features/Home/HomeToday.swift, App/Ledger/Features/Home/HomeFirstSteps.swift
Open question: Should the small tutorial bubbles still appear on the regular Home, or go too?
Seen: p79/A13 against B01; HomeView.swift firstDays, HomeToday.swift parts, HomeFirstStepsSummary.goal.

### note: First day report · First day report like 77, same as a regular day (matches, none)
Differences:
- Same layout as 77. The 'Your first sale.' headline is also in 77; the 7-day bars are absent only because there is no history yet.
Files: App/Ledger/Features/Reports/DayReportScreen.swift
Seen: p79/A21 against book/new77/A21.

### note: Home after day 1 · Home after day 1 like any regular day (big-differences, small)
Differences:
- Same first-days layout as day 1.
Work:
- Fixed by the day 1 change.
Files: App/Ledger/Features/Home/HomeView.swift
Seen: p79/A14, A20, A22.

### note: New company Today · New company, Today, like 75 (small-differences, small)
Differences:
- The 'New' pill under the name is gone.
- The 'Covers served, after the first day' box is gone.
- 75 had a question card and a Partners card; today has a supplies card and 'Also needs you', and Partners has moved to More.
Work:
- Add the 'New' pill and the first-day box.
- Order the blocks as 75.
Files: App/Ledger/Features/Company/CompanyToday.swift, App/Ledger/Features/Company/CompanyStopped.swift, App/Ledger/Features/Company/CompanyDetailView.swift
Seen: p79/C71-new-overview.jpg against shots34/j/C71 (same moment); CompanyStatePill returns nothing for an open company.

### note: New company Team · New company, Team, like 77 (matches, none)
Files: App/Ledger/Features/Company/CompanyDetailView.swift
Seen: p79/C72 and A24 against book/new77/A24.

### note: New company Manage · New company, Manage (owner: comparison missing) (small-differences, none)
Differences:
- The build 75 picture does exist. It had the 'New' pill and tiles for Licences, Places, Growth and Jobs and offers.
- Today equals 77: Team, Menu, Equipment, Suppliers, Marketing, Customers, More.
Work:
- Show the owner the 75 picture beside today's. Page 23's drawing decides the layout.
Files: App/Ledger/Features/Company/CompanyManageTiles.swift
Open question: You had no picture to compare the new company's Manage page with. Here is build 75's: keep today's page, or follow 75?
Seen: p79/C77-new-manage.jpg against shots34/j/C77-new-manage.jpg and book/new77/A25.

### note: Start menu new game · Start menu, new game, like 75 (matches, none)
Files: App/Ledger/Features/Root/StartView.swift
Seen: p79/P64.

### note: Home top · Home, top, like 77 (small-differences, small)
Differences:
- 77 had net worth large above a tall bank card. Today it is inside a slim card. Only the Home with nothing yet asked for it inside the card.
Work:
- Restore the tall card; net worth inside or above per the owner's answer.
Files: App/Ledger/Features/Home/HomeView.swift, App/Ledger/Features/Home/HomeCards.swift
Open question: Should net worth sit inside the bank card on every Home, or only when you have no business yet?
Seen: p79/B01 against book/new77/B01.

### note: Luxury · Luxury, like 75 (big-differences, medium)
Differences:
- 75: MAISON at the left with a Vault link, name and price on the full picture, category tabs, '45 pieces' and 'Highest price first'.
- Today: centred title, name under the picture, a '45 pieces / Your vault' switch and a Filter button.
Work:
- Restore the 75 header, Vault link, picture with text on it, category tabs and sort line.
Files: App/Ledger/Features/Luxury/LuxuryView.swift, App/Ledger/Features/Luxury/LuxuryShowroom.swift
Seen: p79/D12 against shots34/j/D12; LuxurySections in LuxuryShowroom.swift.

### note: Luxury showroom · Luxury showroom, like 75 (big-differences, small)
Differences:
- Same page and same differences as Luxury.
Work:
- Fixed together with Luxury.
Files: App/Ledger/Features/Luxury/LuxuryShowroom.swift
Seen: p79/D13 against shots34/j/D13.

### note: Luxury what you own · Luxury, what you own, like 75 (small-differences, small)
Differences:
- 75: a Showroom link at the top, a small icon, one line and a small outlined button.
- Today: a switch, a large car picture and a wide gold button.
Work:
- Restore the 75 vault header and empty state.
Files: App/Ledger/Features/Luxury/LuxuryVault.swift, App/Ledger/Features/Luxury/LuxuryView.swift
Seen: p79/D14 against shots34/j/D14; LuxuryVaultTab.

### note: AirStay · AirStay, like the mockup (small-differences, small)
Differences:
- An extra line '13 fit you.'
- Cards show room photos; the drawing shows the building with the place marked.
Work:
- Remove the extra line.
- Use the marked-building picture on the cards.
Files: App/Ledger/Features/AirStay/AirStayApp.swift
Seen: p79/E03 against docs/mockups/approved-2026-12-25/phone/airstay.jpg; AirStayApp.swift:113-115.

## company

### 22 · Company page, Today (big-differences, large)
Differences:
- Self-run company (Mockups 4, 12, 13): money, one reason line, one action card, one chart, then the page ends. Today adds an 'On shift' or 'Stock left' strip, Team and Customers rows, 'Also needs you' and 'Top sellers' below the chart.
- The drawings show rating and number of reviews to the right of the money figure. Today shows 'Today, estimated' and 'vs yesterday' there, and the rating is a row far down.
- The money label is 'This month' in the drawings and 'Last 30 days' today.
- The hours chart carries extra text not in the drawings: a staff number under every hour, 'Line: 7 day average. Bottom row: staff on shift.' and a busiest-hour sentence.
- Manager-run company (Mockups 5 and 11): sentence headline, three figures (today, 7 days, how full or how much is booked), profit bars for each day and a manager row (Mockup 11 has 'Talk'). Today shows the same layout as a self-run company, with no manager row.
- Stopped states (Mockups 3, 6 to 9): pill, headline, three facts, picture card or last bill and main button are built.
- A company that is only closed for now (Mockups 3 and 8) has no 'More' line at the bottom of Today. The code shows it only when there is no Manage tab.
- Sold (Mockup 6): the line lacks 'The café is still open.', and the buyer row has a person icon instead of a face.
- Company no longer exists (Mockup 10): the page is already built, with title, line, 'See your companies' and 'Back'. Only the picture differs: a briefcase at sunset in a rounded card, not a full-width shuttered shop.
Work:
- Self-run Today: rating and review count to the right of the money, then reason line, one action card and one plain chart.
- Remove from Today the strip, the Team and Customers rows, 'Also needs you' and 'Top sellers'. Keep other urgent items reachable through the one card and the Manage tile marks.
- Manager-run Today: headline sentence, three figures, daily profit bars, manager row with Talk.
- Sold state: add 'The <place> is still open.' and the buyer portrait when there is one.
- Optionally swap the picture on the 'no longer exists' page for a shuttered shop.
Files: native/App/Ledger/Features/Company/CompanyToday.swift, native/App/Ledger/Features/Company/CompanyHours.swift, native/App/Ledger/Features/Company/CompanyStopped.swift, native/App/Ledger/Features/Company/CompanyDetailView.swift, native/App/Ledger/Design/Components/MBStates.swift
Open question: You picked two looks for Today: money with rating (Mockups 4, 12, 13) and a headline sentence with daily bars and the manager (Mockups 5, 11). Is it right to use the first when you run the company yourself and the second when a manager runs it?
Seen: Sheets p22-picked-1.jpg and p22-picked-2.jpg. Today: p79 C01, C02, C41, C71. No p79 picture of a stopped or gone state, so read in code: CompanyStopped.swift, MBStates.swift:71-112 (art moment.exit viewed), CompanyDetailView.swift:114 and the More line condition in page(), tabs() at :542.

### 23 · Company page, Manage (small-differences, small)
Differences:
- Mockup 4 has six tiles: Team, Menu and prices, Stock, Equipment, Marketing, Customers. Today the goods tile is 'Suppliers', it sits after Equipment, and the cafe and gym show no 'Stock, Enough for N days' tile.
- For trades where stock days are known, the code adds a 'Stock' tile and still keeps 'Suppliers', two ways to the same place (read in code, not seen).
- Today has a seventh tile, 'More' (Grow, papers, settings), not in the drawing.
- Empty places in the Team tile are neither outlined nor dotted ('0 of 1 place'). The drawing outlines it and says '5 of 7 places filled'.
Work:
- Show one goods tile, 'Stock' with days left where known, opening suppliers and stock, in the drawing's order.
- Outline and dot the Team tile when places are empty, and add the word 'filled'.
- Remove the 'More' tile only after the page 25 question is answered, because it is the way into closing, licences, places, brand and jobs.
Files: native/App/Ledger/Features/Company/CompanyManageTiles.swift, native/App/Ledger/Features/Company/CompanyHours.swift, native/App/Ledger/Features/Company/CompanyDetailView.swift
Seen: Sheet p23-picked-1.jpg. Today: p79 C07, C08, C26, C51, C77. Code: CompanyManageTiles.swift (ManageTilesSummary.make, team, supplies, stock).

### 24 · Company page, Results (big-differences, small)
Differences:
- Build 75 order: 'Profit, last 30 days, estimated', line graph, 'Last 30 days / This year' switch, Sales and cost rows, 'All N costs', All costs, then 'Sales and estimated profit'.
- Today puts a second set of rows (Sales, Pay, Goods, Rent and power, Other costs and tax) under the graph, then 'Sold each day', 'Customers by hour' and 'Customers served'. The build 75 part comes after all that, so sales and costs appear twice.
- The word 'estimated' is gone from the top label.
- Build 75 showed a state pill ('No staff yet') under the company name. Today it does not.
Work:
- Keep only the headline and graph from the month block and delete its rows.
- Remove the day bars, hours chart and served card from Results, so the period switch follows the graph.
- Restore 'Profit, last 30 days, estimated'.
- Restore the state pill if it counts as part of the 75 look. Do not restore the 75 switch-company and gear buttons.
Files: native/App/Ledger/Features/Company/CompanyDetailView.swift, native/App/Ledger/Features/Company/CompanyToday.swift, native/App/Ledger/Features/Reports/BusinessResultsView.swift, native/App/Ledger/Features/Company/CompanyCostsCard.swift
Seen: Sheet p24-picked-1.jpg, shots34/j/C16 (build 75 lower part). Today: p79 C15, C16. Code: CompanyDetailView.swift content(.results), CompanyToday.swift (CompanyMonthResults, CompanyDayByDay), CompanyCostsCard.swift.

### 25 · Switch company and company settings (should-be-hidden-but-visible, medium)
Differences:
- The company switch cards and 'See all' on the settings page are already hidden.
- The settings page is still there: 'More' tile on Manage, More line on stopped companies, page titled 'Settings' with Name, Papers and licences, Owners and dividends, manager, Close for a while, Close for good, a 'Grow' list and feedback.
- Company look still has its own 'Switch company' button when you have more than one company, a second way to the removed feature.
Work:
- Remove the 'Switch company' button from Company look, so it dresses the company you came from.
- After the owner's answer, give each kept action its new home and delete the settings page, the More tile and the More lines.
Files: native/App/Ledger/Features/Company/CompanySettingsScreen.swift, native/App/Ledger/Features/Company/CompanySettings.swift, native/App/Ledger/Features/Wardrobe/CompanyLookPage.swift, native/App/Ledger/Features/Wardrobe/CompanyLookPages.swift, native/App/Ledger/Features/Company/CompanyManageTiles.swift, native/App/Ledger/Features/Company/CompanyDetailView.swift
Open question: You said remove 'Switch company and company settings'. Closing the company (for a while or for good) is only on that settings page, and licences, name, owners, places, brand and jobs are only or mostly reached there. Should the page stay without the company switcher, or where should each of these go?
Seen: Sheet p25-others-1.jpg. No p79 picture of the settings page. Code: CompanySettingsScreen.swift (switcher gated, grow list), CompanySettings.swift rows(), CompanyLookPage.swift:68 (not gated), docs/built/hide.md ('The settings page is still there').

### 26 · What you sell and prices (big-differences, large)
Differences:
- A new company does not open with nothing to sell. The engine keeps the first item on sale ('1 of 6 is on sale' on a new cafe, '1 of 8' on a new barber).
- So the tutorial has no step where you pick a product; it goes to setting a price. With nothing on sale, today's code would skip that price step altogether.
- Mockup 3 has a run-out headline ('Cake runs out tomorrow'). Today says how many are on sale and shows a yellow ordering line.
- Drawing rows show name, sold a day, stock bar, price and days left. Today rows show picture, price and pace and an on/off switch, with no stock bar or days left.
- Drawing has a '+ Add something new' row with what people nearby ask for. Today has an 'Add an item' button.
- Drawing has a bottom button 'Order <item>'. Today has none.
- Today also has 'Extras you can add' and a 'More' line, not in the drawing.
- New item page follows Mockup 2 in the main, but adds a row of other choices and a locked 'Profit and market figures. Hire a market advisor' row.
- 'All prices', discounts and own products are already hidden.
Work:
- Stop forcing the first item on for new companies, so nothing is on sale until the player picks. Old saves must keep what they sell.
- Add a tutorial step that waits for the player to pick a product, before the price step. Add an engine test that fails first.
- Restyle the list after Mockup 3: run-out headline, rows with stock bar and days left, 'Add something new' row, 'Order' button.
- Move the extras under 'Add something new' and remove the locked advisor row.
Files: native/Engine/Sources/Businesses/SalesItems.swift, native/Engine/Sources/Businesses/SalesItemsOffer.swift, native/Engine/Sources/Businesses/CompanySetup.swift, native/Engine/Sources/Simulation/Tutorial.swift, native/App/Ledger/Features/Company/CompanySales.swift, native/App/Ledger/Features/Company/CompanyOfferedItems.swift, native/App/Ledger/Features/Company/NewItemSheet.swift
Seen: Sheet p26-picked-1.jpg. Today: p79 A26, C11, C12, C74. Code: SalesItems.hiddenIDs inserts coreID; Tutorial.swift tutorialCannotBeDone(.setPrice). docs/built/hide.md line 111 says all items start switched off, which the code and pictures contradict. No p79 picture of the new item page.

### 27 · Price of one item (small-differences, medium)
Differences:
- Mockup 5 marks named competitors and their prices above the slider. Today marks only 'Cost' and 'Average here' and repeats 'Average here today' below.
- Today has Cheap, Fair and Premium buttons, not in the drawing.
- 'Use this price' appears only after a change (or in the tutorial). The drawing always shows it.
- Mockup 7 has a separate More page (who sets the price, what is in it, stop selling, feedback). Today these are on the price page, with a fold-out 'More' showing a demand curve.
- When a manager sets the price, the picture and slider are replaced by three plain rows, 'Change' and a 'Why it loses money' text. Mockup 7 handles this with a 'Let <manager> set the price' switch.
Work:
- Show up to two real competitors and their prices on the slider, from the competitors the game already has.
- Remove the three tier buttons and the repeated average line.
- Keep 'Use this price' always visible.
- Move the manager switch, what is in the price, stop selling and feedback to one More page as in Mockup 7.
Files: native/App/Ledger/Features/Company/ItemPriceSheet.swift, native/App/Ledger/Features/Company/ItemPriceControls.swift, native/App/Ledger/Features/Company/ItemPricePages.swift, native/Engine/Sources/Businesses/Competitors.swift
Open question: You wrote 'Its never a correct answer.' Do you mean the page should never tell the player a right price (no Fair or Cheap verdict, no fair-price button), or that something on it gives wrong numbers?
Seen: Sheet p27-picked-1.jpg. Today: p79 C13, C60. Code: ItemPriceSheet.swift (content, priceControls, pageLinks, moreSection, showsUsePrice).

### 28 · Customers, regulars and reviews (small-differences, medium)
Differences:
- Customers, Reviews and Business customers are built and close to Mockups 1, 2 and 5.
- Mockups 1 and 3 split customers into kinds (office people, neighbours, tourists or visitors). Today's ring shows only one figure ('all to people who walk in') or people against businesses; the kinds appear as a separate 'Who lives nearby' list.
- The build 75 Reviews tab in Rankings (your businesses, big score, stars given, what customers say) does not exist today.
- Mockup 4 is its own regulars page. Today regulars sit inside one very long Customers page, after 'Who lives nearby' and before performance and sales cards.
- Business customers with none says it three times: headline and two empty boxes.
Work:
- After the owner's answer on placement, add the Reviews tab to Rankings or keep reviews only in the company.
- Put regulars and 'Who lives nearby' on a page opened by a row, so Customers ends after the reviews and business rows.
- Show the customer kinds in the ring.
- Keep one empty message on Business customers.
Files: native/App/Ledger/Features/Company/CompanyCustomers.swift, native/App/Ledger/Features/Company/CustomersRegulars.swift, native/App/Ledger/Features/Company/CustomersNearby.swift, native/App/Ledger/Features/Rankings/RankingsApp.swift
Open question: You liked both but did not know where to put it. Suggestion: Customers stays inside each company, and Phone > Rankings gets the build 75 Reviews tab to compare your businesses, opening the same company review page. Is that right, or only one of the two places?
Seen: Sheets p28-picked-1.jpg and p28-picked-2.jpg. Today: p79 C17, Z105 (business customers), E04. No p79 picture of the company Reviews or regulars pages; read in CompanyCustomers.swift and CustomersRegulars.swift. No 'review' in Features/Rankings.

### 29 · Marketing and ads (small-differences, medium)
Differences:
- The picked request page is build 75: the sentence stacked line by line with 'for <company>', button 'Ask agencies for ideas', no picture or heading. Today has a picture, 'What should your ad do?', a run-on sentence and 'Ask three agencies'.
- Mockup 2 shows the agency's rating and number of jobs, tappable. Today shows name and person only.
- Mockups 2 to 4 have a message button at the top right. Today has none.
- Mockup 4 shows new customers day by day. Today shows bars by week.
- Mockups 7 and 8 show how many came back, how fresh or worn the ad is (with an interest bar) and 'Ask <agency> for a new version'. Today has 'Ask agencies for a new one' and no came-back or interest figure.
- Offers already appear at once: computer agencies are shown first and real players' agencies replace them, with no approval to wait for.
Work:
- Rebuild the request page as in build 75.
- Add the agency rating and job count to the offer (the server already sends a player's rating; the offer does not keep it).
- Show daily bars if the engine can give daily numbers, plus an interest bar, 'came back' and the 'new version' button.
Files: native/App/Ledger/Features/Marketing/MarketingPage.swift, native/App/Ledger/Features/Marketing/CampaignViews.swift, native/Engine/Sources/Businesses/Agencies.swift, supabase/migrations/0291_agency_orders.sql
Open question: Today up to three players' agencies are drawn at random for each request (not first come), so being fastest with a bot does not help, and the client never waits. An agency is paid a share only if its offer is chosen, however well the ad then does. Is that enough, or should its pay also depend on the result?
Seen: Sheet p29-picked-1.jpg. Today: p79 C14, C76, C59. Code: MarketingPage.swift (wish, offerWords, ask, askPlayers), CampaignViews.swift (CampaignRunning, CampaignResult, CampaignWeekBars), 0291_agency_orders.sql (agency_brief_post, agency_pay_due). No p79 picture of a finished campaign. Server state not checked.

### 30 · How well people know your brand (small-differences, small)
Differences:
- The Group Brand page already has the drawing's headline, list of names with percent who know them, and the 'One name for all?' card.
- Below the card it also adds a 'Brand <level>' line with an info button, and sometimes bids and demands, hosting deals and franchise entry for an existing franchisor.
- Each company also has its own Growth/Brand page (More > Brand), a second place for the same subject. The picked drawing is the Group one.
Work:
- Remove the extra brand level line and move bids and hosting off this page.
- After the answer, keep or remove the company Brand page.
Files: native/App/Ledger/Features/Group/GroupHome.swift, native/App/Ledger/Features/Group/OneNameCard.swift, native/App/Ledger/Features/Company/GrowthBrandResearch.swift
Open question: You picked the Group's Brand page. Should the separate Brand page inside each company (new look, train everyone, known by area) stay or go?
Seen: Sheets p30-picked-1.jpg and p30-others-1.jpg. No p79 picture of either Brand page; read in code: GroupHome.swift:614 (GroupBrandPage), OneNameCard.swift, GrowthBrandResearch.swift (GroupBrandLine, GrowthPage).

### 31 · Market research report (hidden-as-asked, none)
Files: native/Engine/Sources/GameCore/LaterFeatures.swift, native/App/Ledger/Features/Company/GrowthBrandResearch.swift, native/Engine/Sources/Simulation/LaterFeatureReads.swift
Seen: Sheet p31-others-1.jpg. Code: LaterFeatures.hidden has marketResearch; the Research tab, row, survey and loading tip are gated; only a save with a report already paid or delivered still shows it (LaterFeatureReads.swift:5-9). A different 'Analyst report' from a hired data analyst remains in the Market app. No p79 picture of a research page.

## place-trades

### 32 · The place your business is in (big-differences, large)
Differences:
- Two pages do this: the company's place page (drawn dark) and the Map's place page (drawn light). They differ in layout, rows and buttons.
- Tapping a place in the company's 'Places' list opens the Map page whenever the building is on the map. The company page is only used in other cases (no map spot, no place yet, and a few side entries), so most players would not see states built only there.
- Map page: a company building always says '<company> works here', also when it is closed or not open yet. It has none of the drawn closed, not open, losing money, paying off or late payment states.
- Map page, rented place: it shows district, floor space, 'worth now' and 'Rent coming in a month'. Drawing 2 shows rent a month, street floor size and people passing a day.
- Map page: no company logo beside the headline, and 'Go inside' and 'Open the property' are not the two side-by-side buttons of drawing 2. Rows are 'Open the building', 'Improve this place', 'Move or buy', 'Who lives here', 'Protect', 'More about this place' instead of 'Open the property', 'Protect the place', 'More about this place'. Let out and sell buttons can also sit on the page itself.
- Company page, not open yet: it says 'This place is getting ready' with no 'What it needs' list (Equipment, The rooms, The team, 1 of 3 ready) and no 'Hire a barista' button.
- Company page, closed: 'This place is closed', 'It needs a spare barista.' and the usual rent and seat figures. No money coming in while closed, no 'You still pay it', and no button that hires or buys the machine.
- Company page, losing money: 'This place loses money' without the amount or the reason sentence, and 'Improve this place' shows only on the main place.
- Company page: no 'You are still paying for this one' with 'Pay it off', no 'A payment is late' with 'Pay now', and no 'This is your only café' block.
- Company page: the chip on the building never says 'Not open yet' or 'Closed'.
- Working from home: the button says 'Find a place in AirStay', the drawing says 'Find a place on the map'.
- Map card for another player's business (drawing 24): today shows worth, floor space and customers that fit, with 'See the place'. The drawing shows rating, open until, coffee price, the owner and 'See the company'.
- Functions on today's Map pages that no picked drawing shows: who lives here, letting it out, selling it, price comparisons, land tax rules, funding, neighbour actions, renovation. (Contests, dress the plot, change use and your name in the city are in the picked drawings.)
Work:
- Do not redesign yet. Give the owner one list of every function on the company page, the Map page and the map card, each marked keep, move under 'More about this place', or remove.
- After the owner decides, build one shared place layout used by both routes.
- Then add the picked states: not open yet with checklist, closed with the fixing button, loses money, still paying, payment late, only place.
- Change the card for another player's business to the facts and 'See the company' button of drawing 24.
Files: native/App/Ledger/Features/Company/BusinessPlacePage.swift, native/App/Ledger/Features/Build/CityPlacePanel.swift, native/App/Ledger/Features/Build/CityPlaceCard.swift, native/App/Ledger/Features/Company/BusinessLocationsSection.swift
Open question: You asked to decide together what stays. Should the company's place page and the Map's place page become one page? And which of these stay: who lives here, letting it out, selling it, price comparisons, funding, neighbour actions, renovation?
Seen: No picture of either place page or the map card exists in p79 (R03 is the 'Open the building' page). Judged from code: BusinessPlacePage.swift:74-205, BusinessLocationsSection.swift open() about :180-187, CityPlacePanel.swift main/headline/own about :640-900, CityPlaceCard.swift:230-400. Sheets p32-picked-1 to 3 and p32-others-1 to 2.

### 33 · Licences (small-differences, small)
Differences:
- The page follows the drawing: courtroom picture, held licence as a paper card, the rest as rows with price buttons.
- A held row reads 'Held · Unlocks ...' with a renewal line, where the drawing says just 'Held' and the date.
- A row not yet held has an extra 'Required' or 'Optional extra' line.
- The paper card has an extra 'Renewal each year' line.
- The same licence list, courtroom picture included, is shown again inside Settings, 'Papers and licences' (a second way in).
Work:
- Shorten the held row to name, 'Held' and date.
- Drop the 'Optional extra' line; keep a short mark only on required ones if needed.
- Replace the embedded list in 'Papers and licences' with one row that opens the Licences page.
Files: native/App/Ledger/Features/Company/DocumentSignSheet.swift, native/App/Ledger/Features/Company/CompanySettings.swift, native/App/Ledger/Features/Company/CompanyOperationsSheets.swift
Seen: No usable picture of today in p79 (the licences one is INSTEAD-). Build 75 picture in p33-others-1.jpg; code DocumentSignSheet.swift CompanyLicences (paper, row, detail), CompanySettings.swift:205-215.

### 34 · Jobs, bids and building work (small-differences, small)
Differences:
- Jobs: under the drawn content there are three extra rows (Still to be paid, Hours booked, Requests taken) and a long paragraph about payment terms.
- Bid: extra rows 'Scored on' and 'Writing the bid costs', a higher quality switch and a risk sentence. The intro text is much longer and the figures read 'materials cost you / you keep before pay / to finish'.
- Building to sell: no 'See on the map' button; 'Sell one now' is followed by a quick buyer sentence and three price chips; below come 'Milestones', 'If it runs late' and sometimes 'What is in the way' cards.
- Building to sell: the bar says 'Construction loan left' where the drawing says 'Bank loan used'.
Work:
- Delete the explanation paragraph on Jobs and move the three extra rows into the job detail.
- Put the bid's extra rows behind one 'More' row and shorten the intro.
- Add 'See on the map' beside 'Sell one now' and fold milestones and late risk behind one row.
Files: native/App/Ledger/Features/Company/CompanyProjects.swift, native/App/Ledger/Features/Company/ProjectTimelineViews.swift, native/App/Ledger/Features/Company/ProjectsTabs.swift
Open question: You picked the company's Jobs drawings but not the Group's 'Work' page, which still exists. Should the Group keep it?
Seen: No picture of today exists. Code: CompanyProjects.swift:130-520, ProjectTimelineViews.swift:100-290, ProjectsTabs.swift GroupProjectsTab, GroupView.swift:58. Sheets p34-picked-1, p34-others-1.

### 35 · Small jobs and repairs nearby (small-differences, small)
Differences:
- New offer, the job card on the map and standing deals follow the drawings in the code.
- The repair reminder shows a small trade drawing where the picked drawing shows a photo of the thing that needs service.
- The company's 'Jobs and offers' tile opens 'Jobs near you' (drawing 2, not picked), and that page is where New offer and Deals are reached from the company.
Work:
- Use a photo of the broken item on the repair reminder if the art has one.
- Keep 'Jobs near you' until the owner answers.
Files: native/App/Ledger/Features/Services/CityJobReminderPage.swift, native/App/Ledger/Features/Services/CityJobsNearbyPage.swift, native/App/Ledger/Features/Services/CityServicesPage.swift
Open question: You did not pick the 'Jobs near you' list, but today it is the door to sending offers and to deals. Keep it as that door?
Seen: No picture of today exists. Code: CityNewOfferPage.swift, CityDealsPage.swift, CityJobReminderPage.swift:30-100, CityJobsNearbyPage.swift page() and CityJobMapCard. Sheets p35-picked-1, p35-others-1.

### 36 · What your company makes (small-differences, medium)
Differences:
- Power, oil, fish pens, fields, software and factory line each follow their drawing at the top of the page.
- Factory: extra 'Last week' and stock lines in the figure card, a sentence explaining night shift, and power, selling, contract, machine and worker blocks below.
- Factory: two different factory drawings are picked. Today follows the bars one; the flow circles with 'Add a worker to the saw', 'Buy a second saw' and 'Sold today' of the other are not there.
- Fields: the button is 'Production plan' where the drawing has 'Plan spring', and selling, power and worker blocks follow.
- Fish adds two automation switches. Oil adds 'Buy a stake' and term contracts. Software adds pricing choices and 'Code yourself'.
Work:
- Remove the night shift explanation sentence.
- Move the factory's stock, selling, machines and workers blocks behind rows under the drawn content so the first screen matches.
- Rename 'Production plan' on fields to match the drawing.
- Keep the extra functions on fish, oil and software, below the drawn content.
Files: native/App/Ledger/Features/Build/FactoryScreen.swift, native/App/Ledger/Features/Company/CompanyEnergy.swift, native/App/Ledger/Features/Company/CompanySoftware.swift
Open question: You picked two different factory pages: one with bars for each step, one with numbered circles and suggestions. Which one should it be?
Seen: No picture of today exists. Code: FactoryScreen.swift:75-345, CompanyEnergy.swift CompanyEnergy and CompanySalmon, CompanySoftware.swift:110-290. Sheets p36-picked-1, p36-picked-2.

### 37 · Car dealer: showroom and used cars (small-differences, small)
Differences:
- The showroom page is titled 'Products and prices', not 'Showroom'.
- An empty showroom shows a timber-yard picture instead of a car showroom.
- An empty showroom has a large empty card with its own 'Order cars' link and only 'Sale extras' below, not the two drawn buttons side by side.
- A Supplier block sits under the showroom.
- Used cars has an extra space and stock line and a Buyers block. 'Find cars' is missing as the bottom button when the yard is empty (the empty card has its own button).
- Sale extras has an extra Cheaper/Typical/Dearer choice and a 'So far' list, and no 'Save' button (changes apply at once).
Work:
- Title the pages 'Showroom' and 'Used cars'.
- Use a car showroom picture also when empty and keep both buttons at the bottom.
- Move Supplier, Buyers and 'So far' behind single rows (the supplier row is the only door to brand contracts).
Files: native/App/Ledger/Features/Company/CarDealerSection.swift, native/App/Ledger/Features/Company/UsedCarYardView.swift, native/App/Ledger/Features/Company/DealerAddonsView.swift, native/App/Ledger/Features/Company/CompanySales.swift
Seen: J05-car-dealer.jpg (empty showroom only). No picture of today's used cars or Sale extras. Code: CarDealerSection.swift:100-200, UsedCarYardView.swift:155-300, DealerAddonsView.swift:72-320.

### 38 · Football club (hidden-as-asked, none)
Differences:
- A new football club cannot be started. A club already owned keeps running with its old page.
Files: native/Engine/Sources/GameCore/LaterFeatures.swift, native/Engine/Sources/Businesses/SpecialFamilies.swift
Seen: No picture of today compared. Code: LaterFeatures.swift (.footballClub hidden), docs/built/hide.md. The owner said to wait, so the drawings are not compared.

### 39 · Open another location (big-differences, large)
Differences:
- It opens as a sheet titled 'Add a location · <company>', not the drawn full page headed with the company name.
- First step: the two ways are plain text boxes (stacked on the phone), without the drawn pictures side by side.
- Pick a place: city chips, a small district map and sideways cards, instead of one large map with price pins and three place choices.
- Pick a place: no expected money a month, and the button says 'Get it ready' instead of 'Rent this place'.
- Pick a place: a second way to choose, 'Choose on the city map', opens another full-screen picker, and 'A building you own' sits above.
- There is a 'Get it ready' step (building work, machines, team). That drawing was not picked.
- Will it pay off: adds a Lease/Buy choice, two bars and a cost table under the chart. When renting, the button says 'Sign the lease', not 'Read the contract'.
- Steps after the first use a small 'Back' text instead of the header arrow, with the step number in the body.
Work:
- Make it a full page with the back arrow and step number in the header.
- Draw the two ways as picture cards side by side.
- Rebuild the place step around one large map with price pins (replacing the second map picker), three choices, shared share, expected money a month, average rent and 'Rent this place'.
- Put Lease/Buy, bars and cost table behind one row, and end on 'Read the contract'.
Files: native/App/Ledger/Features/Company/OpenStoreFlow.swift, native/App/Ledger/Features/Company/StoreForecastPanel.swift, native/App/Ledger/Features/Company/BusinessLocationsSection.swift
Open question: You did not pick the 'Get it ready' page, but your picked pages are numbered step 1 of 3 and 3 of 3. Should step 2 (building work, machines, team) be removed, with choices made automatically?
Seen: J01-locations.jpg shows step one only. Later steps from code: OpenStoreFlow.swift place(), ready(), money(); BusinessLocationsSection.swift:119 (sheet). Sheets p39-picked-1, p39-others-1.

### 40 · Go abroad (big-differences, medium)
Differences:
- No photo at the top; the drawing has a large one.
- It starts as 'Where to?' with 'Working out each country: 0 of 22' and dots for money, and until all 22 are done the list is sorted cheapest first instead of best first.
- Each country line reads cost to start and pay difference, not the drawn short description ('High rent, loves cafés').
- A long 'About the country' block follows the button (cash, earnings, tax, pay, currency, registration, cost).
- An extra footnote with an info button, and an 'All 22 countries' button.
Work:
- Add the photo header.
- Work the earnings out before or as the page opens so it shows '... suits you best' with money a month; check that the count moves past 0.
- Give each country a short description line.
- Move 'About the country' behind one row and remove the footnote sentence (keep the blocking reason by the button).
- Keep 'All 22 countries' as a small link.
Files: native/App/Ledger/Features/Company/ExpandAbroadView.swift
Seen: M16-abroad.jpg; code ExpandAbroadView.swift ranked() :41-46, estimate(), content(), detail().

### 41 · Franchise your company (should-be-hidden-but-visible, small)
Differences:
- The 'Grow the group' menu still says 'Start a new company. Any trade. Own name or a known brand', which is the franchise offer that is now hidden.
- The real ways in (taking a franchise, franchising your company, alerts, level lists) are closed.
- Saves that already have a franchise still show its pages and lines.
Work:
- Change that line in the add menu to drop 'or a known brand'.
Files: native/App/Ledger/Features/Group/GroupAddMenu.swift, native/Engine/Sources/GameCore/LaterFeatures.swift
Open question: Old games that already have a franchise still show it. Should it be hidden there too?
Seen: B16-group-add-menu.jpg shows the line; code GroupAddMenu.swift:60. Gates checked: FoundCompanySteps.swift:149, LaterFeatureReads.swift:15-18 (FranchisingEntry), docs/built/hide.md.

## people

### 44 · Team (small-differences, small)
Differences:
- The empty and staffed Team pages follow build 77 and the drawings in layout, order and buttons.
- Under 'Who you need' the pound sign is cut off and does not read as a pound sign (under 1 barista, 1 cook and 1 general helper). Pound amounts elsewhere on screen are fine.
Work:
- In TeamEmpty.need, stop the pay line clipping the currency sign. It is the one-line caption with minimumScaleFactor. Check again with pounds.
Files: native/App/Ledger/Features/Staff/CompanyTeam.swift:272
Seen: p79: C03-company-team.jpg, C04-company-team-lower.jpg, C42-managed-team.jpg, C72-new-team.jpg (enlarged crop confirms the clipped sign). rev80/p44-picked-1.jpg. CompanyTeam.swift.

### 45 · Hire someone (big-differences, large)
Differences:
- The first screen shows nine job tiles (up to Accountant and Market advisor). The drawing shows only the three jobs the shop needs.
- Between the job tiles and the applicants there is a step the drawing does not have: choose Job ad or Agency, pay, confirm, then wait days for replies.
- Once the company has staff terms unlocked, a worker offer opens as a chat with text answers, not the drawn 'Your offer' page with amount, slider and chance of a yes.
- The offer page that does exist mixes this drawing (slider, chance) with page 54's (three pay cards), and adds cost lines, 'Change the terms' and 'Walk away'.
- The drawn offer has three extras to tap (Extra day off, Barista course, Staff flat). Today only a staff flat can be offered, and only if there is one to offer.
- The applicants page has an extra 'More' button that opens CV details, waiting, sorting and a new search.
Work:
- Show only the needed jobs on the first screen and put the other jobs behind 'More'.
- Use the offer page for every worker hire, with contract terms opened from a button on it (today it is used only for simple terms or a manager).
- Settle the offer page layout with the owner (see question), then remove the parts not chosen. Keep the customer chart and the 'starts' screen, which are both drawn and built.
Files: native/App/Ledger/Features/Staff/HireWorkersView.swift:244, native/App/Ledger/Features/Staff/HireWorkersView.swift:392, native/App/Ledger/Features/Staff/HireTalkView.swift:345, native/App/Ledger/Features/Staff/HireTalkView.swift:614
Open question: Page 54 says 'Use this for all hiring'. Should hiring a worker use page 54's offer screen (three pay choices and 'Walk away'), or this page's drawing (slider, extras such as a day off or a course, chance of a yes)? And should posting a job ad and waiting for replies stay as a step?
Seen: p79: C05-company-hire.jpg and C73-new-hire.jpg show only the first screen; no picture of today's applicants, offer or 'starts today' screens, read in code (HireWorkersView.swift, HiringApplicantCard.swift, HireFlowKit.swift HirePayoff, HireTalkView.swift). rev80/p45-picked-1.jpg.

### 46 · One worker (small-differences, medium)
Differences:
- The big headline is only the first name. The drawing says how the person is ('Nadia does well', 'Håkon wants more pay').
- A Mood bar sits above Talk and 'Give a raise'. The drawing has no bar, but a row 'How she is doing' with the word (Mixed, Unhappy).
- The rows are worded and built differently: 'Send on a course / Or give an extra duty' instead of 'Course or extra duty', with two-line rows. The drawing puts one short value on the right of each row.
- When the worker has asked for a raise, today switches to a different layout: two figures and four rows (raise, course, talk, let go) with no Talk or 'Give a raise' buttons. The drawn 'wants more pay' page uses the normal layout.
- The drawing has a message button at the top right. Today there is none (same on pages 47, 48, 49, 54 and 55).
- The photo shows as a soft square box. The drawing has a clean cut-out person against the background.
Work:
- Make the headline a status sentence (reuse doingTitle).
- Remove the mood bar and add the 'How he/she is doing' row with the mood word.
- Rename the first row to 'Course or extra duty' and show duty, warnings, mood and 'What comes next' as right-hand values.
- Use the normal layout when a raise is asked for, with the request in the headline.
- Use face pictures with the background removed so no box shows.
Files: native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:602, native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:606, native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:685, native/App/Ledger/Design/Components/PersonCutout.swift
Open question: The drawings have a message button at the top right, and the same page already has a 'Talk' button. Should the message button be added as a second way in, and if so what should it open?
Seen: p79: C25-company-worker.jpg (a worker on notice). rev80/p46-picked-1.jpg. WorkerProfileSheet.swift (asking layout read in code only).

### 47 · Pay talk, contract and warnings (matches, none)
Differences:
- The contract page in code has the drawn order: pay with the city comparison, hours, start date, both notice periods, 'Change the contract', 'Written warning', 'Let go', 'Details'. Only the message button is missing (page 46).
Files: native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:969
Seen: No picture of today's contract page; read in code (WorkerRecordStep). rev80/p47-picked-1.jpg, p47-others-1.jpg; no drawing was picked for the pay talk chat.

### 48 · Course or extra duty (small-differences, small)
Differences:
- After a course, today shows a person, a headline, one line and a 'Done' button. The drawings show a top banner with the course picture and result, then the person with the headline, role line and pay, skill (green when it rose) and hours.
- With too little money, today the Pay button looks usable and only after a tap says 'Not enough cash for …' and greys out. The drawing shows a warning box beforehand (what the company has, which course it can afford) with Pay already greyed.
Work:
- Rebuild the course result screen as drawn: banner, headline, role line and three figures.
- When a course is chosen, check the company's cash first, show the warning box with the amount and grey out Pay.
Files: native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:809, native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:944
Seen: No picture of today; read in code (WorkerExtraStep). rev80/p48-picked-1.jpg, p48-picked-2.jpg.

### 49 · How a person is doing (small-differences, medium)
Differences:
- For a worker paid less than top earners the drawing says 'He thinks he is worth more' and shows 'Pay and skill' with 'His pay asks for' and 'His skill gives'. Today says 'does well, but waits for a raise' with the ordinary work bars. The wording function for this exists but is never used.
- When it is too early to judge, the drawings show a 'How the work goes' text ('Look again after 4 weeks'). Today shows a row saying 'Too early to say'.
- Headlines differ: a new worker ('is new and still learning' vs 'is not there yet'), how the work goes ('is quick and finishes her work' vs 'does the work well'), leading ('is best at running things' vs 'leads running things best').
- Lines differ: 'Not ready for a bigger one yet' vs 'keep him where he is for now'; 'Below what you pay for … a course can help' vs 'Less skill than you pay for'; 'Nothing good or bad stands out yet' vs 'Nothing stands out'.
- The 'How the work goes' row value is a count of things to fix; the drawings say what ('Quick, late twice', 'Late 5 times').
- On the manager's leading page, 'What it gives you now' is three rows; the drawing has three figures side by side.
Work:
- Add the underpaid variant with the 'Pay and skill' bars and the drawn headline.
- Show the 'look again in N weeks' text when there is not enough to judge.
- Change the headlines, lines and row value to the drawn wording, adding a 'new and still learning' case.
- Show the manager's rating, mood and team size as three figures.
Files: native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:131, native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:150, native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:182, native/App/Ledger/Features/Staff/WorkerProfileSheet.swift:1105, native/App/Ledger/Features/Staff/PersonReportPage.swift:56
Seen: No picture of today; read in code (WorkerDoingStep, WorkerWorkStep, PersonReportPage.swift). rev80/p49-picked-1.jpg, p49-picked-2.jpg.

### 50 · Perks (big-differences, medium)
Differences:
- The perk list differs. Drawing: Free lunch, Extra day off, Health cover, Staff flat. Today: Company car, Gym membership, Health insurance, A team trip each year, Free lunch.
- Each perk has four or five lines of text. The drawing has a name and one short line, and all perks plus totals and Save fit on one screen.
- The third total is 'pay applicants ask'. The drawing says 'more applicants'.
- The picture starts below the title bar. In the drawing it runs behind it.
Work:
- Cut each perk to a name and one short line, keeping price and effect in the totals box.
- Let the picture run behind the title bar.
- Change the third total to 'more applicants' only if the game can give that figure; today it models a lower pay ask.
- Change the perk list according to the owner's answer.
Files: native/App/Ledger/Features/Staff/CompanyPeopleActions.swift:110, native/App/Ledger/Features/Staff/CompanyPeopleActions.swift:191, native/Engine/Sources/Businesses/Resources/staff_perks.json
Open question: The drawing has four perks: free lunch, extra day off, health cover and staff flat. Should car, gym and team trip be removed and 'extra day off' and 'staff flat' added as real perks, or keep today's five and copy only the look?
Seen: p79: C06-company-perks.jpg. rev80/p50-picked-1.jpg. CompanyPeopleActions.swift, staff_perks.json.

### 51 · Pay and hours (matches, none)
Differences:
- In code the page has the drawn headline, three figures, raise strip, free desks, people list with city comparison, 'Staffing plan' and 'Pay rules'.
Files: native/App/Ledger/Features/Staff/TeamPayPage.swift
Seen: No picture of today; read in code (TeamPayPage.swift, TeamWords.swift). rev80/p51-picked-1.jpg.

### 52 · Staffing plan (small-differences, small)
Differences:
- In code the headline, manager line, steppers with faces, 'You chose / Back to the usual', summer extra, no-manager and nobody-missing states follow the drawings.
- The 'This company is gone' state has no building picture.
Work:
- Add the building picture to the 'This company is gone' state.
Files: native/App/Ledger/Features/Staff/StaffingPlanView.swift:112
Seen: No picture of today; read in code (StaffingPlanView.swift, TeamWords.swift). rev80/p52-picked-1.jpg.

### 53 · Pay rules of the country (matches, none)
Differences:
- In code the headline, flag and least pay, three facts, lowest pay in your team, the four rules and the no-least-pay version follow the drawings.
Files: native/App/Ledger/Features/Staff/CompanyLabourCard.swift, native/Engine/Sources/Employees/Labour.swift:192
Seen: No picture of today; read in code (PayRulesPage, Labour.swift rule wording). rev80/p53-picked-1.jpg.

### 54 · Find and hire a manager (big-differences, large)
Differences:
- The search page has a much longer text, 'You pay this even if you hire nobody', extra rows (usual pay, your week here, profit this week, 'You work here') and a warning. The drawing has a short text, one Search button and one 'Candidates' row.
- The candidate page has a row of small faces and 'Talk to …'. The drawing has the people side by side, '1 of 4' beside the name, and 'Offer … the job'.
- The offer page has a slider, cost lines, 'Change the terms', chance of a yes and 'Send the offer'. The drawing has only the bubble, the question, three pay cards and 'Walk away'.
- 'Use this for all hiring' is not done: workers have their own search and, with full terms, a chat; a leaving manager's successor list, head office posts and the data analyst use a separate candidate list.
Work:
- Shorten the search page to the drawn text, button and Candidates row ('You work here' already also lives on the management list).
- Rebuild the candidate page: side-by-side cut-outs, '1 of N', button 'Offer [name] the job'.
- Trim the offer page to the drawn parts, with a tap on a card sending the offer.
- Send successor hiring through the same manager pages and remove the separate list.
- Apply the same three pages to worker, analyst and head office hiring once page 45's question is answered.
Files: native/App/Ledger/Features/Staff/ManagerPage.swift:701, native/App/Ledger/Features/Staff/ManagerPage.swift:761, native/App/Ledger/Features/Staff/HireTalkView.swift:345, native/App/Ledger/Features/Staff/CompanyPeopleActions.swift:246, native/App/Ledger/Features/Staff/OpenPostRow.swift:64, native/App/Ledger/Features/Market/DataAnalystCard.swift:79
Seen: No picture of today (INSTEAD pictures not used); read in code (ManagerPage.swift hire and candidates, HireTalkView.swift HireOfferPage, CompanyPeopleActions.swift SuccessorSection). rev80/p54-picked-1.jpg. The offer conflict with page 45 is asked there.

### 55 · Your manager (big-differences, medium)
Differences:
- No speech bubble from the manager and no big 'Talk to …' button.
- The headline is 'Losing money. You can help.' instead of 'Sales are on target / behind target' with 'No question for you to answer today' under it.
- When behind, a 'What you can do' block of four long rows sits above the figures. The drawing has figures first and no block.
- Rows differ: 'How free he is' instead of 'What he may decide'; extra rows 'Answer him', 'What he goes for' and 'Meet …'. Rows use two lines instead of a value on the right.
- The message button is missing (page 46). The photo sits in a soft box.
Work:
- Use the drawn order: cut-out with bubble (the manager's own line), headline, question line, three figures, 'Talk to …'.
- Move help choices, aims, meeting and pending questions into the 'Talk to …' page so nothing is lost (meetings matter to the manager's work).
- Keep the drawn rows: What he did, What he may decide, Pay and bonus, Report on him, Dismiss (red), with values on the right.
Files: native/App/Ledger/Features/Staff/ManagerPage.swift:182, native/App/Ledger/Features/Staff/ManagerPage.swift:222, native/App/Ledger/Features/Staff/ManagerPage.swift:290, native/App/Ledger/Features/Staff/ManagerPage.swift:313
Seen: p79: C43-managed-manager.jpg (top part). rev80/p55-picked-1.jpg, p55-others-1.jpg. ManagerPage.swift (lower rows read in code).

### 58 · Assistant manager (hidden-as-asked, none)
Differences:
- The row on the manager page, the open post in the management list and the promotion path are closed. They show only for a save that already has an assistant.
Files: native/Engine/Sources/GameCore/LaterFeatures.swift, native/Engine/Sources/Simulation/LaterFeatureReads.swift:11, native/App/Ledger/Features/Staff/ManagerPage.swift:205, native/App/Ledger/Features/Company/CompanyManagement.swift:120, native/Engine/Sources/Businesses/GrowthPaths.swift:55
Seen: No picture shows the lower part of today's manager page; read in code and docs/built/hide.md. rev80/p58-others-1.jpg shows what was removed.

## supply-look-sale

### 42 · Sell the whole company (big-differences, medium)
Differences:
- The page is titled 'Sell' with no company banner card. The drawing says 'Put it up for sale' with logo and banner on top.
- The worth is shown twice ('Worth about X' at the top, then '<company> is worth X' inside the price editor), and a From profit / Equipment and stock / Debts row shows it a third way.
- Extra blocks under the price: 'Your team is safe' and 'Money is held safely' rows, a fee, loan, tax and 'you get' card, and 'Or put it on the stock exchange'. The drawing shows one loan line, 'You get after fee and tax' and one Details row.
- Details opens in place (with a market price strip and the listing length). The drawing is its own 'Details' page headed 'You get X'.
- The button says 'Put it up for sale'; the drawing says 'List for <price>'. The choice reads 'A part / All of it' instead of 'Whole business / A part of it'.
- Once listed, the sell page only says 'For sale in Marketplace' with an 'Open Marketplace' button, an extra step.
- The listing page is headed 'For sale, N days left' with 'You ask X now'. It has no company banner, no 'N players want your café', no bidder faces or tick circles, and loans show as a small text line instead of a row.
Work:
- CompanySellSheet.swift: title 'Put it up for sale', add the company banner card, rename the choice to 'Whole business / A part of it', and keep only one worth headline.
- TradeListingEditor.swift, business sale: keep price, slider, loan line, 'You get after fee and tax', Details row and 'List for <price>'. Remove the safety rows, fact card and worth row.
- Make Details a pushed page: buyer pays, fee, tax, what goes to the buyer, profit for 12 months, market price this month, 28-day note.
- When the company is already listed, open the listing page directly from Sell and from the owners page row.
- Restyle CompanyBidsView and the company listing page: banner, 'N players want your X', listed and days left, bidder rows with faces and a selected tick, 'Deal with', after-tax line, 'Worth about' and 'Loans that go to the buyer' rows, then Renew and Withdraw.
Files: native/App/Ledger/Features/Company/CompanySellSheet.swift, native/App/Ledger/Features/Company/CompanySaleSection.swift, native/App/Ledger/Features/Marketplace/TradeListingEditor.swift, native/App/Ledger/Features/Marketplace/MarketMyListings.swift, native/App/Ledger/Features/Company/CompanyOwnership.swift
Open question: The drawings you picked show no 'sell a part to a friend' choice and no 'put it on the stock exchange' link. Should both stay on the sell page, or be hidden?
Seen: Sheets p42-picked-1.jpg, p42-others-1.jpg. No picture of today's sell or listing page (B15-group-company-owners.jpg is only the way in). Judged from CompanySellSheet.swift:19-112, TradeListingEditor.swift:189-343 and 518-630, CompanySaleSection.swift:49-110, MarketMyListings.swift:235-295, CompanyOwnership.swift:200-215.

### 43 · Close the company (big-differences, large)
Differences:
- Closing pays at once: 55% of the asset value plus the last takings, minus loans and bills. Nothing goes to auction.
- The page lists 'Equipment, stock, deposits and last takings' as money to you. The owner wants only the auction money, with everything else lost.
- The optional 'Sell the machines myself as bargains' opens a closing sale at 50 to 70% of the usual price, which is not an auction.
Work:
- Change the engine wind-up (MiscActions.swift windUpTerms and windUpCompany, also used by the board decision in OfficeActions.swift) so nothing is paid for deposits, last takings or a fixed share of assets.
- On closing, put every machine, vehicle and stock lot up for auction and pay what each sells for. Build on the closing sale listing code (ClosingSales.swift) instead of adding a second sale place.
- Rewrite the close page, confirm page and closed state: what goes to auction, what is lost, money arrives as auctions end. Remove the 'sell the machines myself' choice.
- Add engine tests that closing pays only auction proceeds.
Files: native/App/Ledger/Features/Company/CompanyCloseForGood.swift, native/Engine/Sources/Simulation/MiscActions.swift, native/Engine/Sources/Simulation/OfficeActions.swift, native/Engine/Sources/Simulation/ClosingSales.swift, native/App/Ledger/Features/Marketplace/ClosingSalePages.swift
Open question: When a company closes: are its loans and unpaid bills still taken from the auction money (and from your account if that is too little)? Are buildings you own auctioned too, or do you keep them as today? And if nobody bids on something, is it simply lost?
Seen: Sheet p43-others-1.jpg (nothing picked). No picture of today's close page; judged from CompanyCloseForGood.swift:30-125, MiscActions.swift:132-178, ClosingSalePages.swift:25-60.

### 59 · Suppliers and stock (small-differences, small)
Differences:
- Each row shows a price on the right and a stock bar with days under the name. The drawing shows only the days on the right ('Today, runs out' or '6 days left') with an arrow.
- The line under the name says only 'Government import'. The drawing says who and where ('From the government, Oslo').
- The page is titled 'Suppliers'; the drawing says 'Supplies'.
- Bought hours (accounting, legal, marketing) are not in the list; they sit under More. The drawing lists them with the goods. A company that buys only hours reads 'This business buys no goods' on the main page.
- The line under the headline is about the last order day; the drawing says which goods are fine. The button says 'Order all three' without '1 week of'.
Work:
- CompanySuppliers.swift line(): put days left or 'runs out' on the right with a chevron; remove the bar and the price.
- Write the seller line as 'From <seller>, <city>'.
- Title the page 'Supplies'.
- List bought hours in the main list and show the empty text only when the company buys nothing at all.
- Adjust the detail line and order button wording in SupplyWords.swift.
Files: native/App/Ledger/Features/Suppliers/CompanySuppliers.swift, native/App/Ledger/Features/Suppliers/SupplyWords.swift
Seen: Sheet p59-picked-1.jpg; p79/C52-managed-suppliers.jpg, C78-new-suppliers.jpg; CompanySuppliers.swift:17-200; SupplyOrders.swift:80-112 (services are left out of the list). The order button and More row are below the fold in the pictures.

### 60 · Choose a seller for one good (big-differences, medium)
Differences:
- The top is a large average price with small text lines. The drawing has the good's picture, 'Milk runs out tomorrow.', one line about your current seller, and three figures (used a week, days left, average price).
- Sort buttons are Most reliable, Cheapest, Fastest. The drawing puts Cheapest first.
- Seller rows show price, distance and days on the right. The drawing shows price, 'for 10 litres' and above or below average, with kind, distance and days under the name and the on-time record in colour.
- No seller is selected and there is no 'Buy from <seller>' button with the weekly saving and 'See the seller'. A row tap opens the seller page.
- The subtitle is only the company name, not 'Suppliers for <company>'.
- A 'Send feedback' row is still at the bottom; in the drawing it was inside the More row the owner removed.
Work:
- Rebuild the header in SupplierListScreen: picture, headline, seller note, three figures.
- Put Cheapest first in SupplierSort.
- Make rows selectable with an outline (best one preselected) and add the amount and above or below average column.
- Add the bottom 'Buy from <seller>' button (reuse SupplierSigning.choose) with the weekly difference and 'See the seller'. When your own seller is selected, keep today's order button there so ordering is not lost.
- Subtitle 'Suppliers for <company>'; no More row and no feedback row.
Files: native/App/Ledger/Features/Suppliers/SupplierListScreen.swift, native/App/Ledger/Features/Suppliers/SupplierListModel.swift, native/App/Ledger/Features/Suppliers/SupplierSigning.swift
Seen: Sheet p60-picked-1.jpg; p79/C53-managed-supplier-list.jpg; SupplierListScreen.swift:58-300, SupplierListModel.swift:5-19.

### 61 · One supplier and your deal (big-differences, medium)
Differences:
- Your current government or company supplier opens a different layout: header card, a row of on-time dots, two price figures, 'Delivery speed', 'Local or imported', 'More about them' and a bottom 'Current supplier' bar with 'End this supplier'.
- The drawing has seller face and name, a good card (amount, how often, price), a 'Market price right now' card, three fact rows and two buttons, 'Message' and 'End the deal'.
- The player deal page (SupplyDealScreen) already has this layout, but it is reached only through Supplies, More, Deals with players. Tapping the good leads to the other layout for the same deal.
- On the player deal page the price reads 'each, at most' instead of 'a kg, delivery included', and 'Message <name>' only opens the player's profile, which has no way to write a message.
Work:
- When the supplier is your current one, show the SupplyDealScreen layout: seller header, good card with weekly amount and price, market price card, fact rows, then 'Message' (players only) and 'End the deal'; open that same page from the good.
- Remove 'More about them' and its long sections from that view.
- Make 'Message' open a real message thread with the seller; none exists for supply deals today, so build it on the existing deal chat.
- Fix the price line wording.
Files: native/App/Ledger/Features/Suppliers/SupplierProfileScreen.swift, native/App/Ledger/Features/Suppliers/SupplyDealScreens.swift, native/App/Ledger/Features/Marketplace/DealChatHost.swift, native/App/Ledger/Features/Friends/PlayerProfileView.swift
Open question: The drawing you picked has no place for 'Delivery speed' or 'Local or imported'. Keep them as two rows on the supplier page, or hide them?
Seen: Sheets p61-picked-1.jpg, p61-others-1.jpg; p79/C54-managed-supplier.jpg (black header already fixed, not counted); SupplierProfileScreen.swift:25-360; SupplyDealScreens.swift:90-220. No picture of today's player deal page. A search of PlayerProfileView.swift found no chat or message action.

### 62 · A delivery on its way (should-be-hidden-but-visible, small)
Differences:
- The city map's layer sheet still has a 'Vans' tile ('0 out'). Choosing it shows a Vans chip and card saying vans drive when a supplier delivers to you, which no longer happens while vans are hidden. The vans themselves and the Supplies van card are hidden.
Work:
- Gate the Vans tile in CityMapSearch.swift (and drop any saved Vans choice) with LaterFeatures.offers(.deliveryVans).
- Add that entrance to the list in LaterFeaturesTests.
Files: native/App/Ledger/Features/Build/CityMapSearch.swift, native/App/Ledger/Features/Build/CityMapView.swift, native/Engine/Tests/LedgerTests/LaterFeaturesTests.swift
Seen: Sheet p62-others-1.jpg. CityMapSearch.swift:318 shows the Vans tile with no check; CityMapView.swift:307-317 returns no vans when hidden, and :477-478 shows the Vans card. CompanySuppliers.swift:160 gates the van card. No picture of the map layer sheet today; judged from code.

### 63 · Harbour warehouse (hidden-as-asked, none)
Files: native/App/Ledger/Features/Suppliers/CompanySuppliers.swift, native/App/Ledger/Features/Suppliers/WarehouseScreen.swift
Seen: Sheet p63-others-1.jpg. CompanySuppliers.swift:151 is the only place that opens WarehouseScreen, and only if harbourWarehouse is offered (it is hidden) or a save already has a warehouse. No picture of the Supplies More page today.

### 64 · Equipment (small-differences, small)
Differences:
- An extra line '6 pieces of equipment' sits under the headline.
- An 'Optional extras' block with 'Buy it in the Marketplace' and a 'Machines' heading sit between the large picture and the machine list. In the drawing the list follows the picture directly.
Work:
- In CompanyEquipmentScreen remove the count line and the 'Machines' heading when there are only machines.
- Move 'Optional extras' below the machine list; keep 'Missing but needed' where it is.
Files: native/App/Ledger/Features/Company/CompanyEquipment.swift
Seen: Sheet p64-picked-1.jpg; p79/C56-managed-equipment.jpg, C79-new-equipment.jpg; CompanyEquipment.swift:170-345.

### 65 · One machine (big-differences, medium)
Differences:
- The page is titled 'Equipment' and opens with a big picture, name, 'Good' pill, 'Value now' and a ring. The drawing titles it with the machine name and starts with 'If you do nothing for 4 weeks, 24% chance it breaks'.
- Today's risk line reads 'In 4 weeks' and follows whichever card is chosen, not doing nothing.
- The three choice cards have four lines each. The drawing has name and price only, with one sentence below.
- Below come a 'Built' row, 'Sell on Marketplace', 'List for sale' and 'Take out of use' (two different ways to sell the same machine). The drawing ends with one 'Book the service' button, pinned at the bottom.
- The after-service page matches apart from an extra machine name line and a different sentence under the manager switch.
Work:
- In EquipmentDetailScreen title the page with the machine name and drop the picture, pill, value and ring from this view.
- Head it with 'If you do nothing for N weeks' and the break chance of waiting, then the chart and slider.
- Cards show name and price only, with one explanation sentence below.
- Pin the main button at the bottom; put one sell action, take out of use and the 'Built' detail behind a top-bar menu.
- Remove the extra name line after service and align the manager sentence.
Files: native/App/Ledger/Features/Company/EquipmentDetailScreen.swift, native/App/Ledger/Features/Company/BreakRiskLine.swift
Seen: Sheet p65-picked-1.jpg; p79/C57-managed-equipment-item.jpg; EquipmentDetailScreen.swift:218-500. Buttons below the fold and the after-service page read from code.

### 66 · Company look: start page (should-be-hidden-but-visible, small)
Differences:
- A 'Switch company' button is still at the top, although switching company was removed.
- Building tiles (Walls, Roof, Season, Styles) are already gone, which fits the owner's words and 'preset building for now'.
- A start page with Logo, Banner, Name and 'Where seen' tiles still comes before the Logo, Banner and Name pages, which already switch between each other with tabs.
Work:
- Remove the 'Switch company' button and the CompanyWhichPage route, and add the check to LaterFeaturesTests.
- Do not add building tiles back; when building editing returns it goes on the company's map card.
- If the owner agrees, open the company look straight on the tabs.
Files: native/App/Ledger/Features/Wardrobe/CompanyLookPage.swift, native/App/Ledger/Features/Wardrobe/CompanyLookPages.swift, native/App/Ledger/Features/Wardrobe/CompanyLookModel.swift
Open question: Should this start page go away, so that changing the company look opens straight on the Logo, Banner and Name tabs ('Where seen' and 'Share the company card' would need a new place or be hidden)?
Seen: Sheets p66-others-1.jpg, p66-others-2.jpg; p79/C19-company-customise.jpg; CompanyLookPage.swift:58-110; CompanyLookModel.swift:30-70; docs/built/hide.md says this switcher was left on for confirmation.

### 67 · Company logo, colour and banner (small-differences, medium)
Differences:
- The pages are titled 'Logo' and 'Banner' instead of 'Company look'.
- Two extra preview tiles, 'Company page' and 'Block in Group', sit between the company card and the tabs.
- When trying something, the headline appears but saving is only a small 'Use it' in the top bar. The drawings have a clear 'Use it' button (a 'You are trying' bar under the card, or a big button under the pictures).
- The headline 'This is how others see you.' from one picked drawing is deliberately hidden.
- The count still to win is small text by the heading; the drawing has a '9 more to win' row under the logos. 'The page takes its colours from the banner.' is missing.
- The first letter of banner names is slightly cut off, and the banner in use sits off screen at the end instead of first.
Work:
- CompanyLookEditPage: title 'Company look' and remove the two preview tiles.
- Show the 'You are trying' bar with 'Use it' under the card, replacing the top-bar button and the headline above.
- Turn 'N more to win' into a row under the logos and add the banner colour sentence.
- Fix the clipped banner names and put the banner in use first.
- Add no More row.
Files: native/App/Ledger/Features/Wardrobe/CompanyLookPage.swift, native/App/Ledger/Features/Wardrobe/CompanyLookPages.swift
Open question: You wrote 'Remove more'. Does that only mean the More row on this drawing, or should 'Where seen' and 'Share the company card' also be hidden from the game?
Seen: Sheets p67-picked-1.jpg, p67-others-1.jpg; p79/C20-company-customise-logo.jpg, C21-company-customise-banner.jpg (name clipping checked enlarged); CompanyLookPage.swift:178-330; CompanyLookModel.swift:173-192. 'Switch company' in the drawings ignored as removed.

### 68 · Company name and sign (small-differences, small)
Differences:
- The headline 'People find you by this sign.' is deliberately not shown.
- The sign kind is chosen with three text buttons. One drawing has 'Kind of sign' with small pictures of Board, Painted and Neon.
- The page is titled 'Name and sign' with tabs above the picture, as in the third drawing; the first drawing has 'Company look' with the picture above the tabs.
- The new-name page matches the second drawing, judged from code.
Work:
- Show the headline on the Name tab.
- Replace the Sign text buttons with three picture tiles; keep Lettering as in the third drawing.
- Put picture and sign above the tabs and title the page 'Company look', the same as page 67.
Files: native/App/Ledger/Features/Wardrobe/CompanyLookPage.swift, native/App/Ledger/Features/Company/CompanyRename.swift
Open question: One picked drawing says a new name is 'free every 30 days, sooner for gold'; the other two, like the game today, charge money and make you wait 26 weeks. Keep the game's rule?
Seen: Sheet p68-picked-1.jpg; p79/C22-company-customise-name.jpg; CompanyLookPage.swift:178-330; CompanyRename.swift:40-160. No picture of today's new-name page.

### 69 · Walls, roof and building style (hidden-as-asked, none)
Files: native/Engine/Sources/GameCore/LaterFeatures.swift, native/App/Ledger/Features/Wardrobe/CompanyLookModel.swift, native/App/Ledger/Features/Company/PremisesUpgradePage.swift
Seen: Sheet p69-others-1.jpg; p79/C19-company-customise.jpg has no Walls, Roof or Style tiles. buildingCustomising is hidden; PremisesUpgradePage.swift:49 and CompanyLookModel.swift:59-68 keep the pages only for saves that already have a decorated building or owned roof style.
