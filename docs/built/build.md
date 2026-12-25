# Built: from plot to building (branch claude/w-m-build)

Engine tests run on Linux. The app is NOT compiled and no app test or UI tour has been run. No screenshots.

## Screens
| Mockup | State | Where | Differs from the picture |
|---|---|---|---|
| 1 plot for sale | built | CityFreeCard | Demand faces only when the town has people looking; otherwise good and bad points |
| 1b details | built | CityPlaceScreen (plot details) | The older facts, land rows and offers stay below, so nothing is lost. "Flats would do best here." only when people are looking and flats are allowed |
| 2 buy the plot | NOT rebuilt | ContractDealScreen (shared by all contracts) | No picture on top, read page then sign page, pay switch near the button |
| 3 your empty plot | built | PlotScreen (also opens from the map's plot page) | No "good" after the walkers figure: the game has no rule for it |
| 4 more about the plot | built | PlotMoreScreen | Extra rows: Build together, the collect-money and plaque rows, "Everything about this place" (survey, area, neighbours, offers) |
| 5 what will you build | built | BuildHereScreen | Nothing is chosen. Two more groups when allowed (Hotels and games, Farming). Mansion is a third home card. "Most wanted" marks Flats only when people are looking |
| 6 how big | built | BuildHereScreen | The building is drawn alone, not in the street. Footprint line kept. Style hidden for houses (they have one picture). "a month if let whole" for kinds that are not let to people |
| 7 how will you pay | built | BuildHereScreen | "A building company builds it" opens the old Who builds it page |
| 8 collect money | built | FundingStartScreen | No lender faces (no true list at that point). Floors and kinds appear only when opened without a choice |
| 9 free house | built | CityFreeCard | Only Buy, no Rent (owner's ruling). Good and bad points are the game's own, so no "Own garage" |
| 10 free farm | built | CityFreeCard | Rent shows only when a company of yours can use a farm, and opens the place page to sign; else "Farm for sale" |

## One rule for what fits a plot
`PlotFit` (engine) is used by Build on it and by Collect money: the town's zone rules at that place. Plots bought under these rules no longer need a minimum size or a dearer land type. A building larger than its plot is built smaller: homes, materials, crew cost and upkeep shrink by plot size / needed size (`Plot.compact`, absent in old saves). Plots and buildings from old saves keep the old rules. Test: `PlotFitTests`.

New: paying for a building all at once (`signConstructionContract(atOnce:)`, price without the 4%).

The server's venture quote does not know about smaller buildings: Collect money still prices the full-size building on a small plot. That needs a migration, which this task did not allow.

## Faults (docs/qa/screens34/build-property.md)
| Fault | State | Test |
|---|---|---|
| 205 filters | fixed | BuildPageWordsTests.testEveryPropertyIsInExactlyOneFilterBesidesAll |
| 206 back arrow | fixed | none |
| 207 house picture size | fixed | none |
| 208 lone unit square | fixed | none |
| 209 empty weeks line | fixed | BuildPageSumsTests (shown difference) |
| 210 upkeep and insurance | fixed on the worth card | none |
| 211 rounding of "left" | fixed | BuildPageSumsTests.testShownPartsAddUpToTheShownTotalInAnyCurrency |
| 212, 266 price lines | fixed | same test |
| 213 extend drawing | fixed | none |
| 214 rent places map | the empty map is removed, rows have pictures. Offers carry no district, so no marks or district filter | none |
| 215 land left words | fixed | BuildPageWordsTests.testAlmostUntouchedLandIsNotCalledAHundredPercent |
| 216 two clear buttons | fixed | none |
| 217 back arrow contrast | fixed | none |
| 218 dressing words | fixed | BuildPageWordsTests.testTheDressingWordsSayWhatEachOneIs |
| 219 style marked, restaurant | fixed: first style marked; kinds that do not fit are listed with the reason | none |
| 220 material price | fixed | BuildPageSumsTests.testTheMaterialsQuotedForRunningItYourselfAreWhatTheSiteAsksFor |
| 221 permit weeks | fixed | BuildPageSumsTests.testTheQuotedPermitIsAsLongAsTheStartedOne (does not force an area saving) |
| 222 "again" note | fixed | none |
| 227 style buttons on houses | hidden for houses | none |

"none" means view-only and no test was written; no fix in the app half was seen to fail first.

## D116 and the clickers' five "build" items
Merged claude/w-m-places (it owns the plot's first page and `.mbDayNightLook()`); this branch keeps one plot page and one More page.
| Item | State | Test |
|---|---|---|
| one set of plot and building pages | done: What, How big, Pay use the day and night look; so does Collect money | PlotPageReadsTests (fixed hours) |
| warn when daily payments empty the account | done: counts every running payment, the plot's too | PayOutlookTests |
| Build with two friends as a way to pay | done: a row on Pay, opens today's chooser | none |
| building it yourself | done: "Who builds it?" on Pay; "You" shows due today, materials, builders and Start building | tour steps updated, not run |
| land tax before signing | done for plots bought from the city. Not on a district plot: its place, and so its tax, is known only after buying | none |

## For the join
- Likely compile errors: BuildHereScreen.swift, CityFreeCard.swift, PlotScreen.swift, FundingPlaceSection.swift (FundingStartScreen), WhoBuildsScreen.swift, ContractPurchase.swift.

## Second stage: map-property-homes-market
App not compiled, no screenshots, no UI tour. `SaleStageTests` (app, not run) covers which state a sale is in.
| Mockup | State | Where / differs |
|---|---|---|
| 1, 2, 7a, 7b, 7i browse | built | MarketHomesSection. Ready built keeps its list and city chips. Tabs are chips. Buildings from players use one plain picture; plots from players have no picture. State land rows have no picture |
| 3 country | not rebuilt | the existing country sheet |
| 4, 4b to 4e, 4k, 4l, 7c, 7g, 7m, 7q | built | SaleListingPage, one page for homes, plots and buildings. No "usual price" line on the page (it is under the seller row), no seller level, no "7 real days" |
| 4f contract | not rebuilt | SalePaperPage as before |
| 4g rooms | built as a list | HomeListingRooms, not the two-column grid |
| 4h price and seller | built | market strip, how it is sold, report or block |
| 4i, 4j, 4n, 4o, 7d, 7e, 7h, 7n, 7p | built | same page. Your own home's page in the house now has a "Your sale" row that opens it |
| 5, 5b, 7f rent and lease | built | HomeRentalPage, signature on the lease paper |
| 6, 6b, 6c, 6d plots and buildings | built | SaleListingPage. No district, area or month change (the server sends none) |

Likely compile errors: HomeSalePage.swift, HomeVisits.swift, HouseScreen.swift, PlaceSalePages.swift.

## D120 to D122
next-build (batch 39, which holds this branch's earlier work) was taken in first. Nothing here is compiled or run in the app.

| Older picture | State |
|---|---|
| city-life: own buildings, building together, market prices, landmarks, funding | pages already built from these sheets before 25 Dec; not rebuilt and not compared picture by picture |
| homes-listing-photos, homes-parking-rooms, homes-natural-plots | art sheets; the pictures are what the home pages already show |
| buildings-that-grow | not looked at |
| hiring-stores-buying-homes.html, the homes part | covered by the homes market; not compared picture by picture |

D122, one way in:
| Feature | State |
|---|---|
| homes market | one opener (`openHomesMarket`) for My home and Repairs. The page outside the phone only shows while Marketplace is still locked |
| plot | two pages for land for sale remain: the map's plot and `LandPlotScreen` from Buy land (plots by district, another rule). Joining them changes how land is bought |
| build together | Pay step, the plot's More page and the map panel. Both rows were asked for; needs the entrance table |
| collect money | Pay step and the plot's More page, as drawn |
| rent a place | `RentPlacesScreen` (the places builder's) lists what AirStay lists |

## Older pictures: the gaps list (docs/qa/OLDER_MOCKUPS.md)
| Picture | State |
|---|---|
| city-life/own-buildings.jpg 7, choose a style | done: architect tiles have a picture (on a building a business of yours uses), Yours / gold / Locked, chosen in place with one button. The line "bold styles only on the nightlife street" is left out: the game has no such rule. Test: OlderMockupGapTests (not run) |
| company-pages-2.jpg 14, See on the map on a development | not done: a development has no place on the map; it needs a location rule first |
| thirteen-screens.html 11, repair row | done: the building pages show the open job and open the existing job page. No test |
| city-life/traffic.jpg 6, Admin road project | done: the planned road is drawn and the places it takes are labelled. No test, not seen on a phone |
| phone-apps-eleven.jpg, Admin overview | done: Trades today (new server file 0595_admin_trades_today.sql, test admin_today.sql passes on a local database, not applied anywhere live) and Open reports |

Maintenance mode keeps its switch on Launch, as the list says.


## One way in (docs/qa/ONE_WAY_IN.md, part 2, "build")
| Row | State |
|---|---|
| BuyLandScreen, LandPlotScreen, BuildCityPicker | not done, nothing moved. Removing them would take away two things: paying for land over time (the shared city takes one payment) and buying land in a town with no open map where the player already has a business or property. Both need a decision or server work first |
| Rent, Sell and Dress rows in the plot's More | done. They are on the plot's first page; while paying, building or letting it keeps Dress and "See the letting" |
| "Everything about this place" for a plot | done. Survey, what is allowed, name in the city, party and bids, area prices and the starter rule are on the plot's More page; the second page is gone |
| HomesForSalePage and `.homesForSale` | done. It was only shown if the Marketplace was locked, which it never is (level 1). Back from "Find a run-down home" was not tried on a phone |
| Places kind in Marketplace | done. Private sellers' buildings and plots are under Homes, sorted with it; a search over All also finds ready built homes in every city of the country. Homes listed by players are not in that search. No rent listings were in Places, so nothing had to go to AirStay |
| dead code: BuildWayRow, PlotFigures | deleted |

Test: OneWayInBuildTests (not run). The app was not compiled.
