# Phone apps audit (read-only; nothing built or run)

Paths relative to `/home/user/ledger/native/App/Ledger`. Notebook skipped.
Status: **E** = exists in the app (or reachable in the game, place named; "part" = only partly). **D** = data/function exists but this app does not show it. **N** = no such feature; needs new rules, content or server work.

## 0. Entry, common
- Phone tab (level 5) -> `Features/Phone/PhoneHome.swift`: icon grid (reorderable), widgets (bank balance + 14-day sparkline, next bill, market mover).
- `PhoneApp` / `PhoneLink` / visibility: `Features/Phone/PhoneApps.swift`; router: `PhoneAppScreen.swift`, `PhoneTabHost.swift` (tabbed apps), `BrandKit.swift` (photo cards, pay bar).
- Deep links: `GameStore.openApp(_, tab:, request:)`, `AppRequest` (`Core/GameStore.swift`), push alerts `follow(PushRoute)`, test URL `ledger://test/open?route=app:<name>`. Back = header button / swipe; phone-home button on pushed screens.
- Level gates: Invest 1, Insurance 6, Auctions 7, Rankings 11, Marketplace 13, AirStay 20, Luxury 22. Admin hidden unless admin/feedback access.

## 1. Bank (`Features/Bank`)
**Screens.** Tabs Account / Loans / Tax / Statements (`BankApp`, pinned segmented + pager). Pushes: `.bankTransaction` (`BankTransactions`), `.loanTalk` chat (`BankLoanApply`), `.contract`; sheet `LoanDetailSheet` (`BankLoanDetail`). In: Phone, widgets, Home, `openBank(tab:applyLoan:)`.

**Actions.** Switch tab; open a movement; go to Invest; apply for a loan (amount, term, account, name, income proof, schedule, signature); open loan; pay this month's instalment; pay part back; pay off early; view schedule; open contract; change statement period and step earlier/later; open Giving.

**Data.** Debt notice; balance / overdrawn, month change, overdraft pill; in/out this week; overdraft room; due in 30 days; investments; fund manager; next bill; 30-day balance chart; 8 latest movements (what, who, why, date, balance after); owed, credit word, bank rate, missed payments, running contracts, unsecured/secured offers; tax due, rate, profit, salary, losses carried, paid, breakdown; opening/in/out/closing, up to 200 lines, cost donut, month/year spending.

| Brief item | Status | Where / what |
|---|---|---|
| Total balance | E | Account hero (bank cash only, not net worth) |
| Balance history graph | E | `MBGlowChart`, max 30 days, Account tab |
| Income and expense overview | E | Statements Money in / Money out; week in/out on Account |
| Send money | N | No transfer to players/people; friend "Send a gift" is in Profile > Friends |
| Receive money | N | No request/receive action |
| History shortcut | E | Latest movements; Statements tab |
| Recent transactions | E | Account |
| Account overview | D part | `engine.bankAccounts()` rows and `BankAccountDetail` (available, overdraft rate, deposits, upcoming); only investments figure shown |
| Card overview | N | Bank card is a Wardrobe cosmetic (`MBBankCard`); no card product |
| Monthly spending breakdown | E | Statements "Where the money goes" donut |

## 2. Insurance (`Features/Insurance`: `AtlasApp`, `AtlasProtection`, `AtlasCyberCard`)
**Screens.** One scroll, no tabs. Sheets: quote (unowned), policy (owned), insurer chooser, law firm chooser. Request `.atlas(companyID:)` is consumed and ignored.

**Actions.** Buy policy (insurer, payer company); cancel policy (confirm); hire/change/drop insurer and law firm per company; cyber: insurance on/off, security level, offline backups, train staff, leave to manager.

**Data.** Covered X of Y, yearly total, warning; policy rows In force / Not covered; price yearly and weekly, blurb, deductible, insurer, start date, policy number; firm rating, reviews, premium level, claim reliability, monthly fee; attacks stopped, cyber monthly cost, last log line.

| Brief item | Status | Where / what |
|---|---|---|
| Cover status | E | Shield card |
| Total premium | E part | Shown per year; brief says monthly. `weeklyPremium`, `lawMonthly` exist |
| Policy cards (life/health/home/car/other) | E part | Rows from the game's policy list (business cover); no life, health or car product unless added to content |
| Cover details | E | Quote / policy sheet |
| Insured amounts | N | Only deductible; buildings have `Building.insured` (`Property/PropertyInsurance.swift`), not shown here |
| Claims and claim status | N | Engine pays claims automatically (`.insuranceClaim` payment, `.claimPaid` notice); no claim object or status |
| Renewal dates | N | Policies run until switched off |
| Important notifications | E part | Warning on shield card; claim notices go to Inbox |

## 3. Invest (`Features/Market`, 16 files)
**Screens.** Tabs Overview / Invest / Exchange / Prices / Players (last three level-gated); pinned ticker. Pushes (`MarketRoute`): company, position, country, fundManager, dataAnalyst, stock, prices, venture, pitch, competitor page. Sheets: `MarketOrderTicket`, analyst report. Requests `.market(companyID:)`, `.marketTab`.

**Actions.** Hire/fire data analyst, read report; act on signals (open company/country/buy); buy asset (market/limit, price band, counter offer, venture pitch); buy more; sell position; manage/sell fund; commit to PE fund; accept / ask 10% off / walk from stake offer; add to / take from fund manager, let go, meet/hire by chat; cancel orders; trade players' shares; list own company.

**Data.** Share-of-market gauge, competitors (health, size, owner), own companies and history charts, weekly movers, opportunities/threats, portfolio value, total profit since bought, history (52), allocation bar, holdings with weekly change, position figures, order book, next close, share sparklines and price history, raw material/power prices vs 12 weeks, players' listings, offline state.

| Brief item | Status | Where / what |
|---|---|---|
| Portfolio value | E | Invest hero |
| Total return | E | "since bought" + share |
| Daily return | N | Game closes weekly; `pnlWeek`, exchange `change` per close |
| Performance graph | E | `MBGlowChart`, last 52 points |
| Allocation | E | `MarketAllocationBar` |
| Holdings | E | Invest tab rows, `PositionPage` |
| Performance history | E | Portfolio, position and stock charts |
| Buy | E | Order ticket |
| Sell | E | Position / fund / exchange |
| Transfer | N part | Only fund manager add / take out; no holding transfer |
| Market overview | E | Overview tab, Prices |

## 4. Luxury (`Features/Luxury`: `LuxuryView`, `LuxuryShowroom`, `LuxuryItemSheet`, `LuxuryVault`)
**Screens.** Segmented Showroom / My vault. Sheets: item (buy), inspect (owned).

**Actions.** Category chips; price sort; open piece; choose cash or financed (20% down); buy / buy another; in vault: set use (keep, charter, rent, museum), castle open/private, lend to manager or star worker, yacht dinner, island retreat, week off, get sell quote and sell.

**Data.** Opening net-worth gate, count, photo, category, name, price, monthly upkeep, trend, in-vault mark, about, outlook, earnings or selling costs, value change a year, loan/fee/rate/monthly; vault: collection worth, change on paid, upkeep, per-piece value and %, bought, books value, benefit tax, estate income, vintage.

| Brief item | Status | Where / what |
|---|---|---|
| Editorial photography | E part | `BrandPhotoCard` per piece; no editorial layout or stories |
| Featured pieces | N | Plain list |
| Watches / cars / properties | E | Chips: cars 15, watches and jewellery 8, art 5, yachts 3, jets 5, homes 4, estates 5 (`Engine/Sources/Businesses/Resources/luxury.json`) |
| Experiences | E part | Dinner, retreat, week off as owner actions, not a category |
| Curated collections | N | Category chips only |
| Premium cards | E | |
| Favourites / wishlist | N | None anywhere in app or engine |
| Exclusive offers | N | Only Store deals (real-money shop) |

## 5. Marketplace (`Features/Marketplace`, `Features/Auctions`)
**Screens.** Tabs Browse / Auctions / Deals / Sell / My listings inside `PhoneTabHost` + `AppleGate`. Pushes: listing page, own listing, inventory item, deal chat, auctions. Sheets: sort, filter, country, price editor, seller profile, `AuctionPopup`, auction listing, rules. Requests `.marketEquipment`, `.auctionListing`; push routes `.buy`, `.auctions`.

**Actions.** Search; sort; filter (last 3 days, online sellers, country); category chips; pull to refresh; open listing; quantity; buy (confirm); finance; lease; player listing: view seller, chat, buy now, offer, accept/decline/withdraw; own listing: reprice, save, renew 28 days, withdraw; list an item (price, share %, lease months); deals: accept, decline, counter, withdraw; inventory: repair shop, list, keep; auctions: live/mine, rarity filter, bid, buy now, auction own artifact (duration, reserve), clear notes.

**Data.** Photo, title, price, location, chips, condition, age, km, posted, market price, usual range, delivery, shipping, days left, cash after, lot spaces, fairness, fee and you-get, seller name/avatar/online/level, deliveries with days left, auction clock, bid ladder, cash.

| Brief item | Status | Where / what |
|---|---|---|
| Search | E | Browse field (hand-made, `mk-search`) |
| Category filters | E | Chips |
| Featured | N | |
| Recommended | N | Only equipment-focus chip from a company need |
| Pictures and prices | E | `MarketCard` |
| Seller profiles | E part | Player listings only (`PlayerProfileView`); computer sellers are name + country |
| Favourites | N | |
| Listing details | E | `MarketListingPage` |
| Buy and sell | E | |
| Order tracking | E part | "On the way to you" days left, under My listings only; no history of past orders (`Receipts` in engine) |

## 6. AirStay (`Features/AirStay`)
Business premises rental and purchase, **not holiday stays** (`Engine/.../Businesses/PlaceMarket.swift`).

**Screens.** Tabs Explore / Rented / Let out. Push: listing; `.contractDeal`. Sheets: place actions, move company, `TradeListingEditor`. Request `.airStay(companyID:)`.

**Actions.** Search; category and "for company" chips; open; choose payer company; rent; buy; pay over time; move to another company; work from home; find a place; let a place out; renew; withdraw; give notice. (`MoneyPeopleActions.swift` holds hosting/lending/fund-manager parts used elsewhere.)

**Data.** Count, cities, from-price; photo, kind, city, street Busy/Normal/Quiet, m2, desks, rent, passing trade, price lines, due now, about, own-building note; rent total, rows Owned/At home/Rented, waiting for tenant, lettings, missed payments.

| Brief item | Status | Where / what |
|---|---|---|
| Large property photography | E | `BrandPhotoCard`, `BrandHero` |
| Destination search | E part | Text search of premises by office/shop/city/type/landlord |
| Dates | N | Open-ended lease (next rent days exist) |
| Guests | N | "Waiting for a guest" is wording for tenant |
| Featured stays | N | |
| Recommended stays | N part | "Places for company" chip is a fit filter |
| Ratings | N | |
| Prices | E | Rent/month, buy price |
| Booking details | E part | Listing and Rented rows (lease, not booking) |
| Booking history | D part | `Receipts` in engine; no history screen |
| Favourites | N | |

## 7. Rankings (`Features/Rankings`)
**Screens.** Tabs Board (`RankingsApp`) / Reviews (`CompetitionApp`, `CompetitionReviews`); player profile sheet; `RankingRecords`. `AppleGate`.

**Actions.** Kind (Net worth / Trading result); scope (World/City/Country); open player; retry offline; open company review.

**Data.** Your rank of N, podium with faces, top, around you, rank-climb animation, explanation, Hall of Fame title, retired staff; reviews: verdict, stars, histogram, review lines.

| Brief item | Status | Where / what |
|---|---|---|
| World board | E | Scope chip |
| Friends board | D part | Weekly race top 3 in Profile > Friends (`Features/Friends/FriendPlayViews.swift`) |
| Team board | N | Player groups exist (`Features/PlayerGroups`), no group ranking here |
| Own position | E | Hero |
| Faces | E | |
| Points and achievements | E part | Value shown; achievements = Profile trophies |
| Weekly board | D part | Friends weekly race only |
| Monthly board | N | |
| Progress | E part | Rank-climb replay |
| Rewards and milestones | N | None on boards (weekly race pays gold, in Profile) |

## 8. Inbox (`Features/Inbox`, `Features/News`)
**Screens.** Tabs Inbox / News (`PhoneTabBar`). Inbox: segmented All / Needs you / Handled; search; options (company filter, mark all read); detail sheet `MessageDetail` or `InboxDocumentView`. News: World / Players / Weather; story sheet; push `NewsPaperPage`. In: Home bell, `openMessage`, push alerts, `.newsPlayers`.

**Actions.** Filter, search, open, answer inline or in decision panel, confirm payment, pin/unpin, mark read, follow link to app/profile; News: read story, paper page, player news -> profile.

**Data.** Sender, face, title, caption, body, outcome, consequence, age/expiry, unread dot, pin, grouped pay requests/offers/orders, payroll-late cards, Pinned and day sections; news masthead, top story, this week, earlier, weather, how the paper sees you, front pages.

| Brief item | Status | Where / what |
|---|---|---|
| Unread mark | E | `MBNewDot` |
| Important notices | E | Needs you, late payroll, expiry colours |
| System updates | E part | News tab and game notices; no app update notes |
| Messages | E | |
| Offers | E | Grouped rows |
| Transactions | E part | Payment requests; ledger lines are in Bank |
| Categories | D | `InboxRowSummary.category` (icon only) |
| Filters | E | State, company, search |
| Times | E part | Game date / age, no clock time |
| Read / unread | E | No "mark unread" |

## 9. Profile (`Features/Profile`, `Stats`, `Trophies`, `Friends`, `PlayerGroups`, `Wardrobe`)
**Screens.** Segmented Profile / Records; gold pill. Level ladder popup; pushes Wardrobe (`.customise`: You/App/Businesses/Settings), `.trophies`, Friends, Player groups; privacy sheet. In: Home avatar, Phone, Home balance card -> Records (`.stats`), `.friends`, sign-in URL.

**Actions.** Rename; accept invite; open level ladder; open collection, trophies, wardrobe, friends, groups; set who can see profile; sign in; open Bank statements from Records; open a company's results. Friends: search, invite, requests, gifts, race, challenges, compare cities, block/report.

**Data.** Avatar, name, rank, badges, founder seal, hall of fame, level ring, net worth, companies, weeks played, luxury collection, trophies x of y; Records: best company, worst week, days, records, weekly profit bars, totals, Pro insights.

| Brief item | Status | Where / what |
|---|---|---|
| Picture | E | Avatar (made in Wardrobe, no photo upload) |
| Name | E | |
| Membership | D | Plan card is in Settings; Profile shows founder seal only |
| Personal details | E part | Name only |
| Account overview | E | Figures + account card |
| Achievements | E | Trophies shelf and screen |
| Connected services | D part | Sign-in provider is in Settings |
| Security and privacy | E part | Profile visibility; no security settings |
| Preferences | D | In Settings / Wardrobe |

## 10. Settings (`Features/Settings/SettingsView.swift`, `Features/Account/AccountSettingsGroup.swift`)
**Screens.** One scroll. Sheets: feedback, acknowledgements, lease issue; paywall; hidden admin access (long press version); gallery (5 taps).

**Actions.** Sign in / go online / sign out; export data (share); open Profile; spend-confirm chips; push categories and reminder hour; replay tutorial; manage/see plans; support link; send feedback; acknowledgements; back to start menu; delete account. With no game: sounds, volume, haptics (`WardrobeSettingsPart`).

| Brief item | Status | Where / what |
|---|---|---|
| Appearance / themes | D | Backgrounds and looks in Wardrobe > App; sounds/haptics in Wardrobe > Settings |
| Dark / light mode | N | Forced dark (`LedgerApp.swift`, `project.yml`); "paper" colour variants are for documents only |
| Notifications | E | |
| Privacy and security | D part | Profile visibility lives in Profile; Terms/Privacy links only on paywall, Store and first-run `TermsView`, none in Settings |
| Language | N | No string catalogue or localisation |
| Account | E | |
| Connected accounts | E part | Shows sign-in provider; no linking/unlinking list |
| Accessibility | N | No in-app options; follows system reduce motion / text size |
| Help and support | E | Support link, feedback, tutorial |

## 11. Admin (`Features/Admin`; `AdminModel`, `Core/Online/AdminService.swift`)
**Screens.** Segmented: Launch, Prices, Limits, Gift codes, Grant, Feedback, Events, Test tools, Rules, Queue, Computers, World, Log; feedback detail push; `AdminAccessView`.

**Actions.** View as free player; min build, maintenance on/off, message, store URL; set/reset prices; set limits; make gift codes; find player and grant gold/items/boxes; reward tester; triage feedback; force events; add gold, set level, run; change fixed rules with reason; approve/reject queue; enable computer players; page audit log.

| Brief item | Status | Where / what |
|---|---|---|
| System overview | N part | Crash reports by build in Launch; no dashboard |
| User management | E part | Find player and grant; no list, ban or edit |
| Analytics | D | Server has `private.analytics_*` tables; no admin call or UI |
| Revenue overview | N | No revenue data call or UI |
| System controls | E | Launch, Prices, Limits, Events, Rules |
| Maintenance mode | E | Launch |
| Access permissions | N | Single admin gate; two-person queue is not role management |
| Logs and activity | E | Log tab (audit) |
| Reports | E part | Feedback reports, crash reports |
| Administrative actions | E | Grant, queue, tools |

## 12. Goals (`Features/Goals`; streak `Core/ProfileStreak`)
**Screens.** Tabs Day / Week / Season / Ladder (segmented not pinned in header), gold pill, season strip. `openGoals(tab:focus:)` scrolls and flashes. Locked-feature screens in `LevelLock.swift`.

**Actions.** Claim / Claim all daily and weekly missions, season free/premium rewards, first-step goals; expand tally; open level ladder rows.

**Data.** Missions and rewards, done of total, login streak count and best, next Season box, week days played, season tier, days left, XP, rank, next unlock, all levels with unlocks/gold/outfits.

| Brief item | Status | Where / what |
|---|---|---|
| Overall progress | E | Ladder level card |
| Active goals | E | Missions, first steps |
| Financial goals | N | Only preset missions (`mission_pool.json`) |
| Savings targets | N | |
| Personal milestones | E part | First steps, level unlocks |
| Progress bars | E | |
| Target dates | N | Only day/week/season resets |
| Finished achievements | D | Trophies in Profile; claimed tally |
| Streaks / consistency | E | `StreakCard`, `WeekPlanner` |
| Add a goal | N | |
| Reward moments | E | `ClaimCascade`, `MBMoment` |

## 13. Problems seen
| Problem | Where |
|---|---|
| Bug: owned policy "In force since" shows today's date (`s.dateText`); `policyRecord.startText` unused | `Features/Insurance/AtlasApp.swift` |
| Gift code note says players redeem in Settings; no redeem UI exists in the app | `Features/Admin/AdminGiftSections.swift:57` |
| Records company row opens the business page (GAME_MAP rule: phone apps never redirect into a business) | `Features/Stats/StatsPanel.swift` |
| Two stacked segmented levels in News; News uses another title and accent than Inbox | `Features/News/NewsView.swift` |
| Invest "Daily" info absent while brief expects it (weekly game) | Invest |
| Two identifiers on one segmented control | `LuxuryView` |
| `.atlas(companyID:)` request ignored (dead parameter) | `AtlasApp` |
| Admin uses own `AdminCard/Row/Heading/Field` and `ScrollView` | `Features/Admin` |
| Other hand-made parts: Marketplace and AirStay search fields, insurance policy rows, Luxury vault `ScrollView` instead of `MBScroll` | |
| Ways into the same thing from two places: appearance (Wardrobe vs Settings), sounds/haptics (Settings only with no game, else Wardrobe), privacy (Profile) | |
| Long files: MarketplacePlayers 972, MarketOrderTicket 891, AuctionsApp 884, AirStayApp 780 lines (features total about 18.8k) | |
| `GAME_MAP.md` stale: News "Government" tab and old Admin tabs not in code | |

## 14. Shared layer
| Concern | Defined in |
|---|---|
| Colour tokens `MB.*` (ground 0x0B0A09, card, ink 0xF3F0E9, brass, gain/loss, paper variants) | `Design/Tokens/MBColor.swift` |
| `MBAccent` + per-phone-app accents | `Design/Tokens/MBAccent.swift` |
| Area accents (header line, paper buttons) | `Design/Tokens/MBArea.swift`; `PhoneApp.area` in `Design/Navigation/NavigationHomes.swift` (bank, invest = finance; rest = grey phone) |
| Spacing, radius (card 14), strokes | `Design/Tokens/MBMetrics.swift` |
| Glass card: white frost + rim over wallpaper (`mbCard`, `mbWell`, `mbGlass`) | `Design/Surfaces/MBCardSurface.swift`, `MBCardGlass.swift`, `MBGlass.swift` |
| Background: ground + equipped wallpaper + dim + glow + specks | `Design/Surfaces/MBGround.swift`, `MBBackgroundDim.swift`; `Features/Cosmetics/EquippedCosmetics.swift` |
| Button glass tinted per wallpaper | `Design/Surfaces/MBButtonGlass.swift`, generated `MBGlassTintTable.swift` (`native/tools/art/glass_tints.py`) |
| Header / page / scroll / loading / error | `Design/Components/MBScreen.swift` |
| Tabs | `MBSegmented` (uses `mbAccent`), `MBPager`, `PhoneTabHost`, `MBTabBar` |
| Sheets | `Design/Components/MBSheet.swift` |
| Empty / skeleton / locked | `Design/Components/MBStates.swift` |
| Buttons | `Design/Components/MBButtons.swift` (colour = brass, not the app accent) |
| Charts | `Design/Charts/*` (colours hard-coded brass) |
| Motion / type / icons | `Design/Motion/*`, `Design/Type/*`, `Design/Icons/MBIcon.swift`, `Components/MBAppIcon.swift` |

**New palette + per-app accent touches:** `MBColor`, `MBAccent` (13 values), `MBArea`/`PhoneApp.area`, then components that ignore accent: `MBButtons`, `MBGlowChart`, `MBSparkline`, `MBBarSlots`, `MBProgressBar`, `MBRingGauge`, `MBShareBar`, `MBStates`, `MBControls` (switch/brass), `MBScreen` header line (uses area accent), `MBRow` new dot; plus 43 direct `MB.brass` uses in phone feature files. Today accent reaches mainly icons, segmented, focused field, receipts, BrandKit, Admin. `.goals`, `.profile`, `.desk` are brass. `MBSegmented` special-cases `== .brass`.

**Shared with Home, Build, Group, Store:** every token and component above; `MBGround` (also Group, onboarding, reports, deal chat); wallpapers and button tint (bought cosmetics); `Features/Wardrobe` and `Trophies`. Changing `MB.ground`/card tokens in place restyles the whole game. Phone-only values need an environment-scoped palette (like `mbAccent`/`mbArea`) read by `MBGround`, `mbCard`, `MBFrost`, buttons, sheets and header; `MB.ground` is referenced 57 times and most as a static.

**What would break with own phone ground/surface colours**
| Area | Effect |
|---|---|
| `native/tools/ci/design-guard.py` (CI gate before every Mac job) | Hex colours only under `Design/`; rgb only under `Design/Tokens/`; literal spacing/radius, `.shadow`, `.blur`, materials, `.glassEffect` outside Design fail; stale allow entries fail. New palette is fine if it lives in `Design/Tokens` |
| `LedgerTests/ContrastTests.swift` | Checks inks against `MB.ground`, `cardTop`, `cardFill`, wells, paper, area paper buttons; needs new phone surfaces added (its asserts do not cover them otherwise) |
| `LedgerTests/CardGlassTests.swift` | Worst-glass contrast derived from `inkFaint` and `MBCardGlass` strengths; changing ink or frost moves the result |
| `native/tools/ci/background-contrast.py` | Hard-codes ground 0x0B0A09, soft and faint ink; must be edited by hand; no workflow line calling it was found |
| `MBBackgroundDim` / `MBGlassTintTable` | Dim strengths measured against current ground and inks; re-measure |
| Wallpapers | An opaque phone ground would hide equipped (bought) backgrounds in phone apps: product decision |
| Screenshots / tours | `LedgerUITests/ScreenShots*.swift`, `AccessibilityAuditTests` (routes `app:*`), FilmTests per app: pictures change; no pixel-baseline comparison seen |

## Brief items by status
| App | E | D | N |
|---|---|---|---|
| Bank | 6 | 1 | 3 |
| Insurance | 5 | 0 | 3 |
| Invest | 9 | 0 | 2 |
| Luxury | 4 | 0 | 4 |
| Marketplace | 7 | 0 | 3 |
| AirStay | 4 | 1 | 6 |
| Rankings | 5 | 2 | 3 |
| Inbox | 9 | 1 | 0 |
| Profile | 6 | 3 | 0 |
| Settings | 4 | 2 | 3 |
| Admin | 6 | 1 | 3 |
| Goals | 6 | 1 | 4 |
| **Total** | 71 (20 part) | 12 (6 part) | 34 (3 part) |
