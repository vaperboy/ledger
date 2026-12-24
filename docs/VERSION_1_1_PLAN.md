# Version 1.1: the city and your home

Owner decision, 23 Dec 2026: this is the next update after the current release. The work left for the current release is finished first. Planning and coding are Claude's; the look is shown before it is built.

Playable mockup: `docs/mockups/city-map.html`. Nothing here is coded yet.

## What the owner chose

- **One map.** Build is a full city map: every free plot, every building the city owns, every player's place, from the busy centre to the countryside. Rent from the city, buy land, build, rent out land and buildings and place landmarks, all on that map.
- **Easy to see what is free.** In the free-places view everything taken lies flat. Free plots carry a sign, empty buildings stand up in blue. A filter shows only places that suit a business type.
- **Room for everyone.** Enough places for every business type; new streets open at the edge of an area when it is nearly full.
- **Hoarding is allowed but extremely expensive.** No hard limit. The asking price and the land tax climb with the share of an area a player holds, counting all their companies.
- **Use it or lose it.** Rented places left empty for 30 days go back to the city; empty plots cost more tax over time.
- **Fair deals.** Sales and rents between players stay near market value.
- **Rented places** can be decorated and upgraded; everything put into the building stays when the tenant leaves. The upgrade page says so before paying.
- **Decorating:** front and sign, outside and roof, seasons and night, special styles to collect (looks only).
- **Reasons to return:** streets that grow when shops fit together, a list of what changed while away, rare places by sealed bid over a day, street of the month.
- **Landmarks** are in the Build menu at realistic prices (stadium about 950 million pounds, bridge about 1.4 billion, airport about 7 billion as starting points). Several players can pay together.
- **New players** are protected for 60 game days or until level 10, whichever comes first.
- **Your own home:** rooms to furnish, garage and driveway, gallery and wine cellar, garden, pool and dock. Got by building on a plot or buying a finished home from another player; homes in other countries can be let in AirStay. A free starter flat was not chosen.
- **A home gives** visits from friends and collections to complete. Dinners and parties were not chosen.
- **Company buildings:** every company type gets its own kind of building, all designed when they are built, including a luxury car showroom.
- **Local or imported:** price depends on distance and transport, customs and exchange rate, local quality, and a warehouse of your own at the harbour or airport.
- **Realism:** weather and seasons, traffic and transport, reputation in the area, insurance and accidents.
- **Look:** realistic models everywhere, not drawings. Test pictures first.

## One thing, one home

| Part | Builds on what exists |
|---|---|
| City map | `A:Features/Build`, districts, shared land (0179) |
| Rent from the city | Rent a place, premises options when founding a company, `E:Businesses/PlaceMarket` |
| Buying and signing | The payment contract used for all large purchases |
| A company on the map | The same company as in Group; one look record used by both |
| Home, garage, gallery | Luxury vault items, by their existing ids; no second inventory |
| Letting a home | AirStay |
| Selling a home or building | Marketplace |
| Import and local prices | The goods market and the world economy, `ShippingTariff` |
| Accidents | Insurance policies and claims |

## Rules the server decides

1. Who holds a place. One holder per place, taken in one step so two players can never both get it.
2. Every price, tax and payment. The app shows them and never sends them.
3. The share of an area counts all companies of one owner.
4. Deals between players outside a band around market value are refused.
5. Bids are sealed: no player can read another's bid before the end.
6. Weather, footfall and street popularity are worked out on the server, the same for everyone.
7. A look can only use pieces the player owns. Names go through the existing name filter.
8. Visits, likes and votes count once per player and never pay money.

## Stages

1. **City data and server:** places, areas, footfall, holders, prices, tax, growth. Tests for double booking, price tampering and hoarding.
2. **Map in Build:** full map, free-places view, rent, buy, build, rent out. Old plots and premises moved to places on the map, tested with saves of every version.
3. **Buildings:** own type per company, decorating, upgrades, the same building shown in Group.
4. **Local and imported goods:** transport, customs, quality, own warehouse.
5. **Home:** plot, rooms, garage, gallery, cellar, garden and dock; buying and selling homes.
6. **Living city:** streets, changes while away, rare places, weather, traffic, reputation, accidents.
7. **Landmarks, city projects, events and museum:** see `LATE_GAME_PLAN.md`.

Each stage: engine and server tests, Mac compile, real screenshots compared with the mockup, old saves, then the next stage.

## Risks

- **Speed:** hundreds of detailed buildings on older phones. The map uses ready pictures, draws only what is visible and is measured from stage 2.
- **Download size:** a limited set of building pictures with colour variants, measured before each stage is merged.
- **Moving old saves:** nobody may lose a plot, a lease or money.
- **Too much at once for new players:** areas and systems open step by step.

## Decided 23 Dec, second round

**Approved screens** (docs/mockups/company-setup.html): start a company, take a franchise, set prices, marketing with an agency.

**Start choices.** The four rotating trades are only for a new player's first company. Every later company opens with the full list.

**New trades.** Health and care: pharmacy, optician, vet, nursery, care home. Street shops: florist, butcher and fishmonger, bookshop, jeweller, bicycle shop, phone repair. Evenings and culture: pub, ice cream parlour, cinema, theatre. Behind the scenes: recycling, moving company, solar installer, printer. Each needs products, staff, equipment, premises, pictures, events and balance.

**Cities.** One per country at the start, its largest. The next opens when the first gets busy. Fake players fill the gaps.

**Customers.** Who lives and works near, neighbours and transport, price against places within walking distance, time of day.

**Own buildings.** Mix floors, let to other players through AirStay, knock down and rebuild with notice to tenants, divide or join places.

**Staff.** Travel to work, one shared job market per city, homes for staff as part of the pay.

**Deliveries.** Automatic and seen on the map. Distance decides cost and time. One choice per supplier: cheap, normal or fast.

**City development.** The owner of the game decides, from Admin. City projects by player vote wait for politics in 2.0.

**Old companies.** Nobody but the owner plays yet, so companies are placed automatically at about their present rent. Saves must still load and keep their money.

**Gold.** No limit: money bought with gold can be used for everything, as today.

**Moments.** Opening parties and friendly rivalry. Market days and street groups are left out for now.

## Added 23 Dec, late evening

**Look follows the player.** Starting a company, franchises, prices and marketing take the background, colours and panel the player chose for Home, like Group does. Phone apps keep their own looks.

**Buildings in the style of their country.** Two or three typical styles per country. Bought styles must fit the street, so the city never looks loud.

**Tapping anyone's place or plot** shows how many customers fit, the size, and roughly what the building and land are worth.

**City records.** Facts from real play, for example the longest running café in Stavanger or the fastest growing company this month.

**Fake players** appear in every place other players do: map, streets, rankings, records, reviews, offers and leases, with the same pages. The terms and the App Store text keep saying that the game may include computer-controlled players. They never win anything bought with real money from a real player.

**Found in the real screenshots of build 73** (being fixed on `fix74`): the Store is wider than the screen, a first launch on a cold test Mac waited over four minutes on the loading screen, company pages scroll under their buttons, one logo is blank, number gaps in Bank, and some pages still have the old look.

## City foundation, state on 24 Dec

Rules and server part are written and tested on branch `city11`, not joined in, not applied to a server, no screens yet. Migrations 0200 to 0204, in order, after the goods market's.

Values chosen while building, open for the owner to change:
- One game month of rent or tax is 4 real days. An empty rented place returns to the city after 30 real days.
- Owning a lot raises rent as well as price.
- A city is busy when real players hold 60% of it. Then the next largest city opens.
- Fake players fill at most 30% of an area, make room as real players arrive, never buy from players and never take starter places.
- Customer room is the floor area divided by three.

Still to do: map screens, letting floors, dividing and joining, transport and customer rules, roads and parks in Admin, staff travel and job market, deliveries, opening parties, rivalry, style pictures.

## Decided 24 Dec: flipping houses and companies on the map

The owner picked every option.

**Flipping houses** (Homes and Map, on the existing `BuildingCondition`)
- Run-down homes are cheap. An inspection costs a little and shows hidden faults (damp, wiring, roof); without it they turn up during the work.
- Three levels: paint, new kitchen and bath, full rebuild. Each has its own cost, time and added value. What a street can pay sets the ceiling.
- Materials come from the goods market. Builders, electricians and plumbers are other players' companies or your own.
- The home looks worn on the map and in its listing, changes during the work, and the sale shows before, after and profit.

**Services**
- Jobs show as small marks on buildings, also other players' buildings.
- Security, cleaning, laundry and couriers win streets one by one; more customers on a street makes each visit cheaper. The area shows in your colour.
- Estate agents sell and let for others, take a fee and become known where they sell most.
- Vans with company logos drive to jobs. Owner, word for word: "Vans should show for everyone's companies and all the fake humans living in the areas apartments and houses." So vans of all companies, and residents of flats and houses, are seen on the streets.

**Big companies**
- Hotels, clubs, cinemas and stadiums fill nearby streets on event nights; homes beside a nightclub lose a little value.
- Soil, forest, stone, oil and fishing water lie in certain places; surveying finds more.
- Factories need power and make noise and smoke; solar, parks and filters help.
- Banks value buildings on the map; insurers charge by river and break-in risk, and owners can lower it.

**Together**
- Shopping centre with rented shops and an anchor. Joint building where land, builder and lender split the profit and the server holds the money. Restoring old landmarks. Pop-up places on free corners.

**Order**
1. Flipping, with Homes.
2. After the city map is joined: crowds, raw goods by place, power and noise, risk (they change customers and prices).
3. Jobs on buildings, service areas, estate agents.
4. Shopping centre, joint building, landmarks, pop-ups.
5. Vans and residents: drawn only, few at a time, tested against the frame rate.

**Limits**
- The server decides owners, prices and every payment. Renovation adds value only up to the street's ceiling, so buying and selling between friends can't create money.

## Decided 24 Dec: people, property and easy to use

**People**
- Residents live in the flats and houses. Tap one for one small card: name, age, job, home, where they shop. The card is worked out from the same customer rules that decide sales, never a separate story.
- Regulars tell friends when happy; you see when one stops coming and why.
- Your staff have a home on the map. Distance and rent change what pay they ask for.
- Families, students and older people look for different homes, which shows what to build where.

**Property**
- When a company closes, its premises, machines and stock are sold cheaply for a few days.
- Areas slowly rise or fall by what is opened, built and renovated there. Not every area takes off.
- Changing what a building is (factory to flats, church to restaurant) needs a permit and money.
- Tenants differ in rent, wear and complaints.

**Easy to use**
- One coloured layer at a time: customers, price, noise, free places. Green good, red bad, with a sign as well as colour.
- Every place has three short lines saying why, and one main button.
- Offered but not picked by the owner: the map marking the three best places, and features opening slowly by level. Do not build these.

**When**
- Owner: everything before release. The first App Store version waits for all of this.

## Asked 24 Dec: customers by place, and everything live

Owner: "And customer amounts are also relative to place and ect. And all of this is online and visible for everyone live right?" Yes to both; the map is not finished before all of this works:

- Sales use `CityMapRead.customerInputs`: residents and workers in walking distance, neighbours, stops, price against places nearby, hour and weather. Today only the city's demand and the quality of the location count, and the new inputs are read but not used by `Demand.swift`.
- It replaces the location factor in `Demand.swift`. The two are never multiplied together.
- The server owns who holds a place, prices, rents, buildings, signs and colours. The app never decides these.
- A change by one player shows for everybody else in that city without reopening the map. `private.push_city` exists in the plan but nothing calls it yet.
- Never shown to others: cash, staff pay, exact customers and profit. Others see the trade, size, value, sign, look and how busy it is.
- Test with two accounts: one buys, builds and paints, the other sees it within a few seconds. Both try to take one place at once: only one gets it, and only that one pays.

## Decided 24 Dec: how plots, houses and buildings are sold

Owner: "Buying plots, houses and buildings should be sold reallisticly through auctioning or private sales."

- **Asking price with offers** is the normal way for homes and buildings. Buyers offer, the seller accepts, refuses or answers with another price. An accepted offer binds both.
- **Bidding round** when two or more want the same home: open bids with a deadline. A late bid extends it a little. The seller may refuse all bids under the hidden lowest price.
- **Auction** for repossessed and bankrupt places, and wherever the country normally uses it. Sold as seen, 10% down at once, the rest within some days or the down payment is lost.
- **Sealed bids** for land the state sells and for rare places. One bid each, highest wins, others get their money back.
- **Private sale** straight to a named player or a friend, inside the price limits between players.
- Each country uses its own usual way as the first choice, for example open bidding in Norway and street auctions in Australia.
- Ready-built ordinary places from the state, and the first place of a new player, keep a fixed price, so nobody has to win a bid to start.
- The server holds the bid money, decides the winner and moves money and ownership in one step. No bidding on your own place, no bids from linked accounts, one winner, everybody else refunded.
- Deadlines are in real hours, never seconds, with a push message when outbid. A player can set a highest bid that is raised automatically.
- Built on the auctions and private offers the game already has. No second auction system.
