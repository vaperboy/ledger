# Tapping a place on the Map, second round

Sheet: `map-city-tapping-places.jpg` (2400 x 18319, 30 phones, three per row). Phones: `s/*.png`. First round phones: `s/round1/`.
Made with `g2/r2.py` (map pictures), then in `r2/`: `prep.py` (small pictures), `gen.py` (phones), `shot.js`, `sheet.py`, `shot_sheet.js`, `stitch.py`. Static pictures only, nothing is built in the game.

One order for every card: picture, who has it, three facts (money first, with cheap, usual or expensive under it), a record if there is one, good and bad, buttons, Details.
One order for every page: the same building, one sentence, three facts, one green button, rows, More about this place.
Details and More only show what applies, and Details is gone when nothing does.

## What was wrong and what changed

| Fault | Now |
|---|---|
| Card for a free place not drawn | 4a. Reserved: 5h. Hard to staff: 5f |
| Page behind someone else's place not drawn | 3b (in use), 3c (Buy for 4,600,000 kr from a player), 3d (records, prices, report or block) |
| Page behind your own place not drawn | 2b, 2c, 2d, 5j, 5k, 5l. Cards for a building with floors (5d) and for your home (5e) |
| Two counts of people | One measure everywhere: people who pass a day. 340 on 4, 4a and 4b |
| Only one company drawn | 4c: two companies, none picked, the button is off |
| Free house, plot, reserved, hard to staff only in words | 4g, 4h, 5i, 4f. On 4f the warning stands above the button |
| Buying looked like opening a page | The row says "You read and sign before you pay" and opens the contract 4d |
| Prices words and order | "Red can also mean you cannot afford it." Cheap, Usual, Expensive |
| Price colour hard to read | The plot under each free place is filled, taken houses are grey, six places show their price |
| Empty white line | "Search, colours, list" |
| Filter looked fitted | "No filter yet. One would take away 40% of the noise and smoke", no tick |
| House for sale lost its worth | 5c shows both: he asks 6,200,000 kr, worth about 5,600,000 kr |
| Workshop against "no company fits" | The example is now a farm (4e). The workshop is let to Berg Møbler |
| Brewery as a workshop | A wooden workshop with homes beside it, on map, card and page |
| Nilsen Kaffe changed building | The same three-floor house with the orange roof on 1, 2, 2b and 5b |
| "Usual" in green | Green cheap, yellow usual, red expensive, everywhere |
| Price word missing on cards | Under the money on every card that has a price |
| More or Details, spaces or commas, beige or green | Cards say Details, pages say More about this place. 21,000 kr. Second button pale green |
| Quiet picture for a busy street | 3 stands in the shop streets of the centre |

## Where is it

### 1. Prices layer
- Cheap, usual, dear or more than you have: colour of the plots, words in the dark strip.
- Turn off: the cross on Prices, or Prices again in the white line. One colour at a time.
- Customers, Noise, Free, Traffic and List: tap the white line "Search, colours, list".
- City, date and weather: top left. The line now also says where it is cheapest. That sentence is new.
- Go to your place: My places. More: last row in My places.
- Tap a place: its card.

### 2. Your rented shop (2, 2b, 2d, 5a, 5b)
- Kind, address, state: heading and grey line. Size, floors, figure: the three facts. Three reasons: ticks and crosses.
- Noise rows: take the place of the reasons (5a).
- See what a filter costs: "Price of a filter" on 5a and 2c. Opens Protect the place.
- Open: "See the place". Close: the cross.
- Contests, Opening party: Details (5b), also on 2b and 2d. Sealed bids: one more row in Details when there is one (not drawn).
- Who lives here: Details when it applies, and More (2d).
- Change use: Details on 5a, and 2c. Only when you own the place; it is not there on a place you rent (2, 2b). Checked in `CityNeighbourActions.swift`.
- Go inside, Open the property, Protect the place: 2b. Dress the plot, land and building value, tax, allowed use, your name in the city: 2d.
- Let it out in AirStay, renovation line and button: 5k. Stop selling: 5j. Survey, collecting money: 5l.
- Building with floors: Open the building, floors that earn, empty floors, room for more: 5d. Place details: "See the place".
- Shopping centre, build together, pop-up: rows in Details when they apply (not drawn).

### 3. Someone else's place (3, 3b, 3c, 3d, 5c)
- Owner and company: heading, grey line and face. For sale by, For rent from: the grey line (5c).
- Price, worth about, size, floors, plot, customers fit: the three facts.
- Records: the gold line shows one, all are on 3d. Same line for fastest growing, first ever taken and biggest on the block.
- Three reasons: ticks and crosses. Who lives here: Details.
- Ask for a contest: pale button on the card, green on 3b, only for the same trade. Friend's door: "Visit Henrik". When both apply, the contest moves to Details.
- Opening party, Sealed bids: Details when they apply.
- Report or block: Details, the flag on 3b and 3c, the row on 3d.
- Buy from a player: 3c. In use, not for sale or rent: 3b. Prices nearby and last sales: 3d. The company, its stars and an offer: rows on 3b, 3c, 3d.
- Open: "See the place". A place listed in AirStay: "See it in AirStay".

### 4. Free shop, house, plot or farm (4 to 4h, 5f to 5i)
- Floor space, customers fit, people passing: the facts. Land value, building value, land tax: 4b, on a house the tax is on 4g.
- Allowed uses: card and 4b. Usual rent, last rent and last sale nearby, city fee: 4b.
- Rent for a company and the amount now: green button and the line under it. Several companies: 4c.
- Buy for a company, amount now, bank loan: the row Buy it instead, then the contract 4d.
- Buy a house: 4g. See price of a plot: "Buy for 1,200,000 kr" opens the contract, as on the newer build pictures. Tax rules and who wants to live here: 4h.
- No business can use it, Start a business: 4e. See it in AirStay: 4b and 4e.
- Starter place: 5h and 5i. For a new player the yellow line stays and the button is on. If you already hold one: "You already hold a starter place. Give it up first."
- Hard to staff: 5f, 4f, and the list 5g. "Rent it anyway" is on 4f, where the amount is shown, not on the card.
- Your renovation and funding: same line and row as on 5k and 5l when one is running.

## To know when building
- Rent, tax, deposit and loan amounts are examples that add up; they are not taken from a running game.
- The sheets `map-city-your-place-and-theirs`, `map-city-tap-a-place` and `map-city-more-place-pages` draw some of the same pages. This sheet uses the same cream look, rows and buttons as the first of them.

## Pictures I wished for
- An unlit, empty shop front, so a free or empty place looks empty.
- Larger and sharper pictures of the buildings for the top of a page.
- A workshop with an open yard and a larger noisy factory next to homes.
- A shop with a "For sale" board.

## Open questions
1. Report or block: (a) a flag at the top of the page and a row in More, as drawn (b) only in More (c) only the flag.
2. Buying for a company: (a) the contract to sign, as drawn (b) a short yes or no, as the game does today.
3. Pages opened from the Map: (a) cream like the Map, as drawn (b) in the colours of your chosen backdrop.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
