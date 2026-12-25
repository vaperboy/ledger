# Bank: one loan (phone-money-bank-loan)

Sheet: `phone-money-bank-loan.jpg` (2400 px wide, 15 phones, 3 per row, second round). Single phones: `s/*.png`.
Look: Bank navy top and white sheet, Schibsted Grotesk, the colours of `MBAppLook.bank` and `bankSheet`; header and bottom bar as on the newest phone apps.
Sources read: `Features/Bank/BankLoanDetail.swift`, `BankPartPay.swift`, `BankView.swift`, `BankParts.swift`, `MoneyTroublePage.swift`, `Contracts/ContractAgreement.swift`; engine `LoanFlow.swift`, `BankingInstalments.swift`.

## Where is it

## Where the loan opens from
- Its line in Loans.
- Repay on the account, when there is one loan.
- "Pay or pay off" on the signed contract of a building bought with a bank loan (`ContractAgreement.swift`, a sheet today).

Back and Done always return to the one the player came from.

## What sits in the ring and on the top line
| Loan | Ring | Top line | Sentence under the facts |
|---|---|---|---|
| Machine or vehicle loan | The thing it bought | Its name, "Coffee machine loan" | What it was for |
| Loan for a building (from its contract) | That building | Its name | What it was for |
| Start-up loan (1e, drawn) | The bank building | "Start-up loan" | "The bank lent you this to start your first business." |
| Secured loan (1f, drawn) | The bank building | "Secured loan" | What the bank can sell if you cannot pay |
| Loan against your collection | The bank building | "Loan against your collection" | The same, with the collection |
| Consumer loan | The bank building | "Consumer loan" | None |
| Tax loan | The bank building | "Tax loan" | That it paid your tax |

Before the first payment the ring is empty, the label says 0% and the line under the amount says "all the money you borrowed".

### 1. Loan (1, 1e, 1f, 1b, 1c, 1d)
| Today | In the picture |
|---|---|
| Percent repaid, ring | Ring at the top with "37% paid back" |
| Left of original amount | "You still owe 76 043 kr of the 120 000 kr you borrowed" |
| Yearly rate | Closed row "Details" says 6,4% a year; full line inside (1b) |
| Period and months left | Fact "22 months left to go"; "36 months, 22 left" in Details |
| Monthly payment, "This month's is paid" | Fact "3 672 kr each month"; in Details with "October is not paid yet" |
| Next payment | Fact "31 October"; with the year in Details |
| Lender, borrower, paid out into, arrangement fee | Details, as "Money lent by", "Borrowed by", "Money went to". The fee is called "Bank's start-up fee, already paid" and is left out when there was none |
| Pay off early, Pay back part | The two smaller buttons, always in the same place |
| Pay this month's payment | The main button, with the amount |
| "This month's payment is made" line | The green line in the main button's place (1d) |
| Repayment schedule, show and hide | Row "Payment plan": date, number in the whole loan ("15 of 36"), payment, balance left, and the note that the amounts follow the bank's rate (1c) |
| Paid seal | Phone "Paid" |
| "Nothing is left to schedule", "This loan is paid off." | One line in the same places; not drawn |

### 2. Pay this month (2, 2b)
| Today | In the picture |
|---|---|
| Your account | Last line, "In your account" |
| Left to pay | Top of the page, and "Left to pay after this" |
| Instalment amount | Title and button |
| Not taken again at month end, schedule kept | Under the button |
| Pay | Main button |
| Back | Arrow, top left (one step, to the loan) |
| "Not enough money" message after the tap | Shown before the tap: how much is missing is the title, the account is red, and what a missed payment does is said in plain words (2b). The pay button returns when the money is there; until then the main button is "Ways to get money" |

New here: how much of the payment goes to the loan and how much is interest. The engine already has both numbers (`instalment`).

### 3. Pay back part (3, 3b, 3c)
| Today | In the picture |
|---|---|
| One month's payment, Half, All | Three choices, each with its amount. Nothing is chosen beforehand |
| Typed amount | The field below them |
| You pay now | The same field, once an amount is in it |
| Left after, Balance | The two lines |
| Short | Title "You are 25 622 kr short", red frame, red account amount. The main button is "Choose 12 400 kr instead", which fills the field; then the pay button is back (3c) |
| Pay button, "Choose an amount" | Main button |
| Back | Arrow |

New here: "After this you pay about 1 836 kr a month". The engine re-works the monthly payment after a part payment (`repay`), but nothing on today's screen says so.

### 4. Pay off early (4, 4b, Paid)
| Today | In the picture |
|---|---|
| Balance | "Left of the loan" |
| Interest since last month end | "Interest since 30 September" |
| Total | "You pay today" |
| No early fee, interest saved, loan ends today | Under the button, and the green line with the amount saved |
| Account balance with Short | "In your account", red when short, with the missing amount as the title (4b) |
| Pay off button | Main button |
| Back | Arrow |
| Paid seal, then closes | Phone "Paid" |

New here: "Pay back part" is the main button when the money is short; the pay-off button returns when the account covers it (4b). The Paid page stays until "Done" is tapped (today it closes by itself).

The three "not enough money" pages (2b, 3c, 4b) share one form: "You are X kr short" as the title, the account in red, one button that helps, one line under it. All pages for 2, 3 and 4 have the loan's name under the title.

The three dots hold Help with the Bank and Send feedback, as in the Inbox.

## The sums
120 000 kr over 36 months at 6,4%: 3 672 kr a month, 76 043 kr left after 14 payments. October: 406 kr interest and 3 266 kr off the loan (shown amounts are rounded), 72 777 kr left. Interest for 27 of 31 days: 353 kr. Saved by paying it all today: 4 398 kr, shown as about 4 400 kr. The account is the 1 209 565 kr of the other sheets; the "not enough money" phones use a poorer player.

Start-up loan: 150 000 kr over 60 months at 8,5% (Norway's start loan and bank rate in the game), 3 077 kr a month. The game can raise the amount. Secured loan: 600 000 kr over 60 months at 6,4%, 33 paid: 11 712 kr a month, 293 773 kr left (51% paid back). The paid Start-up loan is a later day in another game.

## Needs code when built
- "Ways to get money" opens the Bank's existing Money page (`MoneyTroublePage`, "Ways out"). Today that page is empty ("You are not short of money") unless the whole account is in trouble; it must also list the ways for a player who is only short for one payment.
- The payment plan rows are numbered from 1 by `loanSchedule`; "15 of 36" needs the payments already made added.
- The sentence under the facts needs what the loan was for or its security; both are on the loan or its asset, but not in `LoanDetailSummary`.

## Invented for the pictures
- The loan's name "Coffee machine loan" and the machine's picture in the ring. Today such a loan is called "Machine finance: ...", the others keep their names. The building in Storgata 12 is an example.
- The amounts, the 720 kr fee, and the borrower's name (Amara Nilsen, from the other sheets).
- The gold Paid seal is drawn for this sheet; the game today shows a small gold pill.

## Found in the code while reading (not changed)
- Pay back part, All: the page shows only the balance, but `Banking.repay` also takes the interest since the last month end. "You pay now" is then too low, and a player with just enough for the balance is refused after the tap. The picture shows "All + interest, 76 396 kr".
- `Paid out into` is always "Your account", because there is one account.

## Pictures I wished existed
- A Paid seal in the game's own painted style (gold, blank middle for the word).
- A square picture of the bank building in its street, 600 px or more. The one used is the game's own bank (`building.trade.bank`, 270 x 392) set on a plain evening sky.
- The coffee machine larger than 320 px, for the big ring on the Paid page.

## Questions
1. Secured loan: what is in the ring?
   A: the bank building, like the other bank loans (as drawn, advised). B: the building or machine the bank can sell.
2. What is a loan called?
   A: what it paid for, "Coffee machine loan" (as drawn, advised). B: the kind, "Machine finance", as today. C: you name it when you sign.

Settled in this round: the bank building stands for every loan that bought no single thing, and the Paid page waits for Done.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
