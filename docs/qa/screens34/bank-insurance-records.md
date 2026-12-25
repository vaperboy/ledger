# Bank account, statements and loan months, wages figure, insurance, Records, and money typed in the player's currency (fund manager and franchise)

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Bank/BankAccountView.swift, native/App/Ledger/Features/Bank/BankStatementsTab.swift, native/App/Ledger/Features/Bank/BankLoanDetail.swift, native/Engine/Sources/Finance/BankingInstalments.swift, native/Engine/Sources/Simulation/LoanFlow.swift, native/Engine/Sources/Simulation/MoneyProjectsReadModels.swift, native/Engine/Sources/Simulation/PlayerMarketMoney.swift, native/Engine/Sources/Simulation/PlayerMarketOperations.swift, native/Engine/Sources/PlayerMarket/SaleEffects.swift, native/Engine/Sources/Finance/BusinessStatementLines.swift, native/Engine/Sources/Simulation/FinanceReport.swift, native/Engine/Sources/Businesses/CompanyWeek.swift, native/Engine/Sources/Simulation/AccountingReads.swift, native/Engine/Sources/Finance/Payments.swift, native/App/Ledger/Features/Group/GroupPeoplePage.swift, native/App/Ledger/Features/Insurance/AtlasApp.swift, native/App/Ledger/Features/Stats/StatsSummary.swift, native/App/Ledger/Features/Stats/StatsPanel.swift, native/Engine/Sources/Simulation/Milestones.swift, native/App/Ledger/Features/AirStay/MoneyPeopleActions.swift, native/App/Ledger/Features/Franchise/FranchiseBrandsView.swift

## 100. D03-app-bank-lower (words, clear)
Under the 'Today' list sits 'Payroll · Highfield Partners, 15 Feb 2027, £7,742' with no heading such as 'Coming up' and no minus sign. A future bill looks like money already in today (or money received).
- Where: native/App/Ledger/Features/Bank/BankAccountView.swift:121 and 220-225
- Cause: The next bill row is placed directly after BankRecentList with no section of its own, so it reads as one more 'Today' row. MBMoney(kind: .cost) shows no minus sign, while the payments above it do have one.
- Fix: Wrap nextBill in BankSection("Coming up") and show the amount as money going out, with a minus, as the rows above do.
- Test: App test on the Bank home page: the element 'bank-next-bill' sits under a header 'Coming up', and its spoken amount starts with minus. Neither is true today.

## 101. D01-app-bank / M03-bank / D03 (words, clear)
'Today' shows rows of zero money ('Albionstone Partners, Sales at the till £0', 'Marketplace purchase £0') and a long run of identical 'Marketplace purchase 2 Feb 2027' rows (−£20, −£12, £0, −£9, −£14) that never say what was bought.
- Where: native/App/Ledger/Features/Bank/BankStatementsTab.swift:259-265 (BankRecentSummary.make); native/Engine/Sources/Simulation/PlayerMarketMoney.swift:34-41; native/Engine/Sources/PlayerMarket/SaleEffects.swift:7; native/Engine/Sources/Finance/BusinessStatementLines.swift:8-17
- Cause: marketLabel always returns the fixed words 'Marketplace purchase', because the MoneyMove carries no name of the goods, and Ledger.move writes one line per purchase. Zero rows are only filtered in raw game units (rounded != 0), so a raw amount smaller than half a pound still shows as £0.
- Fix: Carry the goods' name in the MoneyMove and use it in the label ('Bought coffee beans'). Merge same-day lines for the same goods, as company lines are already merged. In BankRecentSummary leave out lines that round to zero in the player's currency; the full statement keeps them.
- Test: Engine test: a restocking purchase writes a statement line whose label contains the goods' name. App test: BankRecentSummary.make returns no line whose currency.amount text is '£0'. Both fail today.

## 197. INSTEAD-Z201-empty-loans (words, small)
Bank list: five rows in a row all say only 'Marketplace purchase' (-£83, -£127, -£343, -£158, -£23), so a child cannot tell what was bought.
- Where: native/Engine/Sources/Simulation/PlayerMarketMoney.swift:34-37 (used at :16, :18 and in PlayerMarketOperations.swift:182)
- Cause: The bank line for a market deal is a fixed text, 'Marketplace purchase', although the deal knows the item.
- Fix: Pass the listing's title into the label: 'Bought Timber', 'Sold Dishwasher'.
- Test: After buying a listing, the newest bank line contains the listing's name.

## 102. D04-app-bank-statements / M04 (layout, clear)
'Opening, In, Out' fill one row and 'Closing' drops alone to a second row below a divider.
- Where: native/App/Ledger/Features/Bank/BankStatementsTab.swift:156-165; native/App/Ledger/Design/Components/MBFigureGrid.swift:19-32
- Cause: Four figures are given to MBFigureGrid with columns: 3, so the fourth, Closing, falls alone onto a second row under a divider.
- Fix: Use columns: 2 with the order Opening, Closing on the first row and In, Out on the second.
- Test: App test: the number of items in the statement figure grid is a multiple of its column count. Today it is 4 items in 3 columns.

## 103. D04-app-bank-statements / M04 (numbers, small)
Opening £16.1M, In £6k, Out £9.2k, Closing £16.1M. The rounding is so coarse that opening and closing look identical although the headline says −£3,191.
- Where: native/App/Ledger/Features/Bank/BankStatementsTab.swift:158-161
- Cause: All four figures use currency.compact, so £16.1M opening and £16.1M closing look equal although the balance moved by -£3,191. The page cannot be checked by adding up. Small.
- Fix: Use currency.amount (whole pounds) for Opening, In, Out and Closing. This fits once the grid has two columns (fault 7).
- Test: App test: with an opening balance of 16.1 million and a net change of -3,191, the Opening and Closing texts differ, and opening + in - out equals closing in whole pounds.

## 104. D04-app-bank-statements / M04 (words, clear)
'Where the money goes' lists 'Depreciation of equipment £76 14%', which is not money paid out. The word is also too hard for a child.
- Where: native/App/Ledger/Features/Bank/BankStatementsTab.swift:62-66 and 194-212; native/Engine/Sources/Simulation/FinanceReport.swift:57-61 and 68-77
- Cause: The bank list takes its lines from financeOverview's cost breakdown, which includes the non-cash cost 'dep'. Depreciation never leaves the account, so it does not belong under 'Where the money goes'. The day report already uses simpler words for it (native/Engine/Sources/Simulation/DayReportLines.swift:20).
- Fix: In BankCostsSummary leave out the 'dep' line and take it off the total. Keep it in the profit reports, and change its label in FinanceReport.costLabels to the day report's 'Wear on equipment and vehicles'.
- Test: App test: BankCostsSummary.make for a company with equipment has no line with id 'dep', and its total equals the sum of its lines. It fails today.

## 105. D04-app-bank-statements / M04 (words, small)
Amount and share are run together as '£219 39%', '£185 33%', '£3 1%' with only a space. The shares add to 101% (39+33+14+14+1). The cost is called 'Accounting' here and 'Filings and bookkeeping' on the Bank page.
- Where: native/App/Ledger/Features/Bank/BankStatementsTab.swift:207; native/Engine/Sources/Simulation/FinanceReport.swift:59; native/Engine/Sources/Businesses/CompanyWeek.swift:98; native/Engine/Sources/Simulation/AccountingReads.swift:71; native/Engine/Sources/Simulation/Payments.swift:36
- Cause: The amount and the share are joined into one string with a single space. The same cost has three names: 'Accounting', 'Filings and bookkeeping' and 'Accounting fees'. The 101% is only rounding of whole percents (39.0 + 33.0 + 13.9 + 13.5 + 0.5) and is not a fault. Small.
- Fix: Show the share as its own lighter text beside the amount, as in the approved picture docs/mockups/phone-apps-bank.png. Use one name for the cost everywhere, for example 'Bookkeeping'.
- Test: Engine test: the label for 'acc' in FinanceReport.costLabels, the day report labels and the statement line for the payment are the same word. They differ today.

## 127. found in the code (more, clear)
'Where the money goes' ignores the period chosen on the same page: the statement shows Week 17 with Out £9.2k, while the list below adds up to £561 for 'This month'. Small, because the list does carry its own label.
- Where: native/App/Ledger/Features/Bank/BankStatementsTab.swift:62-66 and 194-212
- Cause: The costs come from financeOverview's month and year figures with their own switch, not from the chosen week, month or year. In the approved picture the list's total equals 'Out'.
- Fix: Build the list from the statement lines of the chosen period, so that its total equals 'Out'.
- Test: 

## 34. B10-group-people.jpg, B18-tab-phone.jpg (numbers, clear)
People says the 3 staff cost '£9.2k a month', while the Phone card shows 'Payroll · Highfield Partners £7,742' as the next bill, and only Highfield has staff.
- Where: native/Engine/Sources/Simulation/FinanceReport.swift:120
- Cause: The next bill adds pay for (days to payday) / 7 rounded down. On 2 Feb that is 13 / 7 = 1 week, but for six of the seven company weekdays two weekly pay runs happen before 15 Feb. By my sum a week costs about 2,500 pounds here, so the real bill would be about 10,200, not 7,742. The bill also includes 18% employer costs, while '9.2k a month' on People is wages alone.
- Fix: Count the company's real pay runs from tomorrow up to and including payday (days whose weekday is its slot) instead of dividing by 7. On People, say '9.2k a month in wages' or add the employer costs so both mean the same.
- Test: For companies on every slot with fixed staff and no commission: the payroll amount in financeOverview().upcoming on the 2nd equals what payday really takes on the 15th (tolerance 1%). Fails today.

## 36. B10-group-people.jpg (words, clear)
The caption 'work for you, £9.2k a month' stands above the big '3' and starts with a small letter, so it reads as a broken sentence.
- Where: native/App/Ledger/Features/Group/GroupPeoplePage.swift:119-120
- Cause: The words are written to follow the number ('3 work for you'), but they are placed above it.
- Fix: Put the figure first and the words under it, as '3' then 'people work for you, 9.2k a month' (or '1 person works for you').
- Test: GroupPagesTests: the headline read in order is '3 people work for you' and the singular case is '1 person works for you'.

## 115. M05-bank-loans vs M06-loan-sheet (numbers, serious)
The same start-up loan says '56 months to go' on the list and '60 months (57 left)' on its own page. With £10,399 left of £11,000 at £224 a month, four payments look made, so 56 fits and 57 does not.
- Where: native/Engine/Sources/Finance/BankingInstalments.swift:18-19 and 25; used at native/Engine/Sources/Simulation/LoanFlow.swift:129 and 153, shown at native/App/Ledger/Features/Bank/BankLoanDetail.swift:42; the list uses native/Engine/Sources/Simulation/MoneyProjectsReadModels.swift:43-57 through BankView.swift:38
- Cause: The loan's own page counts months as weeks / 4.33 rounded down: 17 / 4.33 = 3.9 gives 3, so 60 - 3 = 57. Payments are taken at calendar month ends, and four have been taken: £11,000 at 8.25% and £224.36 a month leaves £10,398.90 after four payments. The list works from the balance and gives 56, which is right.
- Fix: Count elapsed months by calendar month ends (GameCalendar.monthIndex), adding the current month when its payment is already settled, and use that one number in instalment(of:). The list, the page, the schedule and the re-worked payment then agree. Extra repayments on the fixed-payment start-up loan still need the balance-based count, so loanRecords should take monthsLeft from loanPayoff.
- Test: Engine test: start with the loan story, play 17 weeks, and after every week expect loanRecords().first.monthsLeft to equal loanPayoff(loanID:).monthsLeft. It fails today with 57 against 56. Repeat for a 36-month personal loan.

## 106. D08-app-insurance (missing, clear)
Four 'Add' buttons with no price and no word on what each cover pays, so the player cannot decide.
- Where: native/App/Ledger/Features/Insurance/AtlasApp.swift:236-238
- Cause: uncoveredRow has a fixed detail 'Not covered' and a fixed 'Add'. The row data already carries the blurb, the weekly premium and the priced options (native/Engine/Sources/Simulation/CompanyCoverageReads.swift:187-204), but they are not shown. The approved picture says 'Not covered. From £180 a month.'
- Fix: Set the detail to 'Not covered. From £X a week.' using the cheapest option's weeklyPremium, the same period that covered rows show, and add the short blurb of what it pays for.
- Test: App test: the detail text of an uncovered InsurancePolicyRow contains the cheapest option's price. Today it is always 'Not covered'.

## 107. D08-app-insurance (words, clear)
The bottom link reads 'Insurer, law firm and IT', which makes no sense to a child and does not say what it opens.
- Where: native/App/Ledger/Features/Insurance/AtlasApp.swift:257
- Cause: The link is a list of three trades and does not say what it does. It opens the choice of insurer and law firm and the protection against computer attacks (AtlasProtection.swift).
- Fix: Words only: 'Choose who protects you' when closed and 'Hide who protects you' when open, with the detail 'Your insurer, your lawyer and computer safety'.
- Test: App words test (AtlasWordsTests): the closed link text is an action that starts with a verb. It fails today.

## 108. D08-app-insurance (art, small)
The company chooser at the top is a generic shop symbol, not Albionstone Partners' own logo.
- Where: native/App/Ledger/Features/Insurance/AtlasApp.swift:82 and 105
- Cause: The company chooser draws the fixed icon .storefront whichever company is chosen, and the list behind it shows names only. The player cannot see which company is picked. Small.
- Fix: Draw the picked company's own logo (the same company identity picture other pages use) at the chooser, and in front of each name in the list.
- Test: App test: AtlasCompany carries the company's identity or logo, and the chooser's picture changes when another company is picked. AtlasCompany has no picture today.

## 97. D06-app-stats-tab vs D04-app-bank-statements (numbers, clear)
Records 'Profit and loss by week' stops at week 16, marked as 'Last week +£767'. The bank's latest week is 'Week 17 · 25 Jan 2027 – 31 Jan 2027', and Profile says 'Weeks played 17'. The newest finished week is missing or the week numbers are off by one.
- Where: native/App/Ledger/Features/Stats/StatsSummary.swift:73; shown at native/App/Ledger/Features/Stats/StatsPanel.swift:59 and 87
- Cause: The Records page prints the report id, which is the 0-based week index (native/Engine/Sources/Simulation/Reports.swift:134-138: id = s.week, but title = "Week \(s.week + 1)"). No week is missing: its '16' is the bank's Week 17, and 'Worst week, week 14' is really Week 15.
- Fix: In StatsSummary.make build Week(id: r.id + 1, ...), so the chart axis and the worst-week tile use the same number as the report title and the bank.
- Test: App test: play a game past two weeks, build StatsSummary.make(e), and expect "Week \(weeks.last.id)" to equal e.reports(.week).last.title. It fails today by one.

## 98. D06-app-stats-tab (numbers, clear)
'Best day £1k' beside 'Best week £184.6k'. A best week 180 times the best day, on a chart where weeks are small (last week +£767, worst −£2.9k), looks impossible or includes money that is not trading.
- Where: native/App/Ledger/Features/Stats/StatsSummary.swift:75-76 and 88, StatsPanel.swift:126-129; native/Engine/Sources/Simulation/Milestones.swift:40-44; native/Engine/Sources/Businesses/Valuation.swift:91 and 123
- Cause: Three different measures sit side by side. Best day is the largest daily rise of dayHistory.netWorth, best week is the largest weekly rise of netWorth(forGoals: true), and the weekly chart and worst week are trading profit. The goals net worth holds a company under 8 weeks old at the owner's money and then lifts that cap, so week 8 books a paper rise as the 'best week'.
- Fix: Take best week from the same figure as the chart and the worst week, the weekly net profit, and keep it as a stored record because only 26 weekly reports are kept. Take best day from the daily net profit, stored the same way. Both tiles stay. If the net worth records are wanted too, label them 'Biggest rise in net worth'.
- Test: Engine/app test: run the showcase past week 8 and expect records.bestWeek to be no greater than the highest e.reports(.week) group.pnl.netProfit. It fails today because of the valuation jump.

## 223. found in the code (more, clear)
Serious money fault: the fund manager amount is typed with a pound sign but handed to the engine as kroner. A British player who types 100,000 hands over 100,000 kr, about £7.4k, and the message says so ('£7.4k added'). Adding, taking out and hiring all do this, for every currency except kroner.
- Where: native/App/Ledger/Features/AirStay/MoneyPeopleActions.swift:21-26 (amountBinding), 341, 395, 362, 370, 430-432; native/Engine/Sources/Businesses/FinanceManager.swift:95-101
- Cause: The field shows cur.country.currencySymbol, but its number goes unchanged to addToFundManager, withdrawFromFundManager and hireFundManager, which take base money. cur.compact divides by the rate, so the text afterwards shows the smaller sum.
- Fix: Multiply the typed number by cur.rate before calling the engine and divide when showing it in the field. Test: typing 1,000 in a British game moves 1,000 x rate from the account and the message says £1,000.
- Test: 

## 276. found in the code (more, clear)
SERIOUS MONEY FAULT, fund manager: the amount the player types is never changed into the game's base money. In a pound game, typing 10,000 hands over 10,000 base units, which is about 740 pounds; the talk then says 'Hand me 740' and the fee figure and the 'Money handed over' card show the unconverted number again.
- Where: native/App/Ledger/Features/AirStay/MoneyPeopleActions.swift:21-25, 341, 362, 370, 395, 416, 429-432 and 268-271
- Cause: amountBinding stores the typed number as it is and it goes straight to hireFundManager, addToFundManager and withdrawFromFundManager, which work on state.cash in base money. The field carries the home currency's symbol. cur.compact(amount) divides by the rate, while MBChatFigure and MBChatOffer print the raw value.
- Fix: Multiply the typed number by cur.rate where it leaves the field, and divide by currency.rate at lines 268 and 270 (and give the offer its symbol). Test: in a country whose rate is not 1, typing 1,000 and tapping Add lowers the shown cash by 1,000.
- Test: 

## 224. found in the code (more, clear)
In the fund manager talk the text gives the sum in pounds, while the figure card and the offer card below show kroner numbers with a pound sign ('Fee a year', 'Money handed over').
- Where: native/App/Ledger/Features/AirStay/MoneyPeopleActions.swift:266-271
- Cause: The text uses currency.compact(amount), which divides by the rate; MBChatFigure and MBChatOffer get the undivided amount, and the chat cards only add the symbol.
- Fix: Pass amount / currency.rate and amount * fee / currency.rate, together with the fix above. Test: the offer amount equals the sum named in the text.
- Test: 

## 277. found in the code (more, clear)
Franchise talk: the entry fee on the 'Terms on the table' card is shown in base money without any currency sign, while the sentence above it gives the right converted amount.
- Where: native/App/Ledger/Features/Franchise/FranchiseBrandsView.swift:391, called from 395 and 399
- Cause: MBChatOffer(amount: fee) gets the engine's base amount with no division by the rate and no symbol. Line 41 formats the same t.fee with cur.compact, which divides.
- Fix: amount: fee / cur.rate, symbol: cur.country.currencySymbol. Test: the card's amount equals t.fee / rate.
- Test: 

