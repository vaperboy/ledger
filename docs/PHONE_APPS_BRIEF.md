> 23 Dec 2026: replaced by a separate look for each app, as if made by its own developers. The approved designs are in https://claude.ai/artifact/GW41pcuAYcQN8t8ezLerCf and the values are in `native/App/Ledger/Design/Tokens/MBAppLook.swift`. What each app must do, below, still applies; the shared colours and glass style do not.

# Phone apps redesign: owner's brief (22 Dec 2026)

Feeling: modern private banking meets luxury lifestyle management. One ecosystem; each app keeps its own colour identity.

## Shared
- Dark navy and black grounds, premium glass, subtle transparency and blur, rounded cards with fine borders, soft shadows, restrained accent glows, thin line icons, SF Pro or Inter, strong spacing and hierarchy, smooth restrained motion, consistent bottom navigation.
- No excessive gradients, cartoonish icons or cheap effects. Not a basic dark theme with rounded cards.
- Same navigation structure, typography, card geometry, icon proportions, interaction patterns, loading and empty states, popups and transitions in every app.

## Colours
Background #071417, second background #101E25, surface #182830, glass border white 13%, text #F3F2ED, second text #A6B0B5.

| App | Accent |
|---|---|
| Bank | #75BDF2 |
| Insurance | #83A9EE |
| Invest | #55D6C5 |
| Luxury | #EAB69F |
| Marketplace | #64D4C8 |
| AirStay | #EE8CA9 |
| Rankings | #EAC66D |
| Inbox | #E9BFA5 |
| Notebook | #E6D0A9 |
| Profile | #B9A4DC |
| Settings | #B5BEC4 |
| Admin | #EBC477 |
| Goals | #E6C78B |

## What each app shows
1. Bank: total balance, balance history graph, income and expenses, shortcuts to send, receive and history, recent transactions, account and card overview, monthly spending breakdown.
2. Insurance: overall cover status, total premium, policy cards, cover details and insured amounts, claims and their status, renewal dates and important notices. Clear at a glance.
3. Invest: portfolio value, daily and total return, performance graph, allocation, holdings, performance history, buy, sell and transfer, market overview.
4. Luxury: large editorial photography, featured pieces, watches, cars, properties, experiences, curated collections, premium cards, favourites, exclusive offers. A members' club.
5. Marketplace: search and category filters, featured, recommended, pictures and prices, seller profiles, favourites, listing details, buy and sell, order tracking. Pictures first.
6. AirStay: large property photography, destination search, dates, guests, featured and recommended stays, ratings and prices, booking details and history, favourites. Boutique hotel.
7. Rankings: world, friends and team boards, own position, faces, points and achievements, weekly and monthly, progress, rewards and milestones. Motivating, not childish.
8. Inbox: unread mark, important notices, system updates, messages, offers, transactions, categories and filters, times, read and unread. Important things visible at once.
9. Notebook: notes, pinned, lists, reminders, ideas, to-dos, folders, search, new note. Minimal.
10. Profile: picture, name, membership, personal details, account overview, achievements, connected services, security and privacy, preferences.
11. Settings: appearance, dark and light, notifications, privacy and security, language, account, connected accounts, accessibility, help. Clean rows with clear descriptions.
12. Admin: system overview, users, analytics, revenue, system controls, maintenance mode, permissions, logs, reports, actions. A serious control centre.
13. Goals: overall progress, active and financial goals, savings targets, milestones, bars, target dates, finished, streaks, add a goal, reward moments. No excessive gamification.

## Rules
- Before building: inspect the app and its architecture, audit all modules, list what must be preserved, map every screen, propose the redesign architecture. Then build module by module.
- Never replace working functions with static mockups; every button, chart, filter and form works.
- Never invent integrations or pretend a feature works. Keep backend, player data, sign-in and game rules.
- Small details count: spacing, type, icon weight, colour balance, shadows, transparency, transitions, hierarchy.
- The brief mentions a reference image. None arrived with it.
