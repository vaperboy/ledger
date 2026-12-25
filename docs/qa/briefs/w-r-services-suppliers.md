# Brief: services-suppliers

YOUR JOB "services-suppliers": service hours are not stock; suppliers have names; the warehouse saves only on goods. Push ONLY to claude/w-r-services-suppliers.

Repository: the iPhone game "Magnate: Business Tycoon": a SwiftUI app (native/App/Ledger) over a pure-Swift rules engine with a double-entry ledger (native/Engine), and a Supabase server (supabase/). Read CLAUDE.md first, then look your feature up in native/plans/GAME_MAP.md and FILE_MAP.md. You work on a copy of the branch claude/next-build and push ONLY to the branch named below (no force, no other branch, no pull request).
THE OWNER tested the game on an iPhone and sent screenshots; readers traced each fault to the code. Your faults are GAME-RULE faults: the game simulates or says something that makes no sense. The owner's words about these screens: "proffesional and rich not like a cheap knock off", a ten-year-old must understand every screen, and "I want a fully working economy in the game just like in real life". Earlier decisions are in docs/DESIGN_DECISIONS.md (newest first): read the ones about your area before changing a rule, and never go against one.
HOW TO WORK
- Find the real cause in the engine first. Fix the rule there, then make the screens say the truth. Never patch a sentence on a screen to hide a rule that is wrong.
- The owner's rule: every bug they report gets a test that FAILS before the fix. Write the engine test first, run it and see it fail, then fix, then see it pass: cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter <Suite> (install with native/tools/install-swift.sh if missing; never the whole suite in one go: run the suites of the files you touched, and the money suites LedgerInvariantTests and any *Balance* suite your change can move). Books must stay balanced: every krone booked twice.
- Old saved games must still load and play: when you change stored state, read old saves with a safe default and add a test that loads a save made before your change (see how GoldenSave tests do it).
- You cannot compile the app here (no Mac). For app code: check every call against its real declaration, add an accessibility identifier to every new control, and list anything you are unsure of.
- NOTHING IS REMOVED: no feature, rule, choice, test or identifier (python3 native/tools/ci/keep-guard.py must pass; native/plans/REMOVALS.md is not yours to edit). If a fault can only be cured by removing something, do not: write it down for the coordinator.
- Another team is fixing layout and wording faults from the same screenshots on branches named claude/w-o-<something> (git ls-remote --heads origin 'refs/heads/claude/w-o-*'). Before your last push, look at what each changes (git diff --stat origin/claude/next-build...<branch>); if one changes a file you also changed, merge that branch into yours and settle conflicts keeping both changes. Say which you merged.
- Before pushing: native/tools/parse-check.sh, python3 native/tools/ci/design-guard.py, python3 native/tools/ci/keep-guard.py, python3 native/tools/ops/file_map.py (commit its result). Add one line per fault to native/plans/OWNER_REQUESTS.md under a heading "25 Dec: game-rule faults from the owner's screenshots". Commit in small steps, adding files by name (never "git add -A"), ending each commit message with the two lines "Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>" and "Claude-Session: https://claude.ai/code/session_01NCfzHWMfwnYRYTVRfQcaa4". Push after each fault is dealt with.
- Nobody will answer questions. Where a rule needs a number or a choice, pick the one closest to real life that a ten-year-old can follow, write it and your reason in docs/qa/RULE_CHOICES.md (one line each), and carry on.
YOUR FINAL MESSAGE: for each fault: the cause in one sentence, the rule as it is now, the test (name; failed before and passes after: yes or no), what the screen now says; the choices you made; anything left and why; compile doubts.

RULING for this job: a business that sells services (tutoring, accounting, law, marketing, consulting and the like) does not keep "hours" on a shelf. Bought-in hours are help the firm pays for as it uses them: a cost of doing the work, with no stock level, no "runs out today", no delivery, no distance and no warehouse or harbour saving. Goods (paper, furniture, coffee) stay stock as today. Every supplier a player can choose is a named company of the game's world with its own name, place and character (use the computer-run companies and made-up wholesalers the game already has; "Government imports" may exist at most as one clearly different last-resort choice), and the screen says plainly when the supplier in use is dearer than another on the list. Money and stock already in old saves must come through: hours held as stock in an old save are turned into their money value once, booked properly.

THE FAULTS (16):
1. [IMG_3908] All three rows have the same name, 'Government imports'. The player cannot tell them apart, and the prices differ by up to 31 % for what reads as one seller.
   where: Supplier list, the three rows
   cause found by the reader: SupplierMarket.swift:45-55 keeps one listing per computer seller (cheapest[listing.seller], line 52). ComputerLandlords.swift:10,19 then shows every cp- seller under the same name (supplierSellerName, SupplierMarket.swift:32; SupplierActions.swift:335).
   their proposed fix (check it, improve it): New engine rule: supplierOffers returns a single government offer, the cheapest one. Also keep the current contract's seller if it is a different government one, and show only that in its place. This matches the owner decision that government is the one last fallback. Add a test that no two offers share a sellerName.
2. [IMG_3908] Office hours are shown as coming from a 'Harbour and industry' district, and from 305 km and 1207 km away. The harbour and distances make no sense for accounting.
   where: Second line of each row
   cause found by the reader: CityReachReads.swift:205-226 (haul) gives services a physical origin like goods. ReachDistance.swift:59 places every computer firm only in .harbour or .countryside. SupplierPlaces.swift:17 prints that place, and SupplierListScreen.swift:154-158 adds it with no isService check (only delivery days are skipped).
   their proposed fix (check it, improve it): In detail(), leave out place when m.isService. No new data.
3. [IMG_3908] The 'Delivery' or 'Closest' sort tab is offered for hours, which are not delivered and have no meaningful distance.
   where: Segmented control
   cause found by the reader: SupplierListScreen.swift:49 passes SupplierSort.allCases for every good.
   their proposed fix (check it, improve it): Hide .closest when the need is a service (row?.isService).
4. [IMG_3909] Every supplier is called 'Government imports', so the three rows and the contract sentence cannot be told apart. You cannot see which one you have without reading the small 'Yours' pill.
   where: All three rows and the line 'Government imports supplies 2 a week'
   cause found by the reader: ComputerLandlords.swift:27-29 (shownName) names every computer player with the government name. SupplierMarket.swift:32-35 asks for role .imports, and PlayerMarketReads.swift:171-173 sets sellerKind .government for every cp- seller. Only the filler 'cp-market' is the real import seller (DeliveryRules.swift:16). This follows the 14 Dec decision, but the 19 Dec decision says computer players appear as players ('only fake players').
   their proposed fix (check it, improve it): Engine rule: only DeliveryRules.importSeller is 'Government imports' with source .government. Other cp- sellers get their generated player or company name (ComputerLandlords.displayName already builds one) and source .otherPlayer. Update GovernmentNamesTests. Confirm with the owner that the 19 Dec rule replaces the 14 Dec one.
5. [IMG_3909] 'Local or imported: Only imports right now' is false. The Oslo and Tromso sellers are domestic sellers. Behind it, the comparison page treats the cheapest domestic computer seller (436) as 'Imported', and 'Buy imported' would sign that seller instead of the port import (675).
   where: 'Local or imported' row and the page it opens
   cause found by the reader: DeliveryReads.swift:145-146 takes local as source != .government and imported as the first .government offer. All cp- sellers are .government, and SupplierActions.swift:148 (listRank) puts the filler last, so 'imported' is a domestic trader. importSellerID at DeliveryReads.swift:152-157 does the same.
   their proposed fix (check it, improve it): In localImport and its ids, define imported as sellerID == DeliveryRules.importSeller and local as every other seller. Add a test with two computer traders and the filler.
6. [IMG_3909] The numbers do not connect: you buy 2 a week, but every price is 'per 10 pcs'. Nothing says what you pay each week (about 135 kr). 'pcs' is jargon and '2 a week' has no unit.
   where: Header figure, contract sentence, row prices
   cause found by the reader: SupplierActions.swift:43-57 (SupplierPack) fixes pack = 10 for pieces whatever the need. SupplierRules.swift:27 gives the weekly order. SupplierListScreen.swift:83 and :107 and SupplierKit.swift:40-42 (perPack) print them side by side.
   their proposed fix (check it, improve it): Show a price each when the weekly order is below the pack size, and write the contract as '2 pieces a week, 135 kr a week'. The pack choice is a small change in perPack.
7. [IMG_3909] '520 kr average per 10 pcs, no change this week' is a large figure that helps with no decision. It averages the domestic and import prices, while 'no change' comes from a different number (market list price history).
   where: Header under 'Furniture'
   cause found by the reader: SupplierListScreen.swift:77-84. The average is SupplierActions.swift:136-139. The change is goodWeeklyChange (GoodsMarketReads.swift:200-206), which is not the change of that average.
   their proposed fix (check it, improve it): Keep the mockup layout, label it 'Average price now', and show the change only if it is computed for the same figure.
8. [IMG_3909] The distance is missing for the Bergen harbour row, and under 'Closest' this harbour in your own town would sort behind Tromso at 1207 km.
   where: Third row, and the sort tabs (now 'Closest')
   cause found by the reader: CityReachReads.swift metres() (about lines 188-191) returns nil for same-city hauls when the company has no placeID. SupplierListModel.swift:110-113 (file lines in SupplierListModel.sorted, '.closest') treats nil as Int.max. SupplierPlaces.swift:27 then drops the distance.
   their proposed fix (check it, improve it): In the engine, fall back to a same-city distance (0 or a typical city distance) when a placeID is missing, so same-city sellers sort first.
9. [IMG_3906] The sales card has a large empty area where a chart should be.
   where: CompanySales.swift:148-157; MBSparkline.swift (MBSeriesShape returns an empty path when there are fewer than 2 points)
   cause found by the reader: MBSparkline is always given a 40 pt frame. A young company has 0 or 1 weeks of history, so nothing is drawn.
   their proposed fix (check it, improve it): Show the chart only when s.revenue.count >= 2; otherwise the card is just title, figure and caption.
10. [IMG_3906] The card says 'Sales, last 7 days', but the line under the figure (when it draws) is up to 12 weeks of history.
   where: CompanySales.swift:76 area (revenue: health.revenueSeries.suffix(12)); Engine Simulation/Insights.swift:61
   cause found by the reader: The figure comes from lastSevenDays and the series from weekly activityHistory; one label covers both.
   their proposed fix (check it, improve it): Draw the last 7 daily values (CompanyDashboard already holds daily series), or label the line as weekly history.
11. [IMG_3906] The Supplies list shows Accounting, Legal and Marketing hours 'Under a day left' in warning yellow, with an 'Order stock' button, as if a tutoring firm kept hours on a shelf.
   where: Engine Simulation/CompanyPageReads.swift:251-256; Businesses/GoodsFlow.swift:43-46; overhead_shape.json 'services.default'; CompanyOfferedItems.swift suppliesBlock (:89 Order stock)
   cause found by the reader: Every trade buys legal, accounting and marketing service lines. stockOutlook turns them into stock rows with onHand/pace, so 0 on hand reads as running out. They have a one-week shelf life and 100% spoilage.
   their proposed fix (check it, improve it): Filter service goods out of this list (a flag on StockOutlookRow from the good's kind). If a supplier deal for hours matters, show one row 'Outside help: bought as needed' that opens Suppliers. No new engine rule is needed.
12. [IMG_3906] '510 kr · Service · 0,1 a day' is hard to read: 'Service' repeats the section title and 'a tenth of a sale a day' means nothing. The 550 kr for the week is also not obviously consistent with it (0,1 a day at 510 kr is about 360 kr).
   where: CompanySales.swift:58-59; ItemPriceControls.swift:81-87 (units); ItemModels.swift:160-161 (statusWord)
   cause found by the reader: Weekly units divided by 7 and rounded to one decimal; statusWord returns 'Service' when there is no record. The units and the week figure come from different sources (recentUnits and daily takings).
   their proposed fix (check it, improve it): For services say '510 kr · about 1 a week' (show per week when under 1 a day) and drop the 'Service' word.
13. [IMG_3910] 'Not available yet. Sign in and try again soon.' is shown to a signed-in player. The renting half of the page is gone with it: no Rent out button and no spaces from others.
   where: WarehouseScreen.swift:40; DeliveryKit.swift:54-58; Core/Online/GoodsDealsService.swift:128-147
   cause found by the reader: sync() and loadBoard() set unavailable=true on any error, and there is one sentence for every case. The likely error is that the server functions are missing: docs/qa/GO_LIVE.md says the live server has migrations only up to 0185 plus 0189-0191, and 0353_standing_deals.sql (which creates warehouse_space_board and the deal inbox) is still waiting.
   their proposed fix (check it, improve it): Apply the pending migrations at go-live. In the app, keep the error kind: say 'Sign in' only when the error is notSignedIn. When the feature is not on the server, hide the renting section. For other failures use the existing MBEmptyState.error(retry:).
14. [IMG_3910] The warehouse promises cheaper imports of accounting hours, legal hours and marketing hours. Services do not pass through a harbour warehouse.
   where: Engine/Sources/Simulation/DeliveryReads.swift:207-212; WarehouseScreen.swift:64
   cause found by the reader: warehouseReads() counts every contract with the import seller (cp-market), services included. The real discount applies only to goods that have a price class (SupplierMarket.swift:58-61, GoodsFlow.swift:96), and the 'service' kind has none (goods_market.json kinds: raw, intermediate, finished).
   their proposed fix (check it, improve it): Engine: add `&& GoodsMarket.priceClass(of: $0.good) != nil` to the filter at line 207. Add an engine test with a service contract that fails first.
15. [IMG_3910] The big figure '2 469 kr' and Nilsen Group's '2 404 kr' are overstated. They include savings on service hours that the player would never get.
   where: DeliveryReads.swift:207-216; WarehouseScreen.swift:55
   cause found by the reader: The same unfiltered contract list feeds imports, weeklySaving and each company's saving (8% of all spend).
   their proposed fix (check it, improve it): The same one-line engine filter corrects both the total and the rows.
16. [IMG_3910] '64,57 kr' has decimals while '2 404 kr' and '2 469 kr' do not.
   where: DeliveryKit.swift:37; WarehouseScreen.swift:55,65; Design/Type/MBMoneyFormat.swift:20-36
   cause found by the reader: DeliveryMoney.text uses MBMoneyFormat.price, a unit-price format that adds two decimals below 100. These are monthly totals.
   their proposed fix (check it, improve it): Format the monthly totals, upkeep and savings with the whole-money formatter (MBMoneyFormat.parts(...).text), for example as DeliveryMoney.total. Keep price() for unit prices.
