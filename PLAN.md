# Ledger polish plan

Owner decisions are final. A stage is done when the compile is green, unit tests pass, and screenshots of every touched screen were checked. A TestFlight build goes out after each big stage.

## A. Make it solid
1. Crashes and dead ends
   - Chest opening crash (find with `testF91_BoxFull`, fix the cause).
   - Welcome back: any tap closes it once the checks finish; day bar and tab bar hidden while it shows.
   - Ghost text showing through the tab bar on Home, Profile and phone apps.
   - Market, Stats and AirStay content clipped at the top or sides.
2. Restore all dropped work: 6-H tours and first-week goal card, 6-N answer guard, 6-I settings, founding card flight to Home, 7c-G part 2 chain screens, 10-G2, rest of 10-E1.
3. Test gate: unit tests compile and pass, UI tests use current identifiers, full screenshot run produces every screen.

## B. Online economy: players are the market
1. Remove engine-made supplier firms (`SupplyPlayers`, fake slots). Every supplier is a player company or a server bot company.
2. Business-to-business offers (buy-out bids, key accounts, volume contracts, rival bids) come only from player or bot companies. The engine keeps consumer demand, government tenders, weather and economy.
3. Stand-in players: server bots own full companies and use the same server functions as players (buy, sell, list, bid, sign, apply). They retire as real players arrive. Delete client-side fakes (`FakePlayers`, `BoardRivals.fill`, `SampleRoster`, `StandInPlayerCounts`).
4. Factory sales desk: price list, order requests from stores, allocation when short, delivery. Unsold stock piles up. A hired sales manager runs it by the owner's rules.
5. Server: migrations for orders, price lists, allocation, bot company behaviour and anti-cheat. Written as files; applied by the owner.

## C. Clarity and layout
1. Home fits one screen with today's content (card, chart, today tiles, companies, Next day) arranged tighter.
2. One hero per tab: the gold card only on Home; Bank opens with a statement (balance, in and out this week, next bill); Group opens with an ownership tree.
3. Each phone app gets its own accent, header and layout suited to its job.
4. Cards: dense rows with a label, one figure and one change. A big card only for the most important thing on a screen. Every box says what it shows.
5. Empty and locked states.

## D. Wow layer, in this order
1. Big moments: founding, first sale, signed deals, level-ups, chests.
2. Living world: customers, deliveries, staff, weather and time of day on Home and company screens.
3. Motion on every screen change, card and figure.
4. Sound and haptics, after the owner approves the 34 sounds.
5. Onboarding that teaches the player economy.

## E. Ship
1. Per-screen review against this plan with screenshots.
2. Performance pass.
3. TestFlight, then release notes.
