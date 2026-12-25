# Pay and contract talks, chat faces and unsent messages, manager figures and words, loan application talk, friends list

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Staff/ManagerPage.swift, native/Engine/Sources/Businesses/ManagerDesk.swift, native/Engine/Sources/Simulation/ManagerActions.swift, native/Engine/Sources/Businesses/ManagerVoice.swift, native/Engine/Sources/Businesses/ManagerPeople.swift, native/App/Ledger/Features/Contracts/ContractDiscussionView.swift, native/App/Ledger/Design/Components/MBPayTalk.swift, native/App/Ledger/Design/Talk/TalkScreen.swift, native/App/Ledger/Design/Talk/TalkTray.swift, native/App/Ledger/Design/Talk/TalkHeader.swift, native/App/Ledger/Design/Talk/TalkModel.swift, native/App/Ledger/Design/Talk/TalkReply.swift, native/App/Ledger/Design/Chat/MBChatBubble.swift, native/App/Ledger/Design/Chat/MBChatThread.swift, native/App/Ledger/Core/Online/FriendPlayModel.swift, native/App/Ledger/Features/Friends/FriendPlayViews.swift, native/App/Ledger/Features/Rankings/FriendRaceBoard.swift, native/App/Ledger/Features/Friends/FriendsScreen.swift, native/App/Ledger/Features/Marketplace/DealChatHost.swift, native/App/Ledger/Features/Marketplace/MarketplacePlayers.swift, native/App/Ledger/Features/Online/OnlineScreenState.swift, native/App/Ledger/Features/Bank/BankLoanApply.swift, native/Engine/Sources/Simulation/LoanApplication.swift

## 67. C43-managed-manager.jpg (numbers, serious)
Manager page says '−£20 profit a week', but C41 shows 'Last 30 days −£4,887' (about −£1,100 a week) for the same café.
- Where: native/Engine/Sources/Businesses/ManagerDesk.swift:54-57; native/App/Ledger/Features/Staff/ManagerPage.swift:194
- Cause: weeklyProfit is the last finished calendar month with revenue divided by 4.33 (-£20 a week is about -£87 for that month), while the company page shows the last 30 days (-£4,887). Different periods, and neither is named on the manager page.
- Fix: Give the desk the company's own last seven days from lastSevenDays(co).estimatedProfit (Simulation/BusinessResultsReads.swift) in GameEngine.managerDesk (ManagerActions.swift:100) and use it for 'profit a week', the target row and the help text.
- Test: Engine test: after a costly week the profit target's now value equals lastSevenDays(co).estimatedProfit.

## 94. found in the code (more, clear)
The manager's results are headed 'Last 7 days vs your targets', but the profit under it is not the last 7 days.
- Where: native/App/Ledger/Features/Staff/ManagerPage.swift:330; native/Engine/Sources/Businesses/ManagerDesk.swift:54-57
- Cause: weeklyProfit is the last finished calendar month divided by 4.33.
- Fix: Solved by the fix of fault 22: use the company's real last seven days.
- Test: 

## 68. C45-managed-manager-did.jpg (numbers, serious)
'Profit −£20 target £65', but C46 shows the profit target as 880 a week.
- Where: native/App/Ledger/Features/Staff/ManagerPage.swift:453-454
- Cause: The stepper is bound to t.target in the engine's base money and prints it unconverted. 880 / 13.54 = £65, the figure on the other page. Serious: the player sets a target 13.5 times smaller than the number shown.
- Fix: Bind the stepper to t.target / cur.rate, multiply by cur.rate on set, divide range and step by cur.rate, and use the engine's profitStep instead of budgetStep.
- Test: App test with a UK company: the number shown by the profit stepper equals the number in cur.amount(t.target).

## 69. C46-managed-manager-free.jpg (numbers, serious)
Weekly budget is set to '30,881', yet the line under it says 'Used £0 this week · £2,280 left', and C45 says '£0 of £2,280'.
- Where: native/App/Ledger/Features/Staff/ManagerPage.swift:422-435
- Cause: Same fault: the stepper shows desk.weeklyBudget in base money under the words 'per week, in £'. 30,881 / 13.54 = £2,280, which is what the line below says. Serious.
- Fix: Convert the value, range and step by cur.rate on read and back on write.
- Test: App test with a UK company: stepper number equals cur.amount(desk.weeklyBudget); setting 100 stores 100 * cur.rate.

## 184. INSTEAD-C44-managed-manager-talk (words, small)
'Covers is below where it should be. I need support or time.' 'Covers' is trade jargon a child will not know, and the grammar reads wrong. 'Skill good' and 'Behind target. Nothing to ask you.' are also odd.
- Where: native/Engine/Sources/Businesses/ManagerVoice.swift:51-61, 279-285; native/App/Ledger/Features/Staff/ManagerPage.swift (about line 365, 'Skill good')
- Cause: The sentence puts one trade word per manager type into one fixed pattern: 'covers', 'throughput', 'footfall', 'pipeline', 'cash conversion', 'programme'. The result is jargon and wrong grammar ('Covers is'). 'Behind target. Nothing to ask you.' has already changed in the newest code (ManagerPage.swift:206-211). KNOWN.md line 167 is about the line being untrue, not about these words.
- Fix: Use plain words with their own verb: 'We serve too few guests', 'Too few people come in', 'We work too slowly'. Write 'Good at the job' instead of 'Skill good'.
- Test: For every manager family and result level the verdict contains none of covers, throughput, footfall, pipeline, cash conversion, programme, utilisation.

## 253. INSTEAD-C44-managed-manager-talk (words, clear)
'Covers is below where it should be. I need support or time.' is wrong grammar, and 'Covers' is jargon a child will not know. A café's manager is also titled 'Restaurant and kitchen manager'.
- Where: native/Engine/Sources/Businesses/ManagerVoice.swift:51-61 and 280-285, native/Engine/Sources/Businesses/ManagerPeople.swift:13
- Cause: One word per manager type is put into '{kpi} is below where it should be', so plural 'Covers' gets 'is'. The words are trade jargon (covers, throughput, footfall, vehicle utilisation, cash conversion). The 'host' manager type is titled 'Restaurant and kitchen manager' for cafes, hotels, pubs, fun parks and ski resorts alike.
- Fix: Store plain words with their own verb, for example 'We serve fewer guests than we should', and title the host type 'Guest manager' or use the trade's name, such as 'Cafe manager'.
- Test: For every manager family the scorecard line contains none of the jargon words and never 'Covers is'; ManagerModel.title for a cafe does not contain 'Restaurant'.

## 71. C47-managed-manager-pay.jpg (numbers, serious)
'Pay now £43,342' with no 'a year', beside 'Now £3,200' (a month, C43 '£3.2k a month'). £3,200 x 12 is £38,400, not £43,342.
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:293
- Cause: MBChatFigure gets value: s.pay without dividing by the currency rate, so it prints base money with a £ sign: £3,200 x 13.54 = 43,342. It is not a yearly figure. Every other use of MBChatFigure for pay divides by the rate. Serious.
- Fix: value: s.pay / (s.rate > 0 ? s.rate : 1), label 'Pay now, a month'.
- Test: App test with a UK company: the 'Pay now' figure equals the 'Now' mark on the pay track and s.payNow.

## 180. INSTEAD-C48-managed-worker (numbers, serious)
Manager pay says 'Pay now £43,342' with no period, beside 'Now £3,200'. £3,200 a month is £38,400 a year, not £43,342, and £43,342 a year would be £3,612 a month.
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:293
- Cause: The chat figure gets s.pay in the engine's base money without dividing by the exchange rate and puts a pound sign on it: 3,200 x 13.54 = 43,342. The same file divides correctly in contractFigure (line 316), and the label has no period.
- Fix: Use s.pay / rate (rate guarded as in contractFigure) and the label 'Pay now, a month'.
- Test: Build the opening chat for a British company: the 'Pay now' figure equals the 'Now' figure on the slider (3,200), not 43,342.

## 255. INSTEAD-C48-managed-worker (to C60) (numbers, clear)
'Pay now £43,342' (a year, unlabelled) sits above 'Now £3,200' (a month, unlabelled). The manager page says '£3.2k a month'.
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:293
- Cause: SERIOUS MONEY FAULT. 43,342 is not a year's pay. It is the monthly pay in the engine's base money shown with a pound sign without dividing by the rate: 43,342 / 3,200 = 13.54, the exchange rate. Line 403 divides correctly, line 293 does not.
- Fix: Use value: s.pay / (s.rate > 0 ? s.rate : 1) and label it 'Pay a month now'.
- Test: For a company in a country whose rate is not 1, the 'Pay now' figure of contractOpening equals s.pay / s.rate, the same amount as the 'Your contract' card.

## 72. C47-managed-manager-pay.jpg (numbers, clear)
'Their ask £3,200' is the same as current pay, and 'Your offer £3,392' is higher than what they ask. The '£192' between them has no label.
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:272-284 and 337-341; native/App/Ledger/Design/Components/MBPayTalk.swift:29-37
- Cause: When nobody has asked for anything, contractTrack uses the present pay as 'Their ask' and the default 6% rise as 'Your offer', and contractTalk shows both before a topic is chosen. The gap between them has only an accessibility label.
- Fix: Add contractOffer only when input.chosen is true or there is a request; with no request label the left figure 'Pay now'; label the middle figure 'Difference'.
- Test: App test: a fresh talk with no request has no payTrack message, and after choosing Pay rise the left label is not 'Their ask'.

## 181. INSTEAD-C48-managed-worker (words, clear)
Slider shows 'Their ask £3,200', the same as 'Now £3,200', while 'Your offer £3,392' is above what he asks, under 'Pay rise'. A bare '£192' floats between them with no label.
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:335-340; native/App/Ledger/Design/Components/MBPayTalk.swift:29-37
- Cause: When the person has asked for nothing, the ask falls back to the current pay, but the slider still labels it 'Their ask'. The gap between the two marks is printed as a bare amount.
- Fix: Without a request show one mark called 'Pay now' and no 'Their ask'. Label the gap in words: '£192 more a month'.
- Test: Pay talk without a request: the slider model has no 'Their ask' label, and the gap text contains 'more' or 'less'.

## 256. INSTEAD-C48-managed-worker (to C60) (numbers, clear)
The pay-rise slider shows 'Their ask £3,200', equal to 'Now £3,200', with 'Your offer £3,392' and a bare '£192' in the middle. He asks for no rise, the default offer is higher than he asks, and £192 has no label.
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:338-346 and about 365-370, native/App/Ledger/Design/Components/MBPayTalk.swift:36-46
- Cause: With no request, the ask falls back to the present pay, but the panel always shows 'Their ask'. The gap between the two figures (192) is drawn with only an accessibility label.
- Fix: Show 'Their ask' only when there is a real request; otherwise show 'Pay now' and 'Your offer'. Label the gap '192 more a month'.
- Test: With no request the pay track has no ask text; with one it has. The gap figure has a visible label.

## 75. C47-managed-manager-pay.jpg (words, small)
Chip says 'Needs decision', but C42 and C43 say 'Behind target. Nothing to ask you.'
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:279-280; native/App/Ledger/Design/Talk/TalkHeader.swift:9-16
- Cause: contractTalk sets .needsAnswer for everyone still employed, so the header says 'Needs decision' even when the player opened the talk and nobody asked anything. Small.
- Fix: Show 'Needs decision' only when s.request?.isRequest is true; otherwise show 'Your move'.
- Test: App test: a talk with no request does not show 'Needs decision'.

## 258. INSTEAD-C48-managed-worker (to C60) (words, small)
The page shows 'Needs decision' although the manager page just said 'Nothing to ask you.'
- Where: native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:280, native/App/Ledger/Design/Talk/TalkHeader.swift:11
- Cause: The talk's status is .needsAnswer for every employee, whether or not the person asked for anything, so the header always says 'Needs decision'.
- Fix: status: s.isEmployee ? (s.request?.isRequest == true ? .needsAnswer : .waiting) : .closed, with the header text for .waiting reading 'Nothing to answer' in a pay talk.
- Test: A pay talk with no request does not have status .needsAnswer; with a request it does.

## 73. C47-managed-manager-pay.jpg (layout, clear)
The bottom panel covers the 'Your proposal: Pay rise' card mid-card, 'Pay basis' text is clipped at the panel's end, and 'Pay rise' has a chevron on both sides.
- Where: native/App/Ledger/Design/Talk/TalkScreen.swift:28-31 and 43-62; native/App/Ledger/Design/Talk/TalkTray.swift:7
- Cause: Partly fixed: the second chevron is gone and talks without a track now scroll as one page. A talk with a pay track still uses the split layout with the options capped at a third of the height, so the proposal card and the last option are still cut.
- Fix: Let a talk with a track scroll as one page too (drop hasTrack from scrollsAsOnePage); the slider already uses mbHorizontalDrag. Fix 30 removes it from the first view as well.
- Test: App test in PageChromeTests: TalkTray.scrollsAsOnePage(hasTerms: false, hasComposer: false, hasTrack: true) is true.

## 179. INSTEAD-C48 to C60 (and C50, C51, C54, C57) (layout, serious)
Pay and contract: the lower sheet with the pay slider lies over the page. 'Your proposal: Pay rise' is half covered above it and the 'Benefits' row is sliced in half below it.
- Where: native/App/Ledger/Design/Talk/TalkTray.swift:5-7; native/App/Ledger/Design/Talk/TalkScreen.swift:28-62
- Cause: scrollsAsOnePage returns false as soon as the talk has a pay slider, so the slider tray is pinned at the bottom and capped at about a third of the height. The proposal card above and the topic rows below are cut.
- Fix: Let a talk whose tray holds only the pay slider and rows scroll as one page, with only the send button pinned.
- Test: native/App/LedgerTests/MBTalkTests.swift: TalkTray.scrollsAsOnePage(hasTerms: false, hasComposer: false, hasTrack: true) is true. It is false today.

## 254. INSTEAD-C48 to C60 (layout, serious)
On the Pay and contract page the slider panel lies on top of the content. It cuts through 'Your proposal: Pay rise' above and slices the 'Benefits' row title in half below.
- Where: native/App/Ledger/Design/Talk/TalkTray.swift:5-7, native/App/Ledger/Design/Talk/TalkScreen.swift:29-60
- Cause: The newest code lets a talk scroll as one page only when it has no pay slider (scrollsAsOnePage requires !hasTrack). The pay talk therefore still has two scroll areas with the slider panel capped at a third of the screen, which cuts the proposal card above and the 'Benefits' row below.
- Fix: Drop hasTrack from the condition, so a talk with a pay slider is also one scrolling page.
- Test: XCTAssertTrue(TalkTray.scrollsAsOnePage(hasTerms: false, hasComposer: false, hasTrack: true)).

## 74. C47-managed-manager-pay.jpg (art, small)
George's chat avatar is the initial 'G' although his photo is on the same page.
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift:66-78
- Cause: The badge beside a message always draws the sender's first letter, although message.sender.face is filled in and TalkHeader uses it.
- Fix: Draw MBPortrait with sender.face when it is there; keep the letter only for a sender with no face.
- Test: App test: the badge for a party with a face resolves to a portrait, not to its initial.

## 182. INSTEAD-C48-managed-worker (art, clear)
The chat bubble from George Campbell has a letter 'G' as his face, although his photo is shown just above.
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift:65-79 (initialBadge)
- Cause: The bubble always draws the first letter of the sender's name, although the message's sender already carries his face or company picture.
- Fix: Draw the sender's portrait (or crest) in the badge and keep the letter only when there really is no picture.
- Test: A chat bubble whose sender has a face key reports a portrait badge, not an initial.

## 257. INSTEAD-C48-managed-worker (to C60) (art, clear)
The chat avatar is the initial 'G' in a circle, although George Campbell's photo is shown just above.
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift:66-80 (initialBadge)
- Cause: The bubble draws sender.initial in a circle even when sender.face holds the person's face.
- Fix: When sender.face is set, draw MBPortrait(face: sender.face, size: .s); keep the initial only for senders without a face.
- Test: A bubble for a party with a face chooses the portrait, not the initial.

## 116. M07-loan-apply / M08-loan-choose (art, clear)
The bank's chat picture is the letter 'T' (from 'The bank') in a circle, an initial standing in for a real picture.
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift:66 and 72-79; native/App/Ledger/Features/Bank/BankLoanApply.swift:15
- Cause: The bubble's badge always draws the first letter of the sender's name and ignores the sender's face, crest and icon, which the header of the same page does use (TalkHeader.swift:49-60). 'The bank' therefore becomes 'T'.
- Fix: Make the badge draw the party's face, then its crest, then its icon, with the same view as TalkHeader. Give lenderParty a real picture, such as a bank adviser's face or the bank's logo.
- Test: App test: for a sender with a face, crest or icon the bubble's badge is not a letter. Today it is a letter for every sender.

## 123. found in the code (more, clear)
Chat bubbles show a letter instead of the face for every person, not only the bank: workers in hiring and contract talks, the fund manager.
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift:72-79; senders with a face at native/App/Ledger/Features/Staff/HireTalkView.swift:245 and 510, native/App/Ledger/Features/Contracts/ContractDiscussionView.swift:272, 284 and 591, native/App/Ledger/Features/AirStay/MoneyPeopleActions.swift:263
- Cause: initialBadge reads only sender.initial, although the party carries a face.
- Fix: The same fix as fault 24: draw the face, then the crest, then the icon.
- Test: 

## 143. S02-S11-chat-pending (art, clear)
Nora Lind's chat bubble has a letter 'N' in a circle instead of her face, although the friends list (S01) shows a face.
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift:72-78 (initialBadge); used by MBChatThread.swift:96; sender missing at native/App/Ledger/Core/Online/FriendPlayModel.swift:210
- Cause: The bubble always draws the first letter and never looks at sender.face, although MBTalkParty has a face (Design/Chat/MBTalk.swift:39-47). The picture is a sample page, but the same component is used in real talks. In friend chats the incoming line has no sender at all, so the circle is empty.
- Fix: Draw MBPortrait when the sender has a face, the friend's own look for friends, and no circle when neither is known. Give incoming friend lines the friend as sender in FriendPlayModel.
- Test: MBChatBubble mark test: a sender with a face gives a portrait, no sender gives no circle. FriendPlayModel test: a fetched incoming message has a sender.

## 169. S02-S11-chat-pending.jpg (art, clear)
Nora Lind is shown as the initial "N" in a circle, although she has a face in the friends list (S01-S11).
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift:66 and 72-78; friend talks without a face at FriendsScreen.swift:9 and 265, DealChatHost.swift:5, MarketplacePlayers.swift:478
- Cause: The picture is a Gallery sample, but the part is wrong in the game too. The badge always draws the initial, even when MBTalkParty.face is set (HireTalkView.swift:245, ContractDiscussionView.swift:272), and friend chats never pass the friend's face.
- Fix: Draw the sender's face in the badge when there is one, and PlayerFace for players. Keep the initial only when no face exists.
- Test: Unit test: a sender with a face gives a picture badge, and the party built for a friend's chat carries that friend's look.

## 144. S02-S11-chat-pending (words, small)
Unsent messages are unclear: 'Going higher now.' is only greyed with no label, and 'Waiting for the network.' looks like an ordinary sent message. Only the last one says 'Not sent. Tap to retry'.
- Where: native/App/Ledger/Design/Chat/MBChatBubble.swift, yours (.opacity for .sending; text only for .failed)
- Cause: Only .failed has words. .sending is just paler and .local looks exactly like a sent message. Today .local is used only by the sample page (GalleryCatalog.swift:795), while .sending is used by real friend chats.
- Fix: Add a small line under the bubble: 'Sending' for .sending and 'Waiting for a connection' for .local, in the same place as 'Not sent. Tap to retry'. Read it out in the accessibility label too.
- Test: A delivery-words test: sending, local and failed each give their own text, and sent gives none.

## 146. found in the code (more, clear)
A friend or deal chat message that did not go through looks sent.
- Where: native/App/Ledger/Design/Talk/TalkModel.swift:128-130 (say) and 184-200 (absorb); native/App/Ledger/Core/Online/FriendPlayModel.swift, deliver (sets .failed)
- Cause: say() adds the player's line as .sent at once. absorb() only takes new lines with a server id ('s' + number), and for known lines it copies only pay and offer. The .failed state set in ServerChatThread never reaches the screen.
- Fix: Add the line as .sending with the same id as the thread's own line, and let absorb copy delivery for known ids.
- Test: 

## 147. found in the code (more, clear)
'Not sent. Tap to retry' does nothing when tapped.
- Where: native/App/Ledger/Design/Chat/MBChatThread.swift:96; native/App/Ledger/Core/Online/FriendPlayModel.swift, retry(_:)
- Cause: MBChatBubble is made without onRetry, so the button calls nil. A search found no caller of ServerChatThread.retry.
- Fix: Pass a retry closure from the chat page through MBChatThread to the bubble and call ServerChatThread.retry(id).
- Test: 

## 117. M07-loan-apply (words, clear)
'Monthly at the maximum £19,491' beside 'Repayment period 12 to 120 months' does not say it is for 12 months only, so it looks like the normal monthly cost of the £220,240 loan.
- Where: native/App/Ledger/Features/Bank/BankLoanApply.swift:36 and 41
- Cause: examplesAtMaximum.first is the shortest term, 12 months. £220,240 at 11.25% over 12 months is £19,491 a month; over the 36 months the page then offers it is £7,236. The row does not say it is for 12 months.
- Fix: Use the example for a.defaultTermMonths and say so in the label: 'Each month, over 36 months'.
- Test: App test in LoanApplyCardsTests: the monthly row's value equals the example for defaultTermMonths, and its label contains that number of months. Both fail today.

## 118. M08-loan-choose (layout, small)
The chip row reads '25%, 50%, 75%, Maximum, £132,144', repeating the amount already in the box above as an unexplained fifth choice.
- Where: native/App/Ledger/Features/Bank/BankLoanApply.swift:112-118 and 155
- Cause: The suggested amount is 60% of the maximum, which matches none of the steps 25, 50, 75 and 100%. A fifth 'custom' chip is therefore always added, showing the bare amount again. Small.
- Fix: Suggest the 50% step, so that one of the four chips is chosen. Keep the custom chip only when the page was opened with a wanted amount, and label it 'What you need'.
- Test: App test: after 'Choose an amount' with no prefill, the amount term has four choices and one of them is selected. Today it has five.

## 119. M09-loan-continue (words, serious)
The button that moves the loan on says 'Use Alex'. It does not say that pressing it chooses Alex as borrower or agrees to borrow £132,144.
- Where: native/App/Ledger/Features/Bank/BankLoanApply.swift:256 and 277; native/App/Ledger/Design/Talk/TalkModel.swift:84-89; native/App/Ledger/Design/Talk/TalkReply.swift:9-13
- Cause: The button answers the question 'What name should the loan carry?'. TalkModel joins all the bank's messages into one long bubble and TalkReply opens at its top, so the question is below the fold and only 'Use Alex' is seen. Pressing it does not sign anything: proof of income and a held 'Sign the loan' follow. The bank accepts no other name (native/Engine/Sources/Simulation/LoanApplication.swift:164).
- Fix: Title the button 'Put the loan in my name, Alex' with the consequence line 'You sign at the end.' Let the reply open at its newest message, or send the question as its own bubble next to the button.
- Test: App test: the option with id 'name' has a title containing 'loan' and a non-empty consequence. UI check: the text 'What name should the loan carry?' is on screen when that button is. Both fail today.

## 120. M09-loan-continue (words, clear)
The offer is a long wall of legal text ('Fee and disbursal', 'the central bank rate plus the bank's margin', 'the bank sells assets') that a ten-year-old cannot follow, and it calls the person 'A player who cannot pay'.
- Where: native/Engine/Sources/Simulation/LoanApplication.swift:149-155; native/App/Ledger/Features/Bank/BankLoanApply.swift:255
- Cause: The five clauses are written in contract language and all pushed into the chat at once. Clause 5 speaks of 'A player who cannot pay' while clause 3 says 'your credit'. The agreement card with the main numbers ends up hidden from view.
- Fix: Rewrite each clause in one or two plain sentences spoken to 'you', for example 'You get £130,657 now. The bank keeps £1,487 as its fee.' and 'If you cannot pay, you get four more weeks. After that the bank sells things you own.' Keep every rule and number, show the card with the main numbers first, and put the full terms behind 'Read the full agreement'.
- Test: Engine words test: no loan clause contains 'A player', 'disbursal' or 'central bank rate plus', and clause 5 speaks to 'you'. It fails today.

## 121. M09-loan-continue vs M07-loan-apply (numbers, small)
The fee is shown as '1.12%' but charged as £1,487 on £132,144; 1.12% would be £1,480 (the sum uses 1.125%).
- Where: native/Engine/Sources/Countries/Figures.swift:32 through LoanApplication.swift:146 and 151 and BankLoanApply.swift:42; rate at LoanApplication.swift:90
- Cause: The rate is a quarter of the credit margin, 4.5% x 0.25 = 1.125%, and the fee is right: £132,144 x 1.125% = £1,487. The text prints two decimals, and the format rounds the exact half down to 1.12%, which would give £1,480. Small.
- Fix: Show the fee rate with three decimals; trailing zeros are already removed, so other rates stay short. Changing the rate itself would change the money and is not needed.
- Test: App test in LoanApplyCardsTests: the percentage printed in the 'Arrangement fee' row times the amount equals the fee charged, to the nearest pound. It fails today for a 'fair' credit score.

## 124. found in the code (more, clear)
The loan's own sums are one pound off: borrowed £132,144, fee £1,487, paid out £130,658 (1,487 + 130,658 = 132,145).
- Where: native/App/Ledger/Features/Bank/BankLoanApply.swift:112-115 and 139-142; native/Engine/Sources/Simulation/LoanApplication.swift:113 and 137
- Cause: The amount and the fee are rounded in raw game money, not in whole pounds, so each of the three figures is rounded separately when shown.
- Fix: Round the suggested amount and the fee to whole units of the player's currency before working out what is paid out. Test: the shown fee plus the shown pay-out equals the shown loan.
- Test: 

## 145. S01-S11-friends-stale (words, small)
The page shows the friends list and also says 'Could not load this. Check your connection and try again.' under 'Could not refresh'. The message contradicts the loaded list and offers no Try again button.
- Where: native/App/Ledger/Features/Online/OnlineScreenState.swift:40-51 (failed with a stale value); native/App/Ledger/Features/Friends/FriendsScreen.swift:63 and 339-348
- Cause: With an old list in hand, the page still prints the full failure text above that list and never offers the retry it was given; only the empty case gets the button. The real Friends page does this too: 'Could not load friends. Check your connection and try again.' above the friends.
- Fix: In the stale branch replace the failure text with 'This is the last list we got.' and add a 'Try again' button that calls retry. Leave the branch without a list as it is.
- Test: Online state test: failed with a stale value gives words that do not contain 'Could not load', plus a retry; failed without a value keeps the error text.

## 173. found in the code (more, clear)
When the friends list cannot be refreshed, the real page says 'Could not load friends. Check your connection and try again.' right above the friends it shows, and offers no button to try again.
- Where: native/App/Ledger/Features/Friends/FriendsScreen.swift:346; Features/Online/OnlineScreenState.swift:43-50
- Cause: The same failure text is used with and without an older list, and the branch with an older list ignores 'retry'.
- Fix: With an older list, write 'This list may be old. Check your connection.' and add the retry button. Test: the failure text with a stale list must not say 'Could not load'.
- Test: 

## 194. I08-profile-friends (words, small)
The shared goal's reward 'Pewter trade plate' is only words on a button, with no picture. The text 'Friends race on net worth growth per game week played this week' is very hard for a child.
- Where: native/App/Ledger/Features/Friends/FriendPlayViews.swift:66 and 152-180; same sentence in native/App/Ledger/Features/Rankings/FriendRaceBoard.swift:99
- Cause: Small. The race is described with its internal formula ('net worth growth per game week played this week'), and the shared goal's reward is only a name, though it is a cosmetic item with a picture.
- Fix: Write 'Whose money grows the most this week? The top three win gold.' and show the reward's picture beside the ring.
- Test: The race footer does not contain 'per game week'; the shared goal card has a picture for its reward.

