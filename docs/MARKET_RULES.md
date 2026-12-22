# Market rules

One path for goods: every good is made, imported, stored, listed, bought and used through the goods market. No second shop, stock format or price list.

## Price per good and country
- `base` = catalogue base price x country cost index x inflation. One scale for all goods, construction goods included.
- `demand` = smoothed weekly quantity bought plus quantity wanted but not bought (businesses, builds, factories, households).
- `supply` = smoothed weekly quantity produced and offered by players and computer companies. Imports are not supply.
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

## Selling
- Listing at the seller's price inside the allowed band around the market price, supply contract, or auto-sell at the market price.
- Auto-sell is limited by demand; every unit offered counts as supply, so dumping lowers the price.

## Who decides
- The server holds the price, demand and supply per good and country and gives them to the game. The game never sets its own price while a server price exists.
- The engine has the same formula for tests and for computer companies inside a save.
- One table of classes and numbers, used by both sides, with a test that they match.

## Land
- One amount of land per country, shared by every player and every use: apartments, factories, farms, shops. Held on the server.
- Amount = 0.02% of the country's real area, at least 2,000,000 m2 (Claude's number, one constant). It does not grow.
- Price of new land = today's plot price x a factor from 1 when nothing is taken to 3 when all is taken.
- Only empty plots bought from the state use land. Existing buildings and plots bought from another player do not. Demolishing leaves the owner the plot.
- When the state has none left, plots are bought from other players in Marketplace.
- Plots already owned in saved games keep their owner and count as taken.
