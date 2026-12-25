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
| 205 filters do not add up | fixed, `PropertyFilterTests.testEveryThingIsInExactlyOneFilterBesidesAll` |
| 206 no back arrow on Your property | fixed, no test |
| 207 one-floor house drawn with two floors | fixed for place and design pages with the map's own chooser, `OneFloorHouseTests` |
| 213 extending draws an extra floor | fixed, `PropertyFilterTests.testAnExtendedHouseDrawsAsManyLevelsAsItHasFloors` |
| 217 back arrow lost on the plot's pale map | gone: the plot page has a header on a calm ground |
| 218 meaningless words on the plot page | gone: the rebuild removed them |
| 208 to 216, 219 to 227, 266 | not mine (renting out, buying land, design, building site) |

## Merging
- `origin/claude/next-build` is merged (its day report compile error is fixed there now).
- `origin/claude/w-m-build` is merged (commit 598de3be). Conflicts I decided, for its builder to check: `PlotScreen` first page is mine; `BuildingPicture` uses its `homeArea` with the map's house chooser; in `FundingPlaceSection` its collect-money screen replaced next-build's version of the same blocks.
- Where the calm map and place-pages both changed the map files, the calm map was kept, so place-pages' changes in `CityMapView`, `CityMapScene`, `CityMapPainter`, `CityMapData`, `CityAreaCards` and their tests are not here. The map's builder should check ways back from the list and Buy land, and the grouped list.

## Where a compile error is most likely
`CityPlacePanel.swift`, `FundingPlaceSection.swift`, `PlotScreen.swift`, `CityPersonCard.swift`, `BusinessPlacePage.swift`, `CitiesPage.swift`, app tests that name removed functions.

## Checked
Engine builds; 96 tests passed: PlaceSentences, PlotPageReads, CityTownsPage, CityOpenTowns, CityPlacePages, PlotFit, BuildReadModel, PaymentContract, CityRules, PlotLetting, CityInsight. design-guard passes, changed Swift files parse.

## Not checked
No Mac build, no app tests, no UI tests, no pictures, large text and narrow phones. The full engine suite was not run.
