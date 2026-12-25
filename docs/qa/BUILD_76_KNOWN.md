# Build 76: what is unfinished, hidden or rough

For the balance branch (claude/w-x-balance), read first: a wholesale import now costs the market price plus freight and duty (it was 1.25 to 1.5 times the market price), and a local good still costs 20% more than the import. That 20% is written as a local markup of 1.2 on the import price; it was 1.8 on the market price when imports cost 1.5 times it. The number changed with the formula, the rule did not. Shop margins on imported and local goods have not been through a balance run.

Candidate: `claude/next-build` 9f51607cf (join ed9a1d0a5), 25 Dec 2026, 10:20 UTC. The server goes live at this same commit, so app and server match.
Written by the integration manager from `docs/qa/BUILD_75_KNOWN.md`, the commits between the two candidates and a search of this commit's code. Lines that build 75 had and build 76 has a fix commit for are dropped; none of those fixes was run or seen by the integration manager. One line each.

## Read this first
- Nothing is hidden behind a switch. Unfinished pages are in the build as they are.
- A call the server does not have ends in one line, "Not available yet".
- Not seen on a phone or a simulator by the integration manager: every screen in this list and every screen changed since build 75.
- Joined by hand where two helpers changed the same lines, and not compiled by the integration manager: the map page and its drawing (saved last view, old tiles kept under new ones), the small shop tax, a trading day (weather and the day report's cause), the auction bid button, the place panel, the city work calls, the day report's fade, the tutorial stops, the museum guest book.

## Start and first company
- Tutorial follows the new start pages and has a marketing step again; not run.
- Guest play: built, not run. Gold packs and the Season Pass still ask for an account; plans do not.

## Map
- Other players do not see your building look, a rebuilt floor count or joined places on their map (the look comes in the build after).
- Daily weather, the snow delay and tram stops that open on a date are in the rules and on the server; the five-day strip is not on the map.
- Area reputation has no screen; it changes applicants, permit weeks and now fair rent.
- Opening party pins and the contest winner's sticker are not drawn on the map.
- New player: "kept customers a day" is not built.
- Building to sell: "See on the map" is not built.
- Own building: no second own business on another floor.
- A neon shop front has no picture yet.
- Opening gifts use stand-in pictures.
- Plot decoration around a building: two fixes arrived, one is kept; its test has not been seen to run.
- Computer-run companies are one shared set on the server now (townsfolk); a save reads them online. Not run against a live server.

## Group
- Goals for the year: a reached goal puts a trophy on the shelf; the gold chain sign, the flag and the year-end picture are not drawn.
- Close the gap, "Buy a maker": opens the Marketplace; it does not name a business with price and yearly earnings.

## Home
- The two white lines at the top: the lamps in the trading floor backdrop are painted out; not confirmed on the owner's phone.
- The looping after Next day and Continue: possible causes fixed, cause not proven. The Home date that stayed behind is fixed.
- Company costs are still booked once a week, not day by day. The figures say "last 7 days".
- Day report: the cause behind the headline and the payoff stamp are in the rules; the page showing them is not confirmed in this commit, and the two "tomorrow" lines are not built.
- Themed seasons, role changes, trade-specific mechanics and company life stages are paused by the owner.

## Company pages (opened from Home, Group and the Map)
- Hiring: "See places near homes" is not built.
- Deliveries: no warehouse floor area.
- A second location still opens at level 17; the owner decided level 6.

## Phone
- Marketplace: card auctions show no "10% down".
- Marketplace: home styles and furniture cannot be sold.
- Luxury and museum: no ticket income, no likes from non-friends.
- Homes: worn and in-work pictures for a flip are missing; room choices without a picture are not offered.
- Sponsoring: the other company's age and backdrop are not shown.
- Profile: "submenu bar jumps over the navbar" is not confirmed fixed on a phone.
- Inbox: the "pick an ambition" question is still asked; the owner decided to remove it.
- Goals: a Today goal can still ask for more than one game week; the owner decided one game week at most.
- Rankings: the main board still counts money from other players; the owner decided own trading only.
- Admin: roads are only "open the next street"; a crash-free player share is not recorded.

## Store
- Furniture, garage and showroom shelves are empty: no such looks exist yet.
- 49 pictures that showed real brands are redrawn; more that copy real products or marks are still in the build.

## Money and balance to know
- Wholesale imports and local goods: see the first paragraph.
- The small shop tax of a town waits in the tax bill and is paid from Bank > Tax; before, the company paid it at once.
- Rent in the city and between players is still taken every 4 real days; the owner decided it follows the payer's own game months.
- Store items cost the rarity price the server charges, not a named price.
- A hardware store returned 86% a year at the last check (limit 75%); the balance round (extra store payback, boutique, kiosk, factory in a small country) is not done.
- Rain gives cafés 8% more and kiosks 10% fewer customers; three balance tests move with it.
- Untreated lice on a fish farm are harmless below 0.08; an oil stake costs 110, was 190.

## Checks
- Compile, start, five tabs, Next day, an old save and a fresh start on this commit: the Mac's; no result seen by the integration manager.
- Server checks on this commit are in the coordinator's record: full SQL suite, upgrade rehearsal from the 146 live files, and every server call of the app against the migrated database.
- `docs/qa/GO_LIVE.md` in this commit lists the 145 files to apply and the order of the functions.
- Build 74 on a phone after go-live: listing and buying a company stop working (the two functions changed); nothing else it calls changes.
