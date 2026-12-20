# Ledger: design decisions

Newest first. Only decisions the owner approved are listed as decided.

## Waiting for the owner
- Improvement 1, the business page (19 Dec 2026): option A (explain the number), B (the shop floor) or C (the day book). Recommended: B built on top of A's cause line. Mockups: artifact "Ledger improvement 1: the business you can see".

## Decided
- 20 Dec 2026, owner (player business sales and Marketplace):
  - Listing a business or share hands it to the server at once: the business leaves the seller's game and is paused (no income, no costs) while listed; withdraw returns it unchanged; a buyer gets it immediately, seller online or not. No 5-day wait, no 48-hour offline block, listing visible at once.
  - Taxes: buyer pays the country's transfer tax, seller pays capital gains tax on the profit over what they paid, plus the 3% Marketplace fee.
  - Marketplace refreshes quietly every 2 minutes while open and every 10 minutes in the background; pull to refresh.
  - Marketplace mockup approved (https://claude.ai/artifact/Kem2T8Ud7c3d5PBqYDmiR4); search must really work (name, seller, category, as you type).
- 20 Dec 2026, owner (Marketplace and start-up):
  - Government sells every machine model in any quantity ("In stock"); the buyer picks how many at the same unit price. Identical machines from players get a quantity picker up to how many were listed.
  - Your own listings show in Marketplace browse, tagged "Your listing"; tapping opens edit price / withdraw. "My listings" stays.
  - One Marketplace with one listing card and one buy sheet; mockup first, approved before coding.
  - De-lag: listings preload in the background at sign-in and are kept between launches, so Marketplace opens instantly and refreshes quietly; buying and listing update the screen at once (money held), the server confirms in the background, and a refusal is undone with a short message.
  - Only one loading screen at start-up: the main "Loading your game" screen.
- 20 Dec 2026, owner: real players can list and buy whole businesses and shares from each other in Marketplace (server support, payment and ownership handed over safely; new server change, owner applies).
- 20 Dec 2026, owner (next work):
  - Merge into one: money figures (weekly cost of a business, net worth, business money stores, leases); rewards (one XP and gold grant, ladder checked once a week); events and decisions (one decision system, with the pop-up stage); report sentences (one source, with the daily report stage).
  - One balance pass after overpricing: fix the game rules until every parked balance test passes, with before and after numbers.
  - App: largest text size and contrast fixes; the every-screen screenshot test reaches all business pages with a healthy demo game; Marketplace leftovers (one buy sheet, one listing card, dead rent wording, debt notice and ticker once); then the approved stages (managers, pop-ups, daily report, talks, shared banners).
  - Server: the store purchase function checks the app's bundle id (new migration, owner applies).
- 20 Dec 2026, owner:
  - Overpricing: fix now; customers keep dropping as price rises so profit peaks near the list price (at most about 1.3x); brand and cash still soften it.
  - Selling a share of a business comes back as a Marketplace listing (players and computer buyers bid, like a whole business).
  - First run: premises, stock and team choices in Start a business count; starting money is sized to them and may differ from the classic start.
  - A new used-car yard sells at a realistic pace (today about 1 car per 30 weeks).
  - Events never remove a business's last worker without the owner's answer.
- 19 Dec 2026, after the first game-rules batch (owner):
  - Overpricing: no fixed pace. How fast an overpriced business fails depends on how well known it is and its cash reserve (realistic).
  - Suppliers: what each business buys from suppliers is set per trade, realistically (a car dealer does not buy what a cafe buys).
  - Low cash: buy less stock when cash is low; rent and wages come first.
  - Server: write the migration (suppliers open from level 1; health words tight, healthy, setup); the owner applies it.
- 19 Dec 2026, one version of each system (owner, three rounds):
  - Business health: the current six words (New, Setting up, Struggling, Tight, Healthy, Thriving) everywhere, for own businesses, rivals and friends; a business losing money is never green, even when new.
  - Market wage: one full formula (city wages, inflation, shortage in that job, nice rounding) everywhere.
  - Prices: product prices only; every change, including a manager's raise or cut, changes product prices; the old all-products level goes.
  - Suppliers: everyone has the online supplier feature from the start and the tutorial shows how it works; the old open-market restock goes; restock runs once a week.
  - Tax estimate: one estimate that always includes wealth tax.
  - Loans: every loan uses the bank's rate rule, so the contact discount and the minimum rate apply everywhere.
  - Selling a business: Marketplace only (players and computer buyers bid there); the old sale screen and its offers go.
  - Renting out places: AirStay only, for every kind of letting and for both computer guests and real players (players rent from each other in AirStay); leases leave Marketplace.
  - Rivals: rivals are other human players and computer players that appear as players; the old rival list goes.
  - Starting a company: one full flow everywhere, also at first run, guided by the tutorial.
  - Messages: one system with two lists, Inbox (to act on) and News (everything else); each event appears once and reports read from it.
  - Numbers: £1,240 in lists and reports, £1.2k only on small chips; 12%, with + or − only for a change.
- 19 Dec 2026, talk screens (owner, stage 4):
  - Talks use term chips and answer buttons. Each term is a chip you tap to change, and their reply is one line.
  - Send offer stays fixed at the bottom, and older messages fold away.
  - All talks become one talk system. Each kind of talk (hiring, contract, tender, franchise, sale, joint venture, player deal) is a small branch with only the responses it needs.
- 19 Dec 2026, daily report (owner, stage 3):
  - The report is organised by money line: Revenue, Wages, Rent, Supplies, Marketing, Equipment, Tax and the rest.
  - Each line expands into which business, then which product or person.
  - Expanded rows show the numbers and the reason.
  - The full report replaces the current day report after every day. Its rows start closed.
- 19 Dec 2026, pop-ups (owner, stage 2):
  - Events and decisions use the decision card. Only serious ones take the full screen.
  - Old events still using the old pop-up style move onto this system, and the old style is removed.
  - Every event goes through one event system, with no one-off pop-ups.
  - After choosing an option nothing extra appears: no banner and no result card. The result goes to Inbox and the day report.
- 19 Dec 2026, managers (owner, stage 1):
  - A manager hires missing staff and buys needed equipment on its own, as far as its authority allows.
  - The setting today called budget style (Tight, Normal, Free) is renamed Authority.
  - Spending is also capped by a weekly budget per business.
  - Managers do not show forecasts.
  - The whole manager settings section is to be reworked: cleaner, modern, and it must show plainly what the owner expects and how the manager is delivering. Look to be chosen from drawn options before any code.
- None yet in this series. Earlier decisions: `context/DECISIONS.md`, `native/plans/OWNER_REQUESTS.md`.
