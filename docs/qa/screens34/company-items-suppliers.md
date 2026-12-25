# What you sell, item page, licences, equipment, perks, suppliers and marketplace goods, with the wrong or damaged pictures redrawn

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Company/ItemPriceSheet.swift, native/App/Ledger/Features/Company/CompanySales.swift, native/App/Ledger/Features/Company/CompanyOfferedItems.swift, native/App/Ledger/Features/Company/DocumentSignSheet.swift, native/App/Ledger/Features/Company/CompanyOperations.swift, native/App/Ledger/Features/Company/CompanyManageTiles.swift, native/App/Ledger/Features/Company/CompanyEquipment.swift, native/App/Ledger/Features/Staff/CompanyPeopleActions.swift, native/App/Ledger/Features/Suppliers/SupplierKit.swift, native/App/Ledger/Features/Suppliers/SupplierListModel.swift, native/App/Ledger/Features/Suppliers/WarehouseScreen.swift, native/App/Ledger/Features/Company/CarDealerSection.swift, native/App/Ledger/Features/Build/ProductionSection.swift, native/App/Ledger/Features/Marketplace/MarketItems.swift, native/App/Ledger/Features/Marketplace/MarketCards.swift, native/App/Ledger/Resources/Content/art/trade.bakery.webp, native/App/Ledger/Resources/Content/art/moment.law.webp, native/App/Ledger/Resources/Content/art/equipment.van.jpg

## 24. C13-company-sales-item.jpg (missing, serious)
The item page shows only grey placeholder bars in one box, with no item title, picture or numbers, and only 'Albionstone Partners' in the header. The rest of the page is blank.
- Where: native/App/Ledger/Features/Company/ItemPriceSheet.swift:72 (MBSkeletonCard) and :284-300 (load), with CompanySales.swift:93 (case .price: return "")
- Cause: The picture was taken while the page was still loading, about 2 seconds after the tap. The page shows nothing until one background job has worked out the item, 25 sales forecasts and the shops nearby, and its title is empty until then. It is not a dead page, but the player sees a nameless grey box for that whole time.
- Fix: Fill page and currency from itemPage first and show picture, name, price and cost at once; add the curve and the rival prices when they are ready (the view already handles a missing curve). Give the .price sheet the item's name as title.
- Test: Unit test: SalesSheet.price(id) has the item's name as title, not an empty string. Tour: 'sales-item-price' exists within 1 second of tapping a product row.

## 39. C10-company-licences.jpg, C11-company-sales.jpg, C12-company-sales-lower.jpg (missing, clear)
Both licences say 'Unlocks Beer and wine', but the café's product list (Espresso, Iced, Tea, Cakes, Lunch, Coffee beans) has no Beer and wine.
- Where: native/Engine/Sources/Simulation/PlayerActions.swift:80 (toggleKnobOption) and :97 (knobToggleQuote): no caller anywhere in native/App/Ledger; promise made in DocumentSignSheet.swift LicenceWords.unlocks
- Cause: More serious than reported. 'Beer and wine' is an option of the cafe that starts switched off (CompanySetup.swift:166, default 0) and only counts when switched on. No screen can switch it on any more, so the player pays 100 + 190 pounds for licences that change nothing.
- Fix: Show these options in 'What you sell' as rows with the same switch: 'Needs the alcohol serving licence' while locked, then a switch that shows knobToggleQuote and calls toggleKnobOption. The engine part already exists.
- Test: App test: for a cafe holding both licences, the Sales page lists 'Beer and wine' with a working switch, and after switching it on Knobs.activeOptions contains it. Rule test: every option named by licences(companyID:) has a row on the Sales page.

## 45. found in the code (more, clear)
All add-on options that can be combined are out of the player's reach, not only the cafe's Beer and wine. Licences are sold for such options in cafe, hotel, indoor ski hall, kiosk, grocery, brewery, vineyard, cinema and theatre.
- Where: native/Engine/Sources/Simulation/PlayerActions.swift:80 and :97, no caller in native/App/Ledger; options in native/Engine/Sources/Businesses/Resources/trades.json
- Cause: The engine action is still there but no screen calls it, so options such as take-away lunch or tobacco can never be switched on and paid licences for them do nothing.
- Fix: The same switch rows as in fault 27, built once for every trade with multi-choice options. Test: for every trade, each option named in licences(companyID:) can be switched on from the Sales page.
- Test: 

## 47. found in the code (more, clear)
'Next to runs out' grammar: 'Espresso drinks runs out tomorrow'.
- Where: native/App/Ledger/Features/Company/CompanyOfferedItems.swift, runsOutFirst
- Cause: The product name, often plural, is glued to 'runs out'.
- Fix: Use words that fit both: 'Runs out tomorrow: Espresso drinks'. Test: the line for a plural name does not contain 'drinks runs'.
- Test: 

## 95. found in the code (more, clear)
The stock warning has wrong grammar for goods with plural names: 'Clothes runs out today', 'Windows runs out tomorrow'.
- Where: native/App/Ledger/Features/Company/CompanyOfferedItems.swift:64-66
- Cause: The text is always name + ' runs out', while production.json has plural goods names such as Clothes, Windows, Grapes, Olives and Logs.
- Fix: Use a form that fits every name: 'Clothes: none left after today', 'Clothes: 2 days left'. Test: no warning text contains 'Clothes runs'.
- Test: 

## 40. C10-company-licences.jpg (art, clear)
Licences for a London café are headed by an American courtroom picture with a US flag, gavel and judge's bench.
- Where: native/App/Ledger/Features/Company/DocumentSignSheet.swift:106 (MBArt(.file("moment.law")))
- Cause: The page reuses the court alarm picture, which has an American flag, a gavel and a judge's bench. It is shown in every country and says 'lawsuit', not 'permit'.
- Fix: Use moment.contract, which is in the app and shows a sealed paper and a pen, or a new picture of a framed permit on a shop wall. No national flags.
- Test: CompanyTradePagesTests: the licences page picture is not moment.law.

## 81. C77-new-manage.jpg (words, small)
'Licences 2 missing' and 'Equipment 1 missing' (grinders), yet coffee is 'On sale' with 'No staff', and C71 never mentions the missing licences.
- Where: native/App/Ledger/Features/Company/CompanyOperations.swift:50-57; native/Engine/Sources/Simulation/DocumentForms.swift:57-68
- Cause: licences() lists only papers that unlock extra choices (knob options), for example serving alcohol. The café can trade without them, so nothing on the first page is wrong, but the tile says '2 missing' in the red state as if they were required. The missing grinder is real and does not block coffee. The owner runs the café, so 'No staff' is true.
- Fix: For licences show '2 you can add' in a neutral state.
- Test: App test: an open café without optional licences has a licences tile without a warning and without the word 'missing'.

## 62. C27-second-company-manage.jpg (words, clear)
A gym's tile is called 'Menu and prices'.
- Where: native/App/Ledger/Features/Company/CompanyManageTiles.swift:59-60
- Cause: Every trade in the family 'venue' gets 'Menu and prices'. In trades.json that family also holds gym, hotel, casino, fun, skires, indoorski, pcbang, nursery, carehome, cinema and theatre.
- Fix: Use 'Menu and prices' only for foodtruck, cafe, restaurant, nightclub, pub and icecream; the rest fall through to 'Services and prices' or 'Items and prices'.
- Test: App test: the sales tile title is 'Menu and prices' for cafe and not for gym, hotel, cinema or nursery.

## 41. C09-company-equipment.jpg (art, clear)
The headline 'One thing needs care' sits directly above a large Dishwasher picture marked 'Runs well, 98%'. The thing meant is the missing Grinders, shown only further down.
- Where: native/App/Ledger/Features/Company/CompanyEquipment.swift:185-186 and :258-261 (leading)
- Cause: The headline counts missing machines, but the large picture falls back to the first owned machine when none is worn, so a healthy dishwasher stands under 'One thing needs care'.
- Fix: When something is missing and no owned machine needs care, show the missing section directly under the headline and move the healthy machine into the list below.
- Test: CompanyTradePagesTests: with one missing machine and all others healthy, the first item after the headline is the missing machine.

## 84. C79-new-equipment.jpg (words, clear)
Headline 'One thing needs care' sits above a large Dishwasher 'Runs well, 100%', and every machine is 100%. The only problem is the missing grinder.
- Where: native/App/Ledger/Features/Company/CompanyEquipment.swift:68-70, 143 and 183-187
- Cause: attention adds missing, worn and outdated things together, but the headline always says 'needs care', and leading() falls back to the first healthy machine, which is then shown large above the missing list.
- Fix: When only missing things count, say '1 thing is missing' and show the missing block before the large machine.
- Test: App test: with one missing machine and all others at 100%, the headline contains 'missing' and not 'needs care'.

## 85. C79-new-equipment.jpg (words, small)
'Opens the Marketplace' reads like a developer note; '6 machines' counts 'Furniture and interior' as a machine.
- Where: native/App/Ledger/Features/Company/CompanyEquipment.swift:235, 137 and 206
- Cause: The caption describes what the code does, and machineCount counts everything that is not a vehicle or software, so furniture is called a machine. Small.
- Fix: Caption 'Buy it in the Marketplace'; count line '6 pieces of equipment'.
- Test: App test: the header for a café with furniture does not contain 'machines'.

## 42. C06-company-perks.jpg (words, clear)
The text promises 'You see the price and the effect before you say yes', but every row says only 'Costs nothing now: nobody here gets it yet'. No price is shown, and five dense text blocks are hard for a child.
- Where: native/App/Ledger/Features/Staff/CompanyPeopleActions.swift:40 and :105
- Cause: The price is multiplied by the number of staff. With no staff every perk costs 0, so the promised price never appears, although the perk has a fixed price per person or a share of pay in the engine (StaffPerks.monthlyCost).
- Fix: When nobody gets it yet, show the price per person: '<amount> a month for each person you hire' (or '<percent> of their pay'). Keep the longer explanation for after a tap.
- Test: PerksSummary for a company without staff: every row with a price per person shows an amount above 0, and no row says 'Costs nothing now'.

## 82. C78-new-suppliers.jpg (art, clear)
Wrong pictures: Cheese shows a carton of eggs, Chocolate shows crisp packets, and Flour and Grain share one picture.
- Where: native/App/Ledger/Features/Suppliers/SupplierKit.swift:9-19
- Cause: SupplierArt points cheese at dairy_and_eggs, chocolate at snacks_and_sweets, and grain and flour at the same wheat_and_barley_tonne picture. No own pictures for them exist in the products manifest.
- Fix: Draw good_cheese, good_chocolate and good_flour and add them to GoodPictures.own, which the Marketplace also reads.
- Test: App test: all goods a café buys (goods_use.json) have different first picture keys, and cheese and chocolate have their own cell.

## 96. found in the code (more, clear)
The same good has a different picture in two places: chocolate is snack packets at the suppliers and hot chocolate in the Marketplace; flour is a pile of wheat at the suppliers and bread rolls in the Marketplace.
- Where: native/App/Ledger/Features/Suppliers/SupplierKit.swift:16-19; native/App/Ledger/Features/Marketplace/MarketCards.swift:9-13
- Cause: Two separate picture tables for the same goods.
- Fix: Keep one table and let both read it. Test: for every good the first key of SupplierArt.keys equals the first key in MarketPhoto.goodProducts.
- Test: 

## 83. C78-new-suppliers.jpg (words, clear)
A café's suppliers list starts with 'Accounting hours', 'Legal hours', 'Marketing hours' and 'Temp staff hours', before any food, and includes 'Grain'.
- Where: native/App/Ledger/Features/Suppliers/SupplierListModel.swift:42-46; native/Engine/Sources/Simulation/SupplierActions.swift:118
- Cause: The list is sorted by days of stock. Hours of work are never in stock, so they always read 0 days and come before the food. Grain is a real, very small café need (1.17% in goods_use.json), not a mistake.
- Fix: Sort by: no supplier first, then goods before services, then days of stock, then name.
- Test: App test in SupplierListModelTests: with every need covered, no service row comes before a goods row.

## 90. J05-car-dealer.jpg (art, clear)
'0 of 16 places full' under a picture of a showroom, roof and forecourt packed with dozens of cars.
- Where: native/App/Ledger/Features/Company/CarDealerSection.swift:125-131
- Cause: The page always draws the fixed painted showroom full of cars (CompanyTradeScene), whatever is in stock, above '0 of 16 places full' and 'The showroom is empty'.
- Fix: When there are no cars, show the company's own premises picture (s.picture, already passed as the fallback) instead of the full showroom.
- Test: App test: with no entries the header picture is the premises picture, with entries it is the cardealer scene.

## 92. found in the code (more, clear)
The 'Lowest price' stepper for company goods shows a different number than the line beside it. For a UK player the line says 'Not sold below £1.00' while the stepper shows about 13.54.
- Where: native/App/Ledger/Features/Build/ProductionSection.swift:236-241
- Cause: The stepper is bound to item.lowestPrice in base money, with range and step also in base money, while the note uses store.unitPrice, which divides by the currency rate (Currency.swift:100-101). Same fault as 26 and 27.
- Fix: Divide value, range and step by the home currency rate and multiply back in setLowest. Test: for a UK player the stepper number equals the number in the note.
- Test: 

## 93. found in the code (more, clear)
When renting out warehouse space, the heading shows the rent in the player's money but the stepper under it shows the Norwegian amount (starts at 2000, steps of 500).
- Where: native/App/Ledger/Features/Suppliers/WarehouseScreen.swift:170-171
- Cause: The heading converts with DeliveryMoney.server(price, code: "NOK"), but MBStepper is bound to the raw server price, so a player outside Norway sees two different numbers for one rent.
- Fix: Bind the stepper to the converted amount and convert back to the server's money when offering. Test: for a UK player the stepper number equals the heading's number.
- Test: 

## 141. E01-app-marketplace (words, small)
Listing ages are unclear and inconsistent: the same seller line reads 'Government imports, 5 years old', '1 year old' and, for Cardio machines, 'in stock'.
- Where: native/App/Ledger/Features/Marketplace/MarketItems.swift:109 (chip: 'if row.isShopStock { return "In stock" }')
- Cause: The years are the age of the machine, not of the listing, and that part is right. The shop's own machines are always brand new (GovernmentMachineShop.swift skips used ones and prices them at age 0), but the same place in the line says 'in stock'. The player cannot see that this one is new and the others are used.
- Fix: Return 'New' for shop stock, the word TradeWords.age(0) already gives, so that the line always tells the machine's age: 'Government imports, new'.
- Test: MarketCardTextTests: a shop-stock equipment row gives the subline 'Government imports, new'; a five-year-old one gives '5 years old'.

## 19. found in the code (more, clear)
The bread picture of the bakery stands on a white shadow plate that shows on dark cards.
- Where: native/App/Ledger/Resources/Content/art/trade.bakery.webp
- Cause: The cut-out kept the nearly white table with its shadow under and to the right of the bread, with an uneven edge. KNOWN.md:294 names only the tutoring picture.
- Fix: Cut the bread out again without the table, in the same job as trade.tutor.
- Test: 

## 51. found in the code (more, clear)
The court picture with the American flag is also used for law events in every country.
- Where: native/App/Ledger/Design/Events/MBEventCatalog.swift:97 and native/App/Ledger/Resources/Content/art/moment.law.webp
- Cause: The picture itself contains the flag.
- Fix: Redraw moment.law without national flags. The courtroom itself fits law events, so no other change is needed.
- Test: 

## 199. INSTEAD-Z206-empty-marketplace (art, clear)
The panel van picture has solid black rectangles on its side windows and looks like a blanked-out real vehicle.
- Where: native/App/Ledger/Resources/Content/art/equipment.van.jpg (384 x 384), chosen in native/App/Ledger/Design/Art/ItemArt.swift:140
- Cause: The picture file itself has black rectangles on its side windows and a blank patch, with the shape of a real van model. Not named in KNOWN or ACTIONS.
- Fix: Replace the file with the clean made-up van that is already in the app (native/App/Ledger/Resources/art/cells/items/van_l.jpg) or a new clean one.
- Test: No automatic test; look at the Marketplace picture of the next build. A check that equipment.van.jpg is no longer the old file (md5 9542f71ba6e2e168ddb2cf7f7fb16390) would fail today.

## 272. INSTEAD-Z206-empty-marketplace (art, clear)
The 'Fenwick Carrier panel van' picture has flat black rectangles stuck over its side windows, like censor boxes.
- Where: native/App/Ledger/Resources/Content/art/equipment.van.jpg, chosen by native/App/Ledger/Features/Marketplace/MarketCards.swift:59-73
- Cause: The picture file itself has flat black and white rectangles over the side panels and windows, left from removing a brand. The file is unchanged since the pictures; only equipment.dvan.jpg and equipment.vans.jpg were redone.
- Fix: Replace equipment.van.jpg with a clean picture of a plain, brandless panel van in the same size.
- Test: Look at the file; add it to the list of redrawn pictures so the art check covers it.

