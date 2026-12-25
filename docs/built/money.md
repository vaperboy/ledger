# Money part: bank, insurance, records, invest, auctions, group, partners

Branch `claude/w-m-money`. The app was not compiled (no Mac). App and UI tests were not run. Engine tests ran on Linux for the suites listed below.

## Screens from the approved sheets
D121: a page drawn on 24 Dec (group-pages-1 and -2) keeps that layout. The 25 Dec pictures were used for the states 24 Dec does not draw.

| Screen | State |
|---|---|
| Loan, details, payment plan, pay this month, part, early, paid | Built (`BankLoanDetail.swift`); second-reader points on ring, pills, totals, columns and the new monthly amount fixed |
| Group first page: one, two, none | Built; one company shows trade and city, none says "No company right now" |
| Group "More" | Built, without the painted trophy card |
| Group name, problem, empty | Built as a page with a back arrow and a brass plate |
| Shared with friends, friends waiting | Built on Group (`PartnerSharesSection`, decisions part) |
| Boardroom alone, invited, locked | Built (`GroupBoardStates.swift`) on the painting `moment.board`; seats are round faces, not painted people |
| Boardroom with nothing waiting, its More page | Built; with decisions waiting the 24 Dec page stays |
| Owners alone, shared, More, offer bar | Built (`CompanyOwnership.swift`); the titled "Owners and sales" page is removed |
| Offer and pick an answer | Built (`OwnerOfferPage`) |
| Meeting result, nothing left | Built (`BoardResultPage`) |

## Differences from the loan pictures, and why
- "Interest since the last month end" without a date: the payoff quote carries none.
- The plan note does not name the city of a building, and a loan for a building shows the bank in the ring: a secured loan carries no building.
- No three-dot menu on the loan page: there is nothing to put in it.
- The facts grid keeps label above value (the shared grid).

## Differences from the group and owner pictures
- Results rows keep the last 30 days, the period the company pages use.
- The empty plot is a field picture; there is no painted empty plot in the game.
- Offer answers carry their own words only: no second line under each, because a message has none.
- On the shared Owners tab the buy-out rows stay on the tab (24 Dec draws them there).
- Brand still lists offers and hosting (ONE_WAY_IN row 210 not done).

## Fault packages
- bank-insurance-records: tests in `MoneyPageFaultsTests`, `AtlasWordsTests`, `NavigationBackPhoneTests`. Not added: the Atlas line "Your insurer, your lawyer and computer safety".
- invest-auctions-rentals: 99/126/112 small chart, 109 index fund timing (`IndexFundTimingTests`), 237 ticker "today", 110 empty Invest page, 111 market codes and the bank's made-up name, 113 raw materials section, 125 first-step chart, 200/273 no funds, 201 labels, 236 bar fade, 114 vault picture, 129 auctions not loaded, 148 rarity filter, 274 cash pill: see `InvestFaultsTests`. 198 and 271 are AirStay faults for the phone builder. Most app tests here read the source, so they show the change is there, not how it looks.
- group-places-partners: `GroupFaultsTests`, `SeatedTradesTests`, `PaybackPeriodTests` (23/250/186: payback and the monthly figure both use the last 30 days). 36 was already fixed.
- One company in two currencies and `CLICKER_DESIGNS.md` money items: trade and city shown in the Companies list. `OWNER_SHOTS_LEFT.md` has nothing for this part.
- Small edit in `ManagerPage.swift` (typed amounts) belongs to the people builder's area.

## Places most likely to fail to compile
- `GroupBoardStates.swift` (new), `CompanyOwnership.swift` (`OwnershipMorePage`, `OwnerOfferPage`), `BankLoanDetail.swift` hero and plan.
- `BankLoanDetail.swift` (rewritten): `BankPage`, `MBFigureGrid`, `MBConfirmButton`, `ArtImage`, `MBSeal` call shapes.
- `GroupHome.swift` `tiles`, `addPlot`, `GroupMorePage`.
- `ContractAgreement.swift` `navigationDestination` for the loan.
- `MarketInvest.swift` empty state, `AuctionsApp.swift` new small types.

## Not checked
How any page looks; large text; iPhone 17e and 18 Pro Max widths; edge swipes on a device; UI tests changed for the new "More" row and loan tiles.

## Engine tests (Linux)
Run filtered: the new money suites and those matching LoanFlow, MoneyTrouble, Milestone, Bank, PlayerMarket, GroupEntit, Exchange, DayPayoff. 266 tests; all pass except two that fail the same way on `claude/next-build` without this branch: `SpecialModelMoneyTests.testBankYear` and `FailureAndGrowthTests.testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed`. The one failure caused here (`PlayerMarketBuyTests`, goods on the money move) is fixed and passes. The full engine suite was not run.
