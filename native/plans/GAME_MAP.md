# Ledger game map

Read this file first, before any work. Then read `OWNER_REQUESTS.md`.
Checked against code on `engine/player-company` (013e4a93), 13 Dec 2026.
Paths: `A:` is `native/App/Ledger/`, `E:` is `native/Engine/Sources/`, `S:` is `supabase/`.
Words in brackets like [plan] mean "owner decided it, the code may not match yet". Section 8 lists the mismatches.

## 1. The game in five lines

1. The player is the company: one account, one owner of every building, machine, vehicle and stock, one employer, one loan book, one tax bill.
2. Found a business (a label for premises, staff, equipment and customers), sell to the simulated town, discuss contracts, hire people.
3. Grow chains (one business, several buildings), build, trade with other players, then franchise, pitch ventures and invest.
4. Become a millionaire, then spend it (Luxury, football club, gold looks).
5. Online only, signed in with Apple, one wallet held on the server. Every other trader is a player (real or computer).

## 2. Navigation, exactly as in the code

### Bottom bar (`A:Features/Root/RootView.swift`, `AppTab` in `A:Core/GameStore.swift`)
Order: Map, Group, round Home button, Phone, Store.
The round middle button is Home on inner screens and Next day only on Home.

| Tab | Opens at level | Contains |
|---|---|---|
| Map | 1 | A drawn city map of what you own in each district, or the same as a list (`A:Features/Build`). Buy land, Rent a place (the AirStay rent offers, signed in AirStay), builder crew. Own pages for the plot (build, let out, sell), design, who builds, building site, finished building (rent, use, extend, sell). Land, blueprint and contract looks. Sizes in metres, building stages with dates, and rent, costs and payback for each building type. Tapping your house, or My home, opens the house screen (rooms and decorating, garage and driveway, gallery, wine cellar, collections, renovations, building a home, let, sell, visitors and guest book); a short list when there are several. City people: tap a passer-by or Who lives here on a place for their day; a company's Customers page shows Regulars; a worker in Team shows where they live; a home rented to the town lets you choose the tenant. On the map and in its listing a company wears its chosen building look, a house you renovate looks worn or in work, your own vans and residents are on the streets (still when the phone is in low power or hot), another player's place says how many fit, plot size, rough value and any record it holds, and an unused place published for rent opens its AirStay listing. Free city buildings open in AirStay under the same place ids. The page: one search line with a sheet (To rent, To buy, Mine, Jobs, Vans, five ground colours), a list, My places (your companies, My home, Rent a place, Buy land, News near you) and More (your property, landmarks, built together, streets, city offers, events, records, founders wall, feedback). |
| Map | 1 | A drawn city map of what you own in each district, or the same as a list (`A:Features/Build`). Buy land, Rent a place (the AirStay rent offers, signed in AirStay), builder crew. Own pages for the plot (build, let out, sell), design, who builds, building site, finished building (rent, use, extend, sell). Land, blueprint and contract looks. Sizes in metres, building stages with dates, and rent, costs and payback for each building type. Tapping your house, or My home, opens the house screen (rooms and decorating, garage and driveway, gallery, wine cellar, collections, renovations, building a home, let, sell, visitors and guest book); a short list when there are several. Area rules act through the systems that already decide (`E:Property/City/Life/Area*`, `E:Simulation/CityAreaView`, `CityAreaLife`): evening crowds, streets that grow, rising streets, bridge, station and roadworks change shop customers; factory noise and smoke change building values; flood and break-ins change building premiums, company cover and storm damage; the area sets the mortgage deposit; soil, forest, stone, oil and fishing change farm output, with a paid survey; reputation gives better applicants and quicker permits; players vote a street of the month on the server. Three why lines on each place card; layers Customers, Prices, Noise and Free in green and red. Screens for measures, survey and the vote wait for mockup approval (sheet areas-layers). |
| Group | 7 | Your businesses as one group: Overview, Work, People tabs; Boardroom and Owners per entity; plus button "Add to group": New company, Buy a company (a franchise is chosen while starting a company) (`A:Features/Group/Group*`). |
| Home | 1 | See below. |
| Phone | 1 | The app launcher (`A:Features/Phone/PhoneHome.swift`) and every phone app. |
| Store | 2 | Parts: Featured, Boxes, Gold, Cosmetics, Plans (`StorePart`, `A:Features/Store/StoreApp.swift`). Under the header a shelf row jumps to Cards, Outfits, Backdrops, Boxes, Gold, Season, Plans (`StoreAisle`). |

Locked tabs show a lock screen with "Unlocks at level N". There is no Companies tab any more: Map (raw value `build`) replaced it; businesses live on Home.

### Home (`A:Features/Home/HomeView.swift`, `HomeCards.swift`)
- Top bar: avatar, name, level and date (opens Profile), look button, bell (opens Inbox, red dot when something is unread). Gold is in Store; feedback is in Settings.
- Balance card: net worth; tap opens Profile > Records.
- Four round buttons: Bank, Invest, Goals (badge when a reward is ready), More (opens the Phone tab). Goals is not a phone app: two pages (Missions: level, today, this week, streak, first steps, level ladder; Battle Pass: season track, next reward, claim, buying the pass) open from this button, the first-steps card and the "season" link.
- Header: face with level ring (Profile), name and level, gold (gold shop), bell (number = what waits for an answer). Date, one headline about the week and "See results" (Results page: 7 days, month, year, best, net worth). The debt card replaces the headline. Slim bank card (net worth, bank). Bank, Invest, Goals, More (Change look, Records, Feedback, All apps).
- "Your companies" (last 7 days, Start a business, up to four banners, See all), store deal row, Today (today's result against the day before, money in and out, Day report again, deliveries, weather, team note, one city change), Goals (next goal with Collect, season step). The order is fixed; Home cannot be rearranged.
- The day report is one short page (why, figure, one row per company, one next step) with "The whole day" behind it (week, every money line, rivals, news). Choices and offers are full pages after it; an unanswered offer also stands in the Inbox.
- Next day (round button and bar), decisions popup, day report (headline with its proven cause and a button to that page, payoff stamp, profit, last seven days, reasons, one next step). There are no weekly, monthly or yearly report popups; the period figures live in Bank statements and Stats.
- Opening a business gives its pages: Overview, Work, Team, Results, Manage, Sales, Marketing, Customers, Market, Setup, Growth and trade pages Plant, Fish, Club (`CompanySection`).

After an app update, What's new opens once over Home (up to 5 pages, before other pop-ups).

Start menu (`A:Features/Start/StartView.swift`, `StartMenu.swift`): shows when the app is opened fresh, on the loading city. Away card (only when something happened; sources in `ServerAwaySource`, ordering in `E:OnlineLogic/AwayMapping.swift`; waiting first, then money, three lines and "N more"), player card, Continue, What's new, Settings, New game. Without a save: Start and Settings. It never shows on return from the background; a link or notification opens its page directly. Pop-ups, events and tours wait until Continue.

### Phone apps (`PhoneApp` in `A:Features/Phone/PhoneApps.swift`, 13 cases, 12 on the grid: the `goals` case is the route to the Goals screens, which open from Home and have no tile)
Launcher sections: Money, Invest, Shops, Competition, Daily, You.

| App | Section | One line |
|---|---|---|
| Bank | Money | The one account. Tabs: Account, Loans, Tax, Statements. Opens on the account. |
| Insurance (atlas) | Money | One page for one company at a time (picker in the header): what is covered, price a week, open claims (Sent, Checked, Approved, Paid over 7 to 14 days), then Fire and damage, Theft, Staff injury, Vehicles (with vehicles), Customer claims, Lost income, Online attacks as the trade needs them, the rest under More covers with why they do not apply; insured amount (three levels), own share, yearly renewal with a 14 day reminder, alarms; insurer, law firm and cyber below. Claims button: every payout. The one home for insurance. Level 1. |
| Invest (market) | Invest | Tabs: Portfolio (with Overview), Exchange (with Prices and Players), Orders. Pitch and ventures live here. Level 1. |
| Luxury | Invest | Showroom and vault: cars, art, yachts, homes. Level 22. |
| Marketplace | Shops | Player to player. Sections: Browse, Auctions, Deals, Sell, My listings. Browse is one search bar plus category chips (Machines, Vehicles, Places, Businesses, Luxury) over every listing, your own tagged Your listing; the government shop is one In stock card with a quantity picker. Level 1 (Auctions level 3). Homes category: ready built, from players (price, offers, bidding round or auction, private sale), plots for a home, run-down homes; your own home sale is in My listings. |
| AirStay | Shops | Rent out rooms and homes to guests. Level 1. The one place to rent and let, homes included (players and the game's own tenants). |
| Rankings | Competition | Tabs: Board (net worth, trading result), Reviews (your companies as rows with a verdict, and what customers say about the one you pick). Level 9. |
| Inbox | Daily | Tabs: Inbox (overview of what waits, filters Needs you (opens first), People, Money, All, Handled, kind chips) and News (World, Players, Government, Weather). News > World links to your country's economy (the country page; entry `countryPageEntry`, the map header chip will call the same). |
| Profile | You | Tabs Profile and Records. Cards: face, name and level; account figures, level and plan; trophy shelf; Collection (owned Luxury items, also shown to other players through the profile look code); Friends and Player groups; Wardrobe, who can see my profile, Settings. |
| Settings | You | Spending confirmations, reminders and alerts, sound and motion, tutorial replay, What's new (every update and its features), account and sign out, terms and privacy, acknowledgements. |
| Admin | You | Hidden unless the account is an admin. Overview also shows daily and weekly players, retention, where new players stop, economy, gold and purchases by item (`admin_health`, 0421), activity in the newer systems (`admin_activity`, 0422). Reports also has one row listing accounts whose growth reached the limit on 3 or more of the last 7 days (`admin_growth_ceiling`, 0419). Tabs: Overview, Prices, Limits, Grant, Events, Test tools, Rules, Queue, Bots, World, Log, City, Town, Map, Tax, Reports. |

Tabs inside apps are `PhoneTab`: Buy (Marketplace Browse, Deals, Sell, My listings) and Auctions (Marketplace), Board and Reviews (Rankings), Inbox and News (Inbox). `PhoneLink(key:)` maps the old keys "news", "competition", "auctions", "season" to these.

### Where the shared screens live
- Profile: avatar on Home, or Phone > You > Profile.
- Wardrobe: Profile > Wardrobe. Parts: You, App, Businesses, Settings (`A:Features/Wardrobe/Wardrobe*`). The Store only sells and links there.
- Company look: the brush on a company page, or Wardrobe > Businesses: Colour, Logo, Banner, Name and sign, Where it shows (`A:Features/Wardrobe/WardrobeBusinessPart`, `CompanyLookStudio`).
- Settings: Phone > You > Settings. Sounds and haptics are in Settings and in Wardrobe > Settings (the same controls).
- Inbox: bell on Home, or Phone > Daily.
- Bank: Home button, or Phone > Money.
- Trophies: Profile (`NavRoute.trophies`).
- Hiring: inside a business (Team), `hire` and `hireTalk` routes.
- World (elections, donate, president): Admin app only [plan: stays admin-only].
- Country economy page: News > World link and Market; the Map header country chip is its planned home.
- Trade between countries: each farm or factory good has the choice Home market or Best price, also abroad (Factory screen and the sell sheet).

## 3. Every feature, its ONE home, engine, server, level

Levels come from `FeatureUnlocks.table` (`E:Businesses/Unlocks.swift`). Level 1 = open at start (`startingFeatures`): Invest, Exchange, Ventures, Suppliers, Phone, Marketing, Managers, Insurance, Marketplace, AirStay. "-" = no gate. Levels 2 to 5 each open one thing, then 7, 9, 11, 14, 16 to 19, 21 and 22.

| Feature | Home (screen folder) | Engine source | Server | Level |
|---|---|---|---|---|
| Found a business, trades (72) | Home > Start a business, also at first run (guided by the tutorial); `A:Features/Founding`; steps trade, trade page, place, sign and colour, what you open with, money and signature | `E:Businesses` (CompanySetup, trades.json, now 91 trades), `E:Simulation/StartChoices*`, `E:Simulation/TradeSupply*` | player_accounts, save_blobs, start_city_supply, hold_start_choices | 1 |
| Run a business (sales, prices, products, customers, marketing) | `A:Features/Company/BusinessLocationsSection.swift` `A:Features/Company/BusinessPlacePage.swift` `A:Features/Company/CarDealerBrand.swift` `A:Features/Company/CarDealerSection.swift` `A:Features/Company/CompanyCloseForGood.swift` `A:Features/Company/CompanyClub.swift` `A:Features/Company/CompanyComplaints.swift` `A:Features/Company/CompanyCostsCard.swift` `A:Features/Company/CompanyCustomers.swift` `A:Features/Company/CompanyDashboard.swift` `A:Features/Company/CompanyDetailView.swift` `A:Features/Company/CompanyDiscountCard.swift` `A:Features/Company/CompanyEnergy.swift` `A:Features/Company/CompanyEquipment.swift` `A:Features/Company/CompanyHeaderBand.swift` `A:Features/Company/CompanyInventorySection.swift` `A:Features/Company/CompanyManagement.swift` `A:Features/Company/CompanyOfferedItems.swift` `A:Features/Company/CompanyOperations.swift` `A:Features/Company/CompanyOperationsSheets.swift` `A:Features/Company/CompanyOwnership.swift` `A:Features/Company/CompanyPageSummary.swift` `A:Features/Company/CompanyPerformance.swift` `A:Features/Company/CompanyProjects.swift` `A:Features/Company/CompanyProperties.swift` `A:Features/Company/CompanyPublic.swift` `A:Features/Company/CompanyRename.swift` `A:Features/Company/CompanySaleSection.swift` `A:Features/Company/CompanySales.swift` `A:Features/Company/CompanySectionScreen.swift` `A:Features/Company/CompanySellSheet.swift` `A:Features/Company/CompanySettings.swift` `A:Features/Company/CompanySettingsScreen.swift` `A:Features/Company/CompanySetupScreen.swift` `A:Features/Company/CompanySoftware.swift` `A:Features/Company/DealerAddonsView.swift` `A:Features/Company/DividendPolicySheet.swift` `A:Features/Company/DocumentSignSheet.swift` `A:Features/Company/EntityAbroad.swift` `A:Features/Company/EntityExpansion.swift` `A:Features/Company/EquipmentDetailScreen.swift` `A:Features/Company/EquipmentKit.swift` `A:Features/Company/GivingView.swift` `A:Features/Company/GrowthBrandResearch.swift` `A:Features/Company/ItemPriceControls.swift` `A:Features/Company/ItemPricePages.swift` `A:Features/Company/ItemPriceSheet.swift` `A:Features/Marketing` `A:Features/Company/NewItemSheet.swift` `A:Features/Company/PaperSignSheet.swift` `A:Features/Company/ProjectTimelineViews.swift` `A:Features/Company/ProjectsTabs.swift` `A:Features/Company/PromiseMaker.swift` `A:Features/Company/UsedCarPageView.swift` `A:Features/Company/UsedCarYardView.swift` `A:Features/Company/VehiclePhotos.swift` `A:Features/Contracts` `A:Features/Franchise` `A:Features/Group` `A:Features/JointVentures` `A:Features/Marketplace/PlayerDealsViews.swift` `A:Features/PlayerGroups` `A:Features/Staff` `A:Features/Suppliers` | `E:Businesses`, `E:Simulation` | - | 1 |
| Set prices and marketing | Business > Sales: price sheet (people react, what is in a price, all prices); marketing through agencies (`A:Features/Marketing`): game-run, your own mktg company and other players' agencies (`A:Core/Online/AgencyOrdersService`, `supabase/migrations/0290`, `0291`) | `E:Simulation/PriceCrowd`, `E:Businesses/Agencies`, `E:Simulation/AgencyActions` | none | 1 |
| City services: jobs on buildings, offers between companies, standing deals, service streets, estate agents | Company > Manage > Jobs and offers; Map job pins and job card; Inbox cards; home sale > Use an estate agent (mockup m1 service-jobs); route `cityServices`; `A:Features/Services`, `A:Core/Online/CityServicesOnline.swift` | `E:Property/City/Life`, `E:Simulation/CityServicesReads`, `E:Businesses/CityWork` | 0320, 0321 (city_service_*, city_agent_*) | - |
| Set prices and marketing | Business > Sales: price sheet (people react, what is in a price, all prices); marketing through agencies (`A:Features/Marketing`) | `E:Simulation/PriceCrowd`, `E:Businesses/Agencies`, `E:Simulation/AgencyActions` | none | 1 |
| Suppliers: one supplier per business and good at the seller's own price, capacity and promised numbers, own farm or factory, group buying | Business > Manage > Suppliers (CompanySuppliers), pick list with Choose; `A:Features/Suppliers/Supplier*`, `A:Features/Suppliers/CompanySuppliers.swift` | `E:Businesses/Supplier*`, `E:Simulation/Supplier*` | none yet (stage 4: contract offers between players) | 1 |
| Hiring, staff, wages | Business > Team; `A:Features/Staff/Hire*` | `E:Employees`, `E:Businesses/Hiring*` | - | 1 |
| Shared job market per town (roles wanted by many players cost more; a place far from homes and without a tram stop costs more to staff); owner's town tools (next town, new street, tram stop, park, town tax, all logged) | Hiring pages; Admin | `E:Businesses/JobMarket.swift`, `E:Simulation/CityJobs.swift`, `A:Core/Online/CityWorkService.swift` | city_staff_posts, city_additions, city_shop_tax, 0355 | 1 |
| Managers | Business > Manage; `A:Features/Staff/ManagerHire` | `E:Businesses/Manager*` | - | 1 |
| Contracts and tenders (discussions) | Business > Sales; `ContractDiscussionView`, `TenderBidSheet` | `E:Businesses/ContractTalk`, `JobContracts`, `Negotiation` | - | 1 |
| Payment contracts (buy by signature): land, contractor building and upgrades, premises (seller contract or bank mortgage), franchise fee, expanding abroad. Contract on paper, signature pad, box-per-day payment page, late and frozen | From Buy land, Who builds it (new and extend), Add a location, founding with Buy, franchise start and Expand abroad; running contracts in Bank > Loans and on the plot, building, project and business; `A:Features/Contracts/Contract*` (not `CompanyContracts`), `A:Design/Components/MBSignaturePad.swift` | `E:Simulation/PaymentContract*`, `E:GameCore/State/PaymentContract.swift` | - | as the thing bought |
| Decisions, events, news | Home popup, Inbox; `A:Features/Decisions/DecisionCards.swift` `A:Features/Decisions/DecisionPanel.swift` `A:Features/Decisions/DecisionPopup.swift` `A:Features/Goals/LevelLadder.swift` `A:Features/Goals/LevelLock.swift` `A:Features/Home`, `Inbox` | `E:Events` | live_feed, player_events | 1 |
| Your own building floor by floor: each floor shop, office or flats; your business moves in and pays the building, players rent it through AirStay (deposit, three missed payments), town tenants, or empty; divide the street floor or join next door; rebuild bigger (8 weeks notice, 20 weeks plus 5 a floor); style of the country, architect styles from the company look | Map > your building > Open the building; rented floors and offers in AirStay; `A:Features/Build/Building*Page`, `OwnBuildingModel`, `A:Features/AirStay/AirStayFloors` | `E:Property/BuildingFloors.swift`, `E:Simulation/BuildingFloorActions.swift` | `0345`, `0346`; RPCs building_* | 1 |
| Map: plots, construction, buildings, letting empty land | Map tab; `A:Features/Build`; choosing a city is one page (`A:Features/Build/CitiesPage.swift`), used by the map title and founding | `E:Property`, `E:Simulation/Build*`, `E:Simulation` plot letting and property map | player_holdings | 1 |
| Map: plots, construction, buildings, letting empty land | Map tab; `A:Features/Build` | `E:Property`, `E:Simulation/Build*`, `E:Simulation` plot letting and property map | player_holdings | 1 |
| Company page: Today (one sentence, one main button, last 7 days), Manage, Results, More (switch company, grow, settings, feedback) | A company card from Home or Group; `A:Features/Company/{CompanyDetailView,CompanyToday,CompanySettingsScreen}` | `E:Simulation/CompanyTodayReads` | - | - |
| Factories, farms, production chains, stock, warehouse | Map > building, or the company page (Today) for a farm or factory company, which earns only from what its lines make and sell; `ProductionSection`, `StockSection`, `CompanyProductionCard`; the Sales tab of those two shows their goods and lowest selling price (`CompanyGoodSalesSection`) | `E:Production` | - | 16 (big trades) |
| Building together: shopping centre with anchor, joint build (land, builder, lender), old landmarks, pop-up places | Map place panel, Map tab "Built together", a company's Places page; `A:Features/Build/{CentrePages,VenturePages,SharedPlacePanel,SharedBuild*}`, `A:Core/Online/SharedBuildService` | `E:Property/City/Life/Together*`, `E:Simulation/CityCentreTenancy` (a rented centre shop is the business's place; its pull is part of the one customer footfall) | `0300`-`0305`, `0350` | 1 |
| Factories, farms, production chains, stock, warehouse | Map > building, or the company page (Today) for a farm or factory company, which earns only from what its lines make and sell; `ProductionSection`, `StockSection`, `CompanyProductionCard` | `E:Production` | - | 16 (big trades) |
| Deliveries, import warehouse, weekly supply deals between players (screens await the deliveries mockup) | Company > Suppliers; Map > your harbour warehouse | `E:Simulation/DeliveryReads`, `E:Businesses/DeliveryRules`, `A:Core/Online/GoodsDealsService` | goods_deals, warehouse_spaces, warehouse_tenants (0350) | - |
| Traffic, jams, road money, road projects, taking a plot, lawsuits | Map > Traffic layer > jam notice and Road works; Admin > Roads; `A:Features/Roads`, `A:Features/Admin/AdminRoadsSection`, `A:Core/Online/RoadService` | `E:Businesses/TrafficRules`, `E:Simulation/TrafficReads` | road_trips, road_rooms, road_state, road_start (0385, 0386) | - |
| More businesses | Home > Start a business | `E:Businesses/Gates` | - | 5 |
| Chains (more locations) | Business > Locations; `BusinessLocationsSection`, `A:Features/Company/OpenStoreFlow.swift` | `E:Businesses/BusinessLocations` `E:Businesses/Stores` `E:Businesses/StorePlans` | - | 6 |
| Group view, boardroom, owners | Group tab | `E:Businesses/CoOwnership`, `CapTable`, `BoardMeetings` | treasuries, venture_meetings | 7 |
| Group chain (own farm, factory, shops supply each other; gaps and three ways to close them) | Group > Chain | `E:Simulation/GroupChain`, `A:Features/Group/GroupChain` | | 8 |
| Head office and directors (seats past 10 companies, own or rented office) | Group > Head office, the big-group cost card | `E:Businesses/Headquarters`, `E:Simulation/GroupOffice`, `E:LateGame/Directors`, `A:Features/Group/GroupHeadOffice` | | 8 |
| Goals for the year | Group > Goals for the year | `E:Simulation/GroupYearGoals`, `A:Features/Group/GroupGoals` | | 8 |
| Marketplace (machines, buildings, plots and whole businesses, the one place to sell a business; goods sell through Suppliers; renting out is in AirStay) | Phone > Marketplace; `A:Features/Marketplace` | `E:PlayerMarket` | player_market_listings, _trades, _leases, _rules; RPCs player_market_browse, _create, _buy, _withdraw, _start_lease, _pay_rent, _evict | 1 |
| Computer players | no screen (they look like players) | `E:ComputerPlayers`, `E:Simulation/ComputerPlayer*` | computer_players, computer_player_* (private) | - |
| Average price now (places, buildings, rents, businesses, card resale) | "Market price right now", one card `A:Features/Marketplace/MarketStrip.swift` (reads in `MarketStripPlaces.swift`): city place page, AirStay listing, Sell company, listing price step, property sale page, auction page; too few local sales widens to the country and says so; city prices and rents follow area demand | `E:Simulation/CityMapReads` | `0340`, `0341`; place_market, company_price, property_market, listing_market, auction_market | - |
| Auctions (gold, cash) | Marketplace > Auctions; `A:Features/Auctions/AuctionsApp.swift` | `E:Simulation/AuctionRules` | auctions, auction_bids | 3 |
| Report and block another player's text (exchange, map place, shopping centre and unit, pop-up, funding, rent and sale listing, warehouse, venture, player group, franchise offer, estate agent) | "Report or block" on that page; `A:Features/Friends/AuthorSafety.swift` | server only | reports, blocks; report_author, block_author (0465) | 1 |
| Box and look-trading rules by App Store country | Admin > Launch > Countries; `A:Features/Admin/AdminStorefrontSection.swift` | `E:Simulation/StorefrontRules` | storefront_rules (0466) | admin |
| Looks for gold (clothes, hair, bank cards, backdrops, flair and building styles bought in the Store, won in boxes or bought from a player; fixed price or auction; 5 percent fee that leaves the game; earned looks stay with the player) | Marketplace > Browse > Looks, Sell, My listings and Auctions; Sell in Marketplace on the look's own page; `A:Features/Marketplace/LookMarketModel.swift` `A:Features/Marketplace/LookMarketViews.swift` `A:Features/Marketplace/LookSellPage.swift` `A:Features/Marketplace/LookListingPage.swift` `A:Core/Online/LookMarketService.swift` | `E:Simulation/LookTrade` | look_listings, look_bids, look_sales (0375); RPCs look_market, look_price, look_list, look_cancel, look_buy, look_bid | 3 |
| AirStay | Phone > AirStay; its rent offers are also listed in Map > Rent a place, and a whole building is let from Map > building > Rent | `E:Businesses/PlaceMarket` | market_listings | 1 |
| Franchising | Business > Growth; starting a company; `FranchiseBrandsView`, brand page `BrandPage` (brand against own name, what the brand decides) | `E:Businesses/Franchis*` | franchise_listings, franchise_applications | 18 |
| Joint ventures | Group; `A:Features/JointVentures/JointVenture*` | `E:Events/JointVenture*` | ventures, venture_partners, venture_votes | 19 |
| Pitch and ventures (replaces Startups) | Phone > Invest; `A:Features/Ventures/Pitch*`, `Venture*` | `E:Ventures` | ventures, venture_items, venture_payouts | 1 |
| Stock exchange, funds, prices | Phone > Invest | `E:Investments`, `E:Businesses/Exchange*` | exchange_* | 1 |
| Bank, loans, tax | Phone > Bank; `Bank*`, `A:Features/Reports/TaxViews.swift` | `E:Finance`, `E:Simulation/Bank*` | settlements, treasuries | 1 |
| Insurance | Phone > Insurance; `Atlas*` | `E:Businesses/Cover`, `E:Businesses/Accidents`, `E:Businesses/Claims`, `E:Property/PropertyInsurance`, `E:Businesses/Cyber`, `E:Simulation/CoverRenewal` | - | 1 |
| Rankings, reviews | Phone > Rankings; `RankingsApp`, `CompetitionApp`, `A:Features/Rankings/FriendRaceBoard.swift` | `E:Businesses/CompanyRanking`, `Competition` | leaderboard_entries | 11 |
| Private offers | A player's profile (Make an offer); answers in Inbox > Private offers; `A:Features/Friends/PrivateOffers*` | `E:Simulation/PlayerCompanyDeals` | private_offers | 1 |
| Market research | Business > Market | `E:Businesses/MarketResearch` | - | 11 |
| Weekly plan | Inbox: the weekly focus decision (no popup) | `E:Businesses/WeeklyFocus` | - | 14 |
| Luxury | Phone > Luxury | `E:Businesses/Luxury*` | - | 22 |
| House, garage, rooms, wine, collections, renovations | Map > your house or My home (`HomeEntry.screen`); bought and sold in Marketplace > Homes; rented and let in AirStay; friends from their profile or their house on the map | `E:Simulation/Homes.swift`, `E:Simulation/HomeArt*`, `E:Simulation/HomeCatalog*`, `E:Simulation/HomeGarage*`, `E:Simulation/HomeMarket*`, `E:Simulation/HomeOnline*`, `E:Simulation/HomeParking*`, `E:Simulation/HomeRooms*`, `E:Simulation/HomeTenancy*`, `E:Simulation/HomeWeek*`, `A:Core/Online/HomeFlip*`, `A:Core/Online/HomeSale*`, `A:Features/Homes`, `E:Simulation/PlaceSales*` | `0250`, `0253`, `0254`, `0255`, `0256`, `0257`, home_*, sale_*, sealed_* | 1 |
| Football club | Business > Club; `CompanyClub` | `E:Businesses/FootballModel` | - | 16 (big trade) |
| Expand abroad | Business > Growth; `ExpandAbroadView` | `E:Businesses/Abroad`, `Expansion` | country_offices | 21 |
| Goals, missions, level ladder, streak | Home > Goals button | `E:Simulation/Resources/Content/season/mission_pool.json`, `Progression` | mission_drops, mission_gold, level_card_grants | 1 |
| Battle Pass (seasons 1 to 3) | Goals > Battle Pass; Store > Plans row | `E:Simulation/Resources/Content/season` | pass_owners, pass_claims, pass_season_xp | 1 (Store 2) |
| Boxes, packs, gold, cosmetics, deals | Store tab | `E:Simulation/Resources/Content/boxes`, `pricing`, `cosmetics`, `GoldDeals` | store_* (private), gold_wallets, gold_ledger, store_buy | 2 |
| What's new | Once after an update over Home; older updates in Settings > What's new; `A:Features/WhatsNew` (content: `Resources/Content/whats-new.json`, one entry per build that players get, `fromBuild` = first build with it) | - | - | 1 |
| Wardrobe, avatar, backgrounds, bank card | Profile > Wardrobe | `E:Simulation/SeasonRewards`, `A:Features/Cosmetics` | cosmetic_grants | 1 |
| Trophies, collections, artifacts | Profile trophy shelf | `E:Events/Trophies*`, `E:Simulation/Artifacts` | artifact_*, store_collections_done | 1 |
| Friends, player groups | Profile > Friends (invite link and QR, weekly race, challenges, shared goal), friend profile (Compare, Gift, Race, Invite friends), Player groups; `A:Features/Account` `A:Features/Admin` `A:Features/Friends` `A:Features/Marketplace/DealChatHost.swift` `A:Features/Online` | `E:OnlineLogic` | friendships, friend_gifts, association_* | 1 |
| Selling a company | Company page (value and its parts) > Marketplace; bids on the listing in My listings (`CompanyBidsView`), answered on `CompanyDealScreen` (signature, three price rounds, team stays 90 days); buyers bid on the listing page. Server decides value (50 to 150%), holds bid money and moves the whole company once | `E:Simulation/CompanyPackage`, `E:Simulation/PlayerCompanyDeals` | company_listings, company_offers (0240) | - |
| Deal chat | Inside a deal: `DealScreen` (both prices, offers in steps, signature) with `DealChatHost` | `E:OnlineLogic` | chat_messages | 1 |
| Notifications: reminders and pushes, a switch per type, at most 3 a day, quiet from 22 to 8 | Settings > Reminders and alerts; a tap opens the page; tax, money trouble, claims, renewals, permits, finished buildings and rewards are planned on the phone, sales, offers, homes, city, unpaid rent, invitations, openings next door and lawsuit results come from the server (0420); `A:Core/PushPlan.swift`, `PushAlerts.swift`, `Reminders.swift` | `E:Simulation/AwayNotices.swift` | push types in 0180 and 0270, edge function `send-push` | 1 |
| Cloud backups, the one saved game | Settings | `E:SaveSystem` | save_blobs | 1 |
| Account, delete account, export | Settings | `E:OnlineLogic/AccountSnapshot` | player_accounts, apple_tokens | 1 |
| Guest play, sign in with Apple, device check | A new player plays at once as a guest (own save, no server account); plans can be bought as a guest and move to the account at sign-in; the account page opens at the first shared thing (list: `E:OnlineLogic/AccountNeeds`, hook `A:Core/Online/AccountGate.swift`); sign-in also in Settings; when both phone and account hold a game the player picks one and the other is kept as a file in the save folder `Kept`; `A:Features/Account/AccountPage.swift` `A:Features/Account/ChooseGamePage.swift` `A:Features/Account/AppleStartGate.swift` | `E:OnlineLogic/AccountNeeds`, `E:SaveSystem`; server `private.gate_*`, edge function `attest` | apple_links, attest_keys, gate_rules, save_blobs | 1 |
| Full-screen states: No connection, Update required, Back soon | Over everything; `A:Features/Online/FullScreenNotice.swift`, `A:Core/Online/LaunchGuard.swift` | server only | launch_config | 1 |
| Crash and hang reports (MetricKit), Admin > Launch | `A:Core/Diagnostics/CrashReporter.swift`; Admin app | server only | crash_reports | admin |
| Game analytics (our own server) and timing reports | Admin > Usage and the web dashboard (weekly feature use); `A:Core/Diagnostics/Analytics.swift`, `A:Core/GameStore+Analytics.swift`, `A:Core/PerfSignposts.swift`, `A:Features/Admin/AdminUsageSection.swift`, `docs/dashboard` | server only | analytics_* and usage_* (private), 0177 and 0271 | 1 |
| Ads (rewarded, one a week) | Home, Store gold | `A:Core/Ads` | ad_claims | 1 (off for Plus, Pro) |
| World: elections, president | Admin app only | `A:Features/World` | elections, election_* | admin |

Late game (stages in `docs/LATE_GAME_PLAN.md`, pages drawn in mockups m3). Landmarks: Map > Landmarks, or tap a site on the map (`A:Features/Build/LandmarkPages.swift`, `LandmarkShelf.swift`, `E:Simulation/CityLandmarks.swift`), funded only through city funding. Hosted events: Map > Events (`A:Features/Build/HostedEventPages.swift`). Sponsor: another player's profile (`A:Features/Friends/SponsorPages.swift`). Museum: Luxury > My vault > Your museum, or a player's profile (`A:Features/Luxury/MuseumPages.swift`, `E:Simulation/Museum.swift`). Most helpful: Rankings (`A:Features/Rankings/HelpfulRanking.swift`). Group running cost: Group page (`A:Features/Group/GroupRunningCost.swift`). New player head start: Map card (`A:Features/Build/NewPlayerHeadStart.swift`). Server calls `A:Core/Online/LateGameService.swift`, `LateGameActions.swift`; phone alerts `S:migrations/0360_late_game_pushes.sql`, reads `0361_late_game_app_reads.sql`.
Late game (stages in `docs/LATE_GAME_PLAN.md`): landmarks have one home, Map > Landmarks (`A:Features/Build/LandmarkPages.swift`, `LandmarkShelf.swift`, engine `E:Simulation/CityLandmarks.swift`), funded only through city funding. Sponsorship, hosted events, museum and Most helpful have their server calls and read models in `A:Core/Online/LateGameService.swift` and `LateGameActions.swift` (engine `E:Simulation/Museum.swift`); their pages wait for approved mockups. Phone alerts: `S:migrations/0360_late_game_pushes.sql`.
Funding any big project has one page, `A:Features/Build/FundingScreens.swift` (`NavRoute.funding`, link `ledger://fund/<ref>`): reached from a map place and the owner's plot page, Map > Landmarks, the Profile funder badge (`A:Features/Profile/FunderBadgeViews.swift`) and invitations. Pledge, invite and plaque pages sit beside it; server `S:migrations/0306-0308, 0395`, all money on the server.

## 4. Money rules

- One account per player. Businesses hold no cash, no debts, no profit of their own. A business page may show sales and a read-only profit estimate, never a balance.
- Low cash is one warning for the account (`E:Businesses/CashWatch.swift`): running sales and costs over up to 8 weeks plus loan instalments, tax owed set aside, under 4 weeks left; no business has a cash warning of its own.
- Every money movement has a clear reason that the player can read in the Bank statement.
- Whole units: products and services sell in whole units (only goods sold by measure, litres or kilos, may be fractional). Money earned equals units sold times price charged.
- A new business sells only its core product; the player turns on the rest, and each needs its equipment and staff (PRODUCT_REQUIREMENTS.md). Sales never exceed stock held. A business earns nothing while it is setting up.
- The server holds the money. The phone sends decisions only, never amounts of money. Rent (city, land tax, floors, shops, homes, warehouse space, buildings) is charged once per game month of the payer, when the payer's app reports month end; the server is the judge and computer tenants alone still pay by real time. Empty places (30 real days) and tax on empty plots run on real time.
- One loan book, one income tax at home-country rates on all player profit, wealth tax where the country has it. No corporate tax, no VAT.
- Loans up to about 5 times yearly income; buildings and machines can be mortgaged to 70 percent; insurance is required on a building that secures a loan.
- Bankruptcy: a player who cannot pay gets a 4 week grace period, then the bank sells idle things first and running businesses last (75 percent of value, offered to players first). During grace, new loans and big purchases are blocked. [plan] A player who only presses Next day goes bankrupt within 8 game weeks, with clear warnings first.
- Company value: a business younger than 26 weeks is worth only what it owns (premises, machines, stock). From 26 weeks its profit record counts at 2.5 times yearly profit. The server net worth uses the same rule. [plan]
- Net worth drives levels, rankings and goals.
- Marketplace: price band half to double the market price, 3 percent fee paid by the seller, listings last 4 weeks with free renewal. Goods from abroad are slower and cost shipping; buildings are local.
- Rent between players: per the tenant's game month, fixed term, one game month notice, two missed payments allow eviction, no payment for 30 real days lets the landlord end it at once, no sub-letting.
- Pitch: all backers' money is held until the pitch converts at 80 percent of the goal or is refunded. Self-backing is allowed.
- Co-owned companies run on the server, one game week per real day; profit is paid daily by share; votes need more than half of all shares.

## 5. Store and progression

- Gold: bought with real money in gold packs (existing Apple products only), earned from goals, missions and free packs (twice a day). Deals, bundles and limited items are paid with gold only. 1 gold is about 1 NOK.
- Plans (D111): Magnate Plus (4.99 monthly, 39.99 yearly: no ads, premium pass every season, 60 gold a month, Plus flair and icon, monthly club flair), Plus for life (99.99 once, id com.ledger.pro: all of Plus, 500 gold, gilded icon), Founder's Edition (199.99, Season 1 only: Plus for life, 2,500 gold, Founders' wall on the capital's map). Pro yearly is removed and still counts as Plus. Starter Pack 0.99 is the first offer. Server: grant_purchase, revoke_purchase, restore_purchase, store_state, founders_wall, admin_season_start, admin_set_season_start.
- Battle Pass: seasons in `Content/season/season_N.json`, 30 tiers, free and premium tracks, daily, weekly and monthly missions give pass XP.
- Boxes: Basic, Premium, Elite; themed boxes (own loot and pictures); rotating event boxes (12 sets, rotation every 14 days, Basic, Premium, Elite each). Odds are shown on the i sheet. Opening has a film, rarity glow and Open all. Weights add to 10000; paid boxes return less gold than their price.
- X-ray boxes: Belgium and Netherlands only, paid boxes closed by device region (`xray_scans`).
- Daily deals (countdown), season picks, item sets and the starter pack replace Today's shelf [plan; the shelf code is still on this branch].
- Gift codes: removed from the app (App Review 3.1.1, 6 Dec); players cannot type a code for gold or items; the admin code maker is an owner decision [plan].
- Content is JSON under `E:Simulation/Resources/Content`; see `native/README.md` for how to add things.

## 6. Look rules

- One compact button size everywhere; a larger one only for the single main action on a screen.
- Solid cards. Buttons are glass tinted to the chosen wallpaper (`MBGlassTintTable`, made by `tools/art/glass_tints.py`; text 4.5 to 1 checked by `background-contrast.py`). Backgrounds dim so text always reads (contrast at least 4.5 to 1).
- Plain words, not engine numbers or feelings. No notes, helper text or prompts inside code.
- Real bubbles for coach hints and notifications (not clipped, over the button corner).
- Bottom sheets close with X, swipe down or tap outside. Apps and submenus close only with the native Apple swipe back; no drag-down or diagonal closing.
- Phone apps never redirect into a business page: every action finishes inside the app.
- One home per feature: no duplicate menus, no patch that does not connect to an existing screen.
- Clean Apple-style look, art as accents only. Use art that exists. Check `design-guard.py` before a push.

## 7. Rules for helpers

1. Read this file first, then `OWNER_REQUESTS.md`, then only the files your task needs.
2. Update this file in the same commit when a feature moves, is added or is removed.
3. Never remove a feature unless `PLAYER_IS_COMPANY.md` lists it as removed or decided out.
4. Before a patch, check whether the feature already exists elsewhere (section 3). Reuse its home.
5. Say a thing works only after a test or CI run showed it. Say it is "in a build" only after checking the build commit contains it.
6. Ask the owner with multiple-choice prompts when unsure what a bug report means.
7. No two helpers code the same part. Do not queue CI runs; cancel an older run when a newer push has its changes.

## 8. Code that contradicts the plan on this branch

1. Company value: `E:Businesses/Valuation.swift` uses `youngCompanyWeeks = 8` and a goals cap on owner net flow, not the 26 week and 2.5 times rule. The rule is on `engine/stage10-balance`.
2. Businesses hold no money (checked 24 Dec): all cash is `GameState.cash`. Per business there are only records of money moved (`E:Finance/AccountingLedger.swift`), results (`Company.activity`), bills and ownership. Guard: `BusinessMoneyStoresTests`.
3. Rivals are one system (`E:Businesses/Competitors`, `RealPlayers`): computer players and real players compete near a business; `LevelFeature.rivals` (level 4) is shown as "Competing players".
4. AirStay still runs on `E:Businesses/PlaceMarket.swift`, not on Marketplace buildings.
5. Marketplace is one screen: Browse, Auctions, Deals, Sell, My listings (done 20 Dec).
6. World has no player entry (admin only). Matches the plan, but the news Government tab is read-only.
7. Today's shelf code (`A:Features/Store/StoreFeatured.swift`) and Admin "Bots" tab are still present; daily deals live on `engine/patch-store`, computer-player admin on `engine/patch-leftovers`.
8. Insurance unlock text still says "cover your companies"; phone and Insurance app are the one home, but company pages may still show cover until `engine/patch-ux3` merges.
10. `OWNER_REQUESTS.md` exists only on the local `engine/player-company`, not on origin; this branch carries a copy.
11. `FeatureUnlocks.startingFeatures` opens Invest, Exchange and Ventures at level 1, matching F12.
12. Suppliers: the Suppliers page is in the app with one supplier per good, chosen from a list (seller, price per pack, share of the weekly need covered, Choose; full sellers greyed). No talk, no Sell goods button, no separate supplier price; selling is automatic. The Marketplace Goods tab is gone. Contracts renew on the same terms when their term runs, with an Inbox note; goods are paid when ordered. A contract buy is held inside the market price band. Below level 6 a business still tops up on the open market by itself; from level 6 goods arrive only through a supplier contract or a one-off order. Level 6 opens two features (Insurance and Suppliers). Not built yet: real-player sellers (stage 4), the farm and factory product-list price, computer players picking suppliers for their own businesses.

## Together, the small things (one home each)
- Map panel: "While you were away" and a neighbour's opening party (CityNeighbourPanel).
- A place on the map: Change use, Ask for a contest, Opening party, Sealed bids (CityNeighbourActions).
- City records page: Contests, Rare places.
- Marketplace, Bargains tab: closed companies' machines and stock; "Sell what your closed business left". Close for good has the choice to keep the machines.
- Inbox: a City message about a contest opens the contest.
