# Places, cities, homes and people (branch claude/w-m-places)

Not compiled and not seen on a phone. Every changed Swift file parses (`swiftc -parse`), design-guard passes, the engine tests named below ran on Linux.

## Screens
| Picture | State | Where |
|---|---|---|
| plot first page (D116: plot-to-building 3 with Rent, Sell, Dress from places 1a) | built | `Features/Build/PlotScreen.swift`, also what the map opens for your own plot |
| plot More page | the build builder's `PlotMoreScreen` (one set of pages); my "About this plot" page was removed | same file |
| places 2a Building you rent | built | `Features/Company/BusinessPlacePage.swift`, opened from a row on Places |
| places 2b No place yet | built | same file; replaces the empty Places and empty Building pages |
| places 4a, 4b Cities | built | `Features/Build/CitiesPage.swift`, used by the map title and founding |
| homes 1 Home on the map (new pictures) | built: address, sentence, price line, Who lives here row, reasons, See this building | `Features/Build/CityPlacePanel.swift` |
| homes 2 Free home | built: See this house, no rent button | same |
| homes 3 Who lives here | built: two known people large, the others as rows | `Features/Build/CityPersonCard.swift` |
| homes 4 One person | built | same file, `CityPersonPage` |

## D116 and the day and night look
One shared helper: `.mbDayNightLook()` (`PlacePageKit.swift`), rule `DayLight.isDay` (7 to 19 cream), looks `MBAppLook.plotDay` and `plotNight`. The look is read when a page is made, so an open page does not change. Applied to the plot first page, the More page it opens and the city place page for land. `BuildHereScreen` is the build builder's and does not use it yet. Tested with fixed hours: `PlotPageReadsTests`.

## Clickers, heading "places"
| Item | State |
|---|---|
| Homes pictures were the first round | done: built from the new pictures |
| "Same as you paid" while the plot is being paid off | done: only "worth today" while the contract is open, then the signed total (`PlotPageReadsTests`) |
| House card says "to rent or buy" | done: a whole house has no rent button and says "The city sells it". Its button is "See this house" as in the second-round picture, not Buy |
| "Protect it" promises guards | done: "Insurance, alarm and cameras" on the More page |

## What differs from the pictures, and why
- "Works at your cafe" on a person: staff are not linked to city residents. Only regulars are known.
- Person page: the portrait we have, not a painted half body in a room.
- Cities: place counts and "You rent 1" are not on the cards. "Bergen opens next" says the least full open city.
- Cities: the card picture is the drawn city map.
- Rented place: "Fair for this street" and "Full at lunch" have no true number; a full place says "Full".
- Rented place: the floors label shows only when the city building has more than one floor.
- No place yet: the office price is the cheapest place to rent for this trade in your city, left out when there is none.
- Free plots and farms keep the build builder's card (`CityFreeCard`); whole houses use the homes pictures.

## Kept features that the pictures do not show
On the plot page: contract payments, open the build, see the letting, stop selling, published listing. On "More about this place": the contract figures, frozen notice, close this location.

## Faults
| Fault | State |
|---|---|
| 205 filters do not add up | fixed by the build builder's change, merged here |
| 206 no back arrow on Your property | fixed, no test |
| 207 one-floor house drawn with two floors | fixed for place and design pages with the map's own chooser, `OneFloorHouseTests` |
| 213 extending draws an extra floor | fixed by the build builder's change, merged here |
| 217 back arrow lost on the plot's pale map | gone: the plot page has a header on a calm ground |
| 218 meaningless words on the plot page | gone: the rebuild removed them |
| 208 to 216, 219 to 227, 266 | not mine (renting out, buying land, design, building site) |

## Merging
- The newest `origin/claude/next-build` (batch 37b) and `origin/claude/w-m-build` are merged.
- Conflicts I decided, for their builders to check: the `PlotScreen` first page is mine; `BuildingPicture` uses the build builder's `homeArea` with the map's house chooser; in `FundingPlaceSection` the collect-money screen of `w-m-build` replaced next-build's version of the same blocks; `BuildPropertyData` and `BuildDrawings` take the build builder's fixes (faults 205 and 213 are theirs now).
- `keep-guard` reports three removals that come from `w-m-build` and have no line in `REMOVALS.md`: `CityWantsHome.swift`, `DesignBuildingScreen.swift` and the test `testAPlotTooSmallForABuildingRefusesIt`. The first two are replaced by the approved pages (D115, D116); the test goes with the rule that a large building is built smaller. I did not add the lines.

## Second stage (D118)
### map-city-your-place-and-theirs
| Picture | State | Where |
|---|---|---|
| 1a to 1k your own place, one page | built, with More about this place | `CityPlacePanel.swift` (`CityPlaceScreen`) |
| 1m to 1o your land | the plot pages of the first stage | `PlotScreen.swift` |
| 2a to 2i another player's place | built on the same page | `CityPlacePanel.swift` |
| 3a to 3c Protect | built | `CityAreaPages.swift` |
| 4a to 4e Change use | built | `CityUseChangePage.swift` |

Differs: the picture at the top is the building, not the street; no company logo or face beside the headline; "Contests" and "Change use" rows come from the existing neighbour actions; no price comparison line under Buy and no two-mark slider (the average is online only, shown as before under More); "Go inside", "Let it out" and "Stop selling" stay as buttons rather than rows. On Protect, the old value reads "was X". Change use: see the other block reasons in my own wording; the no-answer page no longer shows the server's error text.

### map-property-your-places
| Picture | State | Where |
|---|---|---|
| 1a to 1d My home | built, with Repairs and collections | `HouseScreen.swift`, `HomeRepairsPage.swift` |
| 2a to 2e a building you own | built only for city-bought places without a building record; buildings you built keep their page | `BuildingScreen.swift` |
| 3a to 3c Rent a place | built | `RentPlacesScreen.swift` |
| 4a Let it out, 5a to 5c Sell it | built | `PlaceListingPage.swift` |
| 6a to 6d Use in a business | built; 6c shows in the same sheet | `BuildingUseSheets.swift` |

Differs: with one home the Map still opens it directly; Rent a place shows up to six photos with price tags on a plain ground, not the city map; 5c has no paid and got figures (not kept by the game); 4a and 5a show the building, not the street.

## Not done
- `BuildingScreen` for buildings you built yourself does not follow sheet 2 yet.

## 24 December pictures (D121) and one way in (D122)
| Picture | State |
|---|---|
| city-life/people 1, tap someone | the one person card (`CityPersonCard`), now also what Who lives here opens; my separate person page is deleted |
| city-life/people 2, 3, 5, 6 | already pages of their own (Customers, Team, tenant choice); not changed by me |
| city-life/people 4, who wants to live here | on the plot card and plot page as the build builder made them (plot pages keep D116) |
| city-life/own-buildings 1 to 5, 7 | already built (the map card, floors, one floor, rebuild, shop, style); "Open the building" is the card's button |
| city-life/own-buildings 6, rented place upgrades | built, see below |
| city-life/areas 3, why this place | the map card is the map builder's `CityPlaceCard`; not checked against this picture |
| city-life/areas 1, 2, 4 to 9 | map layers and notices, the map builder's |
| city-life/service-jobs | built earlier; not changed |
| companies-that-grow, homes-cheap-and-luxury, homes-listing-photos | art sheets; the pictures are in the app already, no page to rebuild |

One way in: a place with a city spot opens one page (`CityPlaceScreen`) from the map card, the company's Places list and the building route. It gained Improve this place, Move or buy, Sell it, and the contract with "Close this location" under More. `PremisesPlacePage` and `BusinessPlacePage` remain only for places with no city spot and companies with no place. One city chooser (`CitiesPage`), also on Buy land. Not merged: the home-building city list in `HouseScreen`, and the floors page next to the place page for a building with floors.

## The three removals keep-guard named
`DesignBuildingScreen.swift` lives on as `BuildHereScreen`, `CityWantsHome.swift` as `CitySeekerList` (both listed in `REMOVALS.md` by their builder). `testAPlotTooSmallForABuildingRefusesIt` is in `CityRulesTests.swift` again. keep-guard now passes.

## docs/qa/OLDER_MOCKUPS.md, heading "places"
### Gaps
- [x] `city-life/museum-fairness.jpg` 1: "Your museum" row on a house with a gallery; cars stand in the gallery and garage pictures.
- [x] `city-life/museum-fairness.jpg` 3: a friend's museum opens from their house card; one heart count. Their profile page is unchanged.
- [x] `city-life/own-buildings.jpg` 5: pictures on Now, After and Join; joined size and rent; one button for a let shop. Differs: the game has no "tenant must agree" rule, so a town tenant gets 8 weeks notice, your own business moves out, and a player tenant opens the floor page.
- [x] `home-from-map.jpg` 2: room tags, eye, cars in the photo, street and city, Renovate, Let, Sell, room hint. Renovate is the extend floors and finish rule, on buildings you own only. The new drive positions were checked on composed pictures, not in the app.
- [ ] `home-from-map.jpg` 3: floor, wall and light choices need 224 layer pictures that do not exist. No code change.

### Yesterday's picture counts
- [ ] `city-life/areas-layers.jpg` 9: the rows of what the land gives and the survey are on your countryside plot's first page and on a free plot. The coloured zones on the map are not drawn, and only your own land can be surveyed.
- [x] `city-life/own-buildings.jpg` 6: `PremisesUpgradePage`: the landlord warning, pick upgrades, one Upgrade button. Only upgrades the game has (tables, plants, lights, roof); walls, styles and season are one row below.
- [x] `city-life/market-prices.jpg` 2: the plot for sale shows address, price, market price and last sales, then Buy. No "Make an offer" on the city's own land.
- [x] `city-life/market-prices.jpg` 3: a floor's rent shows the market price like Let it out. No chance within 2 weeks exists for a floor.
- [x] `hiring-stores-buying-homes.html` Home for sale: day by day or cash. Rent, mortgage, price history and buyer count do not exist for a ready-built home. Homes sold by players keep their page.
- [x] `hiring-stores-buying-homes.html` Home (yours): done with `home-from-map.jpg` 2.
- [x] `hiring-stores-buying-homes.html` Garage: true car sizes and a Move mark on All your cars.

## The engine tests could not start
`ClockScanTests.swift` in the shared next build listed six files twice, which crashes every test run ("Dictionary literal contains duplicate keys"). The entries are combined here, and one sentence with "friends in" is allowed.

## Where a compile error is most likely
`PlaceListingPage.swift`, `TradeListingEditor.swift` (members no longer private), `RentPlacesScreen.swift`, `HomeRepairsPage.swift`, the `@ViewBuilder` switches in `CityUseChangePage.swift`, and
`CityPlacePanel.swift`, `FundingPlaceSection.swift`, `PlotScreen.swift`, `CityPersonCard.swift`, `BusinessPlacePage.swift`, `CitiesPage.swift`, app tests that name removed functions.

## Checked
Engine builds; 98 tests passed: TogetherPhone, PlaceSentences, PlotPageReads, CityTownsPage, CityOpenTowns, CityPlacePages, PlotFit, BuildReadModel, PaymentContract, CityRules, PlotLetting, CityInsight. design-guard passes, changed Swift files parse.

## Not checked
No Mac build, no app tests, no UI tests, no pictures, large text and narrow phones. The full engine suite was not run.

Last run: 195 engine tests in the word scans, homes, floors, plots, cities and places suites, all passing after the scan fix. The full suite was not run.
After joining the shared next build again: 195 tests, 1 failure. The clock words scan lists sentences in `PrivateOffersView`, `InboxMailRow`, `InboxWords` and `RankHeroView`. Those files are the same here as in the next build, so they are left to their owners.

## One way in (D122)

BuildingScreen and its premises page are gone. The route `.building(id)` (saved paths included) now opens `BuildingFloorsPage`.

| Was on BuildingScreen | Now |
|---|---|
| Open my home, picture, floors, size, lets, condition, rent, upkeep, left, worth | `BuildingFloorsPage` |
| Town rent (set, change, stop; unit by unit on floors, or Home by home on the rent page) | `BuildingFloorsPage` |
| Use in a business, stop using it | `BuildingFloorsPage` |
| Extend, see the work | `BuildingFloorsPage` |
| Sell, insurance, contracts, frozen notice | `BuildingFloorsPage` |
| Published for rent card | `BuildingFloorsPage` and the place page |
| Production, stock, recipe, sell leftovers, move stock sheets | `BuildingFloorsPage` |
| Whole building letting | row "Let it out in AirStay" (`AirStayLettingsPage.placeFocus`, `AirStayLettings.swift`) |
| Premises with a city place: sale, lease, listing states, their buttons and hints | place page (`PlaceHoldingActions` in `CityPlacePanel.swift`) |
| Premises without a city place | `CityPlaceScreen` (`UnmappedPlacePage`), with Let it out in AirStay and Sell it |

`enum BuildingScreen` in `BuildingFloorsPage.swift` only keeps `monthlyCosts`, because `RentBuildingScreen.swift` calls it and was not ours to edit.

- Second "Go inside" and "Open the property": hidden when the home part shows. The house "Go inside" button only worked for a home, so it is gone. The row is now "Open the building".
- "Extend it" and "Sell it" after moving a business in: removed.
- Tags on the home photo: labels. Rooms open from the room cards, the garage from the Garage row.
- "Protect it": opens Protect the place only; hidden without a city place that is yours.

Not done or not checked: no Mac build, no app or UI tests, no pictures. Swift files parse and design-guard passes.
### Two rent buttons become one (Q7)
Moved: the Map's "Rent for X" opens the AirStay listing with that company filled in; "See it in AirStay" shows only when no company fits; "Buy for X" stays. AirStay lists the same companies and money as the Map did (`cityOfferCandidates`), refuses a reserved starter place with the reason, says how many places fit, and lists shopping centres with free units (they are still signed on the unit page). "Find a place" on the company's place page and on Change use open AirStay.

Not done: `RentPlacesScreen` and `.rentPlaces` stay for the Map builder. A company that already has a place gets "Move here" preselected; the old Map button added a second place, and "Another store" shows only once more locations are open.

### Letting on the place page and premises page
Moved: AirStay > Let out changes, stops and ends a whole-building letting and opens at one building. The Map place page has one row, "Let it out in AirStay". `RentBuildingScreen` keeps home-by-home town rent and that row.

Not done: the premises page in `BuildingScreen.swift` (other builder). It should call `store.openApp(.airStay, request: .airStayLetting(AirStayLettingsPage.placeFocus(buildingID)))`. Home-by-home town rent is not on the floors page yet.

Not checked: no Mac build, app tests, UI tests or pictures.

### Still open after joining both (D122)
- Home by home town rent is still on `RentBuildingScreen`, not on the floors page.
- Shopping centre units are listed in AirStay but signed on the unit page.
- `RentPlacesScreen` and `.rentPlaces` stay until the Map side removes them.
- "Let it out in AirStay" from the floors page opens Let out at that building; check it on a phone.
- A company that already has a place can again keep both places when renting from the city, as the Map button did. Not tried in the app.
- The app was not compiled and no app or screen test ran.
Last check after joining the shared next build: engine builds, 91 tests in the scan, place, city and floor suites ran; the one failure, a moved sentence in the clock words scan, is fixed and that scan was run again. The full suite was not run.
