# Your place, and theirs (map-city-your-place-and-theirs), second round

Sheet: map-city-your-place-and-theirs.jpg (2400 px wide, 32 phones). Phones: s/<name>.png. First round: old/, gen_r1.py, sheet_r1.py, notes_r1.md.
Yellow line round a plot = yours. White line = someone else's.

## One page for your own building
The full place page and the property page on the sheet Your places are now one design: header "Your shop", address under it, message button, one sentence, district, floor space and worth now, one line of rent, one main button, three rows. The Map card's "Place details", My places and My home all open this page.
- "Open the property" is the row to floors, who works there and selling (BuildingScreen and the floors page).
- Your own land uses the approved page "Your plot is empty": address alone, message button, Build here, More. Land with a survey is the same page with "What is in the ground?" added.
- Other players' places: address alone and message button. The flag moved to "Report or block" under More.

## Examples
- Nilsen Kaffe has moved from the rented Strandgata 14 into Kongens gate 11, the shop you bought. So nothing on this sheet says that you own Strandgata 14.
- Skogveien 9 is rented for 5,600 kr a month, and Fjordlund Partners works from it. Brekkegata 20 is your plot. Same as the approved Map list and the sheet Your places.
- Bakkegata 6 (being fixed) and Sjøgata 12 (cottage, waiting for a tenant) come from My home on the sheet Your places.

## Where is it

### 1. Your own place page (CityPlacePanel.swift)
- Floor space, worth: the facts (1a to 1d, 1i, 1k). Customers fit, people passing, land, building, land tax: top of More (1e, 1l). On land: land, worth, people passing on the page (1m, 1n), land tax in the sentence.
- Reasons: More, "Good and bad here" (1e, 1l, 1o).
- "Your name in this city", its lines and the "from 70" mark: its own block at the bottom of More (1e, 1l).
- Go inside: main button (1a, 1g, 1j), second button (1k). Garage: 1j. The company in your home: row on 1j.
- Open the property: row (1a to 1d, 1g, 1i). For a house "Go inside" is the same page, as in the code. For land, 1m and 1n are that page.
- Let it out in AirStay, Sell it: 1b. Published listing with "Open in AirStay": 1d, 1k. Stop selling, My listings: 1c.
- Protect the place: row on every own building (1a to 1d, 1g, 1i to 1k), on land under More (1o).
- Change use: first row under More (1e, 1h, 1l), on every building you own. Not on a home you rent (1j), because the game does not allow it there.
- Dress plot: More (1e, 1l, 1o). Contests: More, only when a business of yours works there (1e).
- Allowed here: More (1e, 1l, 1o).
- Who lives here: row on homes (1j, 1k).
- Build here: 1m, 1n. Collect money to build here, Rent it out, Sell it, land tax rule: More (1o).
- Survey for 8,000 kr and the ground rows: 1n. "The survey is out": yellow line.
- Your renovation, "Open your renovation": 1i.
- Opening party, plaque, "held in your name online": yellow lines, drawn on 1g and 1h.
- The same page on a night backdrop: 1f.

### 2. Another player's place page (CityPlacePanel.swift, FundingPlaceSection.swift)
- Figures: three on the page, land, building and tax under More (2c).
- Prices: one sentence and one line with two named marks, what shops like this sell for and what Kari asks (2c). "Worth about" is gone as a headline. Land and building add up to the same 4,420,000 kr.
- Average, change this month, last sales: 2c.
- Buy for X: 2a. See it in AirStay: 2e. See the sale: 2g.
- Visit (the owner's profile) and Send offer: 2c. Reviews, people, age of the company: 2c.
- Friend's door, Who lives here: 2d. Contest: 2b, 2f.
- Reasons: on the page (2a, 2b, 2e, 2f, 2g). For a friend's home: under More.
- "This place is in use. It is not for sale or rent.": 2b, 2d, 2f.
- Report or block: 2c.
- Opening party: 2f. Plaque: 2g. Unreachable city with Try again: 2h.
- "This place is not on the map right now": 2i.

### 3. Protect the place (CityAreaPages.swift)
- Insurance percent, break-in risk, flood risk: the three figures (3a, 3b).
- Alarm, Locks, Cameras, Flood barrier, Filter, Solar roof: one row each under its effect, with cost and Fit, or "Fitted".
- "Not enough cash": on its row (3b). "This place is not yours": 3c.

### 4. Change use (CityUseChangePage.swift)
- Block reason: 4b. The main button opens the floor where the café works, where the game has "Move it out" (BuildingFloorPage.swift).
- Other block reasons use the layout of 4b, each with a button to the place that fixes it: a lease (See the lease), a listing (Open My listings).
- Asking the town: 4c. Target kind, ready day and time: 4a.
- No answer, with Try again: 4d. Not available, only when you are not signed in or the town has no list: 4e.

### Yellow lines
One stands under the first sentence. When there are more, all stand first under More (1h), also on other players' places. A line with an arrow opens its page. The list with every line is the last column of the sheet.

## Mine, not in the game today
- One merged page for your own building.
- "See my places" (3c), "Find it a new place first" (4b), "Back to ..." (4a, 4e, 2i), "Your money is still yours" (2h).
- Old value beside the new one on 3b. Before and after pictures on 4a.
- "4% more crops" is my wording for the yield the game shows in percent.
- Measure costs follow the engine's shares for a 3,640,000 kr place. Other prices, sales, people and addresses are examples.

## Overlap to settle
- The sheet Your places shows the same shop without the three rows (Open the property, Protect, More). This sheet is the fuller version of that page.
- Haugengata 23 has the approved "More about this plot"; 1o is that page with survey land in it.

## Pictures I wished for
- The same building with a scaffold round it, and a scaffolded Norwegian house for 1i (this one is the photo used on Your places).
- An empty, unlit version of each building.
- "For sale" and "To let" signs to stand on a plot.
- A flood barrier, a filter and a solar roof as pictures.
- Streets at night (1f is tinted).
- Drawn logos for other players' companies (Solberg Bakeri shows bread).

## Open questions
1. Header of your own building: a) "Your shop" with the address under it, as on Your places (drawn), b) the address alone, as on your plot.
2. Change use: a) first row under More (drawn), b) a fourth row on the page itself.
3. Buying from a player: a) one tap (drawn, as today), b) a short "are you sure" step, c) the contract page first.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
