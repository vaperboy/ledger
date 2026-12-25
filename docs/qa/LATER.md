# Details left out because the game has no rule or data for them yet

Written by the builders as they went. Each line is a small feature to build fully: the rule in the engine with a test, the server part where shared, and the screen as its picture shows it.

- Places (mockup 25): profit per place on each row; needs a per-location profit rule and read.
- Places (mockup 25): seats per place and "2 of 3 ready" for a new place; needs a seats figure and a fit-out readiness count.
- Licences (mockup 26): licences with their own expiry date ("Valid until"); only the yearly renewal week exists.
- Growth (mockup 27): awareness by district and priced brand actions ("New look", "Train everyone"); needs district awareness and brand-action rules.
- Building to sell (mockup 24): "See on the map" (developments have no map place) and "Sell one now" (units sell only by the weekly rule).
- Car showroom (mockup 42): "people looking" figure; no engine count.
- Software (mockup 45): "spent" figure; no running total in the engine read.
- Look hub/studio (mockup 01-10): choice tiles "20 gold"/"From boxes" for colours, "Holidays" season scene, "At sunset in your city" lights: need paid colours, a holiday scene and a sunset time.
- Jobs (mockup 22): "8 of 9 people busy" needs a busy-people read (page shows weeks booked).
- New item (mockup 18): supplier name per new item needs a per-item supplier quote.
- Trade between countries: money for an export should arrive when the goods do (server-held arrival time and a due job); today it is paid at once and the screen says so.
- Trade between countries: the wholesale import (no origin country) still uses the import markup, not the freight and duty table.
- Museum: friend loan of a piece needs a server-held transfer of the item; ticket income, likes from non-friends, and "a shown piece cannot be sold" are not built.
- Landmarks: the bridge adds no delivery or customer effect yet (needs a delivery-time rule across the river); funding button needs the city funding page (set LandmarkShelf.fundingPage).
- areas-layers 2 (noise layer): "Home -19%" / "Quiet" pills on the map; needs per-home value drop passed into the map scene.
- areas-layers 5: "4 days left" and street photos cut from the map (cards use the building art); no extra rule.
- areas-layers 6: gold plaque standing on the street on the map (plaque is drawn on the winner card only).
- areas-layers 7 (weather): 5-day day strip and "deliveries come a day late"; weather is weekly, needs daily weather and a delivery delay rule.
- areas-layers 8 (tram): newly opening tram stops with a date and a week of warning; only fixed stations and weekly roadworks exist.
- areas-layers 9 (raw goods): zones drawn on the countryside map; needs resource zones in the map scene.
- Area reputation has no screen (no mockup); it only changes applicants and permit weeks.
- people (person card): "4 mornings a week" visit frequency and the blue ring on the tapped walker; needs visit counts per person and a highlighted walker in the map surface.
- people (Customers): "Told Sofie and Ali / +2" names and counts, "9 days" since a last visit, and "Add a barista at 8:00"; needs friend links, last-visit week per person and an hour-level staffing advice.
- people (staff page): "Best" mark, rent change "up 1,400"; needs a rent history and a ranking rule.
- people (free plot): map chips per group and "people looking" counts (shares are shown as percent); needs a demand headcount per plot.
- people (tenant follow-up): neighbour speech, "Talk to them / Talk to the students" and "paid on time"; needs neighbours, a talk rule and a rent arrears record.
- Build together (b-together1): "Raise the money from many players" on a joint build, needs the funding page to open a venture round (venture_fund exists on the server, no screen).
- Shopping centre page (b-together1): owner sets own rents per unit, centre_open accepts a band but the app sends the suggested rent.

- City services screen 1 (job on map): distance in metres and poster name: no rule or read yet; minutes away and the Jobs chip are built (b-services).
- City services screen 3: "N min away" per job and the drawn street map (now numbered dots from real positions; own streets listed as text) (b-services).
- City services screen 5 (offer in Inbox): sender rating and review count: server sends none (b-services).
- City services screen 6: weekly names like "Alarm response" use the job names (b-services).
- City services screen 7 (estate agent): letting through an agency (server has sales only), "to let" homes, one month rent figure (b-services).
- Landmarks (mockup A1): amount chips and "Give" sit in b-funding's flow; Landmarks page only shows the bar and links there (LandmarkShelf.fundingPage).
- Events (mockup A6): "1 in 5 visitors become your customers" needs the engine to add event customers to the stand company (EventRules.newCustomers exists, not applied); posters have no own title (server has none).
- Sponsor (mockup A7): "Bakery in Stavanger, day 21" needs the other player's company age; company logo and backdrop not shown.
- Museum (B1, B3, B4): friend loans; piece description and purchase year on a visit; visitor "Who came" shows names only.
- Most helpful (B5): "Up 2 places this month" and row arrows need stored past ranks.
- New player map (B7): "Starter, 1.2 mill" tags on the map and "kept customers a day" not built.
- Open another store (OpenStoreFlow "Pick a place"): walking circle and overlap not shown there; its sites are generated listings without a city place (needs store sites to come from city places). The circle card is on the AirStay city listing.
- Map: walking circle not drawn on the map itself (reads give placeIDs and radiusMetres).
- Funding pages (b-funding): invite rows show country and level, not the friend's town (no home city on the server); plaque and "Who gave" show names without towns; no buy-out or sell-to-city buttons for the owner of a funded place (server calls venture_buy_out and venture_sell_city exist, no approved screen); "Start collecting" offers the building types with the floor count, price shown only after the round opens (no quote call).
- Sell company page (market-prices 1): rows "Profit, last 12 months" and "Follows the sale" - needs a 12 month profit read per company and a transfer summary; not added.
- Buy a plot (market-prices 2): the sticky "Make an offer" + "Buy for" pair - the existing buttons on the place page are kept as they were; layout not changed.
- AirStay set the rent (market-prices 3): slider cap "Nobody here would pay more" and "Good chance: 7 of 10 within 2 weeks" - the existing guest outlook line stays; no let-probability rule exists for city rents.
- Auction (market-prices 5): bidder count, "10% down if you win", auto max bid row on card auctions - no such rules for card auctions; property auction figures not changed.
- Job market 1 (hire page): 8-week wage history ("Up 3,300 kr in 8 weeks" and the chart) needs a stored town wage history; "Wait a week / Offer X" stay the existing applicant buttons (b-small).
- Job market 2 (hard to staff): "See places near homes" button (no rule); stop distance is "nearby", not "within 10 minutes" (b-small).
- Job market 3 (staff flat): offering a flat before hiring (an applicant has no home); the toggle is on the hired worker's page (b-small).
- Admin city: town picture on Next town; "A normal shop pays" and "City budget gets" (shop profit lives on players' phones); walking circle on the admin map; roads are only "open the next street in this area"; report cards show the reason, not the kind of text (review, sign, ad) (b-small).
- Own building floors: a second own business on another floor of the same building; needs a premises record per floor.
- Own building floor page: "Upkeep X a month" for an empty floor and "1 week to move"; no per-floor upkeep or move time rule.
- Divide shop: "closed for 3 weeks" and the isometric before/after pictures; no rule or art.
- Rented place: "Spent here so far" total on the upgrades banner; no spent record.
- Style: Neon front (no art, nightlife street not built); architect styles for a building no business uses.
- Rebuilt floor count and joined places are not yet shown on OTHER players' maps (city_places floors change on the server; the app's CityLayout is generated, needs a per-place override in city_browse).
- Job market 4-5 (rankings): "Sara Berg, your friend, is not counted yet: 18 of 26 weeks" needs friends' counted weeks from the server; city and line of business under each name stay as the board rows are (b-small).
- Job market 6 (friend race): "Grew 31 weeks" under each name (server sends growth only); staked prize "10 gold from each, winner takes all" (the race pays the top three 3, 2, 1 gold) (b-small).

## Group strategy (w-b-group)
- Goals for the year: the "gold chain sign" and a company flag have no art and no rule for where they show. Reached goals unlock an existing box logo instead. Missing pictures: gold chain sign, gold flag, a year-end hero picture (an office picture is used).
- Head office: the city map has no marker of its own for the head office ("On the map" opens the office's place page). Needs a map pin picture and a rule for when it shows.
- Close the gap, "Buy a maker": it opens the Marketplace; a named business with price and yearly earnings needs a rule for reading what a player's listed business makes.
- b-together2: the map picture does not mark "New" / "Opening party" pins or draw the contest winner's window sticker (server does not give others' stickers); contest result has no "On the map and your page" row for that reason.
- b-together2: opening gifts use plain icons, not gift drawings; "10% down" on the closed company's premises row is left out (the listing gives no figure).
- b-together2: a bargain is bought whole (all units of a goods lot).
- Area factors: power need (AreaEnvironment.weeklyPower) is not charged; needs a rule against double charging the existing energy bill.
- Area reputation: fair rent (rentPoints) is in the tuning but not counted.
- Weather: rain +8% cafés / -10% kiosks shifts three balance tests; strength needs a balance pass.

## Found by the tests of batch 44 (for build 77)
- Money goals for a tiny company: a one-person tutoring or car cleaning company with no ads gets about 2 customers a week, some weeks none, yet can be asked for a "Today" money goal (`MissionPaceTests.testEveryDailyMoneyGoalOfAStarterShopIsFinishedWithinSevenPlayedDays` is red because of it). Ask for money only when the company sells most days.
- `StoreOldSaveTests`: an old café save takes in about 25% more than the figure written down on 24 December. Players lose nothing; find which balance change did it, then decide the figure.
- Company page: the Team page says "4 customers found it sold out, order more stock" while a manager orders everything and stock shows 7 days left. Find which item was sold out.
- Supplier page: the header card and the band behind "Buy here" are black on the brown company page.
- `ScreenShotsTests`: C44, C48, C49, C50, C59, C60 and B13 look for names that the redesign changed; give them the new names.
- Luxury: 14 pictures (jets, homes, watches among them) are only 384 x 384. Redraw them at 1200 or more so the front piece can fill the whole top as in approved-2026-12-25/phone/maison.jpg.
- Insurance: a cover that costs under half a pound a week reads "From £0 a week".
- Profile: company names under the logos are cut at both ends when long.
- Owner to decide: the daily question for one company waits forever by rule (DayLoopTests.testTheCardWaitsForTheAnswerAndNeverLapses). In a real save one from 6 October still waited in February with an old forecast and no new one came. Suggestion: close it when the day it asks about has passed.

## From the engine run on next-build, 25 Dec evening
- A shop left on its defaults, with goods ordered by hand, ends its first year about 47% down in Norway and 38% down in Poland, but level in the UK and the US. Tune for build 77.
- Tests that still expect the old rules: goods arriving by themselves, papers left for the player, five gold packs, Pro yearly, commission-only pay. Rewrite each against the decision it belongs to.
- Harbour at dusk is for the profile only; the server has no backdrop group for both profile and company. Add one if the company look needs it.
- Wine ageing in barrels shows no sales in the first weeks (FoodRecipesTests).
- My home draws a larger house than the building page of the same address.
