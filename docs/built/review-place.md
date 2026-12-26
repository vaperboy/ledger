# Review pages: place (build 79)

Branch `claude/w-80-place`. In no build. Nothing here has been looked at on a screen: no picture, film or tour run was started (the coordinator does that).

## Page 32: the place your business is in

One page, `BusinessPlacePage`, is used from the company's Places list and from the Map.

Done as drawn: building with chips on top, one headline and one line, three numbers, one main button, the rows. States: rented, owned, not open yet with the checklist, closed (worker or machine missing), loses money, still paying, payment late, only place (inside More), works from home.

Differs:
- The picture is the building itself, not the street scene of drawings 2, 3 and 19.
- Rented places have no "Open the property" button: there is no property page for a rented place. Owned buildings have the row.
- "Only café" is inside More about this place, where closing would be. As a whole-page state it would replace the normal page for everyone with one place.
- Someone else's business (drawing 24): the game holds no rating, opening hours or price for another player's business in the city, so the card keeps worth, floor space and customers that fit. The button says "See the company" and opens the place page.
- "people pass a day" has no "many" word; the game rates no foot traffic level.
- A late payment shows days late only once the game has stamped the date.

Where every old function went:

| Function (old company page or old Map page) | Now |
|---|---|
| Go inside / Open the company | Go inside |
| Improve this place | Row (main place only, as before on the company page); main button when it loses money |
| Move or buy | Row |
| Open the building, let out, sell the building | Row "Open the property" (owned) |
| Protect it, Protect the place, Price of a filter | Hidden (`LaterFeature.placeProtection`); measures already bought keep working |
| Contest rows, ask, ask again, contest links | Hidden (`LaterFeature.placeContests`); a running contest stays in My places and the Inbox |
| Who lives here | More about this place |
| Good and bad points, value of land and building, customers, people, land tax | More about this place |
| Dress the plot, neighbour actions, change use, party, sealed bids | More about this place |
| Allowed here, your name in the city, renovation, survey, starter note, funding, tax rules | More about this place |
| Contract figures, close this location | More about this place |
| Stop selling, "move the company out first" | More about this place / the property page |
| Payments on a contract | New row "The payments", plus Pay now and Pay it off |
| Find a place in AirStay (no place yet) | "Find a place on the map" |
| Or build your own, shopping centre | Unchanged |
| Home, rented out, listed, empty buildings, free places, other players' places | Unchanged Map page |

## Page 32, second round: the building you own

The finished building without a company now uses the same layout: building on top, one headline and line, three numbers, one main button, short rows. The Map shows this page too.

Main button: empty "Rent it out"; home "Go inside"; rented "See the rent"; offered in AirStay "Open in AirStay"; late payment "Pay ... now"; building work "See the work".

| Before | Now |
|---|---|
| Open my home | Go inside |
| Rent tile, Let it out in AirStay | "Rent it out"; the AirStay button is on that page |
| Stop renting | On the rent page |
| Use it yourself, Stop using it, Sell, Change style | Short rows |
| Extend, Rebuild bigger | "Make it bigger" row |
| Insurance card | "Insurance" row |
| Floor cards and "floors allowed" | "Floors" row |
| Production and Stock blocks | "Production" and "Stock" rows |
| Sizes, finish, let count, condition, upkeep | "Size and costs" row |
| Contract cards | "The payments" rows |
| Garage (map card) | "Garage" row |
| Who lives here, dress the plot, reasons, renovation, funding | "More about this place" |
| Stop selling | "Stop selling" row |

Company places: a missed rent now shows "The rent is late" with the amount. There is no button to pay it by hand, because the game takes it from the account itself.

Film: `testF90_PlaceStates` opens a company's place rented, doing well, full, rent late and owned (test route `place:<state>`). "Well" and "full" set last week's figures by hand.

Page 39's bottom bar is the app's own tab bar in the company's colours; this part did not change it. The café pictures on step one showed offices; they now use the trade's own kind of room.

## Page 34: jobs, bids and building work

Done: the payment terms paragraph is gone; "Still to be paid", "Hours booked" and "Requests taken" are on a job's own page. Bid: short intro, the extra rows behind More. Development: "Bank loan used"; price chips, quick-buyer line, milestones and late risk behind "Price and steps".

Differs: no "See on the map". A development has no place on the map in the game. The Group's Work page is untouched.

## Page 35: small jobs and repairs

Done: the lift and alarm reminders show a photo. "Jobs near you" stays as the door.
Differs: pipe, lights, door, office and building jobs have no fitting photo and keep the trade drawing.

## Page 36: what your company makes

The owner picked the bars factory drawing (D133).

Done: factory shows the building, one headline, a bar for each step, what it makes, three numbers and two buttons. The night shift sentence is gone. Stock and sales, Contracts, Power, Machines and lines, and Workers are single rows under it, so nothing was dropped. The fields button reads "Plan spring", "Plan summer" and so on, after the next season. Fields also keep their rows behind the same single rows.

Where the factory's blocks went:

| Before | Now |
|---|---|
| Last week, input stock and weeks left, automatic selling, where to sell, stock and profit, List at my price | Stock and sales |
| Buyers and forward sales, Sell ahead (factory), Offer a contract | Contracts (the row shows only when there is one) |
| Power and homes next door | Power |
| Machines, Production plan, Add a second line, rest a field, buy a machine (fields) | Machines and lines / Machines and fields |
| Workers on the line | Workers |

Differs:
- The row under "Makes" shows only the lines this factory has; a second product is added with "Add a second line".
- Power, oil, fish, fields and software were not changed at the top: the review found they already follow their drawings. Their extra functions stay below.
- On fields, the figures stay under the buttons although the drawing has none.

## Page 37: showroom and used cars

Done: titles "Showroom" and "Used cars", car showroom also when empty, both buttons at the bottom, Supplier and Buyers behind one row each, Find cars always there. Sale extras: price choice and "So far" behind one row.
Differs: no "Save" button on Sale extras. Changes apply at once, so it would do nothing.

## Page 39: open another location

Done: full page with back arrow and step number, two picture cards, one map with price pins, choices with "Yours", shared share, expected money a month, average rent, "Rent this place", costs and Lease/Buy behind one row, "Read the contract".

Differs:
- The map is the game's district map, with one pin for each place at its district.
- All places of the city are offered, not only three.
- "Expected a month" is the last month of the normal-year forecast with machines bought and a team hired.
- Renting had no contract page. "Read the contract" now opens a short lease page (rent, deposit, building work, paid at signing, weeks) with "Sign the lease".
- Step 2, "Get it ready", is unchanged.

## Page 40: go abroad

Done: photo, one short line for each country (from start cost and pay), "About" behind one row, footnote and info button gone, countries worked out several at a time.
Differs: the lines say cheap or costly start and high or low pay; the game has no "loves cafés" data. The photo is the existing `moment.exit`.
Not checked: that the count passes 0 quickly on a phone.

## Page 41: franchise

Done: "or a known brand" removed; franchise pages, rows, titles and group lines hidden, in old games too; no new listing is published and no new applicant is booked. Royalties and contracts already agreed keep running.
Note: a company that is someone's franchise can no longer leave the franchise, because that button was on a franchise page.

## Page 62: vans

Done: the Vans layer is off the map's sheet.

## Open questions

1. Should a franchise shop from an old game still be able to leave the franchise?
2. Damage to buildings can still happen, and Protect is hidden, so players cannot buy protection. Is that wanted?
3. Should the closed-place page for another player's business get real facts (rating, hours, price)? That needs the server to share them.

## Checked

- All pages, page 36 and the merge of next-build included, compiled on macOS CI: run 51939652474, commit 87066eb3. Later commits change only notes.
- `LaterFeaturesTests` after the merge: 16 tests passed.
- `design-guard.py`, `parse-check.sh`, `file_map.py`, `keep-guard.py`: passed.
- No engine rule that moves money was changed in this part.

## Compile and film results (26 Dec)
- Commit 744f26ae: app and tests compiled; `testF90_PlaceStates` passed and saved a picture of each state (run 51983423847, marked failed because the simulator recorded an empty video). Rented, full and late rent showed as intended. Doing well looked the same as rented. The owned page showed a £0 rent line and two numbers.
- Commit 7a884204 fixes those two. It compiled, the test passed, and all five pictures were checked (run 52002706504, marked failed only for the empty video). The tour café already earns £551 a month, so "rented" and "doing well" show the same page. The owned page shows £0 rent, seats and district.
- The own-building page (no company) has compiled but has not been pictured, and the tours have not been run.
