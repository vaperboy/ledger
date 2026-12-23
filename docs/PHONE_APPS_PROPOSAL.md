# Phone apps redesign: proposal (22 Dec 2026, waiting for the owner)

Brief: PHONE_APPS_BRIEF.md. What exists today: PHONE_APPS_AUDIT.md. Mockup: mockups/phone-apps-bank.png.

## Architecture
1. One phone palette in `Design/Tokens` (ground, second ground, surface, border, inks) carried through the environment. The shared parts (ground, card, header, buttons, sheets, rows, states, charts, progress bars) read it. Home, Build, Group and Store keep today's palette because they never set it.
2. One accent per app through the existing `MBAccent`. Shared parts stop using brass directly inside phone apps (43 places in phone files, plus buttons and charts).
3. The game's main bar (Build, Group, Home or Next day, Phone, Store) stays at the bottom of every screen, phone apps included. An app's own pages sit in one shared glass switch under the title, same place in every app.
4. One dashboard kit on top of today's parts: big figure, chart with touch, shortcut row, figure strip, list card, progress bar. No second component set.
5. Order: shared palette and parts, Bank, Insurance, Invest, Marketplace, AirStay, Luxury, Rankings, Inbox, Profile, Settings, Goals page, Admin. Each app: build, its tour, pictures looked at, then the next.
6. The contrast tests, card glass test and background contrast script get the new surfaces.

## Bought backgrounds
Decided: phone apps always use the brief's dark ground; bought backgrounds keep showing everywhere else.

## Bugs found by the audit
- An insurance policy shows today's date as "In force since".
- The gift code note in Admin points to a redeem page in Settings that does not exist.

## Owner's answers
- New game feature: insurance claims (insured amounts, claims that can be followed until paid, yearly renewal). Favourites, own goals, sending money, team and monthly boards are left out and not faked.
- Light mode and other languages are left out.
- Bank look: the owner asked whether replacing the main bar per app is smart. It is not, so the mockup was corrected. Approval still open.
