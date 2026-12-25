# Money part: bank, insurance, records, invest, auctions, group, partners

Branch `claude/w-m-money`. The app was not compiled (no Mac). App and UI tests were not run. Engine tests ran on Linux for the suites listed below.

## Screens from the approved sheets
| Screen | State |
|---|---|
| Loan (all kinds), details, payment plan, month paid | Built (`BankLoanDetail.swift`) |
| Pay this month and short | Built |
| Pay back part, half, short | Built |
| Pay off early and short | Built |
| Paid page, waits for Done | Built |
| Group first page: one company, two, none | Built: company tile beside the empty plot, words under it |
| Group "More" page | Built, without the painted trophy card |
| Group name, name problem, name empty | Built in the existing sheet, plaque is a plain card, not painted brass |
| Group vote and friend pages ("Shared with friends", friend invitations with Answer) | Not built |
| Boardroom (alone, invited, locked, three) | Not built |
| Owners (alone, more, offer) | Not built |
| Offer and pick an answer | Not built |
| Meeting result and nothing left | Not built |

## Differences from the loan pictures, and why
- "Interest since the last month end" instead of a date: the payoff quote carries no date.
- Payment plan shows "You pay, left after" in one column, not three.
- The plan note and the sentence under the facts do not name the city of a building: a secured loan does not carry it.
- The ring shows the bought machine only when a picture exists under its name; else the bank building.
- No three-dot menu on the loan page.
- "about X" saved is worked from the plan at today's rate.

## Differences from the group pictures
- Results row keeps "in 30 days" (not "this month") so it shows the same period as the company pages.
- The More row says "Companies, partners, giving" or "Chain, goals, partners and more", without counting.

## Fault packages
- bank-insurance-records: tests in `MoneyPageFaultsTests`, `AtlasWordsTests`, `NavigationBackPhoneTests`. Not added: the Atlas line "Your insurer, your lawyer and computer safety".
- invest-auctions-rentals: 99/126/112 small chart, 109 index fund timing (`IndexFundTimingTests`), 237 ticker "today", 110 empty Invest page, 111 market codes and the bank's made-up name, 113 raw materials section, 125 first-step chart, 200/273 no funds, 201 labels, 236 bar fade, 114 vault picture, 129 auctions not loaded, 148 rarity filter, 274 cash pill: see `InvestFaultsTests`. 198 and 271 are AirStay faults for the phone builder. Most app tests here read the source, so they show the change is there, not how it looks.
- group-places-partners: `GroupFaultsTests`, `SeatedTradesTests`, `PaybackPeriodTests` (23/250/186: payback and the monthly figure both use the last 30 days). 36 was already fixed.
- One company in two currencies and `CLICKER_DESIGNS.md` money items: trade and city shown in the Companies list. `OWNER_SHOTS_LEFT.md` has nothing for this part.
- Small edit in `ManagerPage.swift` (typed amounts) belongs to the people builder's area.

## Places most likely to fail to compile
- `BankLoanDetail.swift` (rewritten): `BankPage`, `MBFigureGrid`, `MBConfirmButton`, `ArtImage`, `MBSeal` call shapes.
- `GroupHome.swift` `tiles`, `addPlot`, `GroupMorePage`.
- `ContractAgreement.swift` `navigationDestination` for the loan.
- `MarketInvest.swift` empty state, `AuctionsApp.swift` new small types.

## Not checked
How any page looks; large text; iPhone 17e and 18 Pro Max widths; edge swipes on a device; UI tests changed for the new "More" row and loan tiles.

## Engine tests (Linux)
Run filtered: the new money suites and those matching LoanFlow, MoneyTrouble, Milestone, Bank, PlayerMarket, GroupEntit, Exchange, DayPayoff. 266 tests; all pass except two that fail the same way on `claude/next-build` without this branch: `SpecialModelMoneyTests.testBankYear` and `FailureAndGrowthTests.testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed`. The one failure caused here (`PlayerMarketBuyTests`, goods on the money move) is fixed and passes. The full engine suite was not run.
