# Company pages

Not checked: the app was not compiled and no app test or UI tour was run (no Mac here). Engine tests named below ran on Linux and passed.

## First stage: the approved `company` pictures

| Screen | State |
|---|---|
| today, today-kaffe | built (`CompanyToday.swift`) |
| manage | built |
| more-company | built (`CompanySettingsScreen.swift`, route `companySettings`) |
| lessons | built (`CompanySales.swift`, `CompanyOfferedItems.swift`); the word follows the trade: menu, lessons, rooms, services, products |
| price, price-changed | built (`ItemPriceSheet.swift`) |
| price-parts | built as a receipt (`Design/Components/PriceSlip.swift`) |
| cup | built with the existing cup for food and drink trades |
| more-price | built; "A sale" and "Local or imported" are their own pages |

One rule for the week's money: `GameEngine.companyWeek` reads the same last seven days as Home, Results and Group. Test `CompanyTodayTests.testEveryTradeShowsTheSameWeekMoneyAsResultsOnEveryDay` (cafe, kiosk, bakery, cleaning, tutor, hotel, farm).

### Differs from the pictures, and why
- The bar keeps the tab the page was opened from (coordinator ruling and the testers' finding), not always Group.
- The brush is the existing edit symbol; there is no brush symbol.
- Manage keeps a Stock tile where a company has stock but no suppliers page.
- Today also shows the manager's row, "Today so far" and the trade's live gauge (testers' finding).
- With a manager, no page says to order goods.
- "Let Piotr decide" is a row "What Piotr may decide" that opens the manager page.
- More shows the current company and one other; "All N companies" opens Group.
- "Find Local or imported" sits on "What is in the price", not on More.
- Verdict, sales need and "who say yes" use only engine numbers; the invented names in the pictures are not used.
- The open and close movement is left to the motion builder.

### Behind "More" or moved, not in the notes
- Company More: Needs you (when more than one), contracts, joint venture partners, software, board meetings (inside Name and owners).
- Lessons More: the seven day sales card, discounts, marketing, sale extras, outside help.
- Price More: quick Cheap/Fair/Premium for one item and the demand curve.
- Results: day bars, customers by hour and the live gauge.
- Customers page: complaints.

### Testers' findings (CLICKER_DESIGNS, company and motion)
| Finding | State |
|---|---|
| One Today page with action card, money bars, rows and More | done |
| No Order or "runs out" with a manager | done, `testAManagedCompanyHasNoShortageToOrder` |
| Company cards bury Grow and Settings | done, `testMoreShowsAtMostTwoCompanyCards` |
| Board meetings shortcut | done, not tested |
| One name for firing, and the manager level row | level row done; the words on the manager page belong to the people builder |
| Lit tab follows where you came from | done, `testACompanyPageKeepsTheTabItWasOpenedFrom` |
| Manage, Customers, Back | returns to Manage (`CompanyDetailView.stepTarget`, from `w-o-company-pages`), `testBackFromCustomersOpenedInManageReturnsToManage`; not reproduced on a simulator |
| Fault 180, near-black box | done: `CompanySlot` uses the palette's well |

### Where a compile error is most likely
`CompanyToday.swift`, `ItemPriceSheet.swift`, `ItemPricePages.swift`, `CompanySales.swift`, `CompanySettingsScreen.swift`, `CompanyDetailView.swift`, `Design/Components/{MBMore,PriceSlip}.swift`, `LedgerTests/CompanyTodayPagesTests.swift`.

UI tours that used the old header buttons, the Sales part switcher or the old price page will need new steps.
