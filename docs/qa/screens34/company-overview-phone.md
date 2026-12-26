# Company Today page, health word, the customers and members gauge in plain words, company card and name plate, costs card, and the Phone's top card

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Company/CompanyDashboard.swift, native/App/Ledger/Design/Components/CompanyChrome.swift, native/App/Ledger/Design/Components/CompanyCardFace.swift, native/App/Ledger/Features/Company/CompanyCostsCard.swift, native/App/Ledger/Features/Company/CompanyComplaints.swift, native/App/Ledger/Design/Motion/MBAnimations.swift, native/Engine/Sources/Simulation/TradeGauge.swift, native/Engine/Sources/GameCore/BusinessHealth.swift, native/Engine/Sources/Businesses/CashWatch.swift, native/Engine/Sources/Events/StrategicDecisions.swift, native/App/Ledger/Features/Phone/PhoneHome.swift, native/App/Ledger/Features/Phone/PhoneHomeSummary.swift

## 31. C02-company-overview-lower.jpg, C18-company-partners.jpg (words, small)
Under 'ALSO NEEDS YOU', 'Steady day ahead at Albionstone Partners', sent 'From Albionstone Partners', asks the player to 'Decide'. A forecast is not a decision.
- Where: native/App/Ledger/Features/Company/CompanyDashboard.swift:259
- Cause: There is a real choice: the message is an 'ask' with two moves for the day (DayMoves.swift). The row shows only the forecast title and 'From ' plus the company's own name, so the player cannot see what there is to decide.
- Fix: For day-move messages (kind 'dmove') put the two choices in the second line, for example '<first move> or <second move>?', instead of 'From <own company>'.
- Test: CompanyScreensTests: the issue row of a day-move message contains both option titles and not the company's own name as sender.

## 57. C24-second-company-overview.jpg (words, clear)
Chip says 'Healthy' beside 'Last 30 days −£503'. C41 does the same with '−£4,887' and 'Today, estimated −£27'.
- Where: native/Engine/Sources/GameCore/BusinessHealth.swift:50-80; native/Engine/Sources/Businesses/CashWatch.swift:75-103; native/Engine/Sources/Simulation/BusinessResultsReads.swift
- Cause: The chip reads the stored weekly results, with one-off costs capped (CashWatch.weeklyResults), while the figure beside it is the last 30 days with every cost included. The two can disagree in sign. I read this from the code; I did not rebuild this save's weekly rows.
- Fix: In companyHealth, never give a better word than Tight while the last 30 days, as shown on the page, are a loss.
- Test: Engine test: a company at least 3 months old with good weekly rows and one large one-off cost has lastThirtyDays below 0 and must not read healthy or thriving.

## 58. C24-second-company-overview.jpg (words, small)
The rent card is titled 'The landlord of Highfield Partners wants 20% more rent' and signed 'From Highfield Partners', so the company appears to send it to itself. C71 'From Oakley Trading' is the same.
- Where: native/App/Ledger/Features/Company/CompanyDashboard.swift:259; native/Engine/Sources/Events/StrategicDecisions.swift:696
- Cause: A decision with no sender of its own gets from = co.name (also DayMoves.openCard), and the company page prints 'From <company>' on that company's own page. Small.
- Fix: At line 259 show 'Waiting for your answer' when m.from is empty or equals co.name; give UK_rent from: "Your landlord".
- Test: App test: with an open UK_rent decision, no issue on the company page has the subtitle 'From ' + company name.

## 59. C24-second-company-overview.jpg (numbers, small)
'Profit each day' bars are numbered 1 to 7 with no days and no values, and the total +£923 sits beside a 30-day figure of −£503 with no word that it covers 7 days.
- Where: native/App/Ledger/Features/Company/CompanyDashboard.swift:209-211 and 388-390
- Cause: The profit chart labels its bars '\(i + 1)' while the units chart uses weekday names, and its total is only the sum, while the units total says 'in 7 days'. Small.
- Fix: Label the profit bars with the weekday of each day and add ' in 7 days' (Figures.counted) to the total.
- Test: App test: a .profit chart has weekday labels and its total text contains the number of days.

## 264. INSTEAD-J02-franchise (words, small)
The 'Profit each day' bars are labelled only 1 to 7, which names no day. The '+£2,170' total is not explained against 'Today, estimated +£232'.
- Where: native/App/Ledger/Features/Company/CompanyDashboard.swift:209-212 and about 378-396
- Cause: The profit chart labels its bars with 1 to 7 although the weekdays list stands at line 186 and the units chart uses it. The total under it is the sum of these days but, unlike the units chart, does not say 'in 7 days'. The last bar is today (DayAccrual.profitToday = days.last).
- Fix: Label bar i with weekdays[(now - (count - 1 - i)) % 7] and write 'in N days' beside the total.
- Test: For a company with 7 day profits the labels are weekday names, the last one is today's, and the total's text ends 'in 7 days'.

## 61. C27-second-company-manage.jpg (numbers, clear)
Team tile says '1 person needs attention', but C25 flags all three: Fiona 'On notice', Ava and Jack 'Paid less than the job usually pays'.
- Where: native/App/Ledger/Features/Company/CompanyDashboard.swift:250 and 268; native/App/Ledger/Features/Staff/CompanyStaffRoster.swift:92-107
- Cause: Two rules for the same thing. The tile counts only a flag, notice or sickness; the team page also marks people whose mood is Unhappy or Leaving as worried, so it colours all three.
- Fix: Count with one shared rule: flag, notice, sickness, or mood Unhappy or Leaving.
- Test: App test: with one worker on notice and two unhappy, the people issue says '3 people need attention', equal to the number of worried faces in TeamWallSummary.

## 76. C71-new-overview.jpg (words, clear)
A café with no trading day yet shows 'Last 30 days −£520' and directly under it 'Shows after the first trading week', which reads as if the −£520 is not shown yet.
- Where: native/Engine/Sources/Simulation/Insights.swift:101; native/App/Ledger/Features/Company/CompanyDashboard.swift:188-193
- Cause: The placeholder for the sales limit ('Shows after the first trading week') is printed as the reason directly under the 30-day figure, so it seems to speak about that figure.
- Fix: In reason(), when ops.limit.kind is .unknown on an open company, return 'Just opened. Costs come before the first sales.'
- Test: App test: a company open with no last week never has the reason 'Shows after the first trading week'.

## 77. C71-new-overview.jpg (art, clear)
Top seller 'Oakley coffee' has a plain box with '1' instead of its picture, which exists on C74.
- Where: native/App/Ledger/Features/Company/CompanyDashboard.swift:587-591
- Cause: sellerRow draws the rank number in a box as the leading item; the product picture used on the Sales page is not used here. J03 is the same.
- Fix: Use ProductPicture(keys: ProductArt.keys(co, name: p.name), name: p.name) as the leading picture, as CompanyOfferedItems.swift does.
- Test: App test: for 'Oakley coffee' the seller row's picture keys equal those on the Sales page and are not empty.

## 243. Y03-company-ax5 (layout, small)
The main figure "−£27" under "Today, estimated" is printed smaller than its own label and smaller than the comparison "−£30 vs yesterday" below it.
- Where: native/App/Ledger/Features/Company/CompanyDashboard.swift:417-423; native/App/Ledger/Design/Type/MBTextRole.swift:112
- Cause: The figure uses cardFigure (15 pt, scaled like title2) and its labels use caption (11 pt, scaled like caption1). Title styles grow less, so at the largest size both come out at about 35 pt, and the thin figure looks smaller than its label.
- Fix: Use the dashFigure role for this headline at accessibility sizes, as the month figure on the same page does. Changing cardFigure for every page would be a wider change.
- Test: CompanyScreensTests: at accessibility5 the scaled size of the headline figure's role is at least 1.2 times that of caption. It fails today at about 1.0.

## 33. C16-company-results-lower.jpg (layout, small)
The button says 'All 6 costs' but five cost rows are shown (they add to £2,804, total £2,818). It sits alone after a large empty gap.
- Where: native/App/Ledger/Features/Company/CompanyCostsCard.swift:13 and :25-29, with native/App/Ledger/Design/Motion/MBAnimations.swift:263-280 (MBFold)
- Cause: MBFold lays the short and the full list on top of each other and only fades one out, so the hidden full list keeps its height. That is the empty gap, and it grows with every extra cost line. A button for one hidden row is also not worth it.
- Fix: Make MBFold keep only the shown side in the layout (if folded show incoming, else outgoing, with an opacity transition). In the costs card show all lines when there are at most collapsed + 1.
- Test: View test: the folded list with 5 of 12 lines is as tall as 5 rows, not 12. Summary test: 6 lines give no 'All 6 costs' button.

## 50. found in the code (more, clear)
An answered complaint keeps the full height of the open one, leaving an empty gap under its single line.
- Where: native/App/Ledger/Features/Company/CompanyComplaints.swift:56 with native/App/Ledger/Design/Motion/MBAnimations.swift:263-280
- Cause: Same as fault 16: MBFold keeps the hidden side in the layout. Seen in the code, not in a picture.
- Fix: The MBFold fix from fault 16 solves it. Test: a folded complaint is as tall as its one line.
- Test: 

## 43. C01-company-overview.jpg, B18-tab-phone.jpg (words, small)
Hard jargon for a ten-year-old: 'Covers served' for a café on C01, and '+0.2 pts' 'Market mover' on the Phone card.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:75 and :77 ('Covers served'); native/App/Ledger/Features/Phone/PhoneHome.swift moverRow ('Market mover') and PhoneHomeSummary.swift:69 (' pts')
- Cause: 'Covers' is restaurant trade jargon used for every venue. '+0.2 pts' is a change in market share, but the row does not say what moved.
- Fix: Say 'Customers served'. On the Phone say 'Your share of the market' as the second line with '+0.2%' or 'up a little'.
- Test: No trade's gauge label contains 'Covers'; the phone line for a market share contains the word 'share' and not 'pts'.

## 46. found in the code (more, clear)
'Covers served' is also shown for a bar, casino, cinema, theatre, ski resort, PC gaming cafe, nursery and care home.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:75 and :77
- Cause: Every venue except hotel and gym gets the restaurant word.
- Fix: 'Customers served' as the default, 'Tickets sold' for cinema and theatre, 'Children' for the nursery, 'Residents' for the care home. Test: a table of trade to label.
- Test: 

## 229. found in the code (more, clear)
The weekly gauge caption 'of 722 last week' has the same unclear meaning for restaurants and hotels: the second number is the room they had, not guests.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:77-78
- Cause: One shared caption prints the capacity without saying what it is.
- Fix: Use 'room for 722' for all of them, and 'Guests served' instead of 'Covers served'. Test: no gauge label or caption contains 'Covers', and every capacity number is preceded by 'room for'.
- Test: 

## 280. found in the code (more, clear)
Venues that serve no meals say 'Covers served': nightclub, casino, cinema, theatre, amusement park, ski resort, nursery, care home. Even for a cafe 'covers' is a word a ten-year-old does not know.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:75-78
- Cause: venueGauge knows only hotel and gym as exceptions and uses 'Covers served' for every other venue.
- Fix: 'Guests served' for the family, 'Visitors' for cinema, theatre, parks and ski, 'Children' for a nursery, 'Residents' for a care home. Test: no venue trade has a gauge label containing 'Covers'.
- Test: 

## 56. C24-second-company-overview.jpg (words, clear)
'Members 613 of 906 last week' makes no sense: nothing says what 906 is.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:77-78
- Cause: The caption is 'of \(count(lw.capacity)) last week'. 906 is the room the gym had, not a number of members, and no word says so.
- Fix: Caption 'last week, room for 906'.
- Test: Engine test in TradeGaugeTests: the gym caption contains 'room for'.

## 188. INSTEAD-J02-franchise (words, small)
'Members 611 of 722 last week' does not make sense. The profit chart's days are labelled only 1 to 7 in tiny type.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:77-78; native/App/Ledger/Design/Components/CompanyChrome.swift:203-207
- Cause: Small. 722 is the room the gym had last week, but the caption only says 'of 722 last week', so it reads as if there were 722 members. The day labels under the bars may shrink to half size (minimumScaleFactor 0.5).
- Fix: Say '611 members, room for 722'. Label the bars with short weekday names at full caption size.
- Test: The gym gauge caption contains 'room for'; the bar labels of a 7-day chart are weekday names.

## 263. INSTEAD-J02-franchise (words, clear)
'Members 611 / of 722 last week' reads as 611 out of 722 rather than a fall from 722. The header badge still says 'Thriving' after losing 111 members in a week.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:77-78
- Cause: The reader misread it, and so will a player: 722 is lw.capacity, the room the gym had, not last week's members. The gym did not lose 111 members, so 'Thriving' is not contradicted. The caption 'of 722 last week' is the fault.
- Fix: Caption 'room for 722' for a weekly gauge.
- Test: venueGauge for a gym has a caption starting 'room for' and containing no 'last week'.

## 63. C41-managed-overview.jpg (numbers, clear)
'4 customers were turned away', but 'Covers served 13 of 18 today' leaves 5.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:81-92
- Cause: 18 is the room for an average day (week capacity / trading days), not the customers who came. 13 served and 4 turned away means 17 came. The caption 'of 18 today' invites the wrong sum.
- Fix: Caption 'today, room for 18'.
- Test: Engine test in TradeGaugeTests: the daily caption contains 'room for'.

## 130. M17-abroad (numbers, clear)
'13 of 18 today' covers served leaves 5 unserved, but the chart card says '4 customers were turned away'.
- Where: native/Engine/Sources/Simulation/TradeGauge.swift:81-93 (caption on line 91)
- Cause: The 18 is the room for one day (weekly capacity divided by trading days), not the number of people who came. The caption 'of 18 today' reads as '13 of 18 people'. Recomputed: 13 served + 4 turned away = 17 came, with room for 18. Each number is right, but the words make them clash.
- Fix: Change the caption to say what the number is, for example 'room for 18 today'. The same reading is used in CompanyOperations.swift:40 and GroupEntityPage.swift:319.
- Test: Engine test: an open cafe with 13 sold and 4 left today and a day capacity of 18 gives a caption that contains 'room for 18' and is not 'of 18 today'.

## 13. M01-phone-home (words, small)
'Tue 2 Feb · Day 2 of 7' does not say seven of what, and 'Market mover +0.2 pts' is trader wording a child will not understand.
- Where: native/App/Ledger/Features/Phone/PhoneHomeSummary.swift:79-80 and native/App/Ledger/Features/Phone/PhoneHome.swift:332
- Cause: Small. 'Day 2 of 7' is the day of the game week but the word week is missing. 'Market mover' and '+0.2 pts' are the change in the player's share of the customers (percentage points, PhoneHomeSummary.swift:69) in trader words.
- Fix: 'Day 2 of this week'. For a share: 'More customers choose you' or 'Fewer customers choose you', then the trade and city, with '+0.2%' of the market. Keep the investment case as it is.
- Test: The day line contains 'week', and the share row contains neither 'mover' nor 'pts'. Fails today.

## 122. S07-S11-home-offline (words, clear)
The top card calls the player's own gym a 'Market mover' with a badge '+0.2 pts'. It does not say points of what, and it makes no sense for a private gym.
- Where: native/App/Ledger/Features/Phone/PhoneHome.swift:332; native/App/Ledger/Features/Phone/PhoneHomeSummary.swift:64-75; native/Engine/Sources/Simulation/MarketOverview.swift:115-122
- Cause: The line is the player's own company and the change in its share of the local customers, but it is titled 'Market mover' with 'pts' and no word for what is counted. This is about words, not the page's waiting design.
- Fix: For kind .marketShare say 'Share of customers in London' under the company name, and write the change as '+0.2 points' (or '+0.2% of customers'). For kind .investment say 'Your investment, this week'.
- Test: App test: PhoneHomeSummary.mover.detail for a market-share mover contains the word 'customers'. Today it is 'Gym · London'.

## 52. C20-company-customise-colour.jpg (words, small)
A bare '3.1' sits at the corner of the company banner with no star or label (also on C21 and C22).
- Where: native/App/Ledger/Design/Components/CompanyCardFace.swift:107-117
- Cause: The card draws Text(face.rating) alone, so the rating is a bare number with no star. Small.
- Fix: Put the star icon in front of the number at line 116 and add its width to ratingWidth at line 107; read it out as 'Rated 3.1 of 5' in the label at line 91.
- Test: App test: the accessibility label of a CompanyFace with rating 3.1 says 'Rated 3.1 of 5' (today it ends in ', 3.1').

## 171. found in the code (more, clear)
Trade-name plates can be put on but are never shown. The game says 'Under your company name' and 'styles your company names'.
- Where: native/App/Ledger/Design/Art/CosmeticArt.swift:78; Design/RewardThumb.swift:116 and 461; season_1.json tiers 9 and 28 (premium); two in season_2.json; three in gold_cosmetics.json:205-207; friend reward in FriendPlay.swift:255
- Cause: SeasonReward.Kind.tradePlate can be equipped (SeasonRewards.swift:13), but no view reads the equipped plate. Only namePlate, backdrop, bankCard, screenBackground and richListFlair are read. StoreRotation.swift:12 already keeps plates off the daily shelf.
- Fix: Draw the worn plate behind the company name on the company page and company card. Test: with trade.engraved equipped, the company name view must use that plate.
- Test: 

