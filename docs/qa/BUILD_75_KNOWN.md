# Build 75: what is unfinished, hidden or rough

Candidate: `claude/next-build` 1269ab0b0 (join 2303cde10), frozen 25 Dec 2026, 08:33 UTC.
Written by the integration manager from the builders' left-off lists, the notes in `native/plans/OWNER_REQUESTS.md`, the review sweep of 25 Dec and a search of this commit's code. Nothing here was seen on a phone. One line each.

## Read this first
- Nothing is hidden behind a switch. Unfinished pages are in the build as they are.
- The live server is still the old one (files up to 0185, and 0189 to 0191). Every shared part built since build 74 needs the server update and should say "Not available yet" until then; that it does so everywhere has not been checked on a phone.
- Needs the server update: the shared city map (buy, rent, build, auctions, sealed bids), selling homes, places and companies to players, trade between countries, player agencies, building together, landmarks, events, museum visits, sponsoring, service jobs and offers, weekly supply deals, floors let to players, guest plans, selling looks, street of the month, traffic and road projects, funding pages, the two fair-time boards, market averages, the text filter and reports, the new notifications.
- Not seen on a phone or a simulator by the integration manager: every screen in this list and every screen changed since build 74.

## Start and first company
- Choosing Buy for the first place leaves "Take this place" grey; switching back to Rent lets you go on. Buying a place while founding cannot be done.
- "Total price" on the signing page is the part paid from savings, not the price shown on the offer card.
- The Ready page warns about locked share capital and double tax in hard words; the details page of the same flow says profit is taxed once.
- Trades that need no place still say "Pick a place" and "Take this place".
- Tutorial is rewritten to the new start pages (17 steps, no marketing step); not run.
- Guest play: built, not run. Gold packs and the Season Pass still ask for an account; plans do not.

## Map
- Other players' shops next door do not change your customers yet.
- Event days promise more customers everywhere; no sales change unless there is a stadium.
- The stadium and airport lift is only refreshed when you open the Landmarks or Events page, and it does not end by itself.
- A place in a newly opened block keeps its old customer numbers until the app is restarted.
- Staff travel time and tram stop reach count map distance on the wrong scale (fixed in the build after).
- The walking circle is shown on pages, not drawn on the map itself.
- Weather is by week: no five-day strip, and no "deliveries come a day late".
- New tram stops that open with a date and a week of warning: not built.
- The bridge landmark changes no deliveries or customers yet.
- Area reputation has no screen; it only changes applicants and permit weeks.
- Power need of an area is not charged; fair rent is not counted in area reputation.
- Other players do not see your building look, a rebuilt floor count or joined places on their map.
- Friends' homes cannot be opened from the map.
- "New" and "Opening party" pins and the contest winner's sticker are not drawn on the map.
- New player: "Starter" price tags on the map and "kept customers a day" are not built.
- Service jobs: distance in metres and the poster's name are missing; your service streets are a list, not a drawn map.
- Estate agents sell homes only; letting through an agent is not built.
- Shopping centre: the owner cannot set a rent per shop; the suggested rent is used.
- Building to sell: "See on the map" and "Sell one now" are not built.
- Funding pages: friends' towns are not shown, the owner of a funded place has no buy-out or sell-to-city button, and the price shows only after the round opens.
- Own building: no second own business on another floor, no upkeep for an empty floor, no "1 week to move", no "closed for 3 weeks" when dividing a shop, no "spent here so far".
- A neon shop front has no picture yet.
- A bargain lot is bought whole; opening gifts use plain icons.
- Plot decoration around a building: two fixes arrived, one is kept; its test has not run.

## Group
- Goals for the year: no gold chain sign and no flag; the year-end picture is an office picture.
- Head office has no marker of its own on the map.
- Close the gap, "Buy a maker": opens the Marketplace; it does not name a business with price and yearly earnings.

## Home
- The two white lines at the top: the lamps in the trading floor backdrop are painted out; not confirmed on the owner's phone.
- The looping after Next day and Continue: possible causes fixed, cause not proven.
- Company costs are still booked once a week, not day by day. The figures say "last 7 days".
- Themed seasons, role changes, trade-specific mechanics and company life stages are paused by the owner.

## Company pages (opened from Home, Group and the Map)
- Places: no profit per place, no seats per place, no "2 of 3 ready" for a new place.
- Licences: no "Valid until" date of their own; only the yearly renewal week.
- Growth: no awareness by district and no priced brand actions ("New look", "Train everyone").
- Jobs: "8 of 9 people busy" is not built; the page shows weeks booked.
- New item: no supplier name per new item.
- Look: lights "at sunset in your city" are not built.
- Open another store: bad, normal and good years show the same line when online.
- Marketing: agency offers change when you switch the goal or the crowd, so the best roll can be picked for free.
- Customers and people: no visits per week, no "told a friend" names, no "days since last visit", no "add a barista at 8:00".
- Staff: no "Best" mark, no rent change on the worker's home, no neighbours or "paid on time" on a tenant.
- Hiring: no 8-week wage history, no "See places near homes", no flat offered before hiring.
- Deliveries: no origin country or exchange rate on imports, no extra sales from local goods, no warehouse floor area.
- Trade between countries: export money arrives at once, not with the goods; wholesale imports still use the old import markup.
- Factory and farm lines buy their inputs at the same price in every country.

## Phone
- Settings: no Text size row (comes in the build after).
- Invest: the three tabs and the Orders page come in the build after.
- Marketplace: card auctions show no bidder count, no "10% down" and no automatic highest bid.
- Marketplace: home styles and furniture cannot be sold; the six Store building styles need the server update first.
- Luxury and museum: a friend cannot lend a piece, no ticket income, no likes from non-friends, a shown piece can still be sold, a visit shows no piece description or purchase year.
- Homes: floor, wall and light choices do not change the room picture; worn and in-work pictures for a flip are missing.
- Rankings: no "your friend is not counted yet", no "up 2 places this month" arrows; friend race shows no "grew 31 weeks" and no staked prize.
- Inbox: an offer shows no sender rating or review count.
- Sponsoring: the other company's age, logo and backdrop are not shown.
- Profile: "submenu bar jumps over the navbar" was not reproduced.
- Admin: no town picture on Next town, no "a normal shop pays" and "city budget gets", roads are only "open the next street"; the owner dashboard still says "Ledger dashboard"; a crash-free player share is not recorded.
- Account: deleting an account goes on even if the Sign in with Apple revoke fails.

## Store
- Furniture, garage and showroom shelves are empty: no such looks exist yet.
- Plus stays on while Apple retries a failed payment (up to 60 days).
- Vehicle and watch photos carry real brand marks; some pictures are too small for where they show.
- Real names appear in the game (Google, Meta, LinkedIn, Instagram, Facebook, NRK, TV 2, BBC, S&P 500 and others); the terms say all companies are made up.

## Money and balance to know
- Store items cost the rarity price the server charges, not a named price.
- A hardware store returned 86% a year at the last check (limit 75%); the balance round (extra store payback, boutique, kiosk, factory in a small country) is not done.
- Rain gives cafés 8% more and kiosks 10% fewer customers; three balance tests move with it.
- Untreated lice on a fish farm are harmless below 0.08; an oil stake costs 110, was 190.

## Checks
- Compile, start, five tabs, Next day, an old save and a fresh start on this commit: being run by the Mac sessions; no result seen by the integration manager.
- Engine tests: the last full run seen was 45 failed classes of 598, on an older commit; fixes were merged since; the count on this commit is the Mac's.
- At that run a money-loop test on selling a company was red (net worth up 2,445 after the round trip); not known whether it still is.
- Engine files changed after that run without a test run seen: forced sale, the old-save goods step, city job pay, home selling, production (night shift, area yields, part crews), plot decoration.
- Joined by hand and not run: a company's customers from its place on the map are multiplied by the city's late-game effect for every company.
- The sample old save for the store test has not been regenerated.
- Server tests: all 155 passed on a fresh database with every file up to 0422 (join 44da5a47c); file 0450 came after and is checked next.
- Review sweep: of 60 public findings, 36 have a fix commit in this build (both blockers among them; none run by the integration manager), 18 are open (17 are in the lines above; the last is two museum rule files in the engine) and 6 ask only for tests. The server findings were handed to the server fixer; their fixes come with the server update.

## Seen on the Mac on this exact commit (25 Dec, 08:36 to 08:52 UTC)
- It compiles with no changes, starts, opens all five tabs, plays Next day three times without looping, loads a save made by build 74, and a new player can found a first company.
- Home: the date at the top of Home stayed on 2 February for three days while the day reports ran on to 5 February. The day itself moves; only the date on Home lags.
- Map: on a large game the map went black about 12 seconds after opening and stayed black for more than 15 seconds on the Mac's simulator.
- Rule tests on this commit: 204 of 205 money, save and crash tests pass; the one red test compares a single random run and is not a money fault.
