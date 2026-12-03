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

## F. Owner review, December 2
Round 1, fixes, then TestFlight:
1. Layout: no cut-off headers, no cropping, no oversized popups, no overlapping boxes, no doubled company cards; each screen fills the display; the phone home fits one screen.
2. Touch: every box scrolls wherever you drag; every segment bar swipes the same way; main tabs change by tap only; the Store stops jumping.
3. Navigation: each screen has one home tab; opening it from elsewhere switches to that tab with a smooth transition; headers name the parent ("Phone › Bank"); one navigation system for every screen.
4. Chests: "Open all" opens every owned box in one sequence with a summary; the chest glow climbs through the rarity colours and stops at the real rarity just before the flip.
5. Phone: about 12 apps with clear names and jobs (Marketplace with Auctions, Reviews with Rankings, News with Inbox).
6. Store: unopened boxes with "Open all" on top, then segments Featured, Boxes, Gold, Cosmetics, Plans.
7. Admin: remembered on every device; "View as free player" switch; bot controls (list, cash, actions, pause, count); World merged into the Admin app.
8. Progress: one XP for level and season track; missions, streaks and season in one Goals app with one Home tile. A new season starts at tier 0 for everyone whatever their level; no tier is granted by past XP; claims are idempotent; season change mid-session, offline and on reinstall are tested.

Round 2, rules, then TestFlight:
1. Prices: the price sheet shows the price, market price and last week's result only; no curve, no chips, no "best". One sheet for items and factory price lists.
2. Suppliers: only players and bot companies, matched to the products the buyer sells. The buyer sends a weekly contract offer; the supplier accepts, counters or declines. No quality tiers, no one-time orders, no Wholesale fallback; bots fill markets with no supplier.
3. Factories: the Sales tab is the sales desk (price list, requests, deliveries, stock); output comes from real production.
4. Customers: shops and cafés sell to simulated consumers and buy supplies from players and bots. Factories and producers sell to players and bots, never to consumers at factory prices. Mixed trades (for example car dealers) sell to both in a trade-specific share. Sales charts split consumers from business customers. Business deals come only from players and smart bots that order from real needs and answer by price and stock. Government tenders stay.
5. Company and stake sales: players and smart bots only; remove the invented buyers and the duplicate sale path in Group (one engine path). Company selling is "Sell company"; "Auctions" means items only.
6. Bots look and play like players; the board gets City and Country scopes.
7. Startups: players and bots only; remove the old engine startups and the signed-out fake founders.
8. Chat: fix sending and reading; every player-to-player deal opens a thread with the offer as a card.

## G. The loop (owner, December 3)
Cycle: pick today's move, tap Next day, watch customers and cash tick live with the move's effect named, get fixed XP and cash plus a random drop, a new problem or opportunity becomes tomorrow's move.
1. Turn: one tap is one day, 30 to 60 seconds. One decision card per day; it never lapses before the player answers. A skilled and a random answer end the day differently, and the result names the move ("Price cut: +18 customers").
2. Feedback: every tap answers within 0.1 s (haptic, press state, count-up). The day result plays about 3 seconds live on Home: customers arriving, cash ticking, the move's effect called out. No toast says "nothing changes".
3. Variable rewards on top of fixed XP and cash: boxes (better day, rarer box), rare customers (a big client or influencer visit with its own moment), small gold with a rare jackpot, events with a choice (bulk order, cheap lease, press story: take or skip).
4. Difficulty: one thing per level. Start with one company, Home and Next day. Each level unlocks one element (Bank, Suppliers, Market, Store, each phone app...) with one short hint on first visit.
5. Comprehension: a stranger knows what to do within seconds of launch: Home shows the move card and Next day, nothing else asks for attention.
6. Character: one named manager brings every decision, reacts to results and drops with 2 to 3 expressive animations (happy, worried, celebrating) and replaces the nameless senders.
Build after round 3 merges.

## H. Device screenshots (owner, December 3 evening)

Rounds by parallel agents are stopped. Each item is fixed directly, checked by a Linux test or a CI screenshot of that exact screen, and only then ticked.

1. [x] A fresh company sells nothing: demand held at 0 until a hidden first-product picker was used. Gate removed; FirstWeekPlaysTests plays fresh games.
2. [ ] Home: day result greyed out and stuck ("Day 1 of 7, A steady day, 0, 0 kr") while Next day looks disabled; no decision card; large empty gap.
3. [ ] Company logo is an empty circle on Home and in the company hero after the first days.
4. [ ] New game step 4 (What you open): trade cards and the cost summary are drawn on top of each other.
5. [ ] Opening screen: "The bank lends …" overprints "… opens in Oslo".
6. [ ] Coach "Tap Sales to find your product" stays while Sales is already open (the sales desk has no product row to point at).
7. [ ] Company Overview: bakery reads "Line running" (factory wording); empty cash chart; "0 kr What you could sell it for".
8. [ ] Company Manage: Protection card overlaps Stock and Equipment; Equipment text truncated; empty condition ring.
9. [ ] Company Stats: "Profit this month −14,000" next to "This year 14,000 kr"; "Best seller: Your company"; tiles with large empty space.
10. [ ] Team and Sales: last rows (Lay off, Marketing) sit under the tab bar.
11. [ ] Marketing sheet: oversized rows for each channel, "0 kr a week" header.
12. [ ] Customise: "As other players see it" preview is empty; banner photo bleeds behind the header; chosen logo not marked.
13. [ ] Store Featured: only the Pass card, with a large empty bottom; nothing else on the page.
14. [ ] Store Save slots / Card skins: skins show "£1,203,982 · ALEX · Level 25" in a kr game; "Backgrounds" title shows under the tab bar.
15. [ ] Purchase sheet says "Battle Pass" and "Connect first" while online.
16. [ ] Locks contradict: Bank app locked until level 7 while Home shows the bank balance; tapping your own avatar says "Profile is locked".
17. [ ] Phone home: "Next bill" text wraps into three lines.
18. [ ] Insurance: tiles uneven heights in the grid; "0 kr a year" header.
19. [ ] Sales item "Bread 999 kr" with "Made 1 last week": prices and output on the desk look wrong for a bakery.
