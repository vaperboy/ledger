# Economy circle: closing the loop

## Owner's answers (13 Dec 12:55)

1. Fuel: sold directly by oil and gas companies (option A).
2. Vehicles: cars, vans and trucks from factories with one assembly line machine (option A).
3. No supplier, or a full supplier: the buyer pays the open market at plus 50 percent (option B).
4. Fish and meat: salmon farms sell salmon, farms add meat (option A).
5. Service contracts replace part of today's business customers, no double income (option A).
6. Stand-ins: fix the hardware store and add paper and office goods to fix photo, tutor, webshop, warehouse (3PL) and gym (option B, gym included).
7. Build everything at once (order in section 6 no longer applies).

Plan only. No code or data changed. Written 13 Dec 2026 on `engine/economy-circle` (from `engine/player-company`).
Read with the "Suppliers come back" section of `PLAYER_IS_COMPANY.md`. The supplier system is built by another helper: each business picks one supplier per good, price is the seller's own price, capacity is what the seller makes or stocks per week, computer players pick by price and capacity.

## Build status (13 Dec, branch engine/economy-circle)

Finding on the factory assumption: non-extraction recipes run on factory and farm buildings. Extraction (raw goods) runs only on farm buildings. Both checked in `ProductionActions.swift`.

Built and tested (engine):
- 17 new goods, one machine (assembly line) and an office machine for service recipes. Recipes marked `external` are made by company trades and computer players, never on a player line.
- New goods: livestock, meat, salmon, soap, medical supplies, paper, fuel, car, van, truck, and six service goods (legal, accounting, marketing, temp staff, guard hours, power).
- Buyers: building trades, fleets, fuel stations, food trades, care trades, photo, tutor, webshop, 3PL, gym, hardware, wholesale, dealers (goods lists in `goods_use.json`).
- Power and service hours are bought as goods from the fixed overhead (`overhead_shape.json`, `services`).
- Open market: missing or unsupplied goods cost plus 50 percent (`GoodsFlow.openMarketMarkup`, also the price of the market filler listing). Shops no longer lose sales for missing stock.
- Project trades and the developer take materials from stock. Dealers pay the supplier price of the car good on delivery.
- Tests: `EconomyCircleTests.swift`.

Not built, needs a decision or another owner:
- Fleet vehicles (taxi, courier, trucking, rental) still come from the equipment market, not from the vehicle goods.
- Player-owned service firms, salmon farms and oil companies as suppliers: `ExternalSupply.offer` reads their weekly capacity and price; listing and delivery belongs to the supplier code.
- Supplier screens and supplier code edits (see the hand-over note).

## 0. What the data says today (short)

- 31 goods in `production.json`: 12 raw, 5 intermediate, 7 building materials (cement, steel, glass, timber, bricks, wiring, pipes) and 7 finished (oil, bread, beer, wine, cheese, chocolate, clothes, furniture, windows).
- Raw goods can only be extracted on farm buildings. Other recipes run on factory-type buildings.
- Only 36 of the 72 trades list goods they buy (`goods_use.json`). The other 36 buy none (they pay a flat cost of sales or a materials index).
- Nobody buys windows. Cement and bricks are bought only by the handyman. Wiring and pipes only by car repair, factory and handyman.
- Placeholders: barber, dentist, cleaning, laundry, physio, car wash buy "fabric and olive oil" (50/50). Hardware, photo, tutor, webshop, 3PL buy "clothes, fabric, furniture" (40/30/30). Gym, pets, ski, PC cafe and filling station buy a restaurant-style food basket.
- Project trades (construction, electrician, plumber, event, developer) pay materials as money through the economy materials index. No goods move.
- Fuel and power are an index, not a good. Taxi, courier, trucking, shipping, airline pay fuel per km from an index. Every trade pays power as a share of its fixed overhead (5 to 30 percent, `overhead_shape.json`).
- Oil and gas sells barrels at the spot price. Power producer sells MWh at the spot price. Salmon sells tonnes at the salmon price. None of them put a good into a buyer's stock.
- Car dealers buy from invented brand distributors (`car_brands.json`). Fleets buy vehicles from the equipment market.

## 1. Every trade: buys, sells, gap

Key. Closed = every input has a seller in the game. Open = an input has no seller. Stand-in = it buys a good, but not the real one.
"Sells" says what the trade sells today. Many sell to town (private people) and to other players as business customers (b2b share).

| Trade | Buys today | Sells | Status |
|---|---|---|---|
| cons (consultant) | nothing (power overhead only) | advisory hours | Open: power, services |
| tutor | clothes, fabric, furniture (stand-in) | lessons, workbooks | Stand-in |
| carclean | fabric, olive oil (stand-in) | washes | Stand-in |
| photo | clothes, fabric, furniture (stand-in) | shoots, prints | Stand-in |
| handy | bricks, cement, glass, pipes, steel, timber | jobs | Closed (add windows, wiring) |
| cleaning | fabric, olive oil (stand-in) | cleaning hours (b2b 0.8) | Stand-in |
| laundry | fabric, olive oil (stand-in) | linen orders (b2b 0.85) | Stand-in |
| webdev | nothing | dev hours | Open: services |
| mktg | nothing | marketing hours, media (72 percent pass-through) | Open: media has no seller |
| law | nothing | billable hours (b2b 0.85) | Open: services |
| acctfirm | nothing | billable hours (b2b 0.9) | Open: services |
| staffing | nothing (cogs 76 percent is wages) | placed hours (b2b 0.95) | Open: services |
| barber | fabric, olive oil (stand-in) | treatments | Stand-in |
| drivsk (driving school) | nothing (car, fuel by index) | lessons | Open: cars, fuel |
| physio | fabric, olive oil (stand-in) | treatments | Stand-in |
| estate (agency) | nothing | home sales | Open: fine (pure service) |
| travel | nothing | bookings | Open: no hotel or flight seller |
| insbroker | nothing | policies placed | Open: fine (insurance company is the seller, not modelled as supplier) |
| finbroker | nothing | applications | Open: fine (bank is the seller) |
| pets | food basket (stand-in) | visits | Stand-in |
| carrepair | glass, pipes, steel, timber, wiring | repair jobs | Closed, but no spare parts, tyres or paint |
| foodtruck | bread, cheese, chocolate, flour, grain, milk, olive oil | meals | Closed, no meat or fish |
| cafe | same as foodtruck | orders | Closed, no meat or fish |
| restaurant | beer, bread, cheese, chocolate, flour, grain, milk, olive oil, wine | covers | Closed, no meat or fish |
| nightclub | beer, wine, food basket | guests | Closed |
| gym | food basket (stand-in) | memberships | Stand-in |
| hotel | beer, wine, food basket | room nights | Closed, no meat or fish, linen is missing |
| casino | food basket, wine | visits | Closed |
| fun (entertainment) | beer, food basket | tickets | Closed |
| skires | food basket (stand-in) | ski days | Stand-in |
| indoorski | food basket (stand-in) | visits | Stand-in |
| kiosk | beer, bread, cheese, chocolate, flour, milk, oil, wine | baskets | Closed |
| boutique | clothes, fabric, furniture | baskets | Closed (clothes are sold; fabric and furniture are shop fittings) |
| webshop | clothes, fabric, furniture | orders | Closed for clothes and furniture |
| grocery | beer, bread, cheese, chocolate, flour, grain, milk, oil, wine | baskets | Closed, no meat or fish |
| hardware (building-supplies store) | clothes, fabric, furniture (wrong goods) | baskets (b2b 0.45) | Stand-in: should resell building goods |
| wholesale | bread, clothes, flour, furniture, milk, steel | trade orders | Closed |
| cardealer | nothing (brand distributor, invented) | new cars | Open: no car maker |
| usedcar | nothing (buys from public) | used cars | Open: fine for used cars, new stock has no maker |
| construction | nothing (materials index, 42 percent of price) | building contracts | Open: no goods move |
| electrician | nothing (materials index, 38 percent) | projects | Open |
| plumber | nothing (materials index, 36 percent) | projects | Open |
| realdev | nothing (build 31M per project) | homes sold | Open |
| event | nothing (materials index, 55 percent) | events | Open |
| engcons | nothing | design contracts | Open: fine (pure service) |
| bakery | chocolate, flour, grain, milk | items | Closed |
| brewery | grain, malt | beer | Closed |
| furniture | fabric, steel, timber | furniture | Closed |
| salmon | nothing (feed, smolt as cost) | fish, fillets, smoked, roe | Open: sells no good; feed and smolt have no seller |
| factory | glass, pipes, steel, timber, wiring | order lots (parts, components) | Closed, but the lots are not a good anyone buys |
| farm | grain, milk | crops, milk, wood | Closed (feed, seed, machines missing) |
| taxi | nothing (fuel by index, cars from equipment market) | rides | Open: cars, fuel |
| courier | same | parcels | Open: vans, fuel |
| trucking | same | trips | Open: trucks, fuel |
| shipping | nothing (fuel index) | voyages | Open: ships, fuel |
| airline | nothing (fuel index) | flights | Open: aircraft, fuel |
| wh3pl | clothes, fabric, furniture (stand-in) | storage orders (b2b 1) | Stand-in: it stores goods, it does not use them up |
| resrent | nothing | rent | Open: fine (buys homes from realdev via marketplace) |
| comrent | nothing | rent (b2b 0.95) | Open: fine |
| parking | nothing | spaces | Open: fine |
| insco | nothing | policies | Open: fine (finance, own circle) |
| bank | nothing | accounts, loans | Open: fine (finance, own circle) |
| fund | nothing | fund units | Open: fine (finance, own circle) |
| power | nothing | MWh at spot | Open: sells to no one as a supplier |
| oilgas | nothing | barrels at spot | Open: sells to no one as a supplier |
| dental | fabric, olive oil (stand-in) | treatments | Stand-in |
| gamestudio | nothing | games, dev hours | Open: fine (digital) |
| security | nothing | guard hours (b2b 0.9) | Open: sells to no one as a supplier |
| vineyard | glass, timber (bottles, barrels) | wine | Closed |
| pcbang | food basket (stand-in) | hours played | Stand-in |
| carrental | nothing (customer pays fuel; cars from equipment market) | rental days | Open: cars |
| fuelstation | food basket (12 percent of cost) | fill-ups | Open: no fuel seller, cost of sales is 83 percent fuel |

Count (rough): Closed about 17, Stand-in about 15, Open about 40. Of the open ones, about 12 are fine as they are (pure services, finance, rent). Those are listed in section 4.

## 2. The four gaps

General rules for all four:
- A new good is a row in `production.json`. A new recipe is a row too. A new machine is a row in `machines`.
- Prices are `basePrice` times the country cost index and inflation, as today. The seller then sets their own price in Manage product.
- Stock and spoilage rules stay as they are.
- Where I give a cost share it is a first guess for balance, not a final number.

### Gap 1. Building trades get materials

New goods: none. Every material already exists and has a maker (cement, bricks, steel, glass, timber, wiring, pipes, windows).

Who buys what (share of the trade's materials cost):

| Buyer | Cement | Bricks | Steel | Timber | Glass | Windows | Wiring | Pipes |
|---|---|---|---|---|---|---|---|---|
| construction (42 percent of price is materials) | 25 | 20 | 20 | 15 | 0 | 10 | 5 | 5 |
| realdev (build cost per unit) | 25 | 20 | 15 | 15 | 0 | 15 | 5 | 5 |
| electrician (38 percent) | 0 | 0 | 15 | 0 | 0 | 0 | 85 | 0 |
| plumber (36 percent) | 5 | 0 | 15 | 0 | 0 | 0 | 0 | 80 |
| event agency (55 percent) | 0 | 0 | 10 | 40 | 10 | 0 | 40 | 0 |
| handy (today) | 25 | 25 | 15 | 20 | 7.5 | add 5 | add 3 | 7.5 |
| hardware store (replaces clothes, fabric, furniture) | 15 | 15 | 15 | 15 | 10 | 10 | 10 | 10 |

Replaces: the materials index for the four project trades (the money cost stays, but it now buys goods from stock at supplier prices). The hardware store stops buying clothes, fabric and furniture. Wholesale gets cement and bricks added (small).
Made by: existing chains. Cement and bricks by kiln, steel and glass by furnace, timber by sawmill, windows by workshop, wiring by wire drawer, pipes by press. Raw clay, limestone, sand, iron ore, copper and logs come from farm-building extraction.
New trade or machine: none.
What changes in the engine: project trades must take goods from the owner's stock (like `GoodsFlow` for shops) instead of only paying an index. This is the real work. Shop trades already do this.

### Gap 2. Cars and fuel

Vehicles. New goods and one new machine are unavoidable, because no vehicle is made today.

| Good (id) | Name | Unit | Made by | Machine | Inputs per vehicle (share of price) |
|---|---|---|---|---|---|
| car | Car | piece | factory trade | new: assembly line | steel 35, glass 8, wiring 12, pipes 5, rest is wages, energy and parts the town supplies (40) |
| van | Van | piece | factory trade | assembly line | steel 40, glass 5, wiring 10, pipes 5, rest 40 |
| truck | Truck | piece | factory trade | assembly line | steel 50, wiring 8, pipes 7, rest 35 |

Assembly line costs about 150000 like a furnace, 1500 batches of life.
Buyers: cardealer (new cars: the factory takes the place of the invented brand distributor; brand names stay as cosmetics), carrental (cars), taxi (cars), drivsk (cars), courier (vans), trucking (trucks), construction (vans), cleaning, handy, electrician, plumber, security (vans for crews, small). These are capital purchases, not cost of sales. Today they come from the equipment market. Used cars: usedcar keeps buying from the public and from dealers.
Ships and aircraft: not included. See section 4.
Replaces: the invented brand distributor in `car_brands.json` as the only source, and the equipment market for the vehicle pool of fleet trades.

Fuel.

| Good (id) | Name | Unit | Made by | Machine | Inputs |
|---|---|---|---|---|---|
| fuel | Fuel | litre | oilgas trade | none (option B: refinery) | the company's own oil output |

Option A (recommended): the oil and gas company sells fuel directly. Capacity = barrels lifted per week times 159 litres, minus what it sells at spot. One new good, no new machine.
Option B: new good crude oil (barrel, made by oilgas), new machine refinery on a factory building, recipe refine-fuel (crude to fuel). More realistic, adds one good, one machine and one recipe.
Buyers: fuelstation (83 percent of its cost of sales, replaces the food basket), taxi (10 percent of cost), courier (8), trucking (22), shipping (20), airline (28), carrental customers (fuel is theirs; the rental company's own fleet moves use some), drivsk, construction and cleaning fleets (small). Today fuel per km uses `fuelPerKm` times the fuel index. It becomes litres per km times the chosen supplier's price.
The filling station then sells fuel to town and to players' fleets (its b2b share 0.35). That is a second hop: oilgas, then fuelstation, then taxi. Fleets can pick oilgas directly (wholesale price) or a station (retail price). I recommend allowing both.

### Gap 3. Food chain

New goods:

| Good (id) | Name | Unit | Made by | Machine | Inputs |
|---|---|---|---|---|---|
| salmon | Salmon | kilogram | salmon trade (its own harvest) | none (the farm's cohorts) | feed and smolt as today |
| meat | Meat | kilogram | farm trade (farm building) | harvester, new extraction recipe extract-meat (livestock) | none (raw) |
| soap | Care and cleaning products | kilogram | factory trade | still | olive oil (one input, a new recipe make-soap) |
| medsupplies | Medical supplies | piece | factory trade | workshop | fabric plus soap (recipe make-medsupplies) |

Salmon is a bridge, not a new chain: the existing harvest is already tracked as tonnes of product. A harvest also lands as a stock lot of the good "salmon". Capacity = harvest tonnes per week. Roe, smoked salmon and ready meals stay trade items sold by the farm itself.
Meat: spoils fast (shelf life about 1 week) like milk.

Who buys (share of the trade's goods cost):

| Buyer | Meat | Salmon | Soap | Medical | Fabric | Other kept |
|---|---|---|---|---|---|---|
| restaurant | 20 | 12 | 0 | 0 | 0 | rest as today, scaled down |
| cafe | 8 | 4 | 0 | 0 | 0 | rest scaled down |
| hotel | 15 | 8 | 4 | 0 | 6 (linen) | rest scaled down |
| foodtruck, grocery, kiosk | 10 | 5 | 0 | 0 | 0 | rest scaled down |
| nightclub, casino, fun | 5 | 2 | 0 | 0 | 0 | rest scaled down |
| barber | 0 | 0 | 70 | 0 | 30 (towels) | none |
| dental | 0 | 0 | 20 | 70 | 10 | none |
| physio | 0 | 0 | 30 | 50 | 20 | none |
| cleaning | 0 | 0 | 75 | 0 | 25 (cloths) | none |
| laundry | 0 | 0 | 60 | 0 | 40 (linen) | none |
| carclean | 0 | 0 | 80 | 0 | 20 (cloths) | none |
| gym, pets, ski, PC cafe | stay on the food basket (they run a shop or bar); gym adds soap 10 | | | | | |

Replaces: the olive oil half of the "fabric and olive oil" stand-in (olive oil still goes into soap, so olive growers keep a buyer). The fabric half stays for towels and linen.
New trade: none. New machine: none (still, workshop, harvester reused).

### Gap 4. Business services as suppliers

New goods: none. A service is not a good in the warehouse. See section 3.
Sellers: law, acctfirm, mktg, staffing, security, power (and oilgas fuel if the owner picks it).
Buyers and the need they cover:

| Service | Seller | Who buys it | What it replaces |
|---|---|---|---|
| Legal hours | law | every company with legal documents (`docs`: licence, data protection, accountant agreement), plus building trades for contracts and disputes | the flat legal and admin part of fixed cost |
| Accounting hours | acctfirm | every company: bookkeeping, payroll, accounts | the flat bookkeeping part of fixed cost |
| Marketing and media | mktg | every company that runs marketing spend (the marketing screen) | the flat marketing spend, today paid to nobody |
| Temp staff hours | staffing | hotel, restaurant, event, construction, gym, cleaning: shifts the staff plan cannot fill | the hire-from-market cost of temp cover |
| Guard hours | security | casino, nightclub, hotel, comrent, resrent, grocery, kiosk, fuelstation, bank, event, wh3pl | shrink and theft events become cheaper with a contract |
| Power (MWh) | power | every company (overhead power share 5 to 30 percent), factory most (28 percent) | the flat power line in `overhead_shape.json` |
| Consulting, web, engineering hours | cons, webdev, engcons | optional second wave. Not in scope now. | |

## 3. How a service is "supplied" in the one-supplier-per-need system

Same rules as goods, with three differences.

1. Unit. The unit is the seller's own unit: billable hour (law, accounting, marketing, staffing, consulting), guard hour (security), MWh (power), litre (fuel). Price is the seller's own price in its Manage product list (the hour item, the guard hour, the MWh price). For power the price is the producer's set price instead of spot.
2. Capacity. A service cannot be stored, so capacity is per week and resets each week.
   - law, acctfirm, mktg, staffing, cons: billable hours = staff in billing roles times 36 hours times target utilisation (`fteHours` 36 and `u0` in `professional_services.json`).
   - security: guards times 36 hours.
   - power: MW built times 168 hours times the capacity factor (wind about 0.36, `tw.cf`) times the weekly weather output.
   - fuel: barrels lifted per week times 159 litres.
3. Contract. When a buyer picks a supplier, the seller's capacity for that week is booked first (contract hours), the rest is open for town and other buyers. Weekly need of the buyer = its need share times its weekly cost divided by the supplier's price. Booked hours are paid weekly like any supplier and show in the Bank statement as "Legal hours from X".

What if the seller is full or has no price set?
- Recommended: the buyer pays the town rate (today's flat line, plus 25 percent) for the missing part. Nothing breaks, and there is a reason to find a supplier.
- Computer players fill gaps first by price, then by spare capacity, as the supplier helper builds it.
- Services do not spoil and are not shown in the warehouse. The supplier list shows "hours per week free".

Double counting. Law and accounting already sell to businesses in the simulation (b2b 0.85 and 0.9). Contracted hours must come out of that b2b demand, not add to it. The same for security (0.9) and staffing (0.95). Power has b2b 1.

## 4. Gaps that remain after this

Not closed by this plan:
- Ships and aircraft (shipping, airline have no maker).
- Fish feed and smolt for salmon, seed, fertiliser, feed and machines for farms.
- Car parts, tyres, paint and spare parts for car repair (it keeps its steel, glass, pipes and wiring).
- Paper, print and office goods (tutor, photo, mktg media).
- Packaging for food and retail.
- Vegetables, fruit, eggs, sugar. Pharmacy and medicines (no pharmacy trade).
- Electronics for PC cafes, game studios and webshops.
- Travel agency has no hotel or flight seller (hotel rooms and airline seats could be supplied the same way as services).
- Insurance, bank, fund, estate, resrent, comrent, parking, gamestudio, engcons: pure services or finance, left as their own circle.
- Hotel and casino linen, uniforms, furniture fit-out beyond the first hop.
- Water, waste and internet are not modelled at all.
- Staff are not suppliers (no labour market chain).

## 5. Questions for the owner

1. How should fuel be supplied?
   - A. The oil and gas company sells fuel directly (recommended; one new good, no new machine).
   - B. Add crude oil and a refinery machine, so a factory player can refine (two goods, one machine, more realism).
   - C. Fuel stays a price index for now.
2. How far should vehicles go?
   - A. Cars, vans and trucks made by factory players with one new machine (recommended).
   - B. One single good "vehicle" so the build is smaller, no van or truck difference.
   - C. Skip vehicles this release. Do fuel and the other three gaps.
3. When no supplier is chosen or the supplier is out of capacity?
   - A. Buy from the town at the old flat cost plus 25 percent (recommended; nothing breaks).
   - B. Same, but plus 50 percent, so a supplier is more worth it.
   - C. The business cannot sell that item until a supplier is picked.
4. Business services and today's business customers?
   - A. Contracted hours come out of the seller's existing b2b demand (recommended; no double income).
   - B. They are extra on top. Services get richer, so prices must be retuned down.
5. Food: fish and meat?
   - A. Salmon farm sells salmon as a good, farms get a meat recipe (recommended).
   - B. Only salmon now, meat later.
   - C. Neither. Restaurants keep the current basket.
6. The stand-in goods for photo, tutor, webshop, 3PL, gym and the like?
   - A. Fix hardware only now, others stay (recommended; they are small).
   - B. Also add paper and office goods and fix photo and tutor.
   - C. Fix nothing besides the four gaps.

## 6. Size and what must be retuned

| Gap | Size | Why | Retune after |
|---|---|---|---|
| 1. Building trades | Medium | No new goods, but project trades must consume stock | Construction, electrician, plumber, event and developer margins (mat share 36 to 55 percent); hardware basket; base prices of cement, bricks, windows; start stock of computer players |
| 2. Cars and fuel | Large | Three goods, one machine, one recipe set, dealers rewired off invented brands, fleets rewired for vehicles and fuel | Dealer gross margin (14 percent today, now maker margin on top); taxi, courier, trucking cost per km; filling-station margin (3.5 percent today); vehicle base prices; fuel price against the fuel index and oil spot |
| 3. Food chain | Small to medium | Three or four goods, two recipes, salmon bridge | Restaurant, cafe, hotel cost of sales (30 percent today); barber, dental, cleaning supply costs; meat price against milk and grain; salmon spot vs supplier price |
| 4. Business services | Medium to large | New service supplier type, capacity per week, depends on the supplier system | Law, accounting, marketing, security hourly prices and utilisation; b2b demand split; power price against spot; overhead lines that these replace |

Suggested order: gap 3 first (smallest), then gap 1, then gap 4 (needs the supplier system), then gap 2 (largest).
Whole plan: every trade's cost of sales must be re-run through the balance probe after, since several shares move from "flat cost" to "price of a good".
