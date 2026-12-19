# Ledger: design decisions

Newest first. Only decisions the owner approved are listed as decided.

## Waiting for the owner
- Improvement 1, the business page (19 Dec 2026): option A (explain the number), B (the shop floor) or C (the day book). Recommended: B built on top of A's cause line. Mockups: artifact "Ledger improvement 1: the business you can see".

## Decided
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
