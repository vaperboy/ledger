# Build: simplified mockups, second round

Area "build". Ten screens and one half page, next to the owner's five screenshots of build 75. Static pictures only; nothing is built in the game.

- Sheet: `build/build.jpg` (2400 x 12579, three columns, readable at 1300 px wide)
- Phones (PNG with frame, 820 x 1728), in `build/`:
  1. `build-1-plot-for-sale.png` Map: a plot for sale (before: IMG_3943)
  2. `build-1b-details.png` The page behind Details, upper part (before: IMG_3943)
  3. `build-2-buy-the-plot.png` Buy the plot, contract (new, was missing)
  4. `build-3-your-empty-plot.png` Your empty plot (before: IMG_3924)
  5. `build-4-more-about-the-plot.png` More (before: IMG_3924)
  6. `build-5-what-will-you-build.png` What (before: IMG_3925 and the "Allowed here" text of IMG_3924)
  7. `build-6-how-big.png` How big (before: IMG_3925, the floor buttons)
  8. `build-7-how-will-you-pay.png` Pay (new, was missing)
  9. `build-8-collect-money.png` Collect money (before: IMG_3925, the lower part)
  10. `build-9-free-house.png` Map: a built house (before: IMG_3941)
  11. `build-10-free-farm.png` Map: a built farm (before: IMG_3940)
- Rebuild: `mk.sh`. Map pictures: `runw.sh plot mine built2 house farm`, outlines picture: `python3 -I outlines.py`.
- The first round is kept in `round1/`.

## The path, one plot from start to end
Tap the plot (1) > Buy (2) > sign > Your empty plot (3) > Build here > What (5) > How big (6) > Pay (7) > signing. The signing page is the same paper as screen 2 and is not drawn twice. Only a player who picks "Ask others to lend" on 7 sees Collect money (8).

The owner's screenshots show two plots: Haugengata 23 (not owned) and Brekkegata 20 (owned). Both are drawn as Haugengata 23, 291 m2, 1,200,000 kr, so that the size and the price match on every screen.

## Where did it go

### IMG_3943, "Looking for a home here" (screens 1 and 1b)
| Before | After |
|---|---|
| Cut row at the top with a first-aid kit | Details, under Good and bad. A bad point is a red cross |
| "Looking for a home here" | "Who wants to live here?" on the card |
| "Free plot" | "Plot for sale" |
| "Haugengata 23" | Title of the card |
| "126k kr" | On the button: "Buy for 1,200,000 kr", with 291 m2 above it. See Findings 1 |
| Close (x) | Same place |
| Quiet homes for older people, 40 % | Card: face, 40, older people |
| Families, 34 % | Card: face, 34, families |
| Small flats for workers, 23 % | Card: face, 23, workers |
| Cheap student rooms, 3 % | Card: face, 3, students |
| "A quiet street" | Details: "Little traffic noise" (so it does not argue with "people walk past all day") |
| "No school close by" | Details: "But no school close by" |
| "26 minutes to the offices" | Details, same words |
| "Rent here is cheap" | Details: "Cheap to rent here" |
| Percent signs | "of 100 people", plain numbers |
| Same people icon on every row | One portrait each |
| "Build quiet homes" | Not possible before you own the plot. Details opens with "Flats would do best here.", and Flats is already chosen on screen 5 with the mark "Most wanted" |

### IMG_3924, Brekkegata 20 (screens 3, 4 and 5)
| Before | After |
|---|---|
| Back, title | Same |
| Speech bubble (feedback) | Same place, screen 3 |
| Cut picture of a building site | The plot itself, as on the map |
| "Empty plot" | "Your plot is empty." |
| "Suburbs" | First number: "land, suburbs" |
| "Yours" | "Your plot" in the sentence |
| 291 m2 land | Screen 3, first number |
| 1,2M kr land about | Screen 3, second number: "worth today, same as you paid" |
| 1886 pass a day | Screen 3, third number, marked good |
| 0 customers fit | Not shown on bare land. Comes back when something stands on the plot |
| 0 kr building about | Same: comes back when something stands on the plot |
| 1k kr land tax a month | Screen 3, the sentence. The rule is on screen 4 |
| Allowed here, 13 kinds | Screen 5, all 13 named: House, Flats / Small shop, Supermarket, Cafe or restaurant / Office, Clinic, Gym, Craft workshop, Warehouse, Nursery or care home / Parking house, Filling station |
| No parking | Screen 4, Good and bad, red cross |
| Quiet and clean | Screen 4: "Little traffic noise, clean air" |
| Steady passing trade | Screen 4: "People walk past all day, good for a shop" |
| Protect the place | Screen 4: "Protect it" |
| Open the property | Screens 3 and 4 are that page now. Its Rent it out and Sell it are on 4 |
| Dress plot | Screen 4: "Dress it" |
| Collect money to build here | Screen 7, and a short way on screen 4 |
| Bottom bar with 4 on Phone | Same tabs. The 4 is on every screen |

### IMG_3925, Collect money (screens 5, 6, 7 and 8)
| Before | After |
|---|---|
| Back, "Collect money", "Stavanger" | Screen 8, same title. The city is on the map |
| House (above the edge), Flats | Screen 5, Homes, as pictures |
| Restaurant | Screen 5, Shops and food |
| Offices, Warehouse | Screen 5, Work and care |
| Parking | Screen 5, Cars |
| Mansion, Shopping centre, Hotel, Casino, Factory, Farm, Data centre | Screen 5, named in the row "Not on this plot". Tapping it says why and where they are allowed |
| Tick on Flats | Green ring and tick on the picture |
| Same grey sign on every row | The kind's own picture |
| "2 floors" | Screen 6: "8 flats on 2 floors" |
| Fewer floors, More floors | Screen 6, minus and plus |
| Who can lend, Friends only, Everyone | Screen 8 |
| Below the edge: the city's price, building work | Screen 6, "6,400,000 kr to build" |
| Below the edge: to be raised | Screen 8, the big sum |
| Below the edge: Start collecting | Screen 8, the button |
| Below the edge: how people are paid back, no money moves until someone lends, cancelling | Screen 8, behind "How lenders get it back" |

A group row on screen 5 opens to picture cards with cost and earnings, exactly like Homes.

### IMG_3941, free house (screen 9)
| Before | After |
|---|---|
| Bergen with arrows | Same |
| 0 deliveries on the road | With the Vans layer |
| Speech bubble, bag, pin | My places, as on the calm Map sheet (`simple/map/map.jpg`) |
| Magnifier | The white line "What do you want to see?", which comes back when the card is closed |
| Customers, Prices, Traffic, Vans | The same white line, one layer at a time |
| Good for you / Bad | A legend only while a layer is on |
| Skewed yellow box | An outline along the garden's own edge |
| Red cross on the house, green ticks around | Gone from the ground. The good and bad points are on the card |
| "Free house, Kristiansenveien 22" | "House to rent or buy", "Kristiansenveien 22" |
| 338 m2, 1 floor | Same, in words |
| 3,3M kr | On the button Buy |
| "Free, the city lets it" | "Nobody lives here." and "to rent or buy" |
| Few people pass by, Cheap for this city | On the card |
| No parking | "Own garage", because the house in the picture has one. See Findings 3 |
| Who lives here | Only on places where somebody lives |
| Rent this place | The button Rent, with the monthly price |
| Close (x) | Same place |
| 4,3M kr on the neighbour | Shows only when you ask for prices |

### IMG_3940, free farm (screen 10)
| Before | After |
|---|---|
| "Free farm, Pettersengata 23" | "Farm to rent or buy", "Pettersengata 23" |
| Skewed yellow box that cuts through the barns | An outline around the whole yard |
| Red cross on the cows | Gone |
| Blue dot (a person walking) | Not drawn, see Wished pictures |
| The rest of the card was outside the screenshot | Same card as the house |

## The critics' faults and what was done
- Kinds lost: all 13 allowed kinds and all 7 others are named on screen 5, and listed on the sheet.
- Broken path: screen 2 buys the plot; one plot from 1 to 8.
- Forced borrowing: screen 7 has three ways to pay. Paying a bit each day is chosen. Below 2,000,000 kr only the first two are offered.
- Collect money: sentence, sum with time, who can lend, button, one row.
- What page: explanation text gone, two numbers per picture, one main button.
- Plot card: faces and numbers only, 293 of 844 points high.
- How big: drawn, with floors, finish and style.
- Built places: buying is a visible second button with its price. The bubble on the neighbour is gone.
- One look: cream pages, green main button and dark green bar with yellow Map on all screens.
- Pictures match words: the flats have 2 floors in the words and in every picture. Groups show one plain picture and no count.
- House: a one-floor house picture replaces the villa.
- Flat walking figures: removed.
- Ground: natural gardens, meadows, driveways that reach the road, no square tiles.
- Farm: "No farmer yet. The city looks after the animals."
- Before pictures: cropped to the real strip, notes outside.

## Findings for the game
1. The plot in IMG_3943 costs 126,000 kr. At the price per m2 of Brekkegata 20 (about 4,100 kr) that is about 30 m2. No home fits there, yet the button says "Build quiet homes". Size and price must stand together, and the advice must check the size.
2. Two rules disagree. The building page asks for a smallest plot (house 250 m2, flats 600 m2 and at least 3 floors, parking 800 m2, warehouse 2,500 m2), so on 291 m2 only a house or a small shop passes. Collect money offers flats with 2 floors on the same plot. The sheet draws the kind version. See question 1.
3. The words and the picture must come from the same facts. The chosen house picture has a garage, so "No parking" cannot stand beside it. The Residents sheet shows the same house with "Free house" and "No parking"; it should get the same words as here.
4. The number of floors must choose the picture. `stackb.py` builds it from the approved storey and roof pictures (1, 2 and 3 floors tried).

## Numbers
- Real rules in the game: 20% today and the rest over 130 days, 4% more than paying now, collecting from 2,000,000 kr, 8 real days, smallest loan 10,000 kr, land tax that rises while the plot is empty, 18% saved when you run the site yourself.
- From the screenshots: 291 m2, 1,886 people, 1,200,000 kr, 1,000 kr land tax, 40/34/23/3, 338 m2, 3,300,000 kr.
- Examples made up for the pictures: cost and earnings of the house and the flats, 5 months, 8 flats, the player's money, rent of the house (same as the Residents sheet), all farm numbers and its three points, the names Alex Morgan and Ingrid Vik.

## Pictures I wished existed
- Walking people in the look of the buildings, seen from above, in the right size. Until then the map has none.
- An older couple, a family with a child, a worker in work clothes and a student, for "Who wants to live here?". Four single faces stand in now.
- The farm on natural ground without the square edge, like the homes.
- Small versions for a small plot: supermarket, parking house, warehouse, nursery.
- Building sites for a building of 1, 2 and 3 floors.

## Open questions
1. How strict is the plot size? (a) Every allowed kind has a small version that fits a small plot (drawn). (b) Kinds that need more land are grey with the size they need. (c) Small plots are for houses and small shops only.
2. Plot first, or all in one? (a) Buy the plot, then build (drawn). (b) One contract for the plot and the building together. (c) Both, the player chooses.
3. Which button is the green one on a built place? (a) Rent, because it costs least to start (drawn). (b) Buy. (c) The one the player can afford.
