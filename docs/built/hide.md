# Hidden for later (build 79)

One list: `native/Engine/Sources/GameCore/LaterFeatures.swift`, `LaterFeatures.hidden`. Removing a line brings that feature back. Rules, data, art and pages are all still in the code. Line numbers are as of this commit; app paths are under `native/App/Ledger/Features`, engine paths under `native/Engine/Sources`.

## Ways in that are closed

### `trophiesAndCollections`
- `Profile/ProfileBento.swift:78` Profile row "trophies".
- `Group/GroupHome.swift:283` row "Year trophies"; `:293` "win a year trophy" reads "grow your good name".
- `Group/GroupGoals.swift:98` goal reward no longer says ", a trophy".
- `Trophies/TrophyShowcase.swift:143` year trophy strip (Group and Profile).
- `Trophies/ProfileShelf.swift:84` "Collections" row. The shelf of cards and collectibles stays.
- `Friends/PlayerProfileView.swift:170` other players' trophy count.
- `Luxury/MuseumPages.swift:177` "Trophy cabinet" room, unless a trophy is already on show.
- `Phone/PhoneAppHelp.swift` Profile help no longer names trophies.
- Kept: achievement popups and celebrations.

### `marketResearch`
- `Company/GrowthBrandResearch.swift:31` Research row (company market page), `:147` and `:152` Research tab, `:200` survey row on the Brand tab, `:286` order rows.
- `Company/CompanyManageTiles.swift:99` tile reads "Brand".
- `Root/LoadingBackdrop.swift:122` loading tip.
- `Businesses/Unlocks.swift:52` level 11 row is out of the unlock list, "next unlock" and "new at level".

### `assistantManager`
- `Staff/ManagerPage.swift:205` row "Assistant manager".
- `Company/CompanyManagement.swift:120` the open post in the roster.
- `Businesses/GrowthPaths.swift:55` no staff member's next step is "assistant manager".

### `franchise`
- `Founding/FoundCompanySteps.swift:149` "Take a franchise" when starting a company (the only way to brand pages and to applying).
- `Franchise/CompanyFranchise.swift:76` "Franchise this company" (Grow, ownership, Group).
- `Company/EntityExpansion.swift:33` "Franchisor" step of the growth ladder.
- `Company/CompanyOwnership.swift:190` "More" detail no longer says franchise.
- `Company/GrowthBrandResearch.swift:13` group brand help no longer names franchise fees.
- `Settings/SettingsAlerts.swift:31` franchise alert switch.
- `Businesses/Unlocks.swift:52` level 18 row; `Businesses/Gates.swift:86` unlock roadmap.
- `Businesses/Ambitions.swift:135` goal reads "A branch abroad".
- `Events/StrategicDecisionsCorporate.swift:69` decision "Look at franchising".
- `Businesses/FranchiseBrands.swift:450`, `:457` Inbox answers to brand applications.

### `footballClub`
- `Businesses/SpecialFamilies.swift:11`. The club was already retired; it now hangs on the same list.

### `buildingCustomising`
- `Wardrobe/CompanyLookModel.swift:31` Walls, Roof, Season, Styles tiles.
- `Company/PremisesUpgradePage.swift:49` "Walls, roof and season".
- `Build/CityPlacePanel.swift:655` reads "Tables and lights".
- `Build/BuildingFloorsPage.swift:319` "Change style".
- `Build/BuildHereScreen.swift:395` house look and style choice when building: the preset is built.
- `Company/CompanySettings.swift:76` reads "Logo and banner".
- `Simulation/GoldCosmetics.swift:63` building styles are out of the Store and boxes.

### `allPrices`, `discounts`, `ownProducts`
- `Company/CompanySales.swift:168` "All prices" control; `:257` company discount; `:138` hint.
- `Company/ItemPriceSheet.swift:238` "All prices" link; `:417` item promotion.
- `Company/NewItemSheet.swift:92` "Your own" field. "Add a product / service" stays.

### `companySwitching` (page 25)
- `Company/CompanySettingsScreen.swift:20` "Switch company" cards and "See all".
- `Company/CompanyDetailView.swift:167` the line no longer says "Switch company".

### `weeklyPlan`
- `Businesses/WeeklyFocus.swift` the weekly tick posts no "Weekly plan" question. A plan already picked still ends with its result.
- `Businesses/Unlocks.swift` the level 14 row is left out of the listed rows (level up, roadmap, rewards).
- `Features/Root/LoadingBackdrop.swift` the loading tip.
- No mission, goal, tutorial step or notification named it.

### `inventedDayOffers`
- `Simulation/DayLoop.swift` a day's drop never makes a bulk order, press story or cheaper rent offer. A day that rolls "offer" drops nothing; every other roll is as before.
- The pages that show an offer (day report, Home "Needs you", company Today, popup) only show one that exists, so none appears.

## The settings page is still there
Its entrance ("More" on Manage, the line on Today, a stopped company's "needs you") is kept, because these have no other way in or only a partial one:

| On the page | Other way in |
|---|---|
| Name | Company look |
| Papers and licences | only from a warning, for licences |
| Owners and dividends | Group, once Group is open |
| Manager, "Let them decide" | Team |
| Close for a while | none |
| Open again | the company's Today |
| Close for good | none |
| Still running | the stopped company's Today |
| Look (closed company) | none while closed |
| Needs you, Places here and abroad, Licences, Brand, Jobs and offers | none or partial |
| Contracts, joint venture partners, software | partial |

## Saves that already have one

| Save has | What happens | Proof |
|---|---|---|
| Assistant manager | Row and roster post stay, can be changed or let go. An unanswered "hire an assistant" question can still be answered. | `testAnAssistantAlreadyHiredStaysAndCanBeReached` |
| Franchise of its own | Franchising page, units, alerts stay. | `testARunningFranchiseStaysAndANewOneIsNotOffered` |
| Franchise shop | Franchise card on Grow and alerts stay. | `testAFranchiseShopKeepsItsAlerts` |
| Brand application not yet signed | No answer arrives and it cannot be signed. It cost nothing and lapses as before. | not tested |
| Football club | Runs as before. | `testAFootballClubCannotBeStartedAndOneOwnedKeepsRunning` |
| Paid research order | Arrives with its message; that company keeps the Research tab with its reports. No new order. | `testAPaidResearchOrderStillArrives` |
| Decorated building | Keeps its look and its look pages. | `testADecoratedBuildingKeepsItsLookPages` |
| Own product or service | Stays on sale. | `testAnOwnProductStaysOnSale` |
| Company discount running | Shown until it ends (there never was an end button). No new one. | `testADiscountAlreadySetRunsItsWeeksAndEnds` |
| Item promotion running | Shown on the item; can be changed or ended. | not tested in the app |
| Owned building style | Stays owned. An owned architect roof style can be put on (Company look "Styles", and "Change style" on your building, showing owned ones only). | `testStoreAndBoxesOfferNoBuildingStyleButOwnedOnesStay`, `CompanyLookTests.testAnOwnedRoofStyleCanStillBePutOn` |
| Open weekly plan, open day offer | Closed on load; nothing is paid or given. A cheaper rent or press story already paid for runs until it ends. | `testAnOpenWeeklyPlanAndOfferAreClosedOnLoad` |
| Open franchise question | Closed on load; the message stays in the Inbox, no money moves. | `testAnOpenFranchiseQuestionIsClosedOnLoad` |

## Goals
No mission, Battle Pass step or level reward asks for anything hidden. The only missions that name the football club need an owned club. One ambition line changed wording (above); no goal was added.

## Proof
`native/Engine/Tests/LedgerTests/LaterFeaturesTests.swift`, 13 tests, pass on Linux. `testEveryWayInAsksTheOneList` reads the app source and fails if an entrance loses its check.
App compile: run 51890738841 on `5c778dbb4`, success. After it only `Businesses/Gates.swift` (the unlock roadmap uses the listed rows) and engine tests changed.
`LevelGatesTests` and `LevelRewardsTests` expected the two hidden level rows in the unlock lists; they now expect the listed rows.
The suites that touch these features were run, not the whole engine suite (the balance simulations were not finished).
Still failing, also in `docs/qa/ENGINE_TESTS_77.md`: `CountedOneWayTests`, `FailureAndGrowthTests` (2), `PricingTests` (3), `StoreOldSaveTests` (2), `StoreForecastTests` (2), `MoneyLiteralLintTests`, `GoldenSaveGeneratorTests`, `ScenarioTests.testFranchisorGetsUnitsAndRoyalties`.
Failing and not on that list, in files this branch does not touch: `SupplierProfileTests.testCheaperThanGovernmentFactNeedsALowerPrice` ("20 %" against "20%"), `TypedMoneyTests.testEveryPlaceThatTakesATypedAmountChangesItIntoTheGamesMoney` (`Marketplace/MarketplacePlayers.swift`).

Weekly plan and day offers (26 Dec): `testHalfAYearBringsNoWeeklyPlanAndNoInventedOffer` (43 days with an offer and weekly plans before, none after). Tests of the offers and the plan now call `DayOffers.make` and `WeeklyFocus.offer` themselves.

## Not tested
The app was not run; no screen was looked at. App unit tests and UI tours were not run. Tour and screenshot steps that used a hidden entrance were moved to "What is in it" or dropped.

## Page 26, not built
How it works today: `Businesses/CompanySetup.swift:184` calls `SalesItems.startNothingOffered`. A new company gets the trade's usual items in its list, all switched off; the player switches some on or adds one.

## Choices to confirm
- Settings page kept (table above); only the switcher is gone.
- "Company look" still has its own "Switch company" button (picks which company to dress). Not touched: it is the character worker's area.
- Company "Analyst report" (needs a market analyst) is kept: the book showed the paid research reports.
- "Tables and lights" upgrades of a rented place are kept; only walls and roof are hidden.
- Cards, collectibles, boxes and achievement popups are kept.
- The player card may still draw trophy art.

## Noticed, not decided
- The press interview question ("A reporter wants an interview") and the random inbox events are also made up by the game. Not touched: only the weekly plan and the day offers were named.
- Closing a company is only on the settings page.
- A trade with no catalogue items left to add now shows "Nothing new to add right now." with no own-name field.
