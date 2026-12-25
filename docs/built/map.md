# Map (D115), branch claude/w-m-map

Joined first: w-p-map-plots, w-p-map-calm, w-f-perf, w-o-map. w-o-map redid the same tags, layers and map page as the calm map; where both did, the calm map was kept and w-o-map's separate fixes (households page, wanted-homes card, buy-land header, price judged on rent, offline words) were carried over.

## Screens

| Picture | State | Where |
|---|---|---|
| far, mid, close | built | CityMapView, CityMapCalm, CityMapScene, CityMapStamps |
| land | the map's own shape; not changed here | CityTerrain belongs to the plots work |
| ask | built | CityMapSearch (CityAskSheet) |
| states (the white line) | built | CityMapSearch (CityMapSearchLine) |
| closesel | built for a free place | CityPlacePanel |
| list | built | CityMapList |
| mine | built | CityMyPlaces |
| more | built | CityMorePage |
| cust | built | CityMapPainter (colour on streets and ground), CityExplainCard |
| marks | built (6 cheapest, green ground) | CityMapCalm, CityMapPainter |
| ev-away, ev-new, ev-party, ev-road | built | CityAwayPanel, NewPlayerHeadStart, CityPartyPages, CityMapView |

No fault package.

## Where the old things went
Rows of chips and the three round buttons: the white line and its sheet. Find my place: My places, tap a row. Panel counts: More. Rented out by the city: More > City offers. City button: More > City records. Street chips and the week: More > Streets. Landmarks, Events, Built together, Founders' wall, Send feedback: More. Buy land, Rent a place, My home: My places. Your property list: More > Your property. Notes near you: My places > News near you. Ticks, crosses, blue dots, flags on your places: gone as marks (the notes say so); kept as ground colour and as reasons on the card. Area tags (soil, stone and the like): close up only, with nothing else switched on.

## Differs from the picture, and why
- Sheet pictures: To rent, To buy and Mine show the city's own art; Jobs and Vans show an icon; the colour tiles are a three-colour square with an icon. No painted thumbnails exist.
- More: the tiles show a city building with an icon; no event or trophy painting is wired.
- The place card's three reasons are the engine's own sentences, not the three in the picture.
- Street names are read from the addresses and placed along their places; a city whose addresses give no street shows none.
- The line under the city names the district ("Busiest in Centre.") where the picture says "by the park".
- The party card says the address, not "next to" your shop: the server does not send which shop.
- News count includes contests.
- The people and cars are unchanged.

## Performance
Only items, roads, traffic lines, props and colour blots inside the drawn tile are painted; tags only inside the window; colour moved from a whole-map layer into the tiles. CityMapCalmTests.testOnlyWhatIsInViewIsDrawn counts it. Frame time on a phone: not measured.

## Not checked
Nothing in the app was compiled or run: no Mac here. Engine suites CityShowTests and CityInsightTests pass on Linux. App tests and tours were updated but not run. Large text and the iPhone 17e width: not seen.

## Where a compile error is most likely
CityMapView (stage, loading, foot), CityMapList (the memo closure), CityMapSearch (tile's view builder), CityMorePage, CityMapScene (the new block after pins), the updated tests.
