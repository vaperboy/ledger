# Land, building, renting out and construction: sums that add up, pictures that match the house, clear words and a visible way back

Faults seen on the pictures of batch 34 and confirmed in the newest code on 25 Dec 2026. Files: native/App/Ledger/Features/Build/BuildPropertyData.swift, native/App/Ledger/Features/Build/BuildTabView.swift, native/App/Ledger/Features/Build/BuildingPicture.swift, native/App/Ledger/Design/Art/BuildingComposer.swift, native/App/Ledger/Features/Build/RentBuildingScreen.swift, native/Engine/Sources/Simulation/BuildReadOptions.swift, native/App/Ledger/Features/Build/BuildWorthViews.swift, native/Engine/Sources/Simulation/BuildWorth.swift, native/App/Ledger/Features/Build/BuildingScreen.swift, native/App/Ledger/Features/Build/DesignBuildingScreen.swift, native/Engine/Sources/Simulation/PaymentContractActions.swift, native/App/Ledger/Features/Build/LandPlotScreen.swift, native/App/Ledger/Features/Build/BuildDrawings.swift, native/App/Ledger/Features/Build/ExtendBuildingScreen.swift, native/App/Ledger/Features/Build/RentPlacesScreen.swift, native/App/Ledger/Features/Build/BuyLandScreen.swift, native/App/Ledger/Features/Contracts/ContractDealScreen.swift, native/App/Ledger/Features/Contracts/ChainSupplyContract.swift, native/App/Ledger/Features/Homes/HomeSalePage.swift, native/App/Ledger/Features/Build/SupplyContractPage.swift, native/App/Ledger/Features/Build/BuildKit.swift, native/App/Ledger/Features/Build/PlotScreen.swift, native/App/Ledger/Features/Build/PlotCards.swift, native/App/Ledger/Features/Build/PlotLook.swift, native/App/Ledger/Features/Build/WhoBuildsScreen.swift, native/App/Ledger/Features/Build/ProjectScreen.swift, native/Engine/Sources/Simulation/BuildRules.swift, native/Engine/Sources/Simulation/BuildReadModels.swift

## 205. R17-build-list-with-site, R02-build-list (numbers, clear)
Filters do not add up: 'All 3' but 'Land 1, Building 1, Rented out 0' = 2 (R02: 'All 1' with 0, 0, 0). The finished house belongs to no filter, and 'Building' means 'being built', which is unclear.
- Where: native/App/Ledger/Features/Build/BuildPropertyData.swift:24-38 (PropertyFilter)
- Cause: 'Building' keeps only building sites and 'Rented out' only let ones, so a finished building that stands empty or that the player uses belongs to no filter but All.
- Fix: Rename 'Building' to 'Being built' and add 'Buildings' for finished ones that are not let.
- Test: For a list with land, a site, a let and an empty building, every item is in exactly one filter besides All, and the counts add up to All.

## 206. R02-build-list, R17-build-list-with-site (navigation, small)
'Your property' has no back arrow, only chat and pin icons. The page is mostly empty below the rows.
- Where: native/App/Ledger/Features/Build/BuildTabView.swift:389-411
- Cause: Small. The page is opened from the map but its header has only a pin button at the right as the way back, no back arrow like the other pages.
- Fix: Put the standard back arrow at the left, calling the same showMap.
- Test: UI test: 'Your property' has the standard back button and it returns to the map.

## 207. R03-build-finished-building, R14-build-design (art, clear)
Both say '1 floor' / '3 m high', but R03 shows a two-storey mansion with a double garage and R14 a two-storey house. The same basic house also has two quite different pictures.
- Where: native/App/Ledger/Features/Build/BuildingPicture.swift:23-25; native/App/Ledger/Design/Art/BuildingComposer.swift:463-467
- Cause: The house picture is chosen from the floor area of the city lot (cityPlace?.floorM2, else 120) instead of the building's own size and floors, so a one-floor 100 m² house can get a two-storey mansion and the design page and the finished house differ. Related to KNOWN.md lines 58 and 547.
- Fix: Pass the building's own floor area and number of floors to the house picture, on both pages.
- Test: Same plot, same size, 1 floor: the picture key on the design page equals the key of the finished building, and it is a one-floor house.

## 208. R04-build-rent-building (art, clear)
A plain yellow rectangle stands alone above 'About 1 of 1 home let', looking like a missing picture.
- Where: native/App/Ledger/Features/Build/RentBuildingScreen.swift:69, 97 (units)
- Cause: The page draws one coloured square per home as a grid. With a single home that is one lone yellow block.
- Fix: Draw the grid only for two or more homes; for one home show the house picture.
- Test: With 1 home the unit grid is not shown.

## 209. R04-build-rent-building (numbers, serious)
The chosen rent is '£1,863 per home, a month' and '1 of 1 home let', yet 'Rent coming in £1,523 a month'. No line explains the £340 difference.
- Where: native/App/Ledger/Features/Build/RentBuildingScreen.swift (homes); native/Engine/Sources/Simulation/BuildReadOptions.swift:191-197
- Cause: The engine multiplies the rent by the expected share of time let: 1,863 x 0.8175 = 1,523. The page rounds that share to 'About 1 of 1 home let', so the £340 for empty weeks is hidden.
- Fix: For few homes say 'Let about 82% of the time' and add the line 'Empty weeks -£340' between the rent and the rent coming in.
- Test: Rent x homes minus the 'Empty weeks' line equals 'Rent coming in' for 1, 2 and 10 homes.

## 210. R14-build-design, R04-build-rent-building, R03-build-finished-building (numbers, clear)
The same kind of house: design promises £1,523 rent, £621 'Upkeep and insurance', '£901' left a month; once built it shows upkeep £179 and 'Left after upkeep £1,344'.
- Where: native/App/Ledger/Features/Build/BuildWorthViews.swift:49 (BuildWorthCard); native/Engine/Sources/Simulation/BuildWorth.swift:25-27, 52-53; native/App/Ledger/Features/Build/BuildingScreen.swift:117-119
- Cause: The design page counts upkeep 179 + insurance 442 = 621. A new building is not insured, so the finished house shows only upkeep 179 and 'Left after upkeep £1,344'. The promise and the result use different costs.
- Fix: Show two lines on the design page, 'Upkeep £179' and 'Insurance, if you want it, £442', and count 'Left a month' the same way as the finished house (after upkeep).
- Test: Upkeep and left-a-month on the design page equal those of the same building once it stands.

## 211. R14-build-design (numbers, small)
£1,523 rent minus £621 upkeep is £902, but the page says 'Left a month £901'.
- Where: native/App/Ledger/Features/Build/BuildWorthViews.swift:49 (BuildWorthCard)
- Cause: Small. Rent, costs and what is left are each rounded to whole pounds from the exact kroner sums, so 1,523 - 621 shows as 901.
- Fix: Work out the shown 'left' from the two shown (rounded) figures.
- Test: For many sizes in pounds, dollars and kroner: shown rent - shown costs == shown left.

## 212. INSTEAD-R08-build-land-plot (numbers, small)
£101,847 + £4,527 + £6,790 = £113,164, but 'Price £113,163'.
- Where: native/Engine/Sources/Simulation/PaymentContractActions.swift:54-57 (split); native/App/Ledger/Features/Build/LandPlotScreen.swift:38-42
- Cause: Small. The price is split into lines in base kroner and each line is then rounded to pounds, so the lines add up to 113,164 against 113,163.
- Fix: Round the total in the shown currency and give the remainder to the biggest line.
- Test: For plots in every currency the shown lines add up to the shown price.

## 266. INSTEAD-R08-build-land-plot (numbers, clear)
The sum is £1 out: Plot £101,847 + Legal and permits £4,527 + Site preparation £6,790 = £113,164, but Price says £113,163.
- Where: native/App/Ledger/Features/Build/LandPlotScreen.swift:34-38 and 90-103, native/Engine/Sources/Simulation/PaymentContractActions.swift:54-57
- Cause: The engine rounds the parts in its base money. The page then changes each part and the total into pounds and rounds each on its own, so three rounded parts can be 1 more or less than the rounded total.
- Fix: On the page, show the total and the smaller parts rounded, and show the plot line as the rounded total minus the other rounded parts. Do the same where the contract page lists these lines.
- Test: For many plots in a country whose rate is not 1, the shown parts add up exactly to the shown price.

## 213. R05-build-extend (art, clear)
Extending a 1-floor house by 1 floor draws a three-storey office block with rows of six windows.
- Where: native/App/Ledger/Features/Build/BuildDrawings.swift:335-350 (drawTower); native/App/Ledger/Features/Build/ExtendBuildingScreen.swift:49
- Cause: The drawing puts a ground floor under all storeys (drawBase, then one storey per floor), so 2 floors look like 3, and it always draws an office block, also for a house.
- Fix: Count the ground floor as floor 1 (draw floors - 1 storeys above it), and use the house picture or a narrow house drawing for homes.
- Test: For 2 floors the drawing has 2 levels including the ground floor; for a house the style is not the office block.

## 214. R06-build-rent-place (missing, clear)
The map at the top has no pins or labels for any of the 41 places, and two white outlines run off its bottom edge. The listings have no pictures either.
- Where: native/App/Ledger/Features/Build/RentPlacesScreen.swift:19-24
- Cause: The map at the top is the bare city drawing with no pins, names or numbers, cropped so that two district outlines run off its edge. The rows below do not use the place's photo, although the card has one (card.photo).
- Fix: Mark each district with its number of places, fit the map to the frame, tap a district to filter the list, and show card.photo in the rows.
- Test: The page's map model has one mark per district with places and the numbers add up to 41; every row has a picture.

## 215. R07-build-buy-land (words, clear)
A full green bar says '100% of United Kingdom's building land is on sale now', although the player already owns property. It reads as nonsense to a child.
- Where: native/App/Ledger/Features/Build/BuyLandScreen.swift:182, 219 (landLeft); native/Engine/Sources/Simulation/LandRules.swift:21-28
- Cause: The share is land left divided by land put up for sale in the whole country; one or two sold plots do not move it, so it rounds to 100%. The sentence also says 'is on sale now' instead of 'is left'.
- Fix: Say 'Plenty of land left in the United Kingdom' while more than 95% is left and show the bar with 'Land left: 60%' only below that.
- Test: With one plot sold the text does not say 100%; at 60% left it says 'Land left: 60%'.

## 216. R10-build-signing (words, small)
Two controls do the same thing under one signature box: 'Start over' and 'Clear and draw again'.
- Where: native/App/Ledger/Features/Contracts/ContractDealScreen.swift:98 and native/App/Ledger/Design/Components/MBSignaturePad.swift:109; also native/App/Ledger/Features/Contracts/ChainSupplyContract.swift:62, native/App/Ledger/Features/Homes/HomeSalePage.swift:263, native/App/Ledger/Features/Build/SupplyContractPage.swift:86
- Cause: Small. The signature pad has its own 'Clear and draw again', and each signing page adds a second button, 'Start over', that does the same.
- Fix: Keep the pad's own button and drop the pages' copy.
- Test: On every signing page there is exactly one control that clears the signature.

## 217. R12-build-own-plot (navigation, clear)
The white back arrow is almost invisible on the pale map.
- Where: native/App/Ledger/Features/Build/BuildKit.swift:406-417 (BuildFloatingBack); native/App/Ledger/Features/Build/PlotScreen.swift
- Cause: The floating arrow takes its colours from the page's look, which is dark with a see-through plate and a white arrow, but it floats over a pale map.
- Fix: Give this button its own solid light plate with a dark arrow (or a solid dark plate with a white one), independent of the page's look.
- Test: In the dark look the arrow against its plate, and the plate against the pale map colour, both have at least 3:1 contrast.

## 218. R12-build-own-plot (words, clear)
'Looks only, it earns nothing' and the columns 'Grass / Lawn', 'None / Around it', 'None / No sign' are meaningless. The lower half of the page is empty and the plot is a bare white rectangle.
- Where: native/App/Ledger/Features/Build/PlotCards.swift:45-52; native/App/Ledger/Features/Build/PlotScreen.swift:95; native/App/Ledger/Features/Build/PlotLook.swift:153
- Cause: Only the words: the choice is printed above its title without a link ('None / Around it', 'None / No sign'), and 'Looks only, it earns nothing' has no subject. The layout with Lawn, Around it and Sign is approved (KNOWN.md line 379) and the drawing waits for the new map design.
- Fix: Write 'Lawn: grass', 'Fence: none', 'Sign: none', and 'This land earns nothing yet. Rent it out or build on it.'
- Test: The plot page's text for an unlet plot names what the player can do ('Rent it out or build on it'), and no option shows 'None / No sign'.

## 219. R14-build-design (words, small)
None of the style buttons 'Victorian brick terrace', 'Georgian', 'Tudor' is marked as chosen. 'Restaurant needs 300 m², this plot is 250 m²' appears with no Restaurant button.
- Where: native/App/Ledger/Features/Build/DesignBuildingScreen.swift:131, 196; native/App/Ledger/Features/Build/BuildingPicture.swift:15
- Cause: Small. On a new plot no style is stored, so the selected style is an empty text and no button is marked, while the picture above already falls back to the country's first style. The restaurant note stands alone because a building that does not fit is left out of the buttons.
- Fix: Use the same fallback for the buttons as for the picture, and show Restaurant as a greyed button with 'Needs 300 m², this plot is 250 m²' under it.
- Test: On a new plot exactly one style button is selected, and it is the style the picture shows.

## 220. R15-build-who-builds, R16-build-site (numbers, serious)
Materials are '£120,440' on the choice page, but the site's button says 'Buy the rest · £128.5k' with nothing yet bought (all rows 0).
- Where: native/Engine/Sources/Simulation/BuildReadOptions.swift:97-106 (quote); native/Engine/Sources/Property/ConstructionPlan.swift:63-68; native/Engine/Sources/Simulation/BuildRules.swift:33, 51 against 56-58; native/Engine/Sources/Simulation/BuildReadModels.swift:79, 173-176; shown in native/App/Ledger/Features/Build/WhoBuildsScreen.swift:56-59
- Cause: The choice page prices the materials at the bare market price (120,440). The site charges the import price with freight and customs (GoodsMarket.landedPrice), 128.5k. The page's 'Saves £36,807' for building it yourself is therefore about £8k too good.
- Fix: For the build-it-yourself quote, add up the same material list and unit prices as the site uses (materialReads needed x unitPrice).
- Test: For a self-managed build in the United Kingdom: quote.materialCost == missingMaterialsCost right after the start. BuildAbroadTests.swift:20-32 covers only the project-manager way.

## 221. R15-build-who-builds, R16-build-site (numbers, clear)
'The permit takes 2 weeks either way', but the site says 'Waiting for the permit, 1 week', from 2 Feb until 8 Feb.
- Where: native/Engine/Sources/Simulation/BuildProjectActions.swift:41 with CityAreaLife.swift:211-213 (areaPermitWeeksSaved) against BuildReadOptions.swift:102 and PaymentContractActions.swift:164; native/App/Ledger/Features/Build/WhoBuildsScreen.swift
- Cause: Starting the build takes a week off the permit when the player has a good name in the area, but the quote, the contract and the note still give the full plan time.
- Fix: Subtract the same saving in the quote and the contract and say why: 'The permit takes 1 week. Your good name here saves a week.'
- Test: With a good area name quote.permitWeeks == the started project's permitWeeksLeft.

## 222. R16-build-site (words, small)
'The dates hold only if the work does not stop again', but the work has not started or stopped yet.
- Where: native/App/Ledger/Features/Build/ProjectScreen.swift:70
- Cause: Small. The note is shown for every waiting reason, also for the permit, where the work has never started or stopped.
- Fix: While waiting for the permit write 'These dates hold if the work never stops.' Use 'again' only after a real stop.
- Test: The note for a project that waits for its permit with no delay does not contain 'again'.

## 227. found in the code (more, clear)
For a house the three style buttons (Victorian, Georgian, Tudor) change nothing in the picture.
- Where: native/App/Ledger/Features/Build/BuildingPicture.swift:23-25
- Cause: For homes the function returns the house picture before the chosen style is looked at.
- Fix: Let the style choose between the house pictures, or show for houses only the styles that have their own picture. Test: two different styles for a house give two different picture keys.
- Test: 

