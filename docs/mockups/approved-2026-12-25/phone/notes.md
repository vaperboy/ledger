# Phone area, second round: before and after (25 Dec 2026)

Sheet: `phone/phone.jpg` (2400 px wide). Each row: BEFORE, AFTER in the same state, and what ONE TAP opens. Part 7 shows the remaining buttons opened, part 8 the icons, part 9 all screens side by side, then the three questions with pictures.

Single phones (2x PNG) in `phone/s/`:
- `home.png`, `home_open.png` (money row opened), `home_dark.png` (today's dark picture, for question 1), `home_harbour.png` (another backdrop, not on the sheet: shows that the colours follow)
- `inbox.png`, `inbox_menu.png` (three dots), `inbox_filter.png`
- `rankings_wait.png` (not counted yet), `rankings_first.png` (Richest, alone), `rankings_load.png`, `rankings_placed.png` (example with other players), `rankings_list.png` (both list buttons), `rankings_more.png` (More opened), `rankings_game.png` (question 2, option B)
- `airstay.png`, `airstay_search.png`
- `maison.png`, `maison_menu.png`, `maison_filter.png`

Made with `gen.py`, `base.py`, `sheet.py`, `shot.js`, `shot_sheet.js`, `stitch.py`. New art is made by `r2/icons3d.py` (icons) and `r2/scene.py` with `r2/bld.py` (AirStay buildings). First-round files are kept in `r2/old`, `r2/gen1.py`, `r2/sheet1.py`. Nothing in the game repository was touched.

Before pictures: the owner's IMG_3917 (Inbox chips), IMG_3916 and IMG_3915 (Rankings), IMG_3913 (AirStay), IMG_3912 (Maison). No screenshot of the Phone home came with them, so that row shows the build's own picture of 24 Dec, and the Inbox row adds the build's whole page under the owner's crop. Both are labelled on the sheet.

## What the screens share (true as drawn)
- In every app: Back top left, three dots top right, both 42 pt round, title between them. The three dots always hold help and feedback; the Inbox adds search and mark all read. A page that opens over an app (Filter, Search, Choose a list) has a cross instead of Back.
- Every page opens with one plain sentence. The bottom bar has the page's own colour.
- Inbox, AirStay and Maison: one line of tabs with one button at its end (Filter, Search, Filter). Rankings has two list buttons instead. The Phone home has no header and no tabs.
- Small things open in place (the money row, More in Rankings). Bigger choices are full pages in the app's own colours.
- One story: Ingrid's question on the Phone home is the first card in the Inbox; the wages of 42 000 kr in 13 days are under the money row and in the Bank's message; "you are worth 1,8 million kr" is the same in Rankings and Maison. 1 209 565 kr is money in the bank, 1,8 million is worth, and each is always named so.

## 1. Phone home: where did it go
| Before | After |
|---|---|
| Date and day ("Tue 2 Feb, Day 2 of 7") | Same place |
| Bank balance with its curve, opens Bank | The money row: amount, "in the bank, up this week", the curve. A tap opens the row in place; its first line opens Bank |
| Next bill: "Payroll, Highlfield Partners", in 13 days, amount, opens Bank; or "No bills due" | Second line of the opened row: "Wages, Fjordlund Partners, in 13 days, you can pay it, 42 000 kr". Turns red and is shown without a tap on the day it is due |
| Market mover: company, trade and city, "+0.1 pts", opens Invest | Third line of the opened row: "Fjordlund Partners, Tutoring in Oslo, market share, +0,1 points". Green for up, red for down. Opens Invest |
| Ten app icons (Bank, Insurance, Invest, Luxury, Marketplace, AirStay, Rankings, Inbox, Profile, Settings) | Same ten in two rows of five, Inbox first |
| Homes icon (in the 24 Dec picture) | Left the phone on 24 Dec by the owner's decision D063 (Marketplace sells, AirStay rents, the Map opens the house). Said on the sheet |
| Admin icon (owner only) | Unchanged, an eleventh icon for the owner only |
| Red count on an icon and on the Phone tab | Same |
| Locked app (grey, tap says why), new app glows once, drag to change the order | Same (not drawn) |
| Fixed dark picture | The player's backdrop is drawn; asked as question 1 on the sheet |

New here: "3 questions need you", "One is due today. The other two are in the Inbox.", and the first question with Answer. When nothing waits: "All quiet today" and no card.

## 2. Inbox: where did it go
| Before | After |
|---|---|
| Back, title | Same |
| Search, Read all (header) | Three dots: Search messages, Mark all as read (drawn) |
| Gear: one company, one subject | Filter page: Company, About (drawn) |
| Three dots: help, feedback | Same |
| Chips Needs you 3, All, News | Tabs All, Needs you 3, News |
| Chips People, Handled | Filter page: From people, Answered |
| Chip Money and subject Money | One choice, "Money", under About on the Filter page |
| "3 to answer, 0 unread, next deadline: This week" | "3 need your answer. The first one is due today. 1 message is new." |
| Question card: sender, company, question, two answers each with what it does | Same: portrait, name and company, the question, two equal answers, each with what it costs and what it gives. Nothing is highlighted |
| Three lines of explanation under the answers | Details, one tap |
| Next question cards at full size | One line each with the time left; a tap opens the question as a page |
| Deadline | Same, calendar for game days, clock for real days (D109) |
| "Private offers, 1 waiting" | A row with the bidder's face and the real days left |
| Payroll note, city messages, message rows, new dot, pin, small answer chips, grouped rows | Ordinary rows with faces, logos and app pictures (city, pin and group not drawn) |
| Pinned block, empty states, message page, report page, links to Bank | Unchanged |

## 3. Rankings: where did it go
| Before | After |
|---|---|
| Back, three dots | Same, with the title "Rankings" |
| Top tabs Nearby, World, Friends, Reviews | Nearby: the list always shows the players around you. World: the second button. Friends: its own row, always visible, and also a choice on the list page. Reviews: under More |
| Friends: weekly race, prizes 3, 2 and 1 gold, days left, Race rules, "Not ranked yet", Find friends | The row "Friends, this week's race, win gold" opens the same page |
| Second row World, Nearby, Country | The second button: Whole world, Norway, Oslo, Friends (drawn open in part 7) |
| "In the whole world" | The words on the second button |
| "Not placed" | "9 game weeks until you are counted", "17 of 26 game weeks played, 7 real days done", a bar |
| Place, "Up 3 places this week" or "Same place", "of N players", "X to pass NAME" with a bar | Same, when you are placed (picture 4, right) |
| Boards Best profit, Richest, Trading result, Helpful (runs off the edge) | The first button, with one line each that says what it counts |
| "Profit per game week. Counted after 26 game weeks and 7 real days" | On the list page under Best profit |
| Player rows: place, face, name, country, level, figure, up or down, season flair | Same on every row (country and level under the name, the flair picture beside it) |
| "You are the only player on this board so far" and Find friends | Drawn: "1. You are the only player here so far", Find friends |
| World tab's ten best | More, Top 10 |
| Hall of Fame: title, in or not, retired people | More, Hall of Fame, "Entrepreneur, not in yet"; retired people are on its page |
| Customer reviews | More, Customer reviews, "3,1 of 5, mixed" |
| Helpful rows and "How to get points", "You are offline" | Unchanged |
| Loading blocks (IMG_3915) | Gone. The page stands at once: your last place in pale ink, your own row, "Checking the other players now", and Try again after five seconds. The game already remembers the last place. The very first time there is no pale number, only the sentence |

The button "See Richest, it counts from day one" is the only place on that page that offers Richest besides the list button.

## 4. AirStay, Explore: where did it go
| Before | After |
|---|---|
| Search bar "Where should you open?", red search and clear button | The Search button at the end of the tabs; the question is the heading of the Search page. Clear is "Both", "Any" and tapping a chosen kind again |
| Back inside the search bar | Top left as in every app |
| Three dots (help, feedback) | Same place |
| Shops, Offices, Kitchens, Storage, Hotels, Homes | The Search page, same six |
| "82 places, Bergen, Oslo, from 4,1k kr a month" | "82 places to rent. In Oslo and Bergen, from 4 100 kr a month." Said once |
| "Places for (company)" with a cross | Search page, "For which company?"; the sentence then reads "9 places for Nilsen Kaffe" |
| Card: picture, "Fits Nilsen Group", address, kind, size, desks, street, rent, the reason when no company can take it | Same, with the owner's own data (both 48 m2, normal street, 17 280 kr) |
| Homes let by players | Same cards under Homes |
| Explore, Rented, Let out bar over the cards | Three fixed tabs |
| Place page, Show on map, Rent or Buy, "Nothing matches" | Unchanged |

The picture is a street corner put together from the full-size originals of the map's building parts (brick, plaster, wood). The shop to rent is outlined, the rooms are visibly empty, the neighbours are pale. In the game this can be composed from the same parts for each address, so two places never show the same corner. The roof of the house in the owner's picture is above the crop.

## 5. Luxury (Maison), cover: where did it go
| Before | After |
|---|---|
| Back, MAISON, three dots (help, feedback) | Same places (menu drawn in part 7) |
| Vault (header) | Tab "Your vault" beside "45 pieces" |
| Cover, name, kind, price, View the jet | Same jet, same name, 900 million kr |
| "Opens at a net worth of 107M kr. You are at 1,8M kr. Until then you can look around." | "You can look, not buy yet. It opens when you are worth 107 million kr. You are worth 1,8 million kr now." and a thin bar |
| Kinds (runs off the edge), "Highest price first" or "Lowest price first" | Filter page (drawn), with the number of pieces per kind |
| Grid, "In your vault" marks | Same |

## The critics' points and what was done
- Rankings: compared in the same state; one row above and below; three link rows folded into More, Friends kept visible; country, level and flair on every row; loading and not-yet-counted are separate pictures with one button each; Richest offered once; plain faces; the empty board is what is drawn as his own view.
- AirStay: one sentence, cities once, one line of controls; empty rooms; his real data; Back and title like the other apps.
- Phone home: from thirteen facts to one sentence, one card, one row and the icons; company names, trade and city are back; the curve is back; "3 questions", and where the other two are.
- Maison: three dots back, vault as a tab, the real jet, 1,8 million as worth, "highest price first".
- Inbox: both answers say what they do.
- Icons: a set of ten made as one family for this sheet, named as models on the sheet.
- Sheet: every opened menu is drawn, the claims are limited to what is true, the backdrop is a question on the sheet.

## Details I had to invent (please correct)
- People: Ingrid Moe, Amara Lunde, Jun Park. Kari Holm the landlord and the player's face come from the Home sheet.
- From the owner's screenshots: 1 209 565 kr, 82 places, from 4 100 kr, both addresses with size, street and rent, 45 pieces, the jet, 900 and 107 million kr, 1,8 million kr. From the game's catalogue: Stratos Global 8000 (520 million), the villa on the Amalfi cliffs (420 million, name shortened), the number of pieces per kind.
- Invented numbers: wages 42 000 kr in 13 days, +0,1 points, overtime 1 800 kr, about 40 guests, 96 000 kr, 6 and 2 days, 24 messages, 17 of 26 game weeks, place 4 of 12, 2,1 and 1,6 million, levels, 3,1 of 5, Rented 2.
- "Normal price" beside the rent: a comparison with the other places of the same kind in the list.
- "Fits Nilsen Group" on Myhres gate 7: hidden in the owner's screenshot, taken from the same kind of place below it.
- Try again after five seconds.

## Pictures I wished existed
1. The ten app icons in final quality (an eleventh for Admin). The ones on the sheet are quick models that show the family.
2. A large picture (1200 px or more) of the white Zephyr jet, and of the other luxury pieces that only have 384 px. The cover on the sheet is today's picture enlarged by a tool.
3. A street, pavement and neighbour set for the AirStay pictures in the map's own look; the pavement and road here are drawn plainly.
4. Tall versions of the wide backdrops, if question 1 is answered with A.
5. A picture for each city as a sender in the Inbox.
6. Portraits in the new look for everyone in the game (D108).

## Open questions (also on the sheet)
1. Behind the Phone home: (A) the backdrop the player chose, as on Home; (B) the game's dark picture for everyone, as today. D030 and D044 keep bought backdrops out of the apps, so A would be a change for this one page.
2. Ranking lists while few people play: (A) only real players and an honest line when you are alone (recommended); (B) also players run by the game, each marked "Run by the game".
3. App icons: (A) this set, made in full quality (recommended); (B) keep today's line icons.
