# Market rules

One path for goods: every good is made, imported, stored, listed, bought and used through the goods market. No second shop, stock format or price list.

## Price per good and country
- `base` = catalogue base price x country cost index x inflation. One scale for all goods, construction goods included.
- `demand` = smoothed weekly quantity bought plus quantity wanted but not bought (businesses, builds, factories, households).
- `supply` = smoothed weekly quantity produced and offered by players, fake players included. Imports are not supply.
- `target` = base x (demand / supply) ^ sensitivity, held inside the range of the good's class.
- The price moves toward `target` a little at each update, never more than the class limit per day.

| Class | Goods | Range of base | Sensitivity | Most per day |
|---|---|---|---|---|
| Raw | logs, ores, sand, crops, milk, livestock | 0.5 to 2.5 | 0.6 | 4% |
| Processed | timber, cement, steel, glass, bricks, flour, fabric and similar | 0.6 to 2.0 | 0.5 | 3% |
| Finished | bread, furniture, clothes, vehicles and similar | 0.75 to 1.4 | 0.35 | 2% |
| Services and power | existing rules stay | | | |

Zero supply gives the top of the range. Zero demand gives the bottom.

## Imports
- Always available, any quantity, price = market price x 1.25, rising to x 1.5 as imports' share of recent purchases goes from 0 to 100%.
- Arrive after 5 game days. Local goods arrive at once or next day as today.
- An import counts as demand. It never counts as supply.
- A business's standing order to the state pays the top import price (market x 1.5): it buys everything abroad. The 1.25 to 1.5 scale applies to the player's own import orders. Without this a shop's opening stock was bought at 1.25 and used at 1.5, so a shop left alone grew faster than before the market.
- The profit and loss read shows express delivery as its own cost.
- A shortfall bought on the spot arrives the same day and costs 1.5 x the import price; the extra is its own cost line, "Express delivery". A business whose orders cover the good (stock and goods on the way reach the order target) pays the import price, never the extra.
- A shop loses sales only when it has spare cash and too little in stock or on order. Goods on the way count as available.
- A shop's use of goods is measured at the 1.5 x import price, so its margin holds when it imports everything.
- A business's first supplier order, and an imported service, arrive at once.
- Vehicles are priced as finished goods on this market; a fleet or dealer purchase is a planned order and carries no express extra.

## Selling
- Listing at the seller's price inside the allowed band around the market price, supply contract, or auto-sell at the market price.
- Auto-sell is limited by demand; every unit offered counts as supply, so dumping lowers the price.

## Who decides
- The server holds the price, demand and supply per good and country and gives them to the game. The game never sets its own price while a server price exists.
- The engine has the same formula for tests and for fake players inside a save.
- One table of classes and numbers, used by both sides, with a test that they match.

## Making goods
- Land, a quarter of a building, the machine and one week of inputs and wages pay back in 60 to 150 weeks on every recipe when inputs are bought locally at base price; raw goods sit at the long end.
- The recipe quote shows the weekly profit with local and with imported inputs, and warns when the line makes more than the country buys.
- Households in a country spend 40000 a week per million people on each good.

## Selling abroad
- A farm or factory good has one choice: Home market or Best price, also abroad (default).
- What the seller keeps per unit: the other country's market price, times its exchange rate over the home one, minus freight (volume x rate by distance, plus 2% handling) and customs duty (raw 5%, processed 4%, finished 8%; a quarter of that inside the same region).
- The units count as supply in the country where they land, so the price there falls like any local supply. One account can take at most one player share of a country's weekly trade in a good.
- A good cannot be sent back to the country it came from within the same week.
- The server decides the money. The game asks to sell; the server takes the goods it holds for the player, caps the units, prices them at its own quote, pays the wallet and answers. The game books exactly that answer; a refused line gives no money. A repeated request is answered again, not paid again.
- Without the server goods sell in the home market only.
- Paid at once. The quoted days are not waited for yet.
- Home comes first for automatic selling: what the home market does not take this week is offered abroad at the next price sync.
- One table of freight and duty in the game and on the server. Buying goods from a seller in another country pays the same freight and duty. Since 25 Dec 2026 the wholesale import pays the same table (claude/w-x-lint); before, it kept an import markup of 25 to 50%.

## Open points
- Small countries buy little. Norway takes about 11 timber a week and one sawmill line makes 15; it takes 4 steel and one furnace line makes 8; 244 furniture against 280 from one workshop line; 1 car against 2. Trade between countries is the outlet: see below. There is no floor buyer.
- The server rule table needs `expressMarkup` 1.5 next to the import markups; the migrations do not carry it yet.

## Land
- One amount of land per country, shared by every player and every use: apartments, factories, farms, shops. Held on the server.
- Amount = 0.02% of the country's real area, at least 2,000,000 m2 (Claude's number, one constant). It does not grow.
- Price of new land = today's plot price x a factor from 1 when nothing is taken to 3 when all is taken.
- Only empty plots bought from the state use land. Existing buildings and plots bought from another player do not. Demolishing leaves the owner the plot.
- When the state has none left, plots are bought from other players in Marketplace.
- Plots already owned in saved games keep their owner and count as taken.

## Farm and factory companies

A farm or factory company has no sales of its own. It earns when a good from one of its production lines is sold: by auto-sell at the market price, by a listing or by a supply contract. Lines stop when the company holds about one and a half weeks of the country's demand. A missing input is bought for the line at the import price.

A farm or factory line with fewer workers than its recipe asks for is not idle: the crew's work is carried from week to week and a batch is made each time it is complete. Only a line with no worker at all stands still.
