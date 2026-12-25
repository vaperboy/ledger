# Residents, second round

Sheet: `residents/residents.jpg` (2400 x 6757, before on the left)

Phones, all in `residents/`:
1. `residents-1-home-with-people.png`: the map, a building people live in
2. `residents-2-free-home.png`: the map, the owner's villa, empty
3. `residents-3-who-lives-here.png`: the owner's eight people
4. `residents-4-one-person.png`: Ida
5. `residents-5-map-choices.png`: every layer and filter in one panel (as in the map area)
6. `residents-6-my-places.png`: where the pin, bag and speech bubble went

Made by `scenes_res.py` (map ground, with `scene.py`), `assets.py`, `gen.py`, `shot.js`, `sheet.py`, `shot_sheet.js`. Round one is in `old_round1/`.

## Changes that need the owner's yes
- "Rent this place" on a house becomes "See this house" (or "See this building"). In today's code the place page sells a house ("Buy for ..."), it does not rent it.
- "Works at your café" is new. Staff and city residents are two separate lists in the code and have to be linked.
- Colour on the ground replaces the tick or cross on every place.

## What the card shows when
| Place | Sentence | Extra | Button |
|---|---|---|---|
| Empty house, city owns it | Nobody lives here. The city sells it. | | See this house |
| Building with people, city owns it | Eight people live here. The city sells it. | Who lives here | See this building |
| Empty shop or office | Empty. The city rents it out. | | See the place |
| Another player's place | Name of the owner | Who lives here, if anyone does | Open |
| Your place | What it earned | Who lives here, if anyone does | Open |
| Free plot | Who looks for a home here (exists today) | | See the plot |

A place called free never has residents. The card and the residents page always agree.

## Where did it go: map card (IMG_3941)
| Today | After |
|---|---|
| Bergen with arrows | Same place |
| 0 deliveries on the road | Under the city name when Delivery vans is on. Otherwise date and weather |
| Speech bubble | My places, More in Bergen, Send feedback (two taps) |
| Bag | My places, More in Bergen, Your property (two taps) |
| Magnifier | Search line in "What do you want to see?" |
| Pin | My places: tap a place |
| Customers, Prices, Traffic, Noise, Free | Colour the ground, one at a time (the code already allows one at a time) |
| Vans | Its own switch. Customers and vans can still be on together |
| Good for you, Bad | One scale from red to green, shown while a colour is on |
| Cross and tick on places | Ground colour; words with tick and cross on the card of the place you tap |
| Yellow box | Straight-edged plot on the ground: building, yard, along the street, no neighbour touched |
| Blue dots with a white ring | They mark free buildings. Mark places, Free buildings |
| Red figure on the street (a person, tap opens the card) | Not drawn: the flat figure looks cheap. Same people open from Who lives here. Returns when proper figures exist |
| Price tag 4,3M kr | "For sale 4 300 000 kr" on its house (screen 2) |
| Free house, Kristiansenveien 22 | Address as title; "Nobody lives here" replaces "Free house" |
| 338 m², 1 floor, 3,3M kr | One line under the sentence |
| Free, the city lets it | "The city sells it", in the first sentence |
| Few people pass by, Cheap for this city, No parking | Same three. "No parking" reads "No car park nearby", because the villa has a garage |
| Who lives here | Row with faces (screen 1). Not on an empty home |
| Rent this place | See this house, See this building |
| Close, bottom bar | Same |

Not in the screenshot, but on today's card in other cases:
| Today | After |
|---|---|
| Hard to staff, See places near homes | One amber line under the reasons; the main button reads Rent it anyway |
| Noise rows, See what a filter costs | Take the place of the three reasons while Noise is on; tap to see the filter |
| Reserved for new players | In the grey facts line; the button is off and says why |
| Story of a place someone took | One line under the sentence |
| Visit a friend's home | Quiet row "Visit Ingrid at home", same place as Who lives here |
| Report or block | Flag beside the close button on another player's place |
| Neighbour actions (contest, change of use and so on) | On the place page, behind the main button |

## Where did it go: Who lives here (IMG_3942)
| Today | After |
|---|---|
| Back, title, address, speech bubble | Same |
| Ida Halvorsen 37, Oskar Nygård 54 | Large portraits with one green line each |
| Even Halvorsen 51, Even Bakken 81, Live Bakken 74, Hanna Kowalski 27, Bjørn Kowalski 19, Thea Nygård 44 | One line each: name, age, job, arrow |
| Eight small photos | Two are large. Six wait for new portraits (question 2) |
| Card that unfolds in the list: job, home, shops, work | Screen 4, a page of its own |
| Open your café | Main button on screen 4 |
| No shops within reach yet | One line in place of the three day lines |

The eight moved from the villa to a block of flats, because an empty house has nobody in it.

## Invented for the pictures
Møllegata 12 with its price and size, Nilsen Kaffe next door at number 10, everyone's jobs, Strandgata 9, Nordkorn Bakery, the walking time and mornings. The city in Bergen is drawn, not a real street. The tinted map on screen 5 is the map area's picture.
Dropped from round one: "your flat", the tenants, the 9, 7 and 3 home seekers, both rent figures, hats and sunglasses, logo tiles.

## To settle with other areas
The build sheet (screen 5 there) shows the same villa with "24,000 kr a month" and "Rent this place". That does not match today's code or this sheet. Question 1 decides.

## Pictures wished for
1. New portraits without Store items: children, teenagers, adults, old people (at least the six here).
2. Four moods for every portrait.
3. Small painted people walking, for the map.
4. A flat's front door or room, for people pages.
5. House pictures whose garden is not a square.

## Open questions
1. **Can you rent a whole house from the city?** A: no, only buy (as today, drawn). B: yes, rent or buy (new rule, as on the build sheet).
2. **Faces in the list?** A: portraits for people you know, names for the rest (drawn). B: a face on every line once the new portraits exist.
3. **Does the city sell buildings with people in them?** A: yes, and they stay as your tenants (new rule for tenants). B: yes, as drawn, nothing more happens. C: no, only empty ones are for sale.
