# Group totals, tiles and company pages that agree with the company, locations with one period for profit and payback, partners

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Group/GroupHome.swift, native/App/Ledger/Features/Group/GroupTabs.swift, native/App/Ledger/Features/Group/GroupTreemap.swift, native/App/Ledger/Features/Group/GroupEntityPage.swift, native/App/Ledger/Features/Group/GroupAddMenu.swift, native/Engine/Sources/Simulation/StorePayback.swift, native/Engine/Sources/Businesses/PlaceFigures.swift, native/Engine/Sources/Businesses/PremisesLooks.swift, native/App/Ledger/Features/Company/BusinessLocationsSection.swift, native/App/Ledger/Features/Company/OpenStoreFlow.swift, native/Engine/Sources/Businesses/StorePlans.swift, native/App/Ledger/Features/JointVentures/PartnersPage.swift, native/App/Ledger/Features/JointVentures/JointVenturePartners.swift

## 21. B08-tab-group.jpg, B09-group-overview.jpg (numbers, serious)
Group total £177,733, but the two company tiles are £148.3k + £34.6k = £182.9k. The gap of £5.2k equals Highfield's 'Debts -£5.2k' on B15.
- Where: native/App/Ledger/Features/Group/GroupHome.swift:47 (companiesValue: e.netWorth.companies) against GroupTabs.swift:84 (Valuation.companyValue) and GroupHome.swift:156 (tile value)
- Cause: The total counts only the player's part, the tiles show the whole company. The test cafe is 85% owned: 148,281 + 34,649 x 0.85 = 177,733 exactly, so the match with Highfield's debts is a coincidence. The total is also taken before company loans and the tiles after them, so a loan would open a second gap.
- Fix: Use one read for both: tile value = companyValue x ownership / 100 (the same 'Your part' that GroupEntityPage already shows), and header = the sum of those tile values. Take the 'less than 30 days ago' change from the same base.
- Test: Engine or GroupPagesTests: two companies, one 85% owned and one with a loan; the header value equals the sum of the tile values within 1. Fails today.

## 231. X09-group-ax1 / Y09-group-ax5 (numbers, clear)
Group total is "£177,733", but the two company cards under it are "£148.3k" and "£34.6k", which make £182.9k. Nothing on the visible page explains the £5.2k difference.
- Where: native/App/Ledger/Features/Group/GroupHome.swift:47 and 87 (total) against GroupTabs.swift:84 and GroupHome.swift:156 (cards); engine rule native/Engine/Sources/Businesses/Valuation.swift:121-125
- Cause: The total counts only the player's part (value x ownership / 100), while each card shows the whole company. The café in this save is 85% owned (Demo.swift:82): 148.3k + 0.85 x 34.6k = 177.7k, which is the £177,733 shown. The card also subtracts company loans (Valuation.companyValue, line 16-17) while the total does not (valueBeforeLoans, line 122), so a loan opens a second gap.
- Fix: Keep both true figures and name them. On a card with ownership below 100 add a line 'Your part £29.4k', using the same words and rule as GroupEntityPage.swift:28 and 239-243, and put 'Your part of the companies' beside the total. Use one loan rule for both.
- Test: GroupPagesTests: with a company at 85% ownership and no loan, idle building or minority stake, the sum of the cards' 'your part' equals GroupHomeSummary.companiesValue within £1, and the card at 85% carries a 'Your part' line. A second case gives a company a loan.

## 247. found in the code (more, clear)
The Group total and the company cards also differ when a company has a loan, apart from the ownership share in fault 3.
- Where: native/App/Ledger/Features/Group/GroupTabs.swift:84 against native/Engine/Sources/Businesses/Valuation.swift:16-22 and 119-133
- Cause: The card uses companyValue, which subtracts loans on the company's assets. The total uses valueBeforeLoans, because net worth takes debt off separately. The total also holds idle buildings, plots, small stakes and work in progress that have no card. This follows from the code; the pictures show no such case.
- Fix: Use one loan rule for the total on the Group page and the cards, and add one row such as 'Land, buildings and other' for what has no card. Test: total equals the sum of the cards' 'your part' plus that row, with a company that has a loan and one empty plot.
- Test: 

## 23. B11-group-company.jpg, B12-group-company-overview.jpg (numbers, serious)
The location loses money ('-£538 a month') but also says 'Paid back 4%, about 149 months left.' A losing place cannot be paying itself back.
- Where: native/Engine/Sources/Simulation/StorePayback.swift:64-94 (pace over paceDays = 56) against native/Engine/Sources/Businesses/PlaceFigures.swift:48 (last closed month), shown together in BusinessLocationsSection.swift:46-71
- Cause: The two figures on one row use different periods: '-538 a month' is the last closed calendar month, '149 months left' is the average of the last 56 days, which was still slightly positive. The rule already has the words 'It is losing money right now', but only checks its own 56-day average.
- Fix: Give both the same period: use the last 30 stored days of the payback record for the pace and for the row's monthly figure. When that figure is below zero the text becomes 'Paid back 4%. It is losing money right now.'
- Test: DayPayoffTests: 26 good days followed by 30 losing days with a positive 56-day average gives monthsLeft == nil and the 'losing money right now' text; and a row with a negative monthly figure never contains 'months left'.

## 250. INSTEAD-B13-group-company-management (numbers, serious)
The location makes '-£538 a month' yet says 'Paid back 4%, about 149 months left.' A place that loses money cannot be paying itself back.
- Where: native/Engine/Sources/Businesses/PlaceFigures.swift:43-55, native/App/Ledger/Features/Company/BusinessLocationsSection.swift:46-52 and 69-71, native/Engine/Sources/Simulation/StorePayback.swift:16-90
- Cause: The '-538 a month' figure is the last closed calendar month (activityHistory.last). The '149 months left' line uses the average of up to the last 56 days. Two periods stand side by side as if they were one, so a losing place seems to pay itself back.
- Fix: Work out both from the same recent days (the payback's paceDays times 30), so a negative pace gives a negative figure and the payback line says it is not paying back now.
- Test: A place whose last closed month is a loss but whose last 56 days are a gain: the sign of the 'a month' figure must match whether the payback text gives months left.

## 186. INSTEAD-B13-group-company-management (words, clear)
The gym's location reads 'Rented, 375 m² · 125 seats · rent £5.5k', '-£538 a month' and 'Paid back 4%, about 149 months left'. A gym has no 'seats', and a rented place losing money cannot be a child's idea of 4% paid back with a known end.
- Where: native/Engine/Sources/Businesses/PremisesLooks.swift:117 (givesSeats); native/App/Ledger/Features/Company/BusinessLocationsSection.swift; native/App/Ledger/Features/Company/PlaceFigures.swift:48; native/Engine/Sources/Simulation/StorePayback.swift:55-92
- Cause: Every trade of the 'venue' family gets seats, a gym included. The -£538 is the last closed month, while 'Paid back 4%, about 149 months left' is worked out from the last 56 days, so a place that shows a loss also shows an end date.
- Fix: Give seats only to trades where people sit; for a gym say 'room for 125 people'. Use one period for the profit and the payback, and when that profit is negative say 'Not paying back yet'.
- Test: A gym's place line does not contain 'seats'; a place whose shown month is negative has no 'months left' text.

## 35. B11-group-company.jpg (words, clear)
A gym is described as '375 m² · 125 seats'. Seats make no sense for a gym.
- Where: native/Engine/Sources/Businesses/PremisesLooks.swift:117 (givesSeats = family 'venue'), shown by native/App/Ledger/Features/Company/BusinessLocationsSection.swift:46
- Cause: Every trade in the 'venue' family counts as a place with seats, so a gym, hotel, ski resort, nursery and care home all get 'seats' worked out from floor space.
- Fix: Only show seats for trades where guests sit down to eat, drink or watch: cafe, restaurant, pub, nightclub, ice cream parlour, cinema, theatre. Leave the space rule itself unchanged for the others.
- Test: PlaceFigures.seats is nil for gym, hotel, nursery, carehome, skires and indoorski, and a number for cafe, restaurant and cinema.

## 251. INSTEAD-B13-group-company-management (words, clear)
A gym's premises reads 'Rented, 375 m² · 125 seats'. A gym does not have seats.
- Where: native/Engine/Sources/Businesses/PremisesLooks.swift:117 (givesSeats), used by PlaceFigures.swift and BusinessLocationsSection.swift:46
- Cause: givesSeats is true for the whole 'venue' family, which includes gym, hotel, nursery, care home, food truck, ski resort and casino. Those places have no guest seats to count.
- Fix: Show the seats text only for trades that seat guests: cafe, restaurant, pub, icecream, nightclub, cinema, theatre, pcbang. Leave spaceFactor (line 119) as it is, so no money rule changes.
- Test: PlaceFigures.seats is nil for a gym, hotel, nursery and care home, and set for a cafe and a cinema.

## 279. found in the code (more, clear)
Other places without guest seats also read 'N seats': hotel, nursery, care home, food truck, casino, amusement park, ski resort, indoor ski.
- Where: native/Engine/Sources/Businesses/PremisesLooks.swift:117
- Cause: The seats rule covers the whole venue family, as in fault 5.
- Fix: The same list of seated trades as in fault 5.
- Test: 

## 32. B08-tab-group.jpg, C15-company-results.jpg (numbers, clear)
Group shows Albionstone '+£83' (and Results '+£83') with no period named. The company pages show -£246 (30 days), -£1 (7 days) and -£5 (this year), so no page agrees with +£83.
- Where: native/App/Ledger/Features/Group/GroupHome.swift:156 (tile profitText) and :205 (Results row)
- Cause: The amount itself is fixed: in batch 34 this month's profit held takings without their costs, and daily booking corrects that. The period is still not named on the screen; only the VoiceOver label says 'this month'.
- Fix: Show 'this month' with both: on the tile under or after the amount, and in the Results row.
- Test: NavGroupHomeTests: the visible Results detail and tile profit text contain 'this month'.

## 233. X09-group-ax1 / Y09-group-ax5 (words, clear)
The company cards show "£0" (in green) and "+£83" with no word such as "today". The "Results +£83" row has no period either.
- Where: native/App/Ledger/Features/Group/GroupTreemap.swift:149-154 and native/App/Ledger/Features/Group/GroupHome.swift:205
- Cause: The figure is the profit of this month, but only the VoiceOver label says so (GroupTreemap.swift:79). The visible text is the bare amount on the cards and in the Results row. Line 151 paints everything above -0.5 green, so £0 looks like a gain.
- Fix: Show '+£83 this month' on the card (with 'this month' as a small second line when the block is narrow) and in the Results row. Use the soft ink for a profit between -0.5 and 0.5.
- Test: GroupPagesTests: the text of the block and of the Results row contains 'this month', and the tone for a profit of 0 is neutral, not gain.

## 226. found in the code (more, clear)
Other Group pages have the same '£0 this month' on the first days of a month as fault 13.
- Where: native/App/Ledger/Features/Group/GroupHome.swift:277, 295; native/App/Ledger/Features/Group/GroupTabs.swift:61; native/App/Ledger/Features/JointVentures/PartnersPage.swift:57
- Cause: They all add up businessResults.month, the calendar month, while the company page shows the last 30 days.
- Fix: Use the same last-30-days figures and label in all four places. Test: the Group total equals the sum of the company dashboards on the first of a month.
- Test: 

## 278. found in the code (more, clear)
The same 'this month' figures that start at 0 every month are used on the Group results page, the group company list and the partners page, against 30-day figures elsewhere.
- Where: native/App/Ledger/Features/Group/GroupHome.swift:277 and 295, native/App/Ledger/Features/Group/GroupTabs.swift:61, native/App/Ledger/Features/JointVentures/PartnersPage.swift:57 and 221
- Cause: They read businessResults(...).month, the calendar month to date, as fault 3 does.
- Fix: Use lastThirtyDays with the words 'last 30 days' in all of them, in the same change as fault 3. In GroupHome keep the monthly bars as they are, but do not compare a half month with full ones.
- Test: 

## 185. INSTEAD-B13-group-company-management, INSTEAD-J02-franchise (numbers, serious)
Same gym, Highfield Partners: Group says '£0 this month' and 'Open · Sales £0 this month'; its own page says 'Last 30 days +£4,927', 'Profit each day +£2,170' and 'Thriving'. The game date is the start of February, and nothing says why this month is 0.
- Where: native/App/Ledger/Features/Group/GroupEntityPage.swift:46-48 against native/App/Ledger/Features/Company/CompanyDashboard.swift:338
- Cause: The Group page adds up the calendar month (businessResults.month), which starts again at 0 on 1 February. The company's own page shows the last 30 days (+£4,927).
- Fix: Use the same last-30-days figures on the Group page and label them 'last 30 days'.
- Test: On the first day of a month, after 30 days of trade, the Group entity's sales and profit equal the company dashboard's last-30-days figures and are not 0.

## 249. INSTEAD-B13-group-company-management (numbers, serious)
Highfield Partners shows '£0 this month' and 'Open · Sales £0 this month' beside '+2.4% in 30 days'. INSTEAD-J02-franchise shows the same gym with 'Last 30 days +£4,927' and 'Today, estimated +£232'.
- Where: native/App/Ledger/Features/Group/GroupEntityPage.swift:25, 49-51, 200-203
- Cause: The group page sums businessResults(...).month, which is the calendar month to date, so early in a month it reads 0. The company page uses .lastThirtyDays for the same gym (+4,927). '0 this month' beside '+2.4% in 30 days' then contradicts itself.
- Fix: Use .lastThirtyDays.sales and .lastThirtyDays profit in make(), and change the words 'this month' to 'last 30 days' at lines 25 and 202.
- Test: On day 1 of a new month with a company that sold the month before, EntityOverviewSummary.profit and revenue equal businessResults(companyID).lastThirtyDays, and state contains 'last 30 days'.

## 187. INSTEAD-B13-group-company-management, INSTEAD-J02-franchise (art, small)
Highfield's logo is a dumbbell on a dark tile on the Group page and on a white tile on the company page.
- Where: native/App/Ledger/Features/Group/GroupEntityPage.swift:128-132 against native/App/Ledger/Design/Components/LogoTile.swift:15
- Cause: Small. The Group page draws its own dark plate behind the logo instead of the shared logo tile, which is white.
- Fix: Use the shared LogoTile on the Group page.
- Test: Source guard: GroupEntityPage draws the company logo with LogoTile.

## 252. INSTEAD-B13-group-company-management (art, clear)
The same gym has a wooden-hall picture and a dark logo tile here, but a concrete gym picture and a white logo tile in INSTEAD-J02-franchise.
- Where: native/App/Ledger/Features/Group/GroupEntityPage.swift:52-70 (picture and identity) against native/App/Ledger/Design/Components/CompanyChrome.swift:25-90
- Cause: The group page picks TradeArt.hero with a variant by company number and draws the crest on the look's dark colour. The company page draws CompanyBackdrop with the company's chosen backdrop and a white LogoTile. One company gets two faces.
- Fix: Draw the group company page with CompanyBackdrop(backdropID: e.companyBackdrop(companyID:), tradeID:) and the same LogoTile as the company page.
- Test: For one company, the group page summary and the company page chrome resolve to the same picture source and the same logo tile style.

## 37. B16-group-add-menu.jpg (art, small)
'Open with a friend' is pictured by an empty factory hall with no people, and 'Buy a company' by an empty marble atrium. Neither picture fits its words.
- Where: native/App/Ledger/Features/Group/GroupAddMenu.swift:63 and :66
- Cause: The tiles use empty building interiors chosen by premises type ('hotel' 500 m2, 'industrial' 500 m2) that have nothing to do with buying a company or opening one with a friend.
- Fix: Use pictures that show the action. moment.contract (people round a table with a sealed contract) is in the app and fits 'Open with a friend'; 'Buy a company' needs a picture of a business being handed over.
- Test: GroupPagesTests: the three tiles use their own named pictures, not a premises interior.

## 38. B08-tab-group.jpg (art, small)
The café picture on the Albionstone tile sits in its own pale square box on the beige tile, while the gym dumbbells sit cleanly on the blue tile.
- Where: native/App/Ledger/Features/Group/GroupTreemap.swift:129
- Cause: trade.cafe.webp has its own pale background baked in, as do the 18 pictures listed in CompanyCrest.photoTrades. LogoTile clips those to a rounded picture, but the Group tile draws them bare.
- Fix: In GroupTreemap.picture, draw a trade in CompanyCrest.photoTrades as LogoTile does (filled and clipped to a rounded square). Better later: a cut-out cafe picture.
- Test: CompanyLookTests: for every trade in photoTrades the Group tile uses the clipped picture path.

## 49. found in the code (more, clear)
A profit of exactly 0 is painted green like a gain on the Group tiles.
- Where: native/App/Ledger/Features/Group/GroupTreemap.swift:151
- Cause: Only two colours exist: loss below -0.5, otherwise gain.
- Fix: Use the neutral ink between -0.5 and 0.5. Test: the colour for 0 is neither gain nor loss.
- Test: 

## 242. Y09-group-ax5 (art, small)
The company pictures (dumbbells, coffee) stay tiny in the corner of large cards while the text is huge. The dumbbells are barely readable.
- Where: native/App/Ledger/Features/Group/GroupTreemap.swift:104
- Cause: In the stacked layout for large text the picture has a fixed 56 x 44 pt frame, while the name and figures beside it grow to more than twice their size.
- Fix: Scale the frame with the text through @ScaledMetric, capped at about 112 x 88 pt so the profit text keeps its room.
- Test: TreemapLayoutTests in LookTests.swift: a static picture size for accessibility5 is larger than for accessibility1 and never above the cap.

## 241. X09-group-ax1 (layout, small)
The Group menu rows are squeezed: the descenders in "No jobs going" and "Emerging" touch the divider lines.
- Where: native/App/Ledger/Features/Group/GroupHome.swift:462-480 (GroupLinkRow)
- Cause: At accessibility sizes title and detail are stacked, but the row has only a minimum height of 44 pt and no padding, and the divider is drawn as an overlay on the row's bottom edge. Two lines of large text are taller than 44 pt, so the letters 'g' touch the line.
- Fix: Add .padding(.vertical, MB.Space.snug) at accessibility sizes, before the frame on line 476.
- Test: LargeTextLayoutTests: the hosted GroupLinkRow at accessibility1 with 'Work' and 'No jobs going' is at least 12 pt taller than its two text lines.

## 44. found in the code (more, clear)
The cafe's Partners card says 'You own it alone' although an outside shareholder holds 15% (C18, while Group asks for a board vote on the same company).
- Where: native/App/Ledger/Features/JointVentures/JointVenturePartners.swift:34 and :43
- Cause: 'solo' looks only at joint-venture stakes. Ordinary shareholders, which hasBoard (OfficeActions.swift:14) does count, are ignored.
- Fix: Treat the company as owned alone only when hasBoard is also false; otherwise name the owners and their parts. Test: a company with ownership 85 never shows 'You own it alone'.
- Test: 

## 282. found in the code (more, clear)
A friend's avatar in the joint venture friend picker cannot be drawn from its look.
- Where: native/App/Ledger/Features/JointVentures/JointVenturePartners.swift:308-310, native/App/Ledger/Design/Art/MBArt.swift:64-65
- Cause: The face is set to .avatarHead, for which MBArt has no picture source (returns nil). Found in code, not seen in a picture; what MBPortrait then draws in its place was not checked.
- Fix: Pass the friend's look to MBPortrait(look:), which draws avatars, in place of .avatarHead.
- Test: 

## 89. J03-joint-venture.jpg (words, clear)
'How partners work' is one dense paragraph a child cannot follow: 'abstains', 'dividend policy', 'the board', 'practice partner', '26 real days... or 26 of your game weeks'.
- Where: native/App/Ledger/Features/JointVentures/PartnersPage.swift:118-122 and 132-134
- Cause: The rules are one long string with board and law words. The same text opens from JointVenturePartners.swift:77. Small.
- Fix: Split into four short lines: 'More than half of the shares must say yes.' 'Not voting counts as no.' 'Big things need a vote: paying out money, rules and selling.' 'You stay partners for at least 26 days with a friend, or 26 game weeks with a practice partner.'
- Test: App test: PartnersPage.rules is a list of lines, none longer than 90 characters and none with 'abstains' or 'dividend policy'.

## 86. J01-locations.jpg (numbers, serious)
'Make this one bigger · 0 more served a day. £19.1k deposit and fit-out.' offers to spend £19.1k for nothing.
- Where: native/App/Ledger/Features/Company/OpenStoreFlow.swift:117-122; native/Engine/Sources/Businesses/StorePlans.swift:92-107
- Cause: biggerExtraPerDay is max(0, capacity in the bigger place - capacity now) / 7. When staff or equipment is the limit, more floor adds nothing, but the choice is still offered as '0 more served a day' for £19.1k.
- Fix: Keep the choice, but when the extra rounds to 0 say 'More room will not help yet: you need more staff or equipment first.' and give the cost after it.
- Test: Engine and app test: for a café limited by staff, biggerExtraPerDay rounds to 0 and the choice text says that more room will not help, never '0 more served'.

## 87. J01-locations.jpg (layout, clear)
Page is navy with a gold button while the company pages around it are brown; it names no company, and the lower half is empty dark wave shapes.
- Where: native/App/Ledger/Features/Company/BusinessLocationsSection.swift:119-122
- Cause: The sheet is opened without the company colours that the other company subpages get (.modifier(CompanyColours(companyID:))), and its title is only 'Add a location'. The need step names the company only when it is full. Small. The empty lower half is look only and can wait for the design.
- Fix: Give the sheet the company colours and put the company name under the title.
- Test: App test: the Add a location page shows the company's name when nobody is turned away.

