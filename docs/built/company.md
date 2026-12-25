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


## The 24 December pictures (D121, D122): Today, Manage, Results

| Picture (company-pages-1) | State |
|---|---|
| 1 Today | built: banner and logo, month figure, one sentence, one action, customers by hour. The label says "Last 30 days", which is what the books give |
| 2 Manage | built: manager row and tiles Team, Menu and prices, Stock, Suppliers, Equipment, Marketing, Customers, More. Trades with other tools keep their tiles before More |
| 3 Results | built: profit of the last 30 days, its line, Sales, Pay, Goods, Rent and power, Other costs and tax (so it adds up), then the earlier results below |

Test `CompanyTodayTests.testTheMonthAddsUpAndMatchesResults`.

This replaces the Today and Manage rows of the first stage above: Today no longer has the "Came in / Went out" card, the price and supply rows, the manager row or a More line. Prices and supplies open from Manage; Today points at them only through its one action. Manage no longer has the sentence and Order card.

The other pictures of the three sheets are in `company-24dec-pages.md` and `company-24dec-trades.md`.

### OLDER_MOCKUPS "company"
| Item | State |
|---|---|
| company-pages-1.jpg 1 Today | done |
| company-pages-1.jpg 2 Manage | done |
| company-pages-2.jpg 21 Settings, 23 Close for good | see company-24dec-pages.md |
| group-strategy 2 and 6, hiring "Get it ready", thirteen-screens 12 Abroad | not done here; Abroad see company-24dec-pages.md |

## Second stage (D118)
`company-moments.md` and `company-places.md`.

## Fault packages (company-overview-phone, trade-figures-team)
| Faults | State |
|---|---|
| 31, 58 | done, `testAQuestionIsNotSignedByTheCompanyItself` |
| 59, 264 | done, `testProfitBarsAreNamedByWeekday` |
| 61 | done, `testTheTeamCountMatchesTheWorriedFaces` |
| 76 | done, `testACompanyWithNoTradingDayDoesNotTalkAboutTheFirstWeek` (written after the fix) |
| 77, 183, 243, 265 | the row, badge or headline they were about is gone |
| 22, 26, 64, 131, 27, 28, 48, 43, 46, 229, 280, 56, 188, 263, 63, 130, 57, 65 | engine, `CountedOneWayTests`; `next-build` fixed several the same way and its version was kept |
| 29, 30, 189, 270, 234, 33, 50, 52, 13, 43, 122 | app, `PlainCountsTests` (never seen failing; not run) |
| 128 | done, no test |
| 171 trade name plate | not done |
| 188, day labels in `CompanyChrome.swift` | weekday labels done with fault 59; size not checked |
| 25, 60, 66, 70, 78, 79, 80 | staff pages, not mine |

Fault 57 changes an older rule (23 December): a one-off cost large enough to make the last 30 days a loss now reads "Tight". The owner has not been asked.

## Walk through the game (mac-map CLICKER.md)
| Finding | State |
|---|---|
| 4 edge swipe moves the slider | done, `ClickerCompanyTests` (joined with `next-build`'s edge rule) |
| 9 Jobs and offers empty, white bar | signed out: says so, sign in buttons, company colours |
| 10 American court, two "Beer and wine" | done, `LicenceFactsTests` |
| 11 counts disagree | done, `LicenceFactsTests` |

## Not compiled, not run
No Swift in `native/App` was compiled and no app test or UI tour was run. Engine suites were run by name, not all of them. `ClockScanTests` fails on `Features/Homes/HomeSalePage.swift`, which is not a company file. Helpers reported other suites already failing before their changes: SaveVersionTests, SpecialModelMoneyTests, ReportsTests, GoldenSaveGeneratorTests, MoneyLiteralLintTests, DeterminismSavesDatesTests, StoreGrowthTests, GovernmentNamesTests, MissionPaceTests, StoreOldSaveTests.

## Player walk (CLICKER.md and WAY_BACK.md), by number
| Fault | State |
|---|---|
| 12 American court, two licences "Unlocks beer and wine" | fixed: the page shows a contract picture, not a court; licences needed together say so (`LicenceFactsTests`) |
| 13 licence counts disagree | fixed: tile, Settings and page count with `GameEngine.licenceCount` (`LicenceFactsTests`) |
| Way back: Manage, Customers goes to Home | fixed: `CompanyDetailView.stepTarget` (`testBackFromCustomersOpenedInManageReturnsToManage`, app test, not run; not reproduced on a simulator) |

## Not done (stopped, low usage)
- One way in (D122, D123, `docs/qa/ONE_WAY_IN.md` "company"): no row is applied. The duplicate pages and second ways in are still there. Owner rows (owners and dividends, sell, close for good, manager's authority) stay on the company page at every level, also after Group opens, so nothing is out of reach. The test at levels 1, 6, 7 and 20 is not written.
- Company look opens from the brush only (D122, D123); the drawn Settings row shows only for a closed company, which has no brush.
- Expand abroad: no head-office country desk can be set up.
- The second-stage places screens stay with `next-build`'s page.
- Nothing was compiled on a Mac.
- Jobs, Bid and Development (24 December pictures 12 to 14) are not reworked. The other trade pages are in `company-24dec-trades.md`.
