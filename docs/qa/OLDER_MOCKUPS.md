# Older mockups against the game

363 screens of the older approved mockups were compared with the code of the joined game (commit c3e875a98, 25 Dec 2026) by reading, not by running it. A second reader checked every gap. Pictures: `docs/mockups/`.

Counted: 174 built, 38 real gaps, 12 gaps the second reader refuted, 0 not checked twice, 137 drawn again later, 2 dropped or paused.

Under "Yesterday's picture counts" are pages drawn on 24 Dec and again on 25 Dec. The owner chose the 24 Dec look (D121): keep facts, rules and fault fixes, change look and layout. Map cards stay calm as chosen: no price tags or marks until a search or a tap. No Colour tab, no arranging, no hold buttons.

## build

Gaps:

- `city-life/own-buildings.jpg` 7. Choose a building style (typical for the country and architect styles) (partly, small): Architect tiles need a picture, a Locked state and in-place selection with the Use button. Add the line that bold styles are only allowed on the nightlife street.
- `company-pages-2.jpg` 14 Building to sell (partly, small): No 'See on the map' button on the development page. It is not just a missing button: an engine development (ProjectDeveloper.Project) has no plot or place on the city map, so there is nothing to show yet. It needs a map location for each development first (D066 pattern: rule plus screen element), so it is more than a small change. The rest of the drawn page is there.
- `thirteen-screens.html` 11 Your building cut-through (partly, small): Only the repair row is missing on the building page. The repair already exists as the service job (D070: CityJobReminderPage, Inbox, map pins, showing price and building condition), so the building page only needs a row that opens that existing page when a job is open. No new repair rule is needed.

## company

Gaps:

- `city-life/group-strategy.jpg` 2. Close the gap: three ways (partly, medium): 'Buy a maker' has no named company, price, monthly gain or payback (card(.buy) at line 389 is text only and opens Marketplace). Make it yourself and Deal with a player have their figures.
- `city-life/group-strategy.jpg` 6. Year end: goals reached and what you unlocked (partly, small): The unlocks are trophies and logos. The drawn rewards shown on things (a flag on the head office, a named sign for the cafe and shop) are not there.
- `hiring-stores-buying-homes.html` Open another store: Get it ready (2 of 3) (partly, small): No Used / New choice for machines and no three-stage timeline (building work, machines, team). Building work and team choices are built.
- `thirteen-screens.html` 12 Abroad (partly, small): Tax, pay, currency and readiness are folded behind 'About <country>', and there is no action to set up the head-office desk from this page.

Yesterday's picture counts:

- `company-pages-1.jpg` 1 Today. Now built from: approved-2026-12-25/company (today), D115; built as CompanyToday.swift via CompanyDetailView.swift
- `company-pages-1.jpg` 2 Manage. Now built from: approved-2026-12-25/company (manage), D115; CompanyManageTiles.swift, tab on CompanyDetailView
- `company-pages-2.jpg` 21 Settings. Now built from: approved-2026-12-25/company (more-company) and approved-2026-12-25-more/company-page-moments; CompanySettingsScreen.swift and CompanySettings.swift
- `company-pages-2.jpg` 23 Close for good. Now built from: approved-2026-12-25-more/company-page-moments (3 close for good); Company/CompanyCloseForGood.swift:33-200

## home

Yesterday's picture counts:

- `thirteen-screens.html` 1 Day report. Now built from: docs/mockups/approved-2026-12-25/home/day-report.jpg

## looks

Gaps:

- `round2-home-group-profile-company-store-3.jpg` Your card (where players see it) (partly, small): Only two missing example rows: a company you have for sale (with price) and an offer you sent. In the mockup they are previews of where the card appears, so they would matter only while such a sale or offer exists. Share is a large button under the card instead of top right, which is consistent with the newer page 6 and not worth changing by itself.

Yesterday's picture counts:

- `company-customize.jpg` 1 Company look menu. Now built from: approved-2026-12-25/company-look (tabs Logo / Banner / Name, More), D115; Wardrobe/CompanyLookPage.swift and CompanyLookPages.swift:194
- `company-customize.jpg` 3 Logo. Now built from: approved-2026-12-25/company-look (logo, all-logos); Wardrobe/CompanyLookPage.swift, CompanyLookPages.swift:112
- `company-customize.jpg` 4 Banner. Now built from: approved-2026-12-25/company-look (banner, all-banners); CompanyLookPages.swift:153
- `company-customize.jpg` 5 Name and sign. Now built from: approved-2026-12-25/company-look (name, neon, new-name, letters); CompanyLookPages.swift:253, 293
- `company-customize.jpg` 6 Walls. Now built from: approved-2026-12-25/company-look (walls); Company/CompanyBuildingLookPage.swift:130 onward
- `company-customize.jpg` 7 Roof and outside. Now built from: approved-2026-12-25/company-look notes (under More, same page shape as Walls); CompanyBuildingLookPage.swift, row at CompanyLookPages.swift More page
- `company-customize.jpg` 8 Season and night. Now built from: approved-2026-12-25/company-look (season); CompanyBuildingLookPage.swift
- `company-customize.jpg` 10 Where it shows. Now built from: approved-2026-12-25/company-look (where); Wardrobe/CompanyLookPages.swift:478 CompanyShowsPage

## map

Gaps:

- `city-life/service-jobs.jpg` 7. An estate agent's page (partly, small): The page can't be opened by tapping a player's estate agency on the map. It is reached only from your own home listing (sale or let). A map route needs more than a button: CityAgentProfilePage and the server's city_agent_page (0461) both require one of your own listings, so the page must also work without one.
- `city-life/landmarks-events.jpg` 4. Finished landmark card (effects, funders, upkeep, Host an event here) (partly, small): Only the funder faces are missing (initial letters instead). The server's funder rows would need a player id.
- `city-life/landmarks-events.jpg` 6. The event page (poster, your stand is free, three benefits, stands taken, take a stand) (partly, medium): The '1 in 5 visitors comes back' line is not shown and its rule (EventRules.newCustomers) is never applied. Other players get no notice about an event and only find it under Map > My places > More > Events.
- `city-life/areas-layers.jpg` 7. Weather this week (partly, small): Only the main button differs: it opens the first affected company instead of going to order stock. The date tap is not a gap.
- `city-life/traffic.jpg` 4. The city needs your plot (offer, Accept and sell, Sue) (partly, small): Only the planned or widened road line is missing from the map picture. The own-place label is already produced by the map's selection bubble.
- `city-life/traffic.jpg` 5. Sue the city (chance, what the court looks at, three outcomes) (partly, small): Explaining lines are missing under 'A busy shop' (footfall is already sent by the server but not decoded) and 'Jobs on the plot' (the server sends only yes/no, so a worker count needs a server change).
- `hiring-stores-buying-homes.html` Open another store: Pick a place (1 of 3) with walking circles (partly, medium): Draw walking-distance circles for the first store and the candidate (the engine's walkingCircle already exists), and price tags on the map. The shared percentage, people a day and area rent are already there. The button label 'Get it ready' is minor because step 2 follows.
- `hiring-stores-buying-homes.html` On its way: Arrives tomorrow at 9 (route on map) (missing, medium): Bought machine has no tracking page with route, three stages and 'Play the trip'.
- `map-first-open-taps.jpg` 3 Tap a run-down house: photo, value when done up, work, time, risk, Inspect (partly, medium): Run-down homes for sale are not on the map (only your own renovations are marked), so there is no run-down card with value when done up, work, time, risk and Inspect. The rules and the inspect/buy page already exist under Marketplace > Homes > Run-down, so the map card should open that page rather than a second flow.

Yesterday's picture counts:

- `city-life/funding.jpg` 7. The badge on a company card. Now built from: approved-2026-12-25-more/map-city-your-place-and-theirs/2c-more-about-theirs.jpg (company row, Visit, Send offer). Code: Build/FundingPlaceSection.swift:61 OtherCompanyCard plus gold funder block, at the bottom of 'More about this place' (CityPlacePanel.swift:439); it shows a trade logo (logoID empty), not the company's own.
- `city-life/together-small.jpg` 1. Map opens: while you were away. Now built from: approved-2026-12-25/map (ev-away, notes row 7); built in Build/CityAwayPanel.swift, shown at CityMapView.swift:434.
- `city-life/together-small.jpg` 2. A neighbour's opening party. Now built from: approved-2026-12-25/map/ev-party.jpg (Send flowers, Just visit, Other gifts); built to match in Build/CityPartyPages.swift and CityMapView.swift:437.
- `city-life/museum-fairness.jpg` 7. A new player's map (head start card, starter plot tags, kept customers). Now built from: approved-2026-12-25/map/notes.md:76 (head start is one line above the search line and opens the same page); built in Build/NewPlayerHeadStart.swift and CityMapView.swift:445, starter price tags CityAreaLife.swift starter tags. No 'kept customers a day' chip.
- `city-life/people.jpg` 1. Tap someone walking by (person card on the Map). Now built from: approved homes-people/notes.md and plot-to-building/notes.md:123,138 (flat walking figures not drawn; people open from Who lives here). The card still exists: Build/CityPersonCard.swift:423, CityMapSurface.swift:142, and walkers are still in the map code (CityMapLife.swift).
- `city-life/people.jpg` 4. Who wants to live here (free plot card on the Map). Now built from: approved plot-to-building/notes.md:32 and homes-people/notes.md (card row 'Who wants to live here?'); built as Details > seekers list (CityPlaceCard.swift:456, CityFreeCard.swift)
- `city-life/areas-layers.jpg` 1. Customers layer. Now built from: approved-2026-12-25/map (colour on the ground, three words, one layer at a time); CityMapData.swift:332-350, CityMapView.swift:452-456
- `city-life/areas-layers.jpg` 2. Noise layer and factory card. Now built from: approved map and map-city-tapping-places; noise tags CityAreaLife.swift cityMapTags (noise), own-place filter button CityPlaceCard.swift buttons (city-filter), CityAreaPages.swift CityMeasuresScreen
- `city-life/areas-layers.jpg` 3. Why this place (three reasons and one button). Now built from: approved-2026-12-25-more/map-city-tapping-places; CityPlaceCard.swift front() and reasons
- `city-life/own-buildings.jpg` 1. Tap your own building on the map (card: rent a month, floors earning, empty floor, Open the building). Now built from: approved-2026-12-25-more/map-city-tapping-places/notes.md (card 5d 'Building with floors'). Code: Features/Build/CityPlaceCard.swift:389 'Open the building'
- `city-life/guest-start.jpg` 3. Guest taps a free plot on the Map and presses Buy. Now built from: Card redrawn in approved-2026-12-25-more/map-city-tapping-places, built as Build/CityPlaceCard.swift. The guest stop is built: CityDealing.swift cityNeedsAccount and CityPlacePanel.swift:677 call AccountGate, which opens AccountPage
- `city-life/job-market.jpg` 2. A place that is hard to staff, shown before you rent. Now built from: approved-2026-12-25-more/map-city-tapping-places; built in Build/CityPlaceCard.swift (staffing reasons, 'Places near homes', CityStaffingCard.swift). AirStay does not show the warning (cityStaffing is used only by the map card)
- `home-from-map.jpg` 1. Tap your house on the map (card for Fjord villa with Garage and Go inside). Now built from: Redrawn in docs/mockups/approved-2026-12-25-more/map-city-tapping-places/5e-home.jpg. Code: Features/Build/CityPlaceCard.swift:384-386 has Garage and Go inside on the home card. The other five files of this group (homes-and-cars, homes-cheap-and-luxury, homes-listing-photos, homes-natural-plots, homes-parking-rooms) are art sheets with no phone screens.
- `map-first-open.jpg` Map first open: city header, Customers/Prices/Noise/Free chips, home and company pins, price tags. Now built from: approved-2026-12-25/map (far, mid, close: calm until you ask); CityMapView.swift:86, CityMapCalm.swift
- `map-first-open-taps.jpg` 1 You open the map. Now built from: approved map far/mid; CityMapView.swift:86
- `map-first-open-taps.jpg` 2 Tap a free plot: card with three reasons, See the plot. Now built from: map-city-tapping-places 4h-free-plot and plot-to-building 1; CityFreeCard.swift, CityPlaceCard.swift
- `map-first-open-taps.jpg` 5 Show customers: colour layer with Few/Many legend. Now built from: approved map/cust.jpg; CityMapPainter.swift, CityExplainCard

## money

Gaps:

- `world-economy.png` Event page: Drought in Poland (partly, medium): Missing the figures for your own company (extra cost a week, days of stock left) and a 'Raise prices' option. 'Buy flour' is already covered by the 'Stock up' step that opens Suppliers, so a second bottom button is not needed.

Yesterday's picture counts:

- `group-pages-1.jpg` 1 Group front page. Now built from: approved-2026-12-25-more/group-small-group-and-board (group-one, group-two, group-more), D118; code Features/Group/GroupHome.swift (Group tab)
- `group-pages-1.jpg` 9 Boardroom (To decide, next meeting, decided before, call a meeting). Now built from: approved-2026-12-25-more/group-small-group-and-board (board-alone, board-three), D118; code Features/Group/GroupBoards.swift BoardDecisions and GroupBoardroom.swift; company page > Boardroom tab
- `group-pages-2.jpg` 10 Owners. Now built from: approved-2026-12-25-more/group-small-group-and-board (owners-alone, owners-more, offer), D118; code Features/Group/GroupEntityOwners.swift and Company/CompanyOwnership.swift; company page > Owners tab

## people

Gaps:

- `city-life/job-market.jpg` 1. Hiring when chefs are wanted (going wage, why it is up, ready to start) (partly, small): The third 'Why it is up' figure should be the rise from prices and demand ('+2% prices and demand'). The game shows the shortage percentage again, labelled 'on the wage'.
- `hiring-stores-buying-homes.html` Hire: N people a day give up waiting (hour chart, roles) (partly, small): Only the preview of what a hire changes on the hour chart is missing. The headline and chart giving way to applicants, and the Post the ad button in place of 'Who do you need?', follow the game's ad and agency flow and need not count.
- `hiring-stores-buying-homes.html` Hire: <name> starts on Monday (payoff with team timeline) (partly, medium): Missing the full payoff page after a yes (team faces, shift bars, lost customers, profit a day, trial, 'Back to the shop'). The game's wording is 'Starts today'.

Yesterday's picture counts:

- `company-pages-1.jpg` 4 Team. Now built from: approved-2026-12-25-more/staff-supply-team-money; Staff/CompanyTeam.swift
- `company-pages-1.jpg` 5 One person. Now built from: approved-2026-12-25/people (person); Staff/WorkerProfileSheet.swift:578-592
- `hiring-stores-buying-homes.html` Hire: Your offer (pay drag, extras, chance of yes). Now built from: approved-2026-12-25/people/offer.jpg (three pay cards); built: Staff/HireTalkView.swift:345 HireOfferPage, with slider and chance under 'More choices'.
- `suppliers-equipment-manager.html` Your manager (meet the person). Now built from: approved-2026-12-25/people/manager.jpg; built: Staff/ManagerPage.swift:160 manage, reached from ManagerHomeRow and CompanySettingsScreen.swift:161.
- `thirteen-screens.html` 2 Your team: a person asking for more pay. Now built from: docs/mockups/approved-2026-12-25/people/person.jpg

## phone

Gaps:

- `city-life/guest-start.jpg` 6. Help: How the city works, with the line about companies run by the game (partly, small): Topics, the game-run line and More help are in the drawn order, but no row has its drawn icon (CityHelp.swift link() passes no icon to CityPageRow). Extra help content follows below.
- `city-life/admin-city.jpg` 5. Admin: Reports from players (partly, small): The report card does not lead with the quoted text with its kind and age. There is no 'reported by N players' count. The actions are not the drawn 2x2 Dismiss, Hide text, Warn player, Suspend (Suspend is split into pause messages and pause listings). The open count already shows as a badge on the Reports rail item (AdminApp.swift:114), so only the '5 waiting' subtitle wording differs.
- `city-life/job-market.jpg` 6. Friend race (partly, small): A friend's profile has no link that opens the friend race (only a one-line comparison and a challenge button). The position of the race on the Friends tab should not be counted.
- `hiring-stores-buying-homes.html` Buy something: Espresso machine with average price and three ways (partly, large): No one-product page with the three ways side by side, percent against average, 'if you sell', 'to rent a month' and want-it / for-sale counts. Player listings themselves follow the newer phone-trade-player-deals sheet.
- `hiring-stores-buying-homes.html` Checkout receipt (delivery speed, payment, slide to buy) (missing, medium): Missing for maker/dealer machines: one receipt with machine, delivery, VAT and to pay, a delivery-speed choice and the payment choice on the same sheet. Paying over time already exists as Finance and Lease. Player-to-player buys follow the newer sheet without this checkout.
- `phone-apps-five.png` AirStay Rented (partly, small): The Rented main card lacks Next payment and Lease ends. Note that the premises term renews automatically with inflation unless notice is given, so the wording should say renews, or end only after notice.

Yesterday's picture counts:

- `city-life/market-prices.jpg` 1. Selling a company (market price and asking price slider). Now built from: approved-2026-12-25-more/phone-trade-selling/3a-a-whole-business.jpg
- `city-life/market-prices.jpg` 4. Listing a building in Marketplace. Now built from: approved-2026-12-25-more/phone-trade-selling/3f-a-building.jpg and map-property-your-places/5a-sell-it.jpg
- `city-life/job-market.jpg` 4. Rankings main board: Best profit. Now built from: approved-2026-12-25/phone (rankings_*.jpg and notes.md section 3); current code is Rankings/RankingsApp.swift, RankHeader.swift, RankingsBoards.swift
- `city-life/job-market.jpg` 5. Rankings second board: Richest. Now built from: approved-2026-12-25/phone/rankings_list.jpg (Richest chosen on 'Choose a list'); Rankings/RankingsBoards.swift still uses the Richest segment
- `thirteen-screens.html` 7 Selling a company. Now built from: docs/mockups/approved-2026-12-25-more/phone-trade-selling (3a-a-whole-business, 6b-bids-on-your-business)
- `thirteen-screens.html` 8 Deal with another player. Now built from: docs/mockups/approved-2026-12-25-more/phone-trade-player-deals/4-deal-chat.jpg

## places

Gaps:

- `city-life/museum-fairness.jpg` 1. Your museum (Gallery, Garage, Trophy cabinet, visitors, Arrange, Who came) (partly, small): No way into the museum from your house (map card or home page), and cars are list rows instead of standing in the room picture.
- `city-life/museum-fairness.jpg` 3. A friend visits a museum (piece label, likes, guest book, sign) (partly, small): Cannot be opened from the player's house on their map (that card only visits the home). A visitor sees two like buttons, 'Like the museum' and 'Like', where the picture has one heart count.
- `city-life/own-buildings.jpg` 5. Divide a big shop, or join next door (partly, small): No building pictures on the Now/After cards or for Join. The 'Or join next door' teaser lacks the joined size and rent. A let shop is handled in two steps (the button is disabled with 'Give notice on the floor first') instead of the drawn 'tenant must agree or gets 8 weeks notice' on this page.
- `home-from-map.jpg` 2. Your house opens (photo with room tags, Rooms, Garage row, Renovate, Let, Sell) (partly, medium): Built and reachable: photo with room tags, Rooms cards, Garage row with Open, Let and Sell. Missing or different: (1) no Renovate button. D063 lists renovation on this screen, but the only renovation in the game is for run-down houses bought to fix (HomeFlipPages, 'Repairs and collections' on My home), so an owned home has nothing for the button to start. (2) No eye button. (3) Cars are not drawn in the top photo; they show as a car row below it. (4) Subtitle is city, class and state, not street and city. (5) Layout differs: car row, plot picture, figures table and extra rows sit around the Rooms and Garage rows, and Let and Sell are stacked far down instead of one row of three. The 'Tap a room to change it' line is also absent.
- `home-from-map.jpg` 3. Change a room (Living room: Furniture, Floor, Walls, Light, Art; Undo and Buy) (partly, large): The page and its code are built: room picture, Furniture tab, Art (Wine or Boat) tab, eye button, Undo and Buy. The Floor, Walls and Light tabs never appear only because the 224 layer pictures (docs/qa/ART_NEEDED.md, 'Floor, wall and light choices') do not exist. This is mainly missing art, not missing code.

Yesterday's picture counts:

- `city-life/areas-layers.jpg` 9. Raw goods on the outskirts (resource marks and survey). Now built from: approved map-city-your-place-and-theirs/notes.md:9,32 (survey is on your own land page) and tapping-places 5l; Build/PlaceLandSection.swift:10-40, resource tags in CityAreaLife.swift. The coloured zones are not drawn and survey is only for land you own.
- `city-life/own-buildings.jpg` 6. A rented place: upgrades stay with the landlord, pick upgrades and pay. Now built from: approved-2026-12-25/places-cities/2a-building-you-rent.jpg (Improve this place). Code still has the warning: Features/Company/CompanyBuildingLookPage.swift:320, opened from BusinessPlacePage.swift:144
- `city-life/market-prices.jpg` 2. Buying a plot (market price, last sales nearby, offer or buy). Now built from: approved-2026-12-25/plot-to-building/notes.md (build-1-plot-for-sale, build-2-buy-the-plot). Code: CityPlacePanel.swift:530-572
- `city-life/market-prices.jpg` 3. Setting a rent in AirStay. Now built from: approved-2026-12-25-more/map-property-your-places/4a-let-it-out.jpg. A single floor's rent is set with a plain slider in BuildingFloorPage.swift:130-143
- `hiring-stores-buying-homes.html` Home for sale: 12 Hill View (mortgage/cash/rent). Now built from: D063; approved-2026-12-25-more/map-property-homes-market/4-home-for-sale.
- `hiring-stores-buying-homes.html` Home, 12 Hill View (yours, cars outside, rooms). Now built from: D064 docs/mockups/home-from-map.jpg and map-property-your-places/1a-my-home; built: Homes/HouseScreen.swift:43, reached from the map.
- `hiring-stores-buying-homes.html` Garage. Now built from: D064 home-from-map.jpg (true car sizes); built: Homes/HomeGaragePage.swift:35, reached from HomeScenePages.swift:214.

## server

Gaps:

- `city-life/traffic.jpg` 6. Admin: start a road project (partly, small): The map picture shows the first affected place but not the planned road line or the place labels
- `phone-apps-eleven.jpg` Admin overview (partly, small): Only the 'Trades today' tile (no such figure found in the app) and an open-reports tile are missing; the open-report count already shows as a badge on the Reports side-menu entry. The maintenance state is shown and its switch is kept on Launch, so a second switch would duplicate it.

## start

Gaps:

- `company-setup.html` 7 Open today (opening-day moment) (partly, medium): The founding celebration exists, but not the drawn opening-day scene: night street with the shop lit and customers, booked today / first price / number N in town, and a 'Go to the <shop>' button.
- `company-setup.html` Franchises list for the trade (partly, small): From a chosen trade the list should show only that trade's brands, as large brand blocks with select and 'Look inside <brand>'. Today all trades are listed, and a tap on a block opens BrandPage directly.

## supplies

Gaps:

- `city-life/deliveries.jpg` 3. Local or imported, side by side (partly, small): Missing origin name, foreign-currency price with 'In kroner', exchange rate box with monthly change, and the 'Customers like x of 5' row. The engine has none of this data, so it needs rule work as well as UI (D066); size is more like medium than small.
- `suppliers-equipment-manager.html` Milk is late popup with three choices (missing, medium): Needs the engine rule for a failed delivery first, then the question with buy from the city today, sell without it, or find a new supplier, fitted to D115 ordering (with and without a manager).

Yesterday's picture counts:

- `city-life/deliveries.jpg` 4. Your own warehouse at the harbour. Now built from: approved-2026-12-25/company/warehouse-yours.jpg and warehouse.jpg. Code: Features/Suppliers/WarehouseScreen.swift
- `hiring-stores-buying-homes.html` Stock: Milk runs out tomorrow (shelf and fill slider). Now built from: approved-2026-12-25/company/supplies.jpg (D115 ordering rules); built: Suppliers/CompanySuppliers.swift:11 (runs-out list and one Order button).
- `suppliers-equipment-manager.html` Suppliers list (what needs a supplier). Now built from: approved-2026-12-25/company/supplies.jpg; built: Suppliers/CompanySuppliers.swift:11.
- `suppliers-equipment-manager.html` Cakes: everyone who sells it, sorted. Now built from: company/sup-hours and sup-furniture; built: Suppliers/SupplierListScreen.swift:51.
- `thirteen-screens.html` 4 What you sell. Now built from: docs/mockups/approved-2026-12-25/company/today-kaffe.jpg, lessons.jpg, price.jpg
