# Feature inventory (13 Dec 2026)

Read-only audit. Nothing was built or run. Checked by reading code on `origin/engine/player-company` (f00ca995) and by diffing each active branch against it. History read: all 3,714 commits, every version of `RELEASE_NOTES.md` (555 distinct bullets), `PLAN.md`, `MISSING.md`, the deleted `native/docs/*` and `native/design/polish/*`, `PLAYER_IS_COMPANY.md`, `OVERNIGHT_CHOICES.md`, `PARKED_FEATURES.md`.

Paths: `A:` is `native/App/Ledger/`, `E:` is `native/Engine/Sources/`, `S:` is `supabase/`.

Status words: OK (present and reachable), UNREACHABLE (code present, no route or button), DECIDED (removed on purpose, decision named), LOST (removed or broken without a decision), AT RISK (an active branch removes it, breaks it or collides with it), STALE (works, wording or tool left behind).

Parking (12 Dec late) was put on hold and then dropped on 12 Dec 23:11: the full game ships. So Luxury, Football, Expand abroad, Franchising, Auctions, AirStay, Exchange, Pitch, Energy, Lawsuits all stay. `PARKED_FEATURES.md` is an old map, not a to-do.

## 1. Lost or at risk (act on these)

1. UNREACHABLE: World (elections, stand and vote, donate, president's desk, off the books, Countries and People tabs). `A:Features/World/WorldApp.swift` is mounted only by `A:Features/Online/AdminApp.swift` (World tab) and `PhoneApp` has no world case. A normal player cannot vote or donate; News > Government is read-only. Since `c9f44f82` (3 Dec, R3-phone), from the 2 Dec plan line "World merged into the Admin app". Server elections (0010, 0011, 0059) still run. Do: owner decides whether players get World back (phone app or News tab entry) or admin-only is intended.
2. AT RISK: `engine/patch-ux3` and `engine/release-clean` collide. ux3 adds `A:Features/Phone/StartupFoundFlow.swift` and edits `StartupsYours.swift` and `FeatureToursVentures.swift`; release-clean deletes `StartupsYours`, `StartupsView`, `StartupFlows`, `StartupMarketView`, `StartupsShares`, the engine startup files and `PhoneApp.startups`. Decision 12 Dec 23:15 "Delete the old Startups app; pitch replaces it" makes the ux3 startup setup moot. Do: merge release-clean first, drop the Startups part of ux3 (keep buttons, Bank, Inbox, Insurance parts), or port the step-by-step look to `A:Features/Market/PitchBuilderSheet.swift`.
3. AT RISK: `engine/secure-rent` and `engine/secure-money` both carry the rent-clock migration (`0125_server_rent_clock.sql` and the same file renamed `0134_server_rent_clock.sql`). Merge secure-money only, or drop 0125, or the server applies it twice. Migration numbers in flight: 0119 secure-accounts, 0125 secure-rent, 0126 release-clean (retire Startups), 0127 patch-store, 0130 to 0136 secure-money. Apply order must follow the number.
4. LOST: Admin "Bots" tab is dead. `S:0115_retire_server_bots.sql` replaced `admin_bots`, `admin_bots_pause`, `admin_bots_count` with stubs, and no admin call exists for the 46 computer players (0111 to 0114). The 2 Dec ask was "bot controls (list, cash, actions, pause, count)". Do: add admin calls for computer players (list, pause, count) or remove the tab.
5. DECIDED but not in the decision file: gift codes. In-app gift code entry and the admin "make a gift code" screen were removed on 6 Dec for App Review (`81a11a6f`: `AdminGiftSections.swift` deleted, client RPCs removed). The Store row "Redeem a code" now opens Apple's offer-code sheet only (`A:Features/Store/StoreApp.swift:204`). Server code is still there (`S:0037_gift_codes.sql`, `0044_admin_app.sql admin_create_gift`, `tests/gift_codes.sql`). Do: owner confirms codes are dead for good, or Admin gets the maker back for promo use outside the app.
6. AT RISK (small, after patch-store): the old "Today's shelf" is replaced by Daily deals, Season picks, Item sets and Starter pack (`0127_store_deals.sql`, `E:Simulation/GoldDeals.swift`, decision 12 Dec "daily deals with a countdown"). Leftovers still talk about it: `A:Features/Store/BoxInfo.swift:31` (odds sheet), `A:Features/Online/AdminOtherSections.swift:105` ("Reset the shelf" tool, server `reset_shelf`), `AdminStoreSections.swift:21,22` ("Shelf rarities", "today's shelf" price group), `S:0035_store_admin.sql` `store_shelf`. Do: reword, point the admin tool at deals.
7. AT RISK: AirStay still runs on the generated place market (`E:Businesses/PlaceMarket.swift`, `PhoneAppActions.placeOffers`) with invented landlords, while the Marketplace Trade tab already lists buildings from players. Breaks "no special landlords" (F7) and "every feature has one home". Not lost; it is in the way. Do: owner picks one home for renting premises (AirStay as a skin over player listings, or remove it).
8. UNREACHABLE (dead code): `BankTransactionDetailScreen` (`A:Features/Phone/BankTransactions.swift:94`, no caller, so a statement row cannot open its detail), `BoardView` and `BoardLinkRow` (`A:Features/Companies/GroupBoards.swift`), `GroupRewardMenu`, `WorldStrip`. The last two are deleted by release-clean. Do: wire the bank detail to the statement rows or delete it.
9. LOST: sounds. The cue player exists (`MBSound`, 85 files call it) but no `.caf` file ships (`MISSING.md`: each ships after the owner approves it in the gallery). The app is silent. Do: owner approves the set.
10. LOST: the in-app link to the support page. `docs/support.html` exists (mailto only); `LedgerLinks` has terms and privacy but no support (`A:Features/Paywall/PaywallView.swift:146`), no Settings row. The pages are served from `ledger.vitoma.no`; no workflow in the repo deploys `docs/`. Do: add the link and confirm the site has all three pages.
11. NOT CONFIRMED by the owner (`OVERNIGHT_CHOICES.md` lists them "to confirm"): no financing or leasing of machines (cash only), no dealer financing, loans only secured on buildings and machines at 70 percent. Raises the minimum to open a business.
12. CONFLICT in decisions: 9 Dec "Online only. No offline mode." against 12 Dec 23:15 "solo play works without Apple sign-in". The code plays locally (local engine, `A:Core/Online/OnlineLink.swift`, write queue). Do: owner confirms solo play.
13. AT RISK (check after secure-accounts merges): Apple-only sign-in removes Google and guest accounts on purpose (12 Dec 23:15). The Apple gate (`A:Features/Online/AppleGate.swift`) wraps only Marketplace, Auctions, Rankings and Friends. Exchange, pitch backing, joint ventures, franchise applications, player groups and deal chat are not gated in the UI (not verified screen by screen); they will meet a server refusal. Do: put the gate card on each.
14. LOST WITH THE SUPPLIER STACK (decided, listed so nobody searches for them): friend discount 3 percent (`E:Businesses/FriendTies.swift`, no caller, release-clean deletes it); chain locations named after districts (`LocationNames.swift`, no caller since `eca73e24`, release-clean deletes it).
15. AT RISK (paper): release-clean deletes `PLAN.md`. Its section H (device screenshot findings 2 to 19, all unticked) and section G (the loop: rare customer visits, named manager on every decision, jackpot) were never closed. Parts exist (box drop and jackpot in `A:Features/Home/DayResultCard.swift`); rare customer visits and the named-manager character were not found. `MISSING.md` still lists open gaps (block list has no screen, accountant rating has no screen, 30 event paintings, sounds). Do: tag `archive/plan-md` before the delete or confirm the items are obsolete.

## 2. Store, boxes and money

| Feature | Status | Where | Note |
|---|---|---|---|
| Battle Pass free and Plus tracks | OK | `E:Simulation/Resources/Content/season/season_1..3.json`, `bonus_track.json`, `A:Features/Season/*`, Goals app Season tab, Store pass row | S3 has 66 rewards flagged free or premium; starts every player at tier 0 (`S:0080`, `0081`, `0090`) |
| Rotating event boxes (12 sets, 14 days) | OK | `E:.../Content/boxes/events.json` (12 sets, `rotationDays` 14), `A:Features/Store/StoreEvents.swift`, `S:0038`, `0041` | Basic, Premium, Elite per event; patch-store adds a next-event teaser row |
| Box opening animation, rarity glow, Open all | OK | `A:Features/Store/BoxStage.swift`, `BoxCinema.swift`, `LootReveal.swift` | glow takes the colour of the best prize |
| Box opening films (23 mp4) | UNREACHABLE on player-company, fixed by patch-store | `A:Resources/Content/art/box.*.open.mp4`; patch-store `BoxOpenFilm.swift` (e74cdbe1) | decision 13 Dec "connect the box-opening videos" |
| X-ray boxes Belgium and Netherlands | OK | `A:Features/Store/BoxView.swift`, `A:Core/Online/StoreSession.swift`, `S:0063_xray_boxes.sql`, `A:LedgerTests/XRayScanTests.swift` | paid boxes closed by device region |
| Odds sheet | OK | `A:Features/Store/BoxInfo.swift` (the i button) | see item 6 for stale shelf line |
| Redeem code | DECIDED (see item 5) | `A:Features/Store/StoreApp.swift:204` | Apple offer codes only |
| Admin: price editing with reset | OK | `A:Features/Online/AdminStoreSections.swift` AdminPricesSection, `S:0035`, `0044` | |
| Admin: purchase limits | OK | `AdminStoreSections.swift` AdminLimitsSection, `S:0039`, `0044` | |
| Admin: grants (gold, items, boxes) with reason | OK | `AdminGrantSection.swift`, `S:0044 admin_grant`, `0049` notices | |
| Admin: event rotation (force a set) | OK | `AdminOtherSections.swift` AdminEventsSection, `S:0044 admin_force_event` | |
| Admin: audit log | OK | `AdminOtherSections.swift` AdminLogSection | |
| Admin: test tools, View as free player, Rules, Queue | OK | `AdminApp.swift`, `AdminWorldSections.swift`, `FreePlayerSwitch` | |
| Admin: gift code creation | DECIDED (item 5) | removed 81a11a6f | |
| Admin: Bots | LOST (item 4) | `AdminBotsSection.swift` | |
| Admin: World | UNREACHABLE for players (item 1) | `AdminApp.swift` | |
| Admin app for admin accounts only | OK | `A:Features/Phone/PhoneApps.swift:188` (hidden unless `AdminAccess.isAdmin`), `PhoneAppScreen.swift:50` | |
| Today's shelf (daily cosmetics) | AT RISK, replaced by Daily deals in patch-store | `A:Features/Store/StoreFeatured.swift StoreShelfSection` | owner decision 12 Dec; items rule "never Battle Pass items" is kept via `StoreRotation.eligible` |
| Daily deals, bundles, starter pack, season picks | patch-store only | `E:Simulation/GoldDeals.swift`, `A:Features/Store/StoreFront.swift`, `S:0127` | not on player-company yet |
| Gold packs (real money) | OK | `E:.../Content/pricing/prices.json goldPacks`, `A:Features/Store/StoreApp.swift`, `S:functions/store-purchase` | no new Apple products, as decided |
| Gold for in-game money packs, free pack twice a day | OK | `prices.json moneyPacks`, `A:Core/GameStore+MoneyPacks.swift` | |
| Ledger Plus monthly and yearly | OK | `E:Simulation/Monetisation.swift LedgerProduct`, `A:Features/Store/ProPlans.swift` | plus flair and avatar perks in `PurchaseCatalog.swift` |
| Plus removes ads, opens the premium pass | OK | `Monetisation.swift isAdFree`, `A:Core/Ads/AdCoordinator.swift`, `SeasonModel.premiumOpen(plus:founder:)` | |
| Ledger Pro (once and yearly) | OK | `LedgerProduct.pro`, `.proYearly` | 3 save slots, no ads |
| Founder's Edition | OK | `LedgerProduct.founder`, `season_1.json founderEdition`, `PlanPerk.founderPass` | "Season 1 only" label |
| Save slots (careers) | OK | `A:Features/Phone/SaveSlotsView.swift` via route `.saves`; Store row "Save slots" | 1 free, 3 with Pro |
| Cloud save backups, restore | OK | `S:0084 save_backups`, `A:Core/GameStore.swift restoreBackup`, `A:Core/Online/AccountSync*` | |
| Rewarded ads (double the grant, free pack, pass) | OK | `A:Core/Ads/AdCoordinator.swift`, `AdMobProvider.swift`, `S:functions/admob-ssv` | off for Pro and Plus |
| One short ad a week after the weekly report | OK | `AdCoordinator.swift weeklyInterstitialDue`, `weekReportContinued` | |
| EU consent (UMP) | OK | `AdMobProvider.swift gatherConsent` | |
| Tracking prompt (ATT) once, first screen | OK | `AdMobProvider.swift:26`; secure-accounts only rewords the Info text | |

## 3. Accounts, online, social

| Feature | Status | Where | Note |
|---|---|---|---|
| Sign in with Apple | OK | `A:Features/Online/SignInButtons.swift`, `A:Core/Online/SupabaseAuth.swift` | secure-accounts makes it required for online (decided) |
| Google sign-in, guest online | DECIDED out (secure-accounts) | `SignInButtons.swift` `appleOnly` | 12 Dec 23:15 |
| App Attest | secure-accounts only | `A:Core/Online/AppAttestClient.swift`, `S:functions/attest`, `0119` | |
| Account deletion with Apple revoke | OK | `S:functions/apple-revoke`, `S:0053_apple_tokens.sql`, `0033_account_delete.sql`, `A:Core/Online/SupabaseOnlineService.swift` | deletes settle open deals first |
| Data export | OK | `A:Core/Online/OnlineSession.swift` (export) | |
| Friends | OK | `A:Features/Online/FriendsScreen.swift`, from Profile; friend race `S:0024` | |
| Player groups (create, rules, apply, leader accepts) | OK | `A:Features/Companies/PlayerGroupsScreen.swift`, `PlayerGroupPage.swift`, `PlayerGroupJoin.swift`, `S:0052`, `0057` | reached from Profile |
| Joint ventures | OK | `A:Features/Companies/JointVenture*.swift`, `S:0005`, `0028`, `0029` | owner's 12 Dec co-owned rules go in on the server (other branch) |
| Franchises | OK | `A:Features/Companies/FranchiseBrandsView.swift`, `CompanyFranchise.swift`, `PlayerDealsViews.swift`, `S:0054` | decision F11: stays |
| Auctions (gold and cash, holds) | OK | `A:Features/Store/AuctionsApp.swift`, Marketplace Auctions tab, `S:0007`, `0020`, `0048`, `0066` | server unlock gate is old (level 8); engine table was renumbered (`S:0116` follows) |
| Live stock exchange | OK | `A:Features/Market/MarketExchange.swift`, `MarketExchangeLive.swift`, `S:0006`, `0018`, `0060` | |
| Pitch and ventures (replaces Startups) | OK | `A:Features/Market/PitchBuilderSheet.swift`, `PitchPageView.swift`, `PitchBackSheet.swift`, `VenturePageView.swift` | patch-backers is another branch |
| Old Startups app | DECIDED out (23:15) | release-clean deletes it, `S:0126_retire_startups.sql` | item 2 for the ux3 clash |
| World and elections | UNREACHABLE (item 1) | `A:Features/World/*`, `S:0010`, `0011`, `0059` | |
| Rankings (net worth, trading result) | OK | `A:Features/Phone/RankingsApp.swift`, `PhoneTab.board` | Apple gate in secure-accounts |
| Reviews and competitors in your trade and city | OK | `A:Features/Phone/CompetitionApp.swift`, `PhoneTab.reviews` | |
| News (World, Players, Government, Weather) | OK | `A:Features/Phone/NewsView.swift` inside the Inbox app | Government is read-only |
| Deal chat threads | OK | `A:Features/Online/DealChatHost.swift`, `S:0070`, `0082` | |
| Player marketplace (goods, equipment, buildings, plots, businesses) | OK | `A:Features/MarketTrade/*`, `A:Features/Phone/MarketplaceApp.swift`, `S:0098` to `0118` | |
| Computer players (46) | OK | `S:0111` to `0114`, `E:Simulation` planner | no admin control (item 4) |
| Block list | LOST (known gap) | client call only (`MISSING.md`) | no screen |
| Push alerts, reminders | OK | `A:Core/PushAlerts.swift`, `Reminders.swift`, `S:0025_device_tokens.sql`, `functions/send-push` | |
| Offline or solo play | OK, decision conflict (item 12) | local engine | |
| Privacy and terms links | OK | `LedgerLinks` used in Store, Plans, `A:Features/Online/TermsView.swift`; `docs/privacy.html`, `terms.html` | |
| Support page | item 10 | `docs/support.html` | no in-app link |

## 4. Game systems

| Feature | Status | Where | Note |
|---|---|---|---|
| Daily missions, weekly, monthly | OK | `E:.../season/mission_pool.json`, `A:Core/GameStore+Missions.swift`, Goals app | startup missions go with release-clean (intended) |
| Goals, level ladder, login streak | OK | `A:Features/Goals/GoalsApp.swift`, `A:Features/Home/LevelLadder.swift`, `A:Core/ProfileStreak.swift` | |
| Trophies | OK | `E:Events/Trophies*.swift`, `A:Features/Profile/TrophyShowcase.swift` | wardrobe moves them onto the shelf |
| Collections (artifact sets with rewards) | OK, moves in patch-wardrobe | `A:Features/Store/CollectionCards.swift`, `CabinetView.swift` | wardrobe: `Profile/CollectionCards.swift`, `ProfileShelf.swift` |
| Luxury showroom and vault | OK | `A:Features/Phone/Luxury*.swift`, `E:Businesses/Luxury.swift` | |
| AirStay | OK, in the way (item 7) | `A:Features/Phone/AirStayApp.swift` | |
| Football club | OK | `A:Features/Companies/CompanyClub.swift`, `E:Businesses/FootballModel.swift` | |
| Expand abroad | OK | `A:Features/Phone/ExpandAbroadView.swift`, `E:Businesses/Abroad.swift`, decision F5 | |
| Insurance app | OK, grows in patch-ux3 | `A:Features/Phone/AtlasApp.swift`; ux3 moves company cover and cyber into `AtlasProtection.swift`, `AtlasCyberCard.swift` | decided 12 Dec |
| Loans and Tax tab | OK | `A:Features/Phone/BankLoanApply.swift`, `BankTaxTab.swift`, `A:Features/Reports/TaxViews.swift` | one loan book, one income tax (decided) |
| Bank per company accounts, BankChooser | DECIDED out | ux3 removes `BankChooser` | "Bank opens directly on the account" |
| Weekly report | OK | `A:Features/Reports/RecapScreen.swift`, `DayReportScreen.swift` | last day of week shows it |
| Morning briefing | OK | manager briefing messages `E:Businesses/ManagerMeetings.swift`; `A:Features/Home/WelcomeBack.swift` | |
| Daily close / day report | OK | `A:Features/Reports/DayReportScreen.swift`, `DayResultCard.swift` | |
| Next day film (4 seasons) | OK | `A:Features/NextDay/*`, `A:Resources/NextDay/next-day-{spring,summer,autumn,winter}.mp4` | |
| Annual report and group quarterly review | OK | `A:Features/Reports/AnnualReportBook.swift`, `A:Features/Stats/GroupReviewPopup.swift` | |
| Inbox, decisions, notebook (Desk) | OK | `A:Features/Inbox/*`, `A:Features/Home/Decision*.swift`, `A:Features/Phone/DeskApp.swift` | |
| Build tab (plots, buildings, factories, farms) | OK | `A:Features/Build/*` | replaces Companies (decided) |
| Chains as one business | OK | `E:` stage 3 | district names lost (item 14) |
| Supplier stack, rivals, rival buyouts, TechPro store, sales desk, key accounts, formula sell-back | DECIDED out | stage 4b, `OVERNIGHT_CHOICES.md` | release notes say so |
| Company bank accounts, company loans, board and director levels, per-company tax and bankruptcy | DECIDED out | `PLAYER_IS_COMPANY.md` | |
| VAT | DECIDED out | `e4c8a787` (16 Nov) | |
| Difficulty modes, retries, sandbox | DECIDED out | 9 Nov plan, secure-money turns sandbox off | |

## 5. Look and wardrobe

| Feature | Status | Where | Note |
|---|---|---|---|
| Profile and company backdrops in two groups | OK | `E:Simulation/SeasonRewards.swift:66` ("Profile backdrop", "Company backdrop"), `S:0045`, `0051` | kept by wardrobe |
| Avatar faces (4 per skin), skin, hair, outfits, flair | OK | `A:Features/Cosmetics/Avatar*.swift`; wardrobe `WardrobeYouPart.swift`, `WardrobeSummary.swift` | |
| Worker uniforms | OK | `E:Businesses/Uniforms.swift`, `Resources/uniforms.json` | |
| Company logos and banners | OK, moves | R: `A:Features/Companies/CompanyCustomise.swift`; wardrobe: `WardrobeBusinessPart.swift` (name, colour, icon, logo, banner, rename, share card) | CompanyCustomise, CustomiseView, SkinEquipView, CabinetView, LookTile are deleted by wardrobe with replacements |
| Cabinet becomes trophy shelf | patch-wardrobe | `Profile/ProfileShelf.swift` keeps gift to friend, use on card, use for a company | |
| Backgrounds dim with solid cards | patch-wardrobe | contrast test 4.5:1 | |

## 6. Branch check (what each active branch changes)

| Branch | Verdict |
|---|---|
| `engine/patch-store` | Replaces Today's shelf and adds deals; connects box films. Leftover wording (item 6). No feature lost. |
| `engine/patch-wardrobe` | Deletes 5 files (Cabinet, Customise, SkinEquip, LookTile, CompanyCustomise); every function found in the new Wardrobe or Profile shelf. Nothing lost. |
| `engine/patch-ux3` | Removes BankChooser, company Security card and Coverage screen (moved to Insurance app), FoundStartupSheet (replaced by StartupFoundFlow). Clash with release-clean (item 2). |
| `engine/patch-regress` | Marketplace pictures, one switch list, header fixes. Nothing lost. |
| `engine/patch-motion` | Count-up and fade only. Nothing lost. Based 17 commits back. |
| `engine/release-clean` | Deletes the Startups app, dead code (FriendTies, LocationNames, WorldStrip, GroupRewardMenu, rival price reaction, rival buy proposals), world and startup pictures, 5 stage plans and `PLAN.md`. Items 2, 14, 15. |
| `engine/secure-money` | Adds only (server money ledger, rent clock, trust, hardening). Contains secure-rent (item 3). Nothing lost. |
| `engine/secure-accounts` | Apple-only online, App Attest, tracking text. Item 13. |
| `engine/secure-rent` | Contained in secure-money. |
| `engine/stage10-balance` | Balance numbers only. |

## 7. Not found in history as a request that still needs a home

Old ideas never built (from `UPDATE_ROADMAP.md`, ideas only): playable casino, politics, garage and racing, media empire, family and legacy, live city. Planned 30 event paintings (`moment.*`) were never generated. Both are open on purpose.
