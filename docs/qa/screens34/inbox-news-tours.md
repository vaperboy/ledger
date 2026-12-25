# Inbox and decision cards shown in full with real faces, News, Settings header, the other-phone and save-conflict sheet at the app root, and the picture tours that photograph the wrong page

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/News/NewsView.swift, native/App/Ledger/Features/News/PlayerNewsSection.swift, native/App/Ledger/Features/Inbox/InboxMailRow.swift, native/App/Ledger/Features/Inbox/InboxSummary.swift, native/App/Ledger/Features/Inbox/InboxKind.swift, native/App/Ledger/Features/Inbox/InboxOverviewLine.swift, native/App/Ledger/Features/Inbox/InboxHeader.swift, native/App/Ledger/Features/Inbox/InboxMessageView.swift, native/App/Ledger/Features/Decisions/DecisionCards.swift, native/App/Ledger/Design/Components/MBDecisionCard.swift, native/Engine/Sources/Simulation/DailyOrders.swift, native/Engine/Sources/Events/EventQueueRunner.swift, native/App/Ledger/Features/Settings/SettingsView.swift, native/App/Ledger/Features/Settings/SettingsPages.swift, native/App/Ledger/Core/TestHookRunner.swift, native/App/Ledger/Features/Gallery/GalleryCatalog.swift, native/App/Ledger/Features/Account/AccountSettingsGroup.swift, native/App/Ledger/Features/Root/RootView.swift, native/App/LedgerUITests/ScreenShotsApps.swift, native/App/LedgerUITests/ScreenShotsMore.swift, native/App/LedgerUITests/ScreenShotsStage8a.swift, native/App/LedgerUITests/ScreenShotsEmpty.swift

## 133. M11-news (words, clear)
'Top story' is 'A new year begins.' dated 28 Dec 2026, while the paper is dated 2 Feb 2027 and has 1 Feb stories under 'This week'. The top story is five weeks old. Same on F03-app-news.
- Where: native/App/Ledger/Features/News/NewsView.swift, NewsFrontSummary.make, the line 'if let p = page, p.week >= e.state.week || current == nil' (about line 53)
- Cause: When this week has only 'Tip:' items, current is nil. The newest printed front page of any age then becomes the Top story, here 'A new year begins.' from five weeks earlier (Press.issue only prints a page when there is something to print).
- Fix: Accept a front page as the lead only when it is from this week or last week. Otherwise lead with this week's first item, tips included, and leave the old page under Earlier. Give the older.first fallback in the else branch the same age limit.
- Test: NewsFrontSummary test: a front page five weeks old plus only tips this week must not put the old headline in lead.

## 134. F01-app-inbox (art, clear)
Symbols stand in for pictures: Ava Brown has a '?' circle instead of a face (Ava Johnson has a photo), and the Highfield Partners card has a globe instead of the company logo.
- Where: native/App/Ledger/Features/Inbox/InboxMailRow.swift:11-22 (Message.inboxFace); native/App/Ledger/Features/Decisions/DecisionCards.swift, DecisionCardSummary.make; native/App/Ledger/Design/Events/Families/MBDecisionEvents.swift:95-97
- Cause: Half is still wrong. Ava Brown is a customer whose name is made up in DailyOrders.offer and is not in state.people, so inboxFace returns nil and the card falls back to the question mark glyph. The Highfield globe is fixed in the newest code: a card sent in the company's name now falls back to its trade picture ('trade.' + type), added after batch 34 in a8b3a0bfe.
- Fix: When a customer message (dord) has no person record, pick a steady face from the name with FaceCatalog.pick, as CityFaces.art does in Features/Build/CityPersonCard.swift:8-13. Put it in inboxFace so that the card, the list and the message page all get it.
- Test: DecisionCardSummaryTests: a 'dord' message from a name that is not in state.people gives a face that is not nil, and the same face each time.

## 238. X08-inbox-ax1 / Y08-inbox-ax5 (art, clear)
Ava Brown has a "?" symbol where her face should be, while Ava Johnson has a photo (plus a second "?" circle on the right of her card).
- Where: native/App/Ledger/Design/Components/MBDecisionCard.swift:44 and 129-133; native/App/Ledger/Features/Decisions/DecisionCards.swift:61-67; native/Engine/Sources/Simulation/DailyOrders.swift:34 and 56
- Cause: The special-order customer is only a made-up name, not a person in state.people, so inboxFace finds no face. The company picture is used only when the sender's name starts with the company name, so the card falls back to the question mark. For a sender with a photo, line 44 draws the same question mark a second time on the right.
- Fix: Give the customer a steady face with FaceBook.portrait(id:name:age:countryCode:state:), as FranchiseReads.swift:45 does for applicants, and store its key in the message data for the card to read. When no face exists use the company's picture. On line 44 draw the lead only when it is a picture or a crest, not a glyph.
- Test: DecisionCardSummaryTests: a dorder message gives a summary with a face or a crest (hasSenderArt true), and a card whose sender has art and whose lead is a glyph shows no second mark. KNOWN.md line 143 covers the company-sender popup header only.

## 135. F01-app-inbox (layout, small)
The Ava Johnson card has a stray second '?' circle at its top right that means nothing next to her photo.
- Where: native/App/Ledger/Design/Components/MBDecisionCard.swift, asked: 'if summary.hasSenderArt, let lead = summary.look.lead { leadView(lead) }'; MBDecisionEvents.swift:95-97
- Cause: decisionLook always fills lead with the family glyph when it has nothing better, and for a plain decision that glyph is a question mark. The card then draws lead on the right whenever the sender has a picture. In the newest code this also puts the globe to the right of the Highfield trade picture.
- Fix: Draw the right-hand lead only when it is a picture or a crest, never a .glyph. The glyph stays as the fallback on the left when there is no sender art.
- Test: A card with a face and lead = .glyph(.question) must have no trailing mark; a poach card with a rival crest still has one. Test through a small computed property on DecisionCardSummary.

## 136. F02-app-inbox-message (art, clear)
A message from a person, William Patel, carries a newspaper icon instead of a face.
- Where: native/App/Ledger/Features/Inbox/InboxSummary.swift, category(_:) (the 'ctv/pvo/acct' line); InboxMailRow.swift:11-22 (inboxFace) and InboxSenderDisc; MessageDetail
- Cause: William Patel is a made-up customer name with no person record, so there is no face. category() does not know the action 'dord', so it falls through to .newspaper.
- Fix: Use the face fix from fault 9 and add 'dord' to the .person line in category().
- Test: InboxSummaryTests: a 'dord' message gives a row with a face, and glyph .person rather than .newspaper.

## 137. F01-app-inbox (words, clear)
A cafe special order is worded 'Reach 79 units sold' and 'if you reach 79 units'. 'Units' means nothing for a cafe. Same on F02 ('Reach 61 units sold').
- Where: native/Engine/Sources/Simulation/DailyOrders.swift:52 (body), 53 (option text), 68 (note after Accept)
- Cause: All three texts have the fixed word 'units' for every trade. The trade already has its own word: Trade.unit in Businesses/Trade.swift, which is 'order' for a cafe. The money is right: extra x price x 0.5, 11 x about 6.9 x 0.5 = about 38, and 10 x 7 x 0.5 = 35.
- Fix: Use the trade's own word, counted: 'Sell 79 orders by the end of next week (a normal week is about 68)', 'Bonus £38 if you sell 79 orders.', and the same in the note.
- Test: Engine test: the special order of a cafe has no 'units' in the body, the options or the note after Accept, and names the trade's own word.

## 239. X08-inbox-ax1 (words, small)
A café's special order is counted in "units": "Bonus £38 if you reach 79 units", "Reach 79 units sold". It does not say units of what.
- Where: native/Engine/Sources/Simulation/DailyOrders.swift:52, 53 and 68
- Cause: The three texts have the word 'units' written in, although every trade has its own word in trades.json (the café's is 'order', a restaurant's 'cover', a gym's 'member-week').
- Fix: Use data.catalog[co.type]?.unit with a plural, for example 'Reach 79 orders by the end of next week', with a small plain-word table for the technical ones ('member-week' to 'members', 'room-night' to 'nights', 'MWh' unchanged). The note on line 68 needs the same word.
- Test: WorldLifeTests: for a café the body and the option detail contain 'orders' and not 'units'; loop over all trades and check that no text contains 'units sold' or a hyphenated unit.

## 138. F03-app-news (words, clear)
A red 'Warning' says 'No answer in time on "William Patel wants a special order..."', but the offer itself says 'Ignore it and nothing happens' (F02). The alarm contradicts the offer.
- Where: native/Engine/Sources/Events/EventQueueRunner.swift:85 (close); shown by native/App/Ledger/Features/News/NewsView.swift story(_:) ('bad' gives 'Warning')
- Cause: close() writes every expired question with tone 'bad'. A special order has the tone 'n' and the harmless answer 'Not now, No cost.' (CodeEvents 'dord'), yet it becomes a red Warning. The same happens to other harmless ones such as 'st28life', 'ucoffer' and 'wfoc'.
- Fix: Take the tone from the event's own definition: 'bad' only when its tone is bad or its severity is serious, otherwise 'n'. Keep the words 'No answer in time on' because EventRows.swift:166 and 190 look for them.
- Test: Engine test: let a 'dord' question expire and the note's tone is not 'bad'; let 'sue16' expire and it still is.

## 139. F03-app-news (art, small)
News stories, including the Top story, have only the same grey newspaper symbol and no pictures. Same on M11-news.
- Where: native/App/Ledger/Features/News/NewsView.swift, newsRow and toneIcon, NewsReadItem and NewsStorySummary
- Cause: The story models carry no company and no picture, and newsRow always passes a tone icon to InboxLineRow. NewsItem does have companyID (ReadModels.swift:69), but it is dropped in story(). News is not on the list of pages that wait for a new design.
- Fix: Keep companyID in NewsStorySummary. Show the company's logo or trade picture through the existing SenderMark, and for stories with no company use the existing event painting of that kind (MBEventCatalog.painting). Keep the tone icon only when neither exists.
- Test: NewsFrontSummary test: a story with a companyID gives a picture key that is not nil, and a Top story about the economy gives the economy painting.

## 269. INSTEAD-Z104-empty-news (art, small)
News rows use chart and newspaper symbols in coloured circles instead of pictures.
- Where: native/App/Ledger/Features/News/NewsView.swift:267-279, native/App/Ledger/Features/Inbox/InboxMailRow.swift (InboxLineRow)
- Cause: Each news row draws only an icon chosen by tone (warning, rising chart, newspaper). The owner wants pictures and no symbols, and three icons repeat down the whole list.
- Fix: Let InboxLineRow take an optional picture and pass the company's logo or trade picture, or a picture for the story's subject, falling back to one newspaper picture.
- Test: Every news row built from a story about a company has a picture source; no row falls back to an icon.

## 142. F04-app-news-players (words, small)
An empty page carries two long developer-style notes: 'Source: public events from other players. Nothing here comes from a player who keeps their profile private.' and 'Only public events, and friends' events as their privacy allows.' It says the same thing twice around 'No player news yet.' Same on M12.
- Where: native/App/Ledger/Features/News/PlayerNewsSection.swift, first Text in body ('Source: public events...') and footer ('Only public events...')
- Cause: Both notes are always drawn, also on an empty page, and say the same thing twice in developer words. The footer can also add 'This build uses a stand-in server, so other players are samples.'
- Fix: Remove the first note and keep one plain line at the bottom only when there is news: 'Players who keep their profile private are never shown here.' Keep 'N of M players are online now.' and drop the stand-in sentence. Let the empty state say what will come: 'No player news yet. When other players grow or make a deal, you read it here.'
- Test: Move the words into a small function and test that with no news there is exactly one text, and that no text contains 'Source:' or 'stand-in server'.

## 150. found in the code (more, clear)
Special orders from customers are missing under the inbox filter 'People'.
- Where: native/App/Ledger/Features/Inbox/InboxSummary.swift, category(_:); InboxKind.swift, of(_:)
- Cause: category() lists 'ctv', 'pvo' and 'acct' as customer messages but not 'dord', so the message counts as .newspaper, which is 'Updates', and People only takes team and customers.
- Fix: Add 'dord' to the .person line; the same one-word change also fixes the icon in fault 11.
- Test: 

## 151. found in the code (more, clear)
The News front page ends with the same kind of developer note as fault 20: 'Source: the newsroom. Weather, banks, markets and the economy, and what happens to your companies.'
- Where: native/App/Ledger/Features/News/NewsView.swift, footer(_:)
- Cause: The note is always drawn, also under the empty state.
- Fix: Remove it, or keep one plain line only when there is news.
- Test: 

## 190. INSTEAD-Z101-empty-inbox (words, serious)
Both choice cards are cut mid-sentence: 'About 1 more customer, £0 profit today. Some ne...' and 'Costs £7...'. The price of the flyers cannot be read.
- Where: native/App/Ledger/Design/Components/MBDecisionCard.swift:113; used with answersFirst in native/App/Ledger/Features/Inbox/InboxMessageView.swift:10-14
- Cause: Each choice's effect text is limited to 2 lines in a half-width card, so the price of the choice ('Costs £7...') is cut off.
- Fix: Remove the line limit and let the text take its full height; put the two cards under each other when the text is longer than 3 lines.
- Test: DecisionCardSummaryTests or a UI test: the full effect text, including 'Costs', is rendered for a day-move choice at phone width.

## 267. INSTEAD-Z101-empty-inbox (layout, serious)
Both answer cards are cut off mid-word: '£0 profit today. Some ne...' and '£0 profit today. Costs £7...'. The player cannot read what either choice costs before picking.
- Where: native/App/Ledger/Design/Components/MBDecisionCard.swift:113
- Cause: The effect text under each answer is limited to 2 lines. When two answers stand side by side each is half as wide, so 'Costs 7...' is cut before the price. A player must choose without seeing the cost.
- Fix: Replace .lineLimit(2) with .fixedSize(horizontal: false, vertical: true); the pair already stretches to equal heights.
- Test: Render the card at 440 and 375 points with two answers whose effect is 'About 1 more customer, 0 profit today. Costs 71 pounds.' and check that the full text height is given, or that the effect text has no line limit when pairs is true.

## 191. INSTEAD-Z101-empty-inbox (words, small)
The choices promise 'About 1 more customer, £0 profit today' for both options, and the footer says 'next deadline: None'. Neither helps a child choose.
- Where: native/App/Ledger/Features/Inbox/InboxOverviewLine.swift:7; native/App/Ledger/Features/Inbox/InboxKind.swift:42-43
- Cause: Small. The footer always prints 'next deadline: None'. The other half is fixed in the newest code: native/Engine/Sources/Simulation/DayMoves.swift:238-260 no longer offers a choice where nobody is served or less than a minimum amount is at stake.
- Fix: Leave the deadline part out when there is none.
- Test: The overview line without an expiring message does not contain 'deadline'.

## 268. INSTEAD-Z101-empty-inbox (art, small)
The message from Oakley Trading shows a '?' in a circle instead of the company's logo. The footer reads 'next deadline: None'.
- Where: native/App/Ledger/Features/Inbox/InboxOverviewLine.swift:7, native/App/Ledger/Features/Inbox/InboxKind.swift:43; icon part fixed in native/App/Ledger/Features/Decisions/DecisionCards.swift:61-67
- Cause: The question mark is fixed: a sender without a logo now shows its trade picture. The footer still prints 'next deadline: None' when nothing has a deadline.
- Fix: Leave out the deadline part when there is no deadline: '1 to answer, 0 unread'.
- Test: InboxOverviewLine text with no expiring message contains neither 'deadline' nor 'None'.

## 228. found in the code (more, clear)
In decision cards the question is cut after 3 lines and the facts after 3 or 4 lines, so long messages lose their end in the same way as the choices in fault 19.
- Where: native/App/Ledger/Design/Components/MBDecisionCard.swift:49, 84, 166
- Cause: Fixed line limits on texts that hold prices and deadlines.
- Fix: Remove the limits on the opened message and keep them only on small previews. Test: a 5-line question is shown whole on the message page.
- Test: 

## 240. Y08-inbox-ax5 (layout, small)
The filter pills "Needs you 4" and "People" are too short for their large text: the letters fill them to the top and bottom edges and the descender of "y" reaches the edge.
- Where: native/App/Ledger/Features/Inbox/InboxHeader.swift:50-55
- Cause: The chip has only a minimum height of 44 pt and no padding above and below the text, and its coloured capsule is drawn 4 pt smaller on each side. When large text is as tall as 44 pt the capsule is shorter than the line, so letters touch its edges.
- Fix: Add .padding(.vertical, MB.Space.snug + MB.Space.xs) to the text before the minimum height. At normal sizes the 44 pt minimum still decides, so nothing changes there.
- Test: LargeTextLayoutTests: the hosted InboxChip at accessibility5 is at least the text's line height plus 16 pt tall, and still 44 pt tall at the normal size.

## 140. F07-app-settings-lower (layout, clear)
Scrolled rows run under the status bar with no backdrop: the '12:42' clock lies over the 'Sounds' title and its icon, and the battery over the Sounds switch.
- Where: native/App/Ledger/Features/Settings/SettingsView.swift:27-48 (screen); the same in SettingsPages.swift:31-50 (SettingsPageScreen)
- Cause: The header row with Back is inside the ScrollView, so it scrolls away and the rows run up under the clock. Nothing in the app covers the top; the slight blur in the picture is only the system's own edge effect. Inbox, News and Friends keep the header above the scroll (PeoplePage in PeopleHeader.swift:28-43). The Back button is out of reach lower down as well.
- Fix: Put the row with MBAppBack and MBAppTools above the ScrollView in a VStack(spacing: 0), as PeoplePage does, and leave the title 'Settings' in the scroll. Do the same in SettingsPageScreen.
- Test: UI test: open Settings, swipe up to 'Restore purchases'. The Back button must still be hittable and no settings row may have a frame that starts above the header's lower edge.

## 152. found in the code (more, clear)
Picture tour: the abroad page is never photographed, so nobody has checked it (fault 1).
- Where: native/App/Ledger/Core/TestHookRunner.swift:152-156; native/App/LedgerUITests/ScreenShotsStage8a.swift:79-82
- Cause: openCompany pushes the company page later in a Task, after .abroad was already pushed, so the company page covers it. The step does not check what opened.
- Fix: Push only .abroad(id) in the test route and make the step fail when no abroad id is on screen.
- Test: 

## 177. found in the code (more, clear)
Two screen pictures do not show what their names say, so the failed market and the save conflict are unchecked in every build.
- Where: native/App/LedgerUITests/ScreenShotsMore.swift:115-116; native/App/Ledger/Features/Gallery/GalleryCatalog.swift:652 and 659-660
- Cause: 'S11-market-failed' opens the sample 'Friends: failed'. 'S11-save-conflict' shows the conflict key 'not_live', and the message is not on screen when the picture is taken.
- Fix: Add a failed market sample and a save_conflict sample, and make each test check that its message is visible before the picture is kept.
- Test: 

## 195. INSTEAD-G17 to G21 (test, serious)
Test fault: the loot box, its confirm, opening, opened and 'not enough gold' screens all show the top of the Store (gold 2,270, enough to open).
- Where: native/App/LedgerUITests/ScreenShotsApps.swift:117-140; target native/App/Ledger/Features/Store/StorePassShelf.swift:216
- Cause: Test fault. The tour looks for 'store-box-' from the top of the Store, does not find it within its few swipes, and all five loot box pictures show the Store top.
- Fix: Open the page that holds the boxes first (Store aisle or route) and stop with a message when the box is missing, instead of taking the picture.
- Test: The tour: 'store-box-' exists before G17, and each picture's page identifier is checked.

## 196. INSTEAD-G26-store-buy-confirm, G27-store-plan-options (test, clear)
Test fault: both show the card try-on page. The buy confirmation and the plan options were never photographed.
- Where: native/App/LedgerUITests/ScreenShotsApps.swift:84-92; targets native/App/Ledger/Features/Store/StoreAisles.swift:54 and native/App/Ledger/Features/Store/ProPlans.swift:117
- Cause: Test fault. A tap on a card opens the try-on page, not the buy question, and the tour then looks for the plans while the try-on page still covers the Store.
- Fix: Tap Buy on the try-on page for the confirm picture, then go back to the Store before opening the plans.
- Test: The tour: the confirm page and 'plan-plus' are on screen before their pictures are taken.

## 202. INSTEAD-Z101 to Z106, Z201 to Z209 (test, clear)
Test fault: the empty-state pictures show ordinary filled or unrelated pages (inbox with a decision, profile for 'empty shelf', bank for loans and statements, 15 listings, 45 luxury pieces, 40 places). The empty states were not checked.
- Where: native/App/LedgerUITests/ScreenShotsEmpty.swift:4-30
- Cause: Test fault. The tour runs on a new game that already has a company, listings, places and a decision, so the empty pages never appear; it reports 'not empty in a new game' and photographs the filled page.
- Fix: Start these pictures from a test save with those lists emptied, one flag per page.
- Test: The tour: the 'empty-...' identifier must be on screen, otherwise the shot fails.

## 203. INSTEAD-E06, J02, J04, M10; I10-app-admin (test, clear)
Test fault: these show other pages (Reviews instead of the second rankings board, the gym's Today instead of franchise, café customers instead of contracts, the Buy list instead of fund manager, World instead of admin).
- Where: native/App/LedgerUITests/ScreenShotsApps.swift:33-37 (E06); native/App/LedgerUITests/ScreenShotsMore.swift:52-56 (J02), 62-66 (J04); native/App/LedgerUITests/ScreenShotsStage8a.swift:49-53 (M10)
- Cause: Test fault. E06 asks for the results board while the Reviews tab is open; J02 looks for a franchise entry that was removed from the company page; J04 looks for an old contract title; M10's tap on 'invest-fund-manager' landed on the floating Buy bar. I10 is right: the Admin app opens on World.
- Fix: Tap Nearby first (E06), photograph the franchise page by its route from founding (J02), open contracts by route (J04), scroll the row above the floating bar before the tap (M10).
- Test: The tour: each picture's page identifier is checked before it is taken.

## 204. S04-S11-save-conflict, S05-S11-lease (test, clear)
Test fault: neither popup appears. Both pictures show the Gallery's button list.
- Where: native/App/LedgerUITests/ScreenShotsMore.swift:116-117; native/App/Ledger/Features/Gallery/GalleryCatalog.swift:659-662, 676-680; native/App/Ledger/Features/Account/AccountSettingsGroup.swift:35
- Cause: The tour fires both from the Gallery, but 'Conflicts' only shows a short message that is gone before the picture, and the lease sheet is attached only to the account part of Settings, so it cannot open over the Gallery. The second half is also a real fault for players, see 'more'.
- Fix: Attach the lease and save-conflict sheet at the root of the app, and let the tour wait for it.
- Test: UI test: setting leaseIssue on any page shows the lease sheet. It does not today.

## 225. found in the code (more, clear)
A player whose game was opened on another phone, or whose save conflicts with the server, is not told unless he happens to open the account part of Settings. Meanwhile the game stops uploading his save.
- Where: native/App/Ledger/Core/Online/OnlineSession.swift:462, 469, 477-480; native/App/Ledger/Features/Account/AccountSettingsGroup.swift:35-36 (the only place DeviceLeaseSheet is opened)
- Cause: leaseIssue is set anywhere in the game, but the sheet that shows it is attached only to AccountSettingsGroup, which lives in Settings and on the signed-out Friends page.
- Fix: Attach the sheet at the root of the app and remove it from the settings group. Test: set leaseIssue on Home and expect the sheet.
- Test: 

