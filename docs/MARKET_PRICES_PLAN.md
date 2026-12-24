# One market price for everything

Owner, 24 Dec 2026: averages for buying, renting and selling must be shown, and everything, auctions included, follows supply and demand, "just like in real life".

## What exists (checked in the code, 24 Dec)
| Kind | Price today | Moved by supply and demand |
|---|---|---|
| Goods and materials | shared server price per country (0178) | yes on the server; the goods branch corrects old base prices (0195) and connects the app, not yet joined |
| Machines, vehicles, used items | catalogue formula, median of player sales as reference | only the reference |
| Plots and places | base price per area, dearer the more one player holds | partly |
| Buildings, homes | building cost, condition and district | no |
| Rents | formula, 0.55% of value a month for buildings | no |
| Whole businesses | sum of what they own, limits per day | no |
| Company shares | last trade between players | yes |
| Luxury, art, watches, wine | fixed catalogue price | no, and cannot be resold to players |
| Collectibles in auctions | fixed value per rarity, cap 3 times | only the bids |
| Looks in the Store | fixed gold price | no |
| Building materials in construction | own fixed prices | no |

## Rules
1. The goods market is the one engine. It is widened to all kinds, no second system beside it.
2. Every kind has a key: goods by good, machines and cars by model and age, places by city, area, type and size, businesses by trade and size, collectibles and looks by item.
3. Three averages per key and country: paid when buying, received when selling, rent a month. Each comes with the change this week, how many are for sale and how many want one.
4. Finished sales, leases and auctions feed it. Listings and searches count as supply and demand but never set the price alone.
5. Few sales: say "Few sales, estimated" and use the calculated value. Never show an invented average.
6. Fair play: the median is used, linked accounts and repeated pairs count once, a sale far outside the range does not count, and the daily move is limited per kind.
7. Prices move slowly for homes and businesses, faster for goods and collectibles.
8. Rents and prices are tied: a rent far above what the price justifies brings more places to let.
9. Store looks keep a fixed gold price for new ones, because they are bought with real money. Their resale between players follows the market. Items bound to a player stay bound.
10. The app shows the same small market box at every decision to buy, sell, rent or let, and works with the last known price when the server cannot be reached.
11. Values given by the app itself are never trusted for a price. The server works them out.

## Order
1. Goods: join the goods branch, which has the price correction and the app connection.
2. Construction uses the goods prices.
3. Machines, vehicles, used items, luxury and collectibles, resale of luxury included.
4. Places, homes and rents on the city map.
5. Businesses.
6. Resale of looks.
Every step has tests for shortage, surplus, no sales and an attempt to fake a price.
