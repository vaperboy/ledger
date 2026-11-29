# Company shell: polish map

Slice: Home company list, the company page shell (header, tabs, pager), its Overview / Manage / Sales / Stats tabs, Manage sub-pages, settings, customise, rename, close, and the route/zoom plumbing. Also two shared kits (`Design/OverviewKit.swift`, `Design/StructureKit.swift`) that turn out not to be used on the company page at all.

All paths relative to `native/App/Ledger`.

## Overview

**Structure.** Home (`CompaniesView`) lists live companies as rows (phone) or a 10-column `Grid` (iPad). Tapping a row pushes `.company(id)` → `CompanyDetailView`.

The company page is one `appScreen` header (title is the company name, subtitle is "trade · city · run by …", trailing a health chip and a gold wrench), with a `SegmentedPill` tab bar over a `SegmentPager` (a paged `TabView`, swipeable). Tabs are computed in `CompanyDetailView.tabs` (`CompanyDetailView.swift:213`):

| Tab | Content | Second level |
|---|---|---|
| Overview | `CompanyOverview`: Worth hero, `CompanyMainChart`, six `FigureRow` figures, `FixFirstCard` or "Nothing needs you here"; plus JV card and software section when they apply | none |
| Team | `CompanyTeam` (outside this slice) | — |
| Manage | `CompanyOperations`: How busy hero and demand chart, "Run the place" rows (Stock, Suppliers, Licences, Properties, Equipment, then leaf pages), complaints, hold-to-close | rows push `.ops(id, part)` routes: Suppliers, Licences, Properties, Equipment; Stock opens a center sheet |
| Sales | `CompanySales`: Sales-last-week hero, product list (or the car yard / dealer section), add-ons, marketing row | a Sales/Projects pill for project-family trades |
| Stats | Finances/Customers pill. Finances: payment stress, costs donut, result, Owed, supplier records, Company settings row, company record, labour card, "More for this business: Book". Customers: rating, histogram, who buys, key accounts, contracts | Company settings pushes `MoneyPageDestination`; Book pushes `CompanySectionScreen` |

Depth is Home → company → tab → sub-pill → pushed page → center sheet → confirm popup. That is up to six layers, for example Stats → Finances → Company settings → Close for a while → confirm.

Clubs get only Overview, Manage (as `CompanyClub`) and Stats. A company in setup skips the tabs and shows `CompanySetupScreen` alone.

**Does a bakery feel different from a software firm or a car dealer?** Barely. Every trade gets the same chrome, the same "Worth" hero, the same cash chart, the same six figures (a bank or fund still shows "Customers served", `CompanyOverview.swift:261`), the same Manage list and the same Stats stack. The only trade-specific parts are these:
- On the Sales tab, used-car and car dealers get `UsedCarYardSection` / `CarDealerSection` instead of `ItemsList`, and car repair gets an inventory section (`CompanySales.swift:48-60`).
- Manage gains Properties (rentals), Licences, Equipment, and leaf rows for Plant, Fish and Club. All of them use the same `Glyph.opsBox`, so Plant, Fish and Club look identical (`CompanySectionScreen.swift:69`).
- Overview adds a software section and a joint-venture card when those apply.
- The visual identity comes from a cosmetic backdrop (`LookKit.companyBackdrop`) and the logo or trade thumbnail on the Home row. The company page header has no trade art, colour or icon. A bakery and an IT consultancy with the same banner render pixel-identical except for their numbers and the product list.

**How it feels today.** It reads as a well-kept finance dashboard: label/value rows, hairlines, pills, Swift Charts with default styling, and text toasts. Motion is limited to these:
- the pager slide;
- numeric content transitions on the hero (`RollingMoney`: a green/red flash, `HeldValue.swift:32`);
- one `.opacity` transition on Home rows;
- a linear fill on the hold-to-close button.

There are no sounds anywhere in the slice. The iOS 18 zoom transition from a Home row into the company exists but is switched off: `ZoomSwitch.on` reads a `UserDefaults` key that nothing ever sets (`CompanyRouteDestinations.swift:76`).

---

## Surfaces

### 1. CompaniesView (Home, company list)
- **File:** `Features/Companies/CompaniesView.swift:8`. **Kind:** screen (root of the Company tab stack).
- **Reach / do:** the app's main tab. The player sees `HomeSummary` (outside this slice) with a "Companies" block, sorts (iPad), taps "Start a company", "All N", or a row.
- **Looks:** the navigation bar is hidden (`:54`). There is a "COMPANIES" caps label with tertiary buttons on the right. The phone shows up to 5 rows separated by hairlines (`:78`); the iPad shows a full `CompanyTable`. `NextDayDock` sits bottom-right and `AdGoldBubble` bottom-left as overlays (`:36-43`). There is no art beyond 28pt trade thumbnails or logos per row.
- **Motion / feedback:**
  - `Haptics.tap` on Start (`:109`), All (`:116`) and each row (`:150`).
  - Rows have `.transition(.opacity)` (`:154`) and `.animation(Motion.quick, value: ids)` (`:157`) for reordering.
  - `zoomSource` on each row (`:327`) is dead behind the flag.
  - No sound.
- **States:** empty uses `EmptyState` "No companies yet" with a "Choose a trade" button (`:99`). There is no loading state; while the engine is nil the `Group` renders nothing. There is no first-time treatment beyond the coach anchor on row 0 (`:153`).
- **Why it reads as web:** a list of text rows with dot plus status word and a "+£x this week" column, like a mail inbox. Companies are not shown as places.
- **Signature moment:** after Next Day, each row's weekly profit counts up in sequence down the list, and a struggling company's row gets a red lamp that flickers on, like a shop sign.
- **Performance:**
  - Sort `.worth` calls `CompanySale.estimatedValue` inside the comparator, O(n log n) valuations (`:168-170`).
  - Sorting runs every body pass on memoised rows (`:24`).
  - A `GeometryReader` background measures safe-area insets and writes `@State` on change (`:46-50`); this is a layout-feedback hack around a missing-insets bug.
  - The phone path wraps the whole page in a `GeometryReader` (`:76`).
- **Effort:** M.

### 2. CompanyRow
- **File:** `CompaniesView.swift:285`. **Kind:** component.
- **Looks:** 28pt thumbnail, name (with a warning glyph if urgent), a 6pt dot and status word in the health tint, a right-aligned signed weekly profit with "this week" under it, and a chevron. It is 48pt tall.
- **Motion:** none of its own; there is a numeric figure but no `contentTransition`, so the weekly profit snaps.
- **States:** "–" when there is no weekly report yet; there is no "new" badge.
- **Web-ness:** a table cell.
- **Signature moment:** a tiny shopfront chip per trade with its lights on or off for open or closed; the profit figure rolls on day change.
- **Performance:** `store.memo("homeWeekProfit")` is called per row but memoised. `engine.companyLogoID` is called twice per row (`:303`).
- **Effort:** S.

### 3. CompanyTable (iPad)
- **File:** `CompaniesView.swift:208`. **Kind:** component.
- **Looks:** a spreadsheet `Grid` with 10 headers (Company, Status, Revenue 12 mo, … Limited by) and hairlines. This is literally a spreadsheet.
- **Motion:** `Haptics.tap` (`:224`) only. There are no row transitions; the row reorder animation in `CompaniesView` applies only to the phone `LazyVStack`.
- **Performance:**
  - The `Grid` is non-lazy.
  - `estimatedValue`, `RunBy.name` (which calls `decisionChain`) and `RunwayText` are computed per row per render (`:239-243`).
  - With many companies this is the heaviest Home path.
- **Signature moment:** a sortable "boardroom ledger" where the header you sort by underlines in gold and the rows physically shuffle.
- **Effort:** M.

### 4. AllCompaniesList
- **File:** `CompaniesView.swift:186`. **Kind:** sheet (`centerSheet .tallBleed`, `:27`).
- **Reach:** "All N" on the phone. It is the same `CompanyRow`s in a `LazyVStack`. On selection it dismisses and then pushes.
- **Motion:** `Haptics.tap` (`:196`) and the center-sheet default.
- **States:** no sort control here (the sort menu exists only on iPad) and no search.
- **Signature moment:** the sheet opens as a fanned deck of company cards.
- **Effort:** S.

### 5. CompanyDetailView (company page shell)
- **File:** `Features/Companies/CompanyDetailView.swift:40`. **Kind:** screen.
- **Reach:** a Home row, a notification, or `store.openCompany`. The player switches tabs by tapping the pill or swiping the pager.
- **Looks:**
  - The `appScreen` header has the company name as title and a long dot-joined subtitle: trade, city, "Store of X", "Run by Y" (`:86`).
  - Trailing: `HealthChip` and a 40pt black circle with a gold wrench (`CompanyCustomise.swift:13`).
  - Under the header, `CompanySwitcherBar` (a "Your group · N companies" menu) is inserted as a top safe-area inset (`CompanyRouteDestinations.swift:125`).
  - Then the `SegmentedPill` tab bar, which falls back to a horizontal scroll if it does not fit (`:107-119`).
  - Content is capped at 1100 wide.
  - The banner backdrop is the only art.
- **Motion / feedback:**
  - Pager: `TabView(.page)` with `.animation(Motion.quick, value: selection)` (`SegmentPager.swift:24-35`).
  - Tab taps: `Haptics.choose` (`SystemKit.swift:377`).
  - The selected pill background snaps to the new segment; there is no sliding thumb or `matchedGeometryEffect`.
  - Programmatic tab jumps use `Motion.animate(Motion.quickAnimation)` (`:117`, `:128`, `:130`, `:171`).
  - No sound. No entrance animation for the page; it relies on the system push because zoom is off.
- **States:**
  - Setup branch (`:57`) shows the setup screen.
  - A deleted company gets `EmptyState` "This company no longer exists" (`:94`).
  - Closed, sold and bust companies only change the chip. There is no visual "shuttered" treatment of the page.
  - No loading state.
  - First time: coach anchors `companyTabs` and `companyPage` (`:70`, `:84`) and an auto-jump to Sales during the tutorial (`:187`).
- **Web-ness:** a tab strip of words over scrolling cards, which is a SaaS settings layout. The header is identical for every trade.
- **Signature moment:** a per-trade header diorama (bakery awning with oven glow, software office monitors, dealer forecourt with bunting) that reacts to state: lights off when closed, a queue outside when at capacity. The tab indicator slides under it as one continuous piece.
- **Performance:**
  - `e.companyHealth(co)` is called unmemoised for the header chip on every body pass (`:88`), while Overview memoises the same value.
  - `availableSections` (which calls `tradeInfo`) runs in `tabs()`, `content()` per tab and `CompanyMorePages`.
  - The paged `TabView` instantiates neighbouring pages, so Overview, Manage, Sales and Stats bodies can all evaluate on every store publish. Each runs several engine queries (see the per-tab notes).
  - `navigationDestination(isPresented:)` is attached inside pager pages and scroll views (`CompanyMoney.swift:25`, `CompanySales.swift:44-45`) and inside the header button (`CompanyCustomise.swift:25`). This placement is fragile and may log "ignored" warnings.
  - The `opsPage` binding is a sentinel hack: `get` always returns `.setup`, labelled "Operations" (`:99-101`, `CompanyOperations.swift:9`).
- **Effort:** L.

### 6. CompanyOverview (Overview tab)
- **File:** `Features/Companies/CompanyOverview.swift:199`. **Kind:** tab.
- **Do:** read the state of the company and act on the top issue.
- **Looks:**
  - The `CompanyHero` "WORTH" label, then a 42pt serif figure, then "What you could sell it for" (`:243-248`).
  - Below it, the chart, then a 3-column `FigureRow` with six figures (`:251-264`), then `FixFirstCard` or an all-clear line ("Nothing needs you here.", `:277`).
  - Spacing is `xxl`, which leaves a lot of air with nothing in it.
- **Motion:**
  - `RollingMoney` on Worth: numeric text plus a colour flash (`:51`, `HeldValue.swift:57-62`), and a `StockArrow` if there is a gain (not passed here, so never shown).
  - `go()` and `goMoney()` call `Haptics.choose` (`:230`, `:241`).
- **States:**
  - Before the first month closes, the chart says "The graph appears once a month has closed." (`CompanyMainChart.swift:63`), which is a bare grey line.
  - Closed or open companies show figures. Sold or bust companies show only the hero.
  - There is no celebratory first-profit state.
- **Web-ness:** a hero number, a chart and a stats grid: a Stripe dashboard.
- **Signature moment:** Worth shown as a hanging price tag on the shop door that swings and re-inks when the valuation moves after a day.
- **Performance:** each body pass does the following:
  - `operationsFigures`;
  - `CompanySale.estimatedValue`;
  - a full `engine.state.inbox.filter` (`:304`);
  - a staff scan;
  - `teamOverview()` as a fallback (`:287`), which is a whole-game team pass if `teamOverviewNow` is nil;
  - `openingChecklist`;
  - a `loans.contains` scan (`:309`).
- **Effort:** M.

### 7. CompanyHero
- **File:** `CompanyOverview.swift:10`. **Kind:** component, used by Overview, Sales, Performance, Customers and Setup.
- **Looks:** a caps label, a serif display figure, an optional 88×36 sparkline, a context line or `ChangeNote`.
- **Motion:** `RollingMoney` when `live` and `liveFormat` are set (`:51`); otherwise `moneyFlash` numeric text (`:65`). The Sales hero passes `live` without `liveFormat`, so it gets plain `moneyFlash`.
- **Gaps:** the same hero shape on four tabs makes them look the same. Its numbers never relate to a physical object.
- **Signature moment:** see the per-tab entries; the component should accept a trade/fiction "prop" slot.
- **Effort:** S (component), with the payoff landing in the tabs.

### 8. FixFirstCard
- **File:** `CompanyOverview.swift:119`. **Kind:** component (the main call to action on Overview).
- **Looks:** a raised rounded card with a tinted caps "FIX THIS FIRST", a large glyph, title and subtitle, a full-width primary button, then "N more need you" expanding to `LedgerRow`s.
- **Motion:**
  - `Haptics.tap` on the primary button (`:137`).
  - `Haptics.choose` and `Motion.animate` on expand (`:142-143`). The rows appear with the default fade only.
  - When an issue is resolved the card simply re-renders with the next issue; there is no exit.
- **States:** hidden when there are no issues. Issue ordering is hand-built in `issues()` (`:290-327`).
- **Web-ness:** an alert banner with a button.
- **Signature moment:** a red memo slip pinned to a corkboard. Fixing it stamps "DONE", it peels away, and the next memo slides up from the stack.
- **Effort:** M.

### 9. CompanyMainChart
- **File:** `Features/Companies/CompanyMainChart.swift:6`. **Kind:** component.
- **Looks:**
  - A metric pill (Revenue/Profit/Cash, defaulting to Cash), then a caption "£x up £y over 1 year", then a 160pt area+line Swift Chart with a trailing axis, a dashed zero rule and no X axis, then a span pill.
  - There are two pills stacked around one chart.
- **Motion:** none explicit. Switching metric or span replaces the marks with no `withAnimation`, so the chart jumps.
- **States:**
  - Fewer than 2 points gives the plain grey sentence (`:63`).
  - The caption claims "over 1 year" even when only 3 months exist, because `suffix` silently shortens (`:85`). That is misleading.
- **Web-ness:** a default Swift Charts look, a pill-under-chart range switch, and no axis dates.
- **Signature moment:** the line draws itself left to right with the latest month's dot landing with a coin "tink". Cash below zero floods the area red under the zero rule.
- **Performance:** fine (≤24 points).
- **Effort:** S.

### 10. CompanyOperations (Manage tab)
- **File:** `Features/Companies/CompanyOperations.swift:33`. **Kind:** tab.
- **Do:** check how busy the company is; open Stock, Suppliers, Licences, Properties, Equipment and the leaf pages; answer complaints; close the company (`CompanyDetailView.swift:138-143`).
- **Looks:**
  - The `CompanyPerformance` hero and chart.
  - A "RUN THE PLACE" `PageGroup` of `LedgerRow`s with small glyphs and right values ("Balanced", "3 of 4 held", "2 missing").
  - Complaint cards, then a red outlined hold button at the bottom.
- **Motion:** none in the file beyond `LedgerRow` internals and the center sheet.
- **States:**
  - Licences, Properties and Equipment rows hide when they do not apply.
  - The Stock subtitle is empty when there is no stock.
  - No empty state if a trade has only Stock and Suppliers (it shows two rows).
- **Web-ness:** a settings list. "Equipment" uses the generic settings gear (`:94`).
- **Signature moment:** "Run the place" as a floor plan or back-office board where each row is a physical station (stock shelf, supplier van, licence frame, machines) with a status light.
- **Performance:**
  - `licences`, `propertyPortfolio`, `equipmentRelevance`, `equipmentNeeds` and `ownedEquipment` (reduced) are all computed in body (`:51-93`).
  - `equipmentRelevance` is evaluated in `equipmentApplies` and again via `equipmentRow`.
- **Effort:** M.

### 11. CompanyPerformance and DemandCapacityChart
- **Files:** `Features/Companies/CompanyPerformance.swift:7`, `CompanyOperations.swift:100`. **Kind:** component.
- **Looks:** the hero "HOW BUSY 87%" with the hint "100% means fully booked. …" and a sparkline. Then an 84pt `ChartFrame` with bars for demand (gold accent when above capacity) and a dashed capacity line, plus an explanatory caption, because the chart needs a legend sentence to be read.
- **Motion:** none.
- **States:** "–" and "Shows after the first trading week" before trading starts; "None" in red when trading has stopped.
- **Web-ness:** a bar chart explained in prose.
- **Signature moment:** a capacity gauge, or a row of customer silhouettes filling seats or slots. The ones over capacity turn grey and walk off-screen. This shows lost demand instead of describing it.
- **Performance:** `operationsFigures` is also called in Overview and the Sales hero, three times per page build.
- **Effort:** M.

### 12. OpsSettingSheet (Stock)
- **File:** `Features/Companies/CompanyOperationsSheets.swift:42`. **Kind:** sheet (`centerSheet .medium`, `CompanyOperations.swift:47`).
- **Do:** pick Lean, Balanced or Generous.
- **Looks:** a `PeopleSheet` titled "Stock", a "STOCK" caps label repeating the title (`:71`), and a `Card` with a 3-way pill and one caption.
- **Motion:** pill `Haptics.choose` and a `store.saved` toast (`:74`). No preview of the effect.
- **States:** a deleted-company text fallback (`:52`).
- **Web-ness:** a single dropdown in a modal.
- **Signature moment:** a shelf that visibly fills with goods (sparse, neat, overflowing) while a cash-tied-up figure rolls alongside.
- **Dead structure:** the `OpsSheet` enum has one case, and the switch scaffolding (`:57-67`) is unused generality.
- **Effort:** S.

### 13. OpsPageDestination (Suppliers / Licences / Properties / Equipment / premises)
- **File:** `CompanyOperationsSheets.swift:7`. **Kind:** screen (route `.ops`).
- **Looks:** wraps the content in `SettingsPage(title:subtitle:)`; Equipment goes to `CompanyEquipmentScreen`. The non-rental "Premises" case is a full-screen `EmptyState` pointing to AirStay (`:35`).
- **Motion:** system push only.
- **States:** `.setup` returns `EmptyView()` (`:22`), which would be a blank screen if ever routed. The deleted-company `EmptyState` is present.
- **Web-ness:** "Settings page" framing for game systems like suppliers.
- **Signature moment:** none here; it belongs to the child screens.
- **Effort:** S (wrapper).

### 14. Complaints (CompanyOtherSections)
- **File:** `Features/Companies/CompanyOtherSections.swift:7`. **Kind:** component on Manage.
- **Looks:** "COMPLAINTS" with a red bubble count and "answer within two weeks". Each card has initials, the customer's name, the quote in serif ivory, a rule, then three equal inset tiles: Refund, Apologise, Ignore.
- **Motion:** `Haptics.tap` on any answer (`:64`). The result is only a toast (`:84-87`); there is no outcome haptic (success or warning), and the card vanishes with no transition.
- **States:** hidden when there are none.
- **Web-ness:** a support-ticket UI.
- **Signature moment:** the complaint arrives as a handwritten note card.
  - Refund: coins slide across and the note is stamped "SETTLED".
  - Apologise: the customer's face softens, or does not.
  - Ignore: the card crumples and a one-star review drops toward the Customers tab.
- **Effort:** M.

### 15. CompanyCloseButton and HoldButton
- **File:** `Features/Companies/CompanyCloseButton.swift:8` (HoldButton), `:63`. **Kind:** flow step (hold → confirm popup).
- **Looks:** a full-width red-outlined 48pt button whose fill grows left to right; the label changes to "Keep holding…". Then a danger `PendingAction` that either refuses and offers bankruptcy, or "Are you sure?" with job losses and payout.
- **Motion:**
  - `Haptics.tap` on press (`:43`).
  - `withAnimation(.linear(duration: seconds))` for the fill (`:44`).
  - `Haptics.warning` on completion (`:50`); `easeOut` 0.2 to cancel (`:59`).
  - Result haptics `:85`, `:99`, `:102`.
  - There is no haptic ramp during the 3 seconds.
- **Gaps:**
  - A `DragGesture(minimumDistance: 0)` inside the Manage `ScrollView` (`:32`) competes with scrolling. Moving the finger off the button does not cancel.
  - Closing for good produces only a toast and then the page flips to a "Closed" chip. There is no ceremony for the most final act in the game.
- **Signature moment:** holding pulls a roller shutter down over the button (or over the header diorama), with ratchet haptics at each slat. On confirm the "CLOSED" sign swings onto the door.
- **Effort:** M.

### 16. CompanySales (Sales tab)
- **File:** `Features/Companies/CompanySales.swift:7`. **Kind:** tab.
- **Do:** see last week's sales, open products to price them, add products or services, open add-ons and marketing.
- **Looks:**
  - Hero "SALES LAST WEEK" with "Brand good" in the accent colour plus "best seller X", and a 12-month sparkline.
  - Then `ItemsList` (outside this slice) or the car yard / dealer section.
  - Then an "ADD-ONS" row and an `OverviewSettingsCard` "Marketing and more" with a single row. A card titled "and more" holding one row is padding.
- **Motion:**
  - Hero `moneyFlash`.
  - Sheets for marketing, new item and price.
  - A `DispatchQueue.main.asyncAfter(0.35)` delay before opening the price sheet (`:67-69`) waits out a sheet dismissal with a timer. It is a hack that feels laggy.
- **States:** product-list emptiness is handled in `ItemsList`; there is nothing at this level.
- **Web-ness:** a hero, then a product table, then a settings card.
- **Signature moment:** last week's sales print out as a till receipt that curls down from the hero, with the best seller's line highlighted.
- **Performance:** `salesItems`, `companyHealth` (memoised), `brandValue` and `operationsFigures` in body. `value("mkt").object` is reduced per render (`:94`).
- **Effort:** M.

### 17. CompanyMoneySummary and CompanyPaymentStress (Stats → Finances)
- **Files:** `Features/Companies/CompanyMoney.swift:53`, `:107`. **Kind:** tab section.
- **Looks:** a long vertical stack of seven blocks, each in a different container:
  - `CardSection` "Behind on payments" (warning lines);
  - the costs block (pill, display figure, donut and legend, every line);
  - Revenue/Profit/Margin;
  - `LedgerSection` "Owed" (`StatStrip` and a Loans `FlatRow`);
  - `CompanySupplierRecords`;
  - a `SharpTable` with one "Company settings" row;
  - `LedgerSection` "Company record";
  - `CompanyLabourCard`.
- **Motion:** none in the file. `navigationDestination(isPresented:)` pushes Company settings (`:25`).
- **States:** payment stress is hidden when everything is fine. There is no "healthy" reassurance and no summary at the top; the tab opens on a period pill.
- **Web-ness:** the deepest form-like page in the slice: an accountant's report with no headline.
- **Signature moment:** a ledger book that opens to this month's page. The costs donut deals out like slices when the period switches, and debts are written in red ink that dries.
- **Performance:**
  - `financeOverview` and an unmemoised `companyHealth` in `owedCard` (`:74`).
  - Two separate `engine.state.loans.filter` scans (`:92`, `:113`).
  - `CompanyStatsFigures` is instantiated twice, so `companyOverviewStats` runs twice per render.
- **Effort:** L.

### 18. CompanyStatsFigures
- **File:** `Features/Companies/CompanyStatsFigures.swift:9`. **Kind:** component (`.spending` and `.legal` blocks).
- **Looks:**
  - Spending: a This month / This year pill, "COSTS" as a display `Figure`, a 112pt donut with the top-5 legend, then every cost line with an `ArrowAmount`.
  - Result: three cells (Revenue, Profit, Margin) plus conditional `FlatRow`s.
  - Legal: a "Company record" list.
- **Motion:** `ArrowAmount(live: true)` (`:46-47`, `:111`). The period switch has no animation; the donut redraws instantly.
- **States:** `EmptyState` "No costs booked in this period yet" (`:81`) is a full `EmptyState` in the middle of a stack.
- **Gaps:** the donut legend and the full list below it duplicate each other (`:94-116`). Each block has its own `@State period`, so the legal block ignores the pill.
- **Signature moment:** see Finances. Cost slices labelled with small icons (wages = people, rent = key, stock = crate).
- **Performance:** the `companyOverviewStats` call is per block. The non-lazy `ForEach` over all expenses is fine at this size.
- **Effort:** S–M.

### 19. MoneyPageDestination and CompanySettings
- **Files:** `CompanyMoney.swift:32`, `Features/Companies/CompanySettings.swift:9`. **Kind:** screen.
- **Reach:** Stats → Company settings, or "Open settings" from a Closed issue.
- **Looks:**
  - A `SettingsPage`.
  - The `CardSection` "Close for a while": a weeks `SegmentedChoice`, two gold `Toggle`s, and a quiet "Close for N weeks…" button.
  - Branch exit `FlatRow`s with two quiet buttons.
  - "Documents and permits" `FlatRow`s.
- **Motion:** result haptics only (`:40-42`, `:81-84`, `:127`, `:133`). Closing gives a toast; reopening gives a toast.
- **States:** sold or bust companies get only Documents. The deleted-company fallback is a plain `Text` (`CompanyMoney.swift:41`), unlike `EmptyState` elsewhere.
- **Dead or odd code:** `body` calls `closing(cur)` twice under complementary conditions (`:21-22`), which is redundant.
- **Web-ness:** an iOS Settings form for "close my business for 8 weeks".
- **Signature moment:** a calendar on the wall flips through the chosen weeks and a "Back in N weeks" card is hung on the door. Reopen rolls the shutter up.
- **Effort:** M.

### 20. CompanyCustomers and AccountRow (Stats → Customers)
- **File:** `Features/Companies/CompanyCustomers.swift:8`, `:123`. **Kind:** tab section.
- **Looks:**
  - Hero "CUSTOMER RATING 4.2" with stars, then a happy/neutral/unhappy capsule bar and `StatStrip`, then a 110pt star histogram `Chart`.
  - "Who buys": a private/business bar.
  - "Key accounts": `EntityCard`s with an icon circle, a hardcoded 11pt line (`:141`), a "Runs a …" line, discount tiny-buttons, Dinner and End contract.
  - Then `CompanyContracts`.
- **Motion:**
  - Dinner gets `Haptics.success` (`:165`); End contract gets `Haptics.warning` (`:173`).
  - The discount buttons have no haptic (`:154`).
  - There is no animation on bars or stars.
- **States:** no reviews shows "–" and "Reviews arrive once customers come". The key-accounts empty state is "None yet."
- **Web-ness:** an analytics panel. Key accounts are a CRM row with a button soup.
- **Signature moment:** the stars fill one by one when the tab opens, and the happy/unhappy bar is a small crowd of faces. Dinner shows two glasses clinking and the relationship word warming in colour.
- **Performance:** `GeometryReader` for the two bars (not in rows). `reviewSummary`, `keyAccountInfo` and `keyAccountProfile` are called per account in body (`:143`).
- **Effort:** M.

### 21. CompanyFinanceBook (Book leaf)
- **File:** `Features/Companies/CompanyFinanceBook.swift:7`. **Kind:** screen (inside `CompanySectionScreen`).
- **Reach:** Stats → "More for this business" → Book, for finance-family trades.
- **Looks:**
  - A regulator banner using an SF Symbol and a hard-coded 14/15pt font (`:32-35`), unlike `LedgerGlyph` and `textStyle` elsewhere.
  - `KeyFigures` grids, and `CardSection`s for products, salespeople and the bank meter.
  - The copy says "under Finances" and "under Operations" (`:33`, `:115`, `:130`), but the tabs are named Stats and Manage.
- **Motion:** result haptics (`:144-154`). No animation.
- **States:** a nil book shows "no book of business to show yet". The salespeople empty state is text.
- **Web-ness:** three different financial dashboards sharing one generic shell.
- **Signature moment:**
  - Insurer: a storm front rolls over the policy count when storm claims rise.
  - Bank: a vault door whose capital meter fills.
  - Fund: a ticker tape for the unit value.
- **Effort:** M.

### 22. CompanySectionScreen (leaf wrapper)
- **File:** `Features/Companies/CompanySectionScreen.swift:8`. **Kind:** screen.
- **Looks:** an `appScreen` whose title is the raw section `rawValue` ("Book", "Plant", "Fish", "Club", "Chain"), over a padded `ScrollView`.
- **Gaps:**
  - `default: EmptyView()` (`:41`). The `.market` section is in `availableSections` and `isLeaf` but has no case, so a route to it would be blank.
  - It uses `Theme.Space.margin` padding while the tabs use `Theme.Space.page`.
- **Effort:** S.

### 23. CompanyMorePages
- **File:** `CompanySectionScreen.swift:46`. **Kind:** component.
- **Looks:** "MORE FOR THIS BUSINESS" with one `LedgerRow` per leaf, all with `Glyph.opsBox` (`:69`). Plant, Fish, Club and Book are indistinguishable.
- **Signature moment:** each leaf row carries its own illustrated mark (turbine, salmon, stadium, ledger).
- **Effort:** S.

### 24. CompanyProjectsPage (Sales → Projects)
- **File:** `CompanySectionScreen.swift:76`. **Kind:** tab section.
- **Looks:** `Card`s with title, subtitle "stage · due date" and a `RateBar` progress, then `CompanyProjects`. The empty state is a card reading "Nothing running at the moment.".
- **Motion:** none; the progress bars do not animate on change.
- **Performance:** `engine.projectTimelines()` covers the whole game and is then filtered per company (`:82`). `projectBoard` is called in body.
- **Signature moment:** a site board with each job's progress bar as scaffolding rising, and a "topping out" flag when a stage completes.
- **Effort:** M.

### 25. CompanyCoverageScreen (Insurance and law firm)
- **File:** `Features/Companies/CompanyCoverage.swift:7`. **Kind:** screen.
- **Reach:** only via `.ops(id, "Insurance and law firm")`. No row on Manage and no `openCompany` call in the app produces that route; I could not find one (grep for `OpsPart.insurance` and the raw value). **It looks orphaned or dead.**
- **Looks:**
  - `MoreHeader`, `FigureCard`, and `CardSection`s using raw `.font(.caption)`, `.caption2` and `Theme.ivory*` colours, not `textStyle`.
  - Content is capped at 760 wide (the company page uses 1100).
  - The policy rows are check/ring toggles.
- **Motion:** result haptics (`:76-84`, `:153-154`); the drop action has no haptic (`:162`).
- **Gaps:** `.task { prepareAdvisers }` mutates state on every appear (`:34`).
- **Signature moment:** a shield that assembles a segment per policy switched on.
- **Effort:** S if it is deleted, M if it is kept.

### 26. CompanyCustomiseButton and CompanyCustomiseView
- **File:** `Features/Companies/CompanyCustomise.swift:7`, `:31`. **Kind:** screen.
- **Reach:** the gold wrench on the company header.
- **Do:** pick a banner, a logo or a name; share a PNG of the company card.
- **Looks:**
  - The live `CompanyCardView` preview with tappable regions, "As other players see it" text, and a Share link.
  - A Name/Logo/Banner pill and a note line.
  - Content: either an adaptive `LazyVGrid` of `LookTile`s with `ItemArt` and lock states, or the name text and a Rename button.
- **Motion:**
  - `Haptics.tap` on the button (`:12`).
  - Banner: `Haptics.warning` when locked, `Haptics.success` when applied (`:177-178`).
  - Logo: `:203-211`.
  - The preview changes instantly with no transition.
- **States:** locked tiles show the "how" note. The deleted-company fallback is plain `Text` (`:73`).
- **Performance:** `refreshShare` runs `ImageRenderer` at scale 3 and writes a PNG synchronously on the main actor on appear and on every name, logo or banner change (`:70-71`, `:115-126`). That causes a hitch on every tile tap. `bannerGrid` rebuilds and filters all rewards each render (`:164-167`).
- **Signature moment:** a chosen banner sweeps across the preview header like fabric unfurling, and a logo is stamped onto the card with a press haptic.
- **Effort:** M.

### 27. CompanyRenameHost
- **File:** `Features/Companies/CompanyRename.swift:7`. **Kind:** popup (center sheet, then confirm, or the gold-skip purchase).
- **Looks:** a `RenameCard` with a text field and a cost note. The cooldown path offers "Change now · N gold". A short-of-gold card leads to the Store.
- **Motion:** `StorePurchase.afterPopup` sequencing. Result haptics `:69-76`.
- **Gaps:** after a successful rename the only feedback is a toast. The header title just swaps.
- **Signature moment:** the shop sign is repainted: old letters peel away and the new name is brushed on letter by letter.
- **Effort:** S.

### 28. CompanyManagement, AssistantSheet, ManagerCandidateChecks
- **File:** `Features/Companies/CompanyManagement.swift:9`, `:272`, `:196`. **Kind:** component and sheets.
- **Reach:** `CompanyManagement` is not on the company page; its only caller is `GroupEntityManagement.swift`. `ManagerCandidateChecks` is also used by `ManagerSheet` and `CompanyPeopleActions`.
- **Looks:**
  - Thin person rows (owner, chain bosses, manager, assistant, team slots) with "Appoint" cues.
  - A "Works here / Not here" toggle.
  - "Other posts (N open) ›" reveals vacancies.
  - The assistant sheet has duty cards, a 2-pip gold meter, a "Let go" card, and a job-ad flow with a candidate list.
- **Motion:**
  - `Motion.animate` on revealing vacancies (`:67`).
  - Haptics at `:67`, `:86`, `:141`, `:224`, `:254`, `:261`, `:316`, `:349`, `:366-367`, `:403-404`.
  - Rows are type-erased with `AnyView` per row (`:60-64`).
- **Gaps:**
  - Trial week and references are text buttons that dump caption lines; interviewing has no interview feel.
  - Toasts carry the outcomes.
- **Signature moment:** a name card slides into the empty post slot on the org board with a soft "seat taken" thud.
- **Effort:** M.

### 29. ChainStaffShortages
- **File:** `CompanyOtherSections.swift:92`. **Kind:** component, used in `ChainView` and not on the company page.
- **Looks:** cards with a warning circle, the store name, "Needs a cook", and "Store A › Store B" with "Move one".
- **Motion:** result haptics `:151`, `:154`.
- **Signature moment:** a worker token walks along the arrow from one store to the other.
- **Effort:** S.

### 30. CompanySwitcherBar
- **File:** `Features/Root/CompanyRouteDestinations.swift:180`. **Kind:** component (top inset on company routes).
- **Looks:** a 44pt caption row reading "group glyph · Your group · 5 companies ↕". The system `Menu` has sections. On non-game palettes it paints its own backdrop.
- **Motion:** system menu. `store.replaceTop` swaps the route with no transition between companies.
- **Performance:** `GroupPeers.make` builds or reads group entities and loops all of them on each body (`:157-169`).
- **Web-ness:** a breadcrumb dropdown.
- **Signature moment:** swiping or switching flips the page like turning to the next shop on a street, with the header diorama sliding across.
- **Effort:** M.

### 31. CompanyRouteDestination and the zoom transition
- **File:** `CompanyRouteDestinations.swift:5`, `:79-117`. **Kind:** overlay/transition plumbing.
- **Facts:**
  - Every company route gets `screenBackdrop`.
  - The `.zoom` navigation transition is coded for iOS 18 but gated by `ZoomSwitch.on`, which reads `UserDefaults "ledger.zoomOn"`. Nothing in the app writes that key, so it is dead.
  - `.id(route)` on every destination (`:50`) forces a full rebuild whenever the route value changes.
- **Signature moment:** turn the zoom on, with a custom card-to-page morph from `CompanyRow` (the logo and name grow into the header).
- **Effort:** S to enable, M to make bespoke.

### 32. OverviewKit (OverviewFigureCard, OverviewRow, OverviewTable)
- **File:** `Design/OverviewKit.swift`. **Kind:** component.
- **Usage:** used only by Reports (`ReportsView.swift`, `ReportOverview.swift`), not by the company page.
- **Looks:** rounded `Card`s with caps titles, `CardLine` rows, a value column capped at 150 wide, and a footer tertiary button. It uses `Theme.ivory` defaults, the old palette.
- **Motion:** `Haptics.tap` (`:76`), `Haptics.choose` (`:79`), footer tap (`:152`), `CountedFigure` and `moneyFlash` (`:39-41`, `:88`).
- **Note:** this is a third table/row idiom beside `LedgerRow`/`PageGroup` and `CardSection`/`FlatRow`.
- **Effort:** S.

### 33. StructureKit (StructureRow, StructureSplitBar, StructureCrumbs, StructureAvatar)
- **File:** `Design/StructureKit.swift`. **Kind:** component.
- **Usage:** used by Group screens (`GroupStructureTab`, `GroupView`, `ChainLocationViews`).
- **Looks:** 64pt bordered cards with a logo or trade mark, a health pill, a value, and a separate expand chevron. There is a 3-colour split bar and a horizontally scrolling crumbs row.
- **Motion:** haptics `:97`, `:120`, `:175`. Expand/collapse has no animation in this kit.
- **Signature moment:** tree branches grow from the parent card on expand.
- **Effort:** S.

---

## Cross-cutting

1. **One template for every trade.**
   - `CompanyDetailView.availableSections` only adds or removes rows.
   - The header, hero, chart, figures, Manage list and Stats stack are the same for a bakery, a bank and a car dealer.
   - The only per-company art is the purchasable backdrop and logo. The game has no trade identity layer (colour, prop, header art, iconography). This is the single biggest "web app" tell.
2. **Hero / chart / pill on every tab.** `CompanyHero` opens Overview (Worth), Manage (How busy), Sales (Sales last week) and Customers (Rating). They have the same 42pt serif number and the same caps label, so tabs feel like copies.
3. **Container soup.** Sibling tabs mix `PageGroup` (flat), `CardSection`, `LedgerSection`, `OverviewSettingsCard`, `SharpTable`, `Card`, `EntityCard`, `FigureCard`, `KeyFigures`, `FigureRow`, `StatStrip` and `FlatRow`. Spacing alternates between `Theme.Space.xxl` (Overview, Manage, Sales, Customers) and `.l` (Stats, leaves). Max width is 1100 or 760, and padding is `page` or `margin`.
4. **Two palettes at once.**
   - Overview, Operations, Sales and Performance use `@Environment(\.outsidePalette) P` (`P.ink`, `P.inkSoft`).
   - Money, Customers, FinanceBook, Coverage, Settings and Management use `Theme.ivory`, `ivoryMuted`, `ivoryFaint` and `gold` directly.
   - Coverage and FinanceBook also use raw `.font(.caption)` and `.system(size:)` instead of `textStyle`.
5. **Feedback is toasts plus haptics.**
   - Every consequential action ends in `store.show("…", tone:)` and `Haptics.success` or `Haptics.warning`: rename, close, reopen, refund, hire, insurance, dinner.
   - There is no in-place state animation, no sound anywhere in the slice, and no `matchedGeometryEffect`, `phaseAnimator`, `keyframeAnimator` or `symbolEffect`.
   - The selected tab and pill segment snaps (`SystemKit.swift:368-396`).
   - Charts never animate.
   - The only crafted motion is `RollingMoney` and the hold-to-close fill.
6. **Engine work in body, repeated across pager pages.**
   - `companyHealth`, `operationsFigures`, `availableSections`, `estimatedValue`, `companyOverviewStats` (twice), full-inbox and full-loans scans, `projectTimelines()` and `GroupPeers.make` are all computed directly in body.
   - The page-style `TabView` keeps neighbouring tabs alive, so a single store publish can rerun several tabs' worth of queries.
   - Customise re-renders a 3× PNG on the main thread per change.
   - Before chasing 120 fps, these should be memoised per day tick (the `store.memo` pattern already exists and is used inconsistently).
7. **Dead or fragile plumbing.**
   - The zoom transition is never enabled (`ZoomSwitch`).
   - `CompanyCoverageScreen` appears unreachable.
   - `OpsPart.setup` is a sentinel; `CompanySectionScreen` and `OpsPageDestination` both fall back to `EmptyView()`.
   - `CompanySettings` calls `closing` twice; `OpsSheet` has one case.
   - The 0.35 s `asyncAfter` before the price sheet.
   - `navigationDestination(isPresented:)` sits inside pager and scroll content in three places.
   - Copy still points to old tab names ("under Finances", "under Operations").
8. **Bare states.**
   - Before the first month, Overview is a hero, a grey sentence and zeros.
   - Closed, sold and bust companies keep the open-company layout with only a chip changed.
   - The first profit, first customer and first review are not marked anywhere in this slice.
   - The error fallbacks differ: `EmptyState`, plain `Text` or popup `Text`.
