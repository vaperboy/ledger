# Places, cities, homes and people (branch claude/w-m-places)

Not compiled and not seen on a phone. Every changed Swift file parses (`swiftc -parse`), design-guard passes, the engine tests named below ran on Linux.

## Screens
| Picture | State | Where |
|---|---|---|
| places 1a Your plot | built | `Features/Build/PlotScreen.swift` (also what the map opens for your own plot) |
| places 1b About this plot | built | `Features/Build/PlotMorePage.swift` |
| places 2a Building you rent | built | `Features/Company/BusinessPlacePage.swift`, opened from a row on Places |
| places 2b No place yet | built | same file; replaces the empty Places and empty Building pages |
| places 4a, 4b Cities | built | `Features/Build/CitiesPage.swift`, used by the map title and founding |
| homes 1 Home on the map | built as the card: kind, address, sentence, households, Details and Who lives here | `Features/Build/CityPlacePanel.swift` |
| homes 2 Free home | built: no rent button on a whole house; See this house | same |
| homes 3 Who lives here | built | `Features/Build/CityPersonCard.swift` |
| homes 4 One person | built | same file, `CityPersonPage` |

## What differs from the pictures, and why
- "Works for you" and "Your tenants" on a household: staff and tenants are not linked to city residents. Only "regular" is shown.
- Home seekers on a free house (9 older couples ...): the game has this for free plots only, and the designers' notes dropped it for houses.
- Free home card: one button, See this house. The owner chose "Only buy", and Details would have opened the same page.
- Walking time on the Who lives here picture and the Nilsen Kaffe label: left out; the picture is the building itself.
- Person page: one large face, not a painted half body (those pictures do not exist yet).
- Cities: place counts (3,600, 1,800) and "You rent 1" are not on the cards; the card says your businesses and properties. "Bergen opens next" says the least full open city, not "Oslo now 67".
- Cities: the card picture is the drawn city map, not the painted view.
- Rented place: "Fair for this street" and "Full at lunch" have no true number; a full place says "Full". The headline is made from the place's state and last month's result.
- Rented place: the floors label shows only when the city building has more than one floor.
- No place yet: the office price is the cheapest place to rent for this trade in your city, and is left out when there is none.
- Plot: "What you can build" opens the design page; the list page (3d) belongs to the plot-to-building builder.

## Kept features that the pictures do not show
On "More about this plot": survey, reputation, funding and plaques, neighbour actions, how land tax works. On the plot page: contract payments, open the build, see the letting, stop selling, published listing. On "More about this place": the contract figures, frozen notice, close this location.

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
- `origin/claude/next-build` (batch 37) is merged. Where the calm map and place-pages both changed the map files, the calm map was kept whole, so the place-pages changes inside `CityMapView`, `CityMapScene`, `CityMapPainter`, `CityMapData`, `CityAreaCards` and their tests in `CityMapDetailTests` and `CityMapSceneTests` are not on this branch. The map's builder should check: ways back from the list and Buy land, the grouped list.

## Broken in the shared next build
`origin/claude/next-build` (batch 37) does not compile: `Sources/Simulation/DayReportLines.swift:115` uses `DayAccrual.oneOffBooks`, which is declared nowhere. It is not fixed on this branch. For the engine tests it was patched locally with the books named in `RULE_CHOICES.md` (`oth`, `acc`, `fin`).

## Where a compile error is most likely
`BusinessPlacePage.swift`, `PlotScreen.swift`, `PlotMorePage.swift`, `CitiesPage.swift`, `CityPersonCard.swift`, the merged `BuildTabView.swift` and `FoundCompanyScreen.swift`, app tests that name removed map functions.

## Not checked
No Mac build, no app tests, no UI tests, no pictures, large text and narrow phones.
