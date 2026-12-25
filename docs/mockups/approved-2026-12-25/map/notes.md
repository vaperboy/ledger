# Map, simplified. Second round

Sheet: `map.jpg` (2400 px wide). Phones: `s/*.png`. Page sources: `base.py`, `mk.py`, `sheet.py`, `run.sh`. Map pictures: `g2/` (city.py, draw.py, all.py, land.py, tiles2.py, plots.py, sw.py). The first round is kept in `old_v1/r1/`.

## The rules the drawings follow
- **Far away:** nine district names and your own places. No price, no mark on a plot, no street name. After you ask for something, a district shows how many match (not drawn).
- **Middle:** streets, a few street names, your own places. A free place has a thin pale edge on the ground, no tag.
- **Close:** each free place shows its price. Taken places show nothing.
- **A place is tapped:** only that place has a tag and a gold plot.
- **You asked for places:** every match in view gets green ground. Prices stand on the 6 cheapest in view at most. The rest show their price when you zoom in.
- **A tag always points** at its own house or plot, and never lies on one of your places.
- **Price colour:** green when you can pay it, grey when you cannot yet.
- **A colour** lies on streets and ground only, never on houses. One colour at a time. A place filter, a colour and Vans can be on together; each has its own name and cross in the white line.

## Taps, counted honestly
| What | Today | After |
|---|---|---|
| Turn on Customers, Prices, Noise, Traffic, Free or Vans | 1 | 2 (white line, picture). The map changes at once |
| Turn it off | 1 | 1 (its cross) |
| Free plots, Free buildings, Mine, For rent, For sale, Jobs | 1 (some after swiping the chips) | 2. Only the city's, or only players': 3 |
| List or Map | 1 | 1 when places are on. From the empty map: 2 (white line, List) |
| Search | 1 | 1 (tap the white line and type) |
| My home | panel, then 1 | 2 |
| Your property, City, Landmarks, Events, Built together, Send feedback | 1 to 2 | 3 (My places, More in Oslo, the row) |

## Where did it go

### 1. Far away (IMG_3928, IMG_3939)
- City name with arrows: top left, unchanged.
- "Where your business would do well" (the layer's headline): the dark strip above the white line while a colour is on.
- Date and weather: under the city name, always.
- Speech bubble: More in Oslo, last row. Bag: My places, then Your property. Magnifier: the white line. Pin: My places, tap a row to fly there. List button: My places.
- Customers, Prices, Traffic, Vans and the chips beyond the edge (Noise, Free, Jobs): white line, pictures.
- "Good for you" and the first-aid kit "Bad": three plain words for the colour that is on.
- Tick or cross on each plot: gone as marks, kept as ground colour, and as reasons in the card of a tapped place.
- Neighbourhood names on every plot: district names far away, street names nearer, the address in the card.

### 2. Middle (IMG_3938)
- Everything in list 1, plus "0 deliveries on the road": the count under Vans.
- Two layers at once (Customers and Vans): still possible, each named with its own cross.
- Free plots with a white frame: a thin pale edge.

### 3. Close (IMG_3890)
- City picker: top left. List and Map: green button in the white line.
- All, Free plots, Free buildings, Customers, Prices, Noise, Free: white line, pictures. The line is back when the card closes.
- Price tags: on each free place up close, only on the chosen one after a tap.
- Card: title, address, size, floors, rent, "the city lets it", three reasons, See the place, close: all on the card.

### 4. The control (IMG_3926, IMG_3936)
- All: nothing switched on.
- For rent and Free buildings: To rent, 780 = 752 from the city and 28 from players. Tap the word To rent in the white line to choose All, The city or Players.
- For sale and Free plots: To buy, 445 = 436 free plots and 9 from players. Same choice of who sells.
- Mine: Mine, 3. Jobs: Jobs, 3 for you. The jump to the next job: tap Jobs again in the white line.
- Vans: Vans, 4 out.
- The five colours keep their names. Their words, with what it means for you:

| | Green | Yellow | Red |
|---|---|---|---|
| Customers | Many walk past | Some | Few |
| Prices | Cheap | Usual | Expensive, or more than you have |
| Noise | Quiet | Some noise | Loud |
| Traffic | Moves well | Slow | Stuck |
| Free | Free, and you can pay | Yours, or free but too expensive | Taken |

- The road panel that opens with Traffic: tap the strip above the white line.

### 5. The panel (IMG_3891)
- 1 140 free plots, 1 800 free buildings: the counts under To buy and To rent. 2 yours: one row per place.
- Rented out by the city (40): More in Oslo, City offers. They are 40 of the 752, the ones with photos; the row opens the same listing as today.
- "Showing your own places and rentals. Other players appear when the city is online": one quiet line, only while the city is offline.
- "You own no property yet. Tap a free place...": the first line of My places, only when true.
- Property worth, rent a month, what to pay today, list, builders: Your property.
- Buy land, Rent a place: same names in My places. My home: its own row.
- City: City records. Landmarks, Events, Built together: More in Oslo.
- This week (weather), Street of the month (vote), "a street won", "a street is rising", Your streets: More in Oslo, Streets.
- "Your new player head start" with its cross: one line above the white line (row 7). It opens the same page. After closing it, the page stays in More in Oslo for as long as the head start lasts.
- "While you were away, near your places" with its cross and Look around: a card over the lower part of the map (row 7). Tap a row to fly there. Afterwards it is under News near you.
- "The city needs your place": one line above the white line until answered.

### Marks on the map today that are not in the screenshots
- Job marks (burst pipe and so on): when Jobs is on.
- Neighbour contest, opening party, new shop: News near you, with a small number on My places. The mark itself shows up close.
- "Opened near you" card (flowers, other gifts, just visit): unchanged choices, row 7.
- Free units in a shopping centre: part of To rent; the centre's tag says how many units.
- Run-down homes: part of To buy; the card says run-down.
- Tap a van: the same delivery card. Tap a person: the same person card.

### 6. The list (IMG_3889)
- City picker: top left, as on the map.
- Map: green button in the white line. All, Free plots, Free buildings, Mine and the rest: tap the white line.
- Address, district, kind, size, price or yours: on every row. "Free, the city lets it": the group heading; the card says who.
- "Fits a café" (when you come from opening a store): takes the place of the word cheap or usual.
- Long lists: See all 780, See all 445.

## Example data
- Oslo: 3 600 places, 1 188 free from the city (752 buildings, 436 plots), 2 412 taken, 3 of those yours. Players offer 37 more, so 1 225 to rent or buy.
- Nilsen Kaffe rents Strandgata 14. Fjordlund Partners works from the home you rent, Skogveien 9. You own one plot, Brekkegata 20, worth 1 200 000 kr.
- Made up here: all addresses and rents, Lund Bakeri, 450 kr for flowers, day 3 of 60, the road notice, 4 vans, 25 places to rent in view.
- The picture shows about 1 600 buildings, so each stands for about two of the 3 600 places.
- Nilsen Kaffe wears the anchor logo here. Some other sheets use the wave or the fox. One must be chosen for all sheets.

## For whoever builds it
- In today's rules a free house is sold by the city, not rented out. It belongs under To buy, so the real counts will differ from these.
- One drawing scale: a building is about 12 by 12 metres on its own lot, and lots never overlap each other, a road or water.
- Not checked: how fast a phone draws this. The pictures are made offline.

## Pictures wished for
1. Painted people walking, in the same angle as the cars. None exist, so the streets have no people.
2. An empty plot with grass and corner posts, painted. The plots here are drawn.
3. Event pictures: a trade fair and a race day. A gala picture stands in.
4. Two or three more Norwegian shop buildings, so streets repeat less.
5. A small painted picture for the head start.

## Open questions
1. Which colours should the Map wear? A: its own green and gold, as drawn. B: the colours of the chosen backdrop. Both are on the sheet.
2. What should the Map open on? A: the whole city, as drawn. B: close to your own places. C: where you last were.
3. Where should Send feedback sit? A: More in Oslo, as drawn. B: in Profile. C: a small bubble on the map during testing only.
