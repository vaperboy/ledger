# Late game plan

Owner request of 23 Dec 2026. Drawings: https://claude.ai/artifact/Dh4Ffv238JzEFRApBWHSCv. Drawings approved 23 Dec 2026. Nothing here is coded. All numbers are starting values and are settled by balance runs.

## One rule for everything
A rich player can change the city, but cannot earn an advantage over new players from it. Landmarks and city projects pay the owner no income. The gain goes to everyone nearby.

## Where each part lives

| Part | Home in the game | Builds on |
|---|---|---|
| City view | Build, a switch Mine / City on the map | the Build map, districts, shared land (0179) |
| Landmarks | City view | `PlotContract`, building projects and stages, supply contracts |
| City projects | City view | `Giving.swift` places and marks, elections and government |
| Own museum | Luxury, My vault | `LuxuryVault.swift` loans to a museum, "Fund a museum gallery" |
| Hosted events | City view, and Decisions for the invited company | `WorldAndGivingActions` tourist events and yacht dinner, football club stadium |
| Most helpful | Rankings, a third list | friends and weekly change (0186, 0188) |
| Starter land | Build, Buy land | shared land (0179) |

## Stage 1. Fairness first
Built before anything that lets rich players spend more.
1. Starter plots: part of the released land in each country is sold only to players in their first 60 game days, one per player, not resold for 90 days.
2. Protected customers: part of local demand in a district is reserved for companies younger than 60 days with an owner under level 10. An unused part returns to the market every week.
3. Running cost of a large group: 0% up to 10 companies, 2% of costs at 20, 6% at 60 and never more. Shown on Group before a purchase. Saved games get it gradually over 30 game days, with a message first.
4. Most helpful: points for buying from, sponsoring, teaching and giving stands to new players.
5. Against cheating: no points for own companies, friends, the same device or money that comes back within 30 days; at most a set number of points per helped player a month.

Server: starter land, helper points. Tests: a large group cannot buy a starter plot; money sent round earns no points; an old save opens and its profit moves by no more than the rule says.

## Stage 2. City view
1. Mine / City switch on the Build map, with landmarks, projects, museums and open events as pictures on the map.
2. Tapping a place shows one sentence and one button.
3. An empty city shows what could be built, never invented places.

Server: one read call per city. Tests: 1, 20 and 200 places stay readable and fast.

## Stage 3. Landmarks
1. Choice of stadium, bridge or airport. Places are limited per city, so the first one there matters.
2. Contract like all big purchases, but paid in stages as the building rises.
3. Suppliers: at least 40% of the value from companies outside the largest groups, one part kept for new players. After two weeks without a supplier the import desk fills the gap, so a site never stands still for good.
4. Building in 6 to 12 weeks, visible to everyone. Missed payments freeze the site; after 60 days another player can take it over and both names stay.
5. Opening night with fireworks, and a wall naming the owner and every supplier.
6. Effect for everyone nearby: stadium gives more customers on event days, bridge shortens deliveries, airport brings visitors.
7. Upkeep is paid by the owner. Unpaid upkeep lowers the effect; the name remains.

Server: landmarks, suppliers, stages. Tests: supplier share, freeze, takeover, effect equal for owner and stranger, no income to the owner.

## Stage 4. City projects
1. Every month three proposals per city, chosen from what the city lacks.
2. Residents vote for five days. One vote per player who has played for at least 7 days, whatever they own.
3. The winner is funded by several players. Nobody pays more than a quarter. If the sum is not reached in 14 days everyone gets their money back.
4. Park brings walkers to shops, tram gets staff to work on time, school raises the starting skill of new staff.
5. Givers get a bench or sign with their name and helper points.

Server: proposals, votes, pledges held until the sum is reached. Tests: one vote each, the quarter limit, full refund, no double payment when a call is repeated.

## Stage 5. Hosted events
1. Poster editor: type, colour, place, day and number of free stands. The poster is what others see.
2. Trade fair, race day and gala. A stadium holds larger ones.
3. New companies get stands first and free. Larger ones pay the host's cost.
4. On the day the small company sees its own stand live. Some of its visitors become customers the following week.
5. One event per host every four weeks, at most three a week in a city.
6. The host gains public image and helper points, never more than the cost back.

Server: events, stands. Tests: stand order, limits, visitors never counted twice, host never profits.

## Stage 6. Own museum
1. Rooms hung with what the player really owns: cars, art, jewellery, trophies. A shown piece cannot be sold until it is taken down.
2. Three alike make a theme and draw more visitors.
3. Other players walk through, read labels and like pieces. Friends can lend a piece for a set time and always get it back.
4. Small ticket income with a daily limit, below the upkeep of the collection.
5. The existing loan to a museum moves into this, so there is one place for shown pieces.

Server: rooms, visits, loans between players. Tests: a piece is never in two places, loans return, daily limit, old museum loans still finish.

## Order and size
1, 2, 3, 4, 5, 6. Stages 1 and 2 can go out together. Each stage is its own build with engine tests, old saves, server tests and real screenshots before the next one starts.

## Risks
- Few players in a city: fake players supply, vote and visit by the same rules, and are never shown as real people.
- Too much at once for a new player: the City view opens when the first company is running, and hosting and landmarks open late.
- Names on buildings: the existing name filter applies.
