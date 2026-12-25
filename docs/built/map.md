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

## Testers on the approved designs (CLICKER_DESIGNS, map)

| Item | State |
|---|---|
| My places cannot hold twenty places | done: only the place rows scroll (testOnlyThePlaceRowsScrollSoTheButtonsStayInReach) |
| News near you leads to no drawn page | done: changes, opening parties, new shops and contests in one list in the away card's style; a shop with a party is one row (testANewShopWithAPartyIsOneRowOfNews) |
| Who-rents and next job sit behind unmarked taps | done: chevron on To rent, To buy and Jobs (testOnlyChipsThatOpenSomethingCarryAChevron) |
| Two different map tops | done for the map: My places and the white line only, no More button and no drop-down header. The home cards belong to the places builder |
| The same home listed twice | done: a company at home is part of the My home row, with its 7-day figure (testACompanyThatWorksFromHomeSharesTheHomeRow) |
| Green ground means two things | done: with a colour on, matches get a white edge and a tag only (testGreenGroundMeansOneThingAtATime) |

## OWNER_SHOTS_LEFT, map

| Item | State |
|---|---|
| 6, list return inside opened groups | no longer exists: the new list has no groups, every row is its own scroll target. Not seen on a phone |
| 27, colour is a continuous wash | done for the ground: at most a third of the areas, never touching, none for "usual" (testTheColourOnTheGroundNeverBecomesOneWash). Streets are coloured along their whole length, as drawn |
| 30, overlapping tags | done: a pin takes a zoom step only if it is free at every closer step too (testPriceTagsNeverLieOnEachOtherAtAnyRank); drawn tags were already checked against each other |

## Second stage: map-city-tapping-places (D118)

Joined first: claude/next-build (batch 37) and claude/w-m-places (its place, resident and city pages; its map card was replaced by the sheet's card, its words kept).

| Picture | State | Where |
|---|---|---|
| 1 Prices | built | CityMapPainter, CityMapCalm, CityExplainCard |
| 2, 3, 4a, 5a, 5c, 5d, 5e, 5f, 5h cards | built as one card | CityPlaceCard |
| 5b Details | built | CityPlaceCard (opened) |
| 2b, 2c, 2d, 3b, 3c, 3d, 4, 4b to 4h, 5g, 5i to 5l pages | not mine: the places builder's | |

Where the old card's things are: who lives here, who wants to live here, change use, contests, opening party, sealed bids, shopping centre, build together, pop-up, report or block: Details. Filter: Price of a filter. Garage and Go inside: the home card. Household faces on the card: gone, the sheet moves the people to Details.

Differs from the pictures: no face on a neighbour's card (players have none on the map); the home line is "You live here." (who else does is not known); the contest row has no "part 4 of 7"; the party row has no day or guests; "Places near homes" opens the list inside the card; the record line shows only on someone else's place; a noisy place keeps the sheet's two lines and drops the other reasons; cheap, usual and expensive are judged without your money on the card, with it on the map.

Not compiled, not run. Most likely to fail: CityPlaceCard, the shortened CityPlacePanel.

## CLICKER, going back: a place opened from the list

done: closing it with the cross, a swipe down on the card or a swipe from the left edge returns to the list at the same rows (testClosingAPlaceOpenedFromTheListReturnsToTheSameRows, testASwipeClosesTheCardFromTheEdgeOrDownwards). The tester walked next-build b789dc565, which did not have the return yet. Not run on a simulator.

## D121 and D122

| Picture | State |
|---|---|
| map-first-open (opening view) | built in part: opens close (zoom 1.6) on your last used place, else your home, else the middle of the centre; only your own places carry a mark; no price tags or area tags until a search, the Prices view or a tap. The painted scene itself (tree line, mountains, building sizes) is what the map already draws; it was not compared on a screen |
| map-first-open, header (two round buttons, row of layers) | not built on purpose: the coordinator kept the search line and My places, and no row of layer buttons |
| map-first-open-taps | the cards follow D118 (CityPlaceCard); the run-down and person cards were not changed |
| approved map/far (zoom out) | as before |

People and cars: at most 6 people and 3 cars in each 6 by 6 square of the city (the map's own walkers and cars, nothing new), counted by testOnlySoManyPeopleAndCarsStandCloseTogether. The drawing is kept in tiles. Frames a second on a phone: not measured.

Moved: price tags up close now need a search or the Prices view; area tags (soil, stone and the like) show while looking for places to rent or buy; job marks on other places show with Jobs on.

D122, not removed yet (the entrance table docs/qa/ONE_WAY_IN.md did not exist when this was built): "Your property" (More) and My places both list your places; the list view also has a "Yours" group.

Not compiled and not run.

## docs/qa/OLDER_MOCKUPS.md, map

Gaps:

- [ ] city-life/service-jobs.jpg 7, estate agent page from the map: not done. city_agent_page (0461) answers only for one of your own listings, so it needs a server change.
- [ ] city-life/landmarks-events.jpg 4, funder faces: not done. The funder rows carry no player id; server change.
- [ ] city-life/landmarks-events.jpg 6, event page "1 in 5 visitors comes back": not done. The rule (EventRules.newCustomers) is applied nowhere and the notice to other players is server work; the line is not shown until it is true.
- [x] city-life/areas-layers.jpg 7, weather this week: the button is Order stock today and opens the company's suppliers.
- [x] city-life/traffic.jpg 4, the city needs your plot: the three streets by the place are drawn as a dashed planned road (testAPlannedRoadRunsPastThePlaceTheCityNeeds).
- [x] city-life/traffic.jpg 5, sue the city: "people pass by a day" under A busy shop, when the server sends it. The worker count stays out (server sends yes or no).
- [x] hiring-stores-buying-homes.html, open another store, pick a place: a walking circle round your first store and round the place you tap, and prices on the places that fit.
- [ ] hiring-stores-buying-homes.html, on its way (machine route and Play the trip): not done. A machine arrives the moment it is bought, so there is no trip to show.
- [ ] map-first-open-taps.jpg 3, run-down house card: not done. The run-down homes on offer have a district and no place on the map, so none can be marked without inventing one.

Yesterday's picture counts:

- [x] map-first-open-taps.jpg 1, 2 and map-first-open.jpg: opens close and calm (D121). No price tags or marks until you ask, as the owner chose.
- [x] map-first-open-taps.jpg 5: colour on the ground with its words; kept from the approved map.
- [x] home-from-map.jpg 1: your home card is the house's name, "Your home, cars, parked outside", Garage and Go inside.
- [x] city-life/own-buildings.jpg 1: "address, yours", area, floors and rent in one line, three ruled rows, Open the building.
- [x] city-life/areas-layers.jpg 3: title, one line of facts, ruled reasons, one button. Same card for every place.
- [x] city-life/job-market.jpg 2: hard to staff uses the same card.
- [x] city-life/guest-start.jpg 3: the free plot uses the same card.
- [x] city-life/people.jpg 4: who wants to live there is on the free plot card itself again.
- [x] city-life/together-small.jpg 1: "Near your places, closest first".
- [x] city-life/together-small.jpg 2: the four gifts show at once again.
- [ ] city-life/people.jpg 1, person card: left as it is (built from this picture before); not compared on a screen.
- [ ] city-life/museum-fairness.jpg 7, new player's map: head start line kept; no starter price tags beyond the calm rule, no "kept customers" mark.
- [ ] city-life/areas-layers.jpg 1 and 2: the calm choice keeps tick, cross and percent tags off the colour views.
- [ ] city-life/funding.jpg 7, badge on the company card: not done. The company's own logo is not sent with the place.

Not compiled and not run.

## docs/qa/ONE_WAY_IN.md, map (D122, D123)

- [x] City offers: removed from More. AirStay's search has "Who from: Anyone / From the city" next to its city filter.
- [x] RentPlacesScreen: deleted. "Rent a place" on My places (and on a town that is not open yet) opens AirStay. AirStay's headline now says how many places fit; each card already says why one does not. Saved `rentPlaces` links and the two places-owned buttons that push it open AirStay.
- [x] Your property: deleted. My places has worth and rent a month, the five filters, rent on a let building's row, other cities' things and building sites, and Builder crew. A town that is not open yet shows the same list.
- [x] Who lives here, Change use, Records, Prices nearby, What fits here: off the card. All are on the place page ("See the place"). The card keeps "See the place" in Details for a home, a building and a place listed in AirStay that is not yours.
- [x] "See homes for sale" on a rising street opens Marketplace > Homes.

Changed outside the map's files, because the list needs it first: `AirStay/AirStayApp.swift` (from the city filter, how many fit). The places builder's newest head (265c4429) had not changed that file.

Not compiled and not run. UI tours were rewritten for the new ways in and have not been run.

## Not done, at the stop on 25 Dec

- Nothing is half moved: each way in that was removed has its replacement in the same commit.
- The unticked rows above stay not done.
- The app has not been compiled; app tests and UI tours have not been run; no screen pictures have been looked at.
- Most likely to fail a compile: `CityMyPlaces.swift`, `CityMyProperty.swift`, `CityPlaceCard.swift`, `AirStayApp.swift`.
