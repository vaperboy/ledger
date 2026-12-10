# Choices made overnight (9 Dec 2026), for the owner to confirm or change

## Marketplace
- The market price for a good needs at least 3 recent trades in a country; until then a base price is used.
- A lease runs its full fixed term; one month's notice ends it at the term end or later.
- Missed rent stays owed to the landlord; two missed months in a row allow eviction.
- The first month's rent is paid when the lease is signed. The 3 percent fee applies to sales, not rent.
- Delivery: same region 3 days, neighbouring regions 4 days, far 5 days. Owning trucks or a warehouse there cuts shipping cost by 30 percent and a day.

## Build tab (property)
- Build times, minimum size: house about 4 months, apartments about a year, mansion about 9 months, hotel about 15 months, factory about 1.5 years, casino about 2 years. More floors and luxury take longer.
- Permit waits: from 2 months (house, restaurant, farm) to a year for a casino licence (fee 250,000). Slower in Germany, Norway and France, faster in Singapore and the Emirates.
- Rough build costs before land: house 150,000 to 190,000; mansion 600,000; factory 1 million; casino from 1.6 million; hotel about 2.6 million.
- Project manager: 18 percent of the build cost, paid at the start.
- Fair rent is about 0.55 percent of building plus land per month; a fair-priced home is about 85 percent occupied.
- Buildings lose condition slowly; upkeep restores it. Run-down buildings earn less rent and are worth less.
- Insurance costs 0.15 percent of value a month. Claims have a deductible of 2 percent of value (at least 5,000).
- Builder crews are hired as staff and paid through payroll.

## Computer players
- Two per country (46), ids only for now; names come later. Both sell goods and equipment, rent out buildings and run businesses; one of them also produces.
- Each keeps every essential good it holds listed at about the market price, restocks below the market price, and lists surplus slightly cheaper.
- Stale or overpriced listings are taken down and relisted; listings near expiry are renewed.
- Cautious players rent out on 12-month terms, bold ones on 6-month terms.
- To wire later: a building's fair price and rent must come from that building's own value, not one price per kind.

## Shared companies (ventures)
- Founders get shares in proportion to what they put in (cash or things), 1,000,000 shares to start.
- Outside the stock exchange, shares trade within half to double of their book value.
- The board is the chosen director, or the largest holder. Only the board proposes dividends; any holder can propose a sale, a loan, moving a business in or out, a new director or closing down. More than half of all shares decides.
- A business moved in earns its owner new shares at its book value. Taking it back out needs a vote and payment.
- Ventures pay the same income tax as players in their home country, with losses carried forward.
- Closing down: assets are sold or handed out, debts are paid first, the rest is shared out by shares.

## Factories and farms
- 13 production chains: bread, beer, windows, furniture, cement, bricks, steel pipes, wiring, wine, cheese, clothes, olive oil, chocolate.
- Building materials cost the same in factories and in the Build tab (one price list, checked by a test).
- Workers cost 22.5 an hour. A machine runs 80 hours a week, a worker 40. Machines wear out after about 1,500 batches.
- Farms follow the seasons; food without cold storage spoils.
- The town buys leftovers at 40 percent of the base price.

## Server marketplace
- All marketplace rules are also checked on the server, so no game can cheat the price limits, the fee or the rent rules.
- Goods, equipment and vehicles use the server's own price list; buildings, plots and whole businesses use the game's value of that item, within the price limits.
- A seller can have at most 60 live listings.

## To fix when the marketplace is wired (stage 4)
- Machines are stored as one record per equipment line per business. Selling single machines on the marketplace needs one record per machine with its own age; switch then.
- Equipment line ids are made from the business id; when per-machine records arrive they must use the normal id counter, and tests that depend on exact id numbers must be made independent of it.

## Chains (stage 3a)
- Opening a location from the "expand" decision no longer gives a rent discount.
- Demand per location uses its city; rivals and fame are still worked out for the first location. Staff and machine capacity are shared across the business.
- Moving, upgrading and lease notice still act on the first location; per-location versions come with the Build tab screens.
- Buying a rival "as a branch" was removed; merging stays.
- Left to clean up in stage 4: TechPro own-company software offers, own-company shipping in StoreOrders, and a few unused own-supplier helpers.

## Marketplace in the game (stage 4a)
- The world of 46 computer players runs from the first day of every game. Engine tests start without them unless they test the market, to keep test runs fast.
- Market sales, fees, shipping and rent go into your books and are taxed.
- Open item for balancing (stage 10): the hiring payback test only passes for one fixed id seed; it needs to average over several games instead.
- To clean up: the engine reads financeBook and financeOverview have no screen any more and should be deleted.
