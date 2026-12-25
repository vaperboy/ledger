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
