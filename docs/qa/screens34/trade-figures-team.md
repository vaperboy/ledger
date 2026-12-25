# Sales, lost customers and hours counted one way in the engine (the 'Room for more customers' line is mended in Insights, not in the dashboard), and the Customers, Team and Hire pages that show them

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/Engine/Sources/Businesses/SalesItemsSold.swift, native/Engine/Sources/Businesses/DailyTrade.swift, native/Engine/Sources/Businesses/LivingWorld.swift, native/Engine/Sources/Businesses/CustomerHours.swift, native/Engine/Sources/Simulation/Insights.swift, native/Engine/Sources/Simulation/CompanyPageReads.swift, native/App/Ledger/Features/Company/CompanyHours.swift, native/App/Ledger/Features/Company/CompanyCustomers.swift, native/App/Ledger/Features/Staff/CompanyTeam.swift, native/App/Ledger/Features/Staff/CompanyStaffRoster.swift, native/App/Ledger/Features/Staff/HireWorkersView.swift, native/App/Ledger/Features/Company/CompanyDetailView.swift

## 22. C18-company-partners.jpg, C11-company-sales.jpg, C16-company-results-lower.jpg (numbers, serious)
Top seller Espresso drinks, the only product on sale: '£477 last 7 days', while Sales and Results say '£567' for the last 7 days.
- Where: native/Engine/Sources/Businesses/SalesItemsSold.swift:52 and :85 (also :97), called from DailyTrade.swift:208 with week: cycle
- Cause: Each product day is stamped with the company's own week number, not the real day. On and after the company's weekly slot day, the days before it carry a stamp 7 too low and drop out of the 7-day window. The cafe (slot 1) on a Tuesday loses one day, which is the missing 90 pounds (567 - 477, about 13 drinks).
- Fix: Stamp with the real day: (cycle + (day < slot ? 1 : 0)) * 7 + day in recordDay and store, and week * 7 + day in soldOn. Old rows fall out by themselves within 7 days.
- Test: For companies on every slot 0 to 6, each day for 14 days: the sum of recentRevenue over all items == lastSevenDays(company).sales (small rounding tolerance). Fails today for every slot except 0.

## 26. C01-company-overview.jpg (words, clear)
The headline says 'Room for more customers.' while the same page says '4 customers were turned away' and shows red peak bars.
- Where: native/Engine/Sources/Simulation/Insights.swift:116 ('Room for more customers.') used by native/App/Ledger/Features/Company/CompanyDashboard.swift:188-193 (reason)
- Cause: The headline judges the last closed week as a whole, while the card under it shows the last day, when 4 people left unserved. Both can be true, but side by side they contradict each other.
- Fix: In CompanyDashboardSummary.reason, when the last day's hours show people who left unserved, name that reason instead ('Sold out: 4 customers went home without buying' or 'Too busy: 4 customers left').
- Test: CompanyScreensTests: a company with a demand-limited week and unserved people on the last day does not get 'Room for more customers.' as its headline.

## 64. C41-managed-overview.jpg (words, clear)
'Room for more customers.' on the same page as '4 customers were turned away', and C42 says '2 places are empty' and customers gave up waiting.
- Where: native/Engine/Sources/Simulation/Insights.swift:116; native/App/Ledger/Features/Company/CompanyDashboard.swift:188-193
- Cause: 'Room for more customers.' is judged on last week's totals, while the card under it reports the last day, on which 4 were turned away. Both are printed with no period.
- Fix: In reason(), when customerHours.turnedAway is above 0 and the limit is .demand, say 'Busy hours are full; other hours have room.'
- Test: App test: a summary with turnedAway above 0 never has the reason 'Room for more customers.'

## 131. M17-abroad (words, clear)
'Room for more customers.' sits above '4 customers were turned away.' The two lines say opposite things.
- Where: native/Engine/Sources/Simulation/Insights.swift, SalesLimit case .demand ('Room for more customers.') and SalesLimit.reading; native/App/Ledger/Features/Company/CompanyHours.swift:28-41
- Cause: The first line comes only from last week's sold, wanted and capacity figures and ignores people who left with nothing. The second line is today's count. heldBack already has the 'Sold out on N days' words, but they are only reached for .held, and reading gives .demand as soon as about 70% of the demand was served.
- Fix: In salesLimit, when last week had sold-out days (dlast.so > 0) or today's trade has turned people away, return .held with the heldBack text instead of .demand. Let the hours line give the reason when goods ran out: '4 customers left because the goods ran out.' LostCustomers in CompanyPageReads.swift:102-110 already knows soldOutToday and queueToday.
- Test: Engine test: an open cafe whose day sold out and left 4 people must not return 'Room for more customers.'

## 27. C01-company-overview.jpg (numbers, clear)
'Covers served 13 of 18 today' leaves 5 unserved, but the chart card says '4 customers were turned away'.
- Where: native/Engine/Sources/Businesses/DailyTrade.swift:287-294 (row["x"] = L.queue) and native/App/Ledger/Features/Company/CompanyHours.swift:34
- Cause: '13 of 18' is places, not visitors: 18 is what the cafe could serve that day. The 4 people left because the shelf was empty (stock cut the sales on line 287), but line 294 writes everyone still in the queue as 'turned away', which reads as 'too full' while 5 places were free.
- Fix: Store the day's sold-out loss separately in the day row, give CustomerHours a soldOut count next to turnedAway, and write '4 customers found it sold out.' in CompanyHourWords.line.
- Test: A shop with room for 18, 17 visitors and stock for 13: turnedAway == 0, soldOut == 4, and the line says sold out.

## 28. C17-company-sales-customers.jpg, C03-company-team.jpg, C05-company-hire.jpg (numbers, clear)
Team and Hire say '4 customers gave up waiting' on the last day, but 'Why some left in the last 7 days' (65 people) has only Price too high 44, Sold out 16 and Poor reputation 5. There is no waiting reason.
- Where: native/Engine/Sources/Businesses/DailyTrade.swift:294; words in native/App/Ledger/Features/Staff/HireWorkersView.swift:237, CompanyTeam.swift:174, CompanyStaffRoster.swift:79; reasons in native/Engine/Sources/Simulation/CompanyPageReads.swift:115-125
- Cause: Same root as fault 8. The Customers page counts these people correctly as 'Sold out', while Team and Hire take the mixed count and say they 'gave up waiting'. It also gives wrong advice: hiring does not help an empty shelf.
- Fix: Let Team, Hire and the roster use only the people who left because the staff were too busy. When the loss was sold-out stock, say so and point to stock.
- Test: Same shop as in fault 8: the Hire headline is 'Who do you need?', not '4 customers gave up waiting', and lostCauses has soldOut. A second case with too little staff still says 'gave up waiting'.

## 29. C17-company-sales-customers.jpg, C11-company-sales.jpg (numbers, clear)
Customers ring says '11 sales a day'; the Espresso row, the only item on sale, says '10 a day'.
- Where: native/App/Ledger/Features/Company/CompanyCustomers.swift:50 (lastWeekUnits / 7) against native/Engine/Sources/Simulation/CompanyPageReads.swift:248 (recentUnits / 7)
- Cause: The ring divides the last closed week, the product row divides the last 7 days, and the product row also misses a day because of fault 2.
- Fix: After fixing fault 2, take the ring's 'sales a day' from the same last-7-days product units.
- Test: With one product on sale, salesADay on the Customers page equals the product row's units a day, on every weekday.

## 48. found in the code (more, clear)
One product row uses two speeds: '10 a day' and 'days left' do not divide into each other.
- Where: native/Engine/Sources/Simulation/CompanyPageReads.swift:246-249
- Cause: Units a day come from the last 7 days (recentUnits), days left from the last closed week (weeklyUnits).
- Fix: Use the same pace for both, after fault 2 is fixed. Test: onHand / perDay == daysLeft for every item row.
- Test: 

## 30. C17-company-sales-customers.jpg (words, small)
The donut chart is one solid ring with the legend 'People 100%'. It tells the player nothing.
- Where: native/App/Ledger/Features/Company/CompanyCustomers.swift:363-388 (WhoBuysCard donut and legend)
- Cause: A trade that sells only to people always gives a full one-colour ring and 'People 100%'.
- Fix: For mix.kind == .consumers show only the figure and words ('11 sales a day, all to people who walk in'), without the ring and percent. Keep the ring for trades with both groups.
- Test: CompanyScreensTests: a consumers-only mix gives no 100% legend line; a mixed trade keeps two lines that add up to 100%.

## 189. INSTEAD-Z106-empty-customers (numbers, small)
The ring says '0 sales a day' but is completely filled, with 'People 100%' beside it.
- Where: native/App/Ledger/Features/Company/CompanyCustomers.swift:50, 326-395 (WhoBuysCard)
- Cause: Small. The ring shows who buys (people or businesses), always filled to 100%, and puts the number of sales in the middle. With 0 sales it is a full ring around a 0 and claims 'People 100%'.
- Fix: When salesADay is 0 draw an empty grey track and write 'No sales yet' in place of the percentages.
- Test: With 0 sales a day the who-buys card has no coloured segments and says 'No sales yet'.

## 270. INSTEAD-Z106-empty-customers (numbers, clear)
'0 sales a day' sits inside a completely full ring labelled 'People 100%', a full share of nothing.
- Where: native/App/Ledger/Features/Company/CompanyCustomers.swift:353-382
- Cause: The ring shows the trade's fixed share of private customers (CustomerMix.consumerShare), not what was sold. With 0 sales it still draws a full ring around '0 sales a day', which reads as a share of nothing.
- Fix: With no sales, draw the ring in the empty track colour and write 'No sales yet'; keep the legend as 'Who usually buys here'.
- Test: With salesADay = 0 the card has no coloured segments and says 'No sales yet'.

## 128. found in the code (more, clear)
A customer's page says 'since week N' with a number one lower than the bank, the reports and the company page use for the same week.
- Where: native/App/Ledger/Features/Company/CompanyCustomers.swift:634; compare native/App/Ledger/Design/Identity/CompanyIdentity.swift:31, which adds 1
- Cause: account.sinceWeek is the 0-based week index and is printed as it is, like fault 1. The stock notes 'Reorder of N arrives in week N' (native/Engine/Sources/Businesses/AppointmentServices.swift:213, JobContracts.swift:252, IndustrialItems.swift:231) and the event order text (BusinessRequests.swift:75) print the same kind of index.
- Fix: Print the index plus 1 in these texts, best through one shared function for week names.
- Test: 

## 65. C41-managed-overview.jpg (numbers, clear)
Staff-on-shift row reads 0 from 14:00 to closing while customers are served (red peak at 17:00) and the card below says 'On shift 1 of 1 working now'. The row is tiny, unreadable digits.
- Where: native/Engine/Sources/Businesses/LivingWorld.swift:69-82; native/App/Ledger/Features/Company/CompanyHours.swift:119-121
- Cause: shifts() places only hired workers. One worker gets about 6 hours from opening, so the row reads 0 for the rest of the day although customers are served then; the manager or owner who covers those hours is never counted. The digits use the micro style and may shrink to half size. '1 of 1 working now' is right for the hour shown.
- Fix: In the hours read, count the manager or the working owner in open hours where no worker is on shift; draw the staff digits at caption size without shrinking, every third hour if there is no room.
- Test: Engine test: for a café with one worker and a manager, no hour with customers has staffByHour equal to 0.

## 234. X03-company-ax1 (words, clear)
"Customers by hour" reads "9:00: 1 customers", "10:00: 1 customers", "11:00: 1 customers", "13:00: 1 customers", "14:00: 1 customers".
- Where: native/App/Ledger/Features/Company/CompanyHours.swift:148
- Cause: The row always writes 'customers' after the number. This list is the version of the chart shown at accessibility text sizes.
- Fix: Use Figures.counted(hours.lastDay[h], "customer", "customers") from native/Engine/Sources/Countries/Figures.swift:5, moved into CompanyHourWords so it can be tested.
- Test: CustomersSummaryTests: CompanyHourWords.row for 1 customer at 9 gives '9:00: 1 customer', and for 2 gives '9:00: 2 customers'.

## 60. C25-second-company-team.jpg (numbers, serious)
'3 people · £11.2k a month', but the three listed pays are £2,900 + £3,165 + £3,115 = £9,180. No word that extra costs are included.
- Where: native/App/Ledger/Features/Staff/CompanyTeam.swift:251; native/Engine/Sources/Simulation/TeamMetrics.swift:18-28
- Cause: monthlyCost is EmployerCosts.totalMonthly, wages plus employer tax and insurance: £9,180 x about 1.22 = £11.2k. The headline does not say so; the explaining wagesLine is only on the Pay and hours page.
- Fix: Write 'N people · £11.2k a month with tax and insurance'.
- Test: App test: when monthlyCost is larger than the sum of the listed wages, the headline line names tax and insurance.

## 66. C42-managed-team.jpg (numbers, serious)
'1 person · £7.1k a month' but two people are listed, George £3.2k and Thomas £2,621 (£5.8k together).
- Where: native/App/Ledger/Features/Staff/CompanyStaffRoster.swift:134; native/App/Ledger/Features/Staff/CompanyTeam.swift:251
- Cause: headcount counts the workers without the manager, but monthlyCost includes the manager and employer costs: (£3,200 + £2,621) x about 1.22 = £7.1k.
- Fix: Count the manager in the line ('2 people') and add 'with tax and insurance' as in fault 10.
- Test: App test: for a company with a manager and one worker the line starts with '2 people', the number of people listed.

## 70. C45-managed-manager-did.jpg (numbers, clear)
'Team size 1 target 1' is shown full and green while C42 says '2 places are empty' and two people (manager and barista) are listed.
- Where: native/App/Ledger/Features/Staff/CompanyTeam.swift:137-147; native/App/Ledger/Features/Staff/CompanyStaffRoster.swift:71-72
- Cause: The manager's target is the staffing plan (1 of 1 filled; the manager is left out on purpose). When the plan has no vacancy, openRoles falls back to recommended core roles that are not filled, and the headline calls those '2 places are empty'.
- Fix: Keep the suggestions but do not count them as empty places: mark fallback roles as suggested, headline 'Everyone is in place', and head those rows 'Could help you'.
- Test: App test: with staffPlaces.open empty, TeamWallSummary.openPlaces is 0 and the suggested roles are still listed.

## 25. C05-company-hire.jpg (layout, clear)
Role names are broken in the middle: 'Receptioni / st' and 'Accountan / t'.
- Where: native/App/Ledger/Features/Staff/HireWorkersView.swift:369 (GridItem(.adaptive(minimum: 96)))
- Cause: On a 440-point phone exactly four 96-point cards fit (4 x 96 + 3 x 8 = 408), leaving too little room for the text, so one-word names break inside the word. Phones up to 430 points get three columns and are fine.
- Fix: Raise the minimum to 104, which gives three columns on every current iPhone width.
- Test: Unit test with MBFont.width: for phone widths 375 to 440 and every role name in the catalogue, the longest single word fits the card's text width. Fails today at 440 for Receptionist and Accountant.

## 78. C73-new-hire.jpg (layout, serious)
Role names are broken mid-word: 'Receptioni / st' and 'Accountan / t'.
- Where: native/App/Ledger/Features/Staff/HireWorkersView.swift:369 and 398
- Cause: The grid uses .adaptive(minimum: 96), which gives four columns on a 440 pt phone. After the padding about 72 pt is left for the name, too little for 'Receptionist' and 'Accountant', so the words break in the middle.
- Fix: Raise the minimum to about 120 (three columns on this phone, two on the smallest).
- Test: App test: at widths 375, 402 and 440 the longest single word of every role name, measured with MBFont.width in the .name style, fits the text width of a role card.

## 79. C73-new-hire.jpg (words, small)
'Another role, in words' is an empty grey bar with no hint of what to type, and 'in words' is unclear.
- Where: native/App/Ledger/Features/Staff/HireWorkersView.swift:378-380
- Cause: MBField is made without a placeholder, and the label 'Another role, in words' does not say what to do. Small.
- Fix: Label 'Another job' and placeholder 'Type the job, like gardener'.
- Test: App UI test: the empty field on the hire page exposes a placeholder value.

## 80. C73-new-hire.jpg (layout, small)
The company logo and picture are cut off hard by the 'Hire' top bar, the logo touching its edge.
- Where: native/App/Ledger/Features/Staff/HireWorkersView.swift:161 and 196-211
- Cause: CompanyTitle has no top padding here and the top bar always has a solid ground, so the logo touches the bar and the picture is cut by a hard line. The company page adds MB.Space.l above the title and shows the bar's ground only after scrolling (CompanyDetailView.swift:205-208 and 250-255). Small.
- Fix: Add .padding(.top, MB.Space.l) to CompanyTitle and show the bar's ground only when scrolled.
- Test: App UI test: the top edge of the logo is at least 12 pt below the bottom edge of the back button's bar.

## 183. INSTEAD-C44-managed-manager-talk, INSTEAD-J04-contracts (numbers, serious)
Albionstone Partners is badged 'No staff yet' (J04, 12:48, with 11 sales a day), but it has a manager, George Campbell, paid '£3.2k a month' (C44, 12:44).
- Where: native/App/Ledger/Features/Company/CompanyDetailView.swift:188-195 (staffShortage)
- Cause: The badge looks only at the list of workers (state.staff(of:)) and ignores co.managerID, so a company with a hired manager still says 'No staff yet'. The two pictures come from different test saves and do not prove it on their own, but the rule is wrong; the Group page does count the manager.
- Fix: When the company has a manager say 'No workers yet'; keep 'No staff yet' only when there is no manager either.
- Test: An open cafe with a manager and no workers: the badge is not 'No staff yet'.

## 265. INSTEAD-J04-contracts (words, clear)
The café header says 'No staff yet' while the page shows '11 sales a day' and 31 people turned away. The same café (Albionstone Partners) has a manager, George Campbell, in the C pictures.
- Where: native/App/Ledger/Features/Company/CompanyDetailView.swift:188-195
- Cause: The header says 'No staff yet' when state.staff(of:) is empty, but that list leaves out managers. A cafe run by its manager and selling 11 a day is told it has nobody.
- Fix: Return 'No workers yet' when co.managerID is set and the worker list is empty; keep 'No staff yet' when there is no one at all.
- Test: A cafe with a manager and no workers does not show 'No staff yet'.

