import SwiftUI
import GameCore
import Property
import Countries
import Simulation

enum HomesRoute: Hashable, Identifiable {
    case offer(String)
    case home(String)
    case listing(String)
    case designs
    case flip(String)
    case place(PlaceSaleRow)
    case landBid(StateLandRow)
    var id: Self { self }
}

struct HouseVisit: Hashable {
    var ownerID: String
    var name: String
}

enum HomeEntry {
    @MainActor static func screen(_ key: String, visit: HouseVisit? = nil) -> HouseScreen { HouseScreen(homeKey: key, visit: visit) }
    @MainActor static func peek(_ key: String, garage: @escaping () -> Void, inside: @escaping () -> Void) -> HomePeek { HomePeek(homeKey: key, garage: garage, inside: inside) }
    @MainActor static func mapCard(cityPlaceID: String) -> HomeMapCard { HomeMapCard(cityPlaceID: cityPlaceID) }
}

struct HomeMapCard: View {
    let cityPlaceID: String
    @Environment(GameStore.self) private var store
    @State private var garageShown = false

    var body: some View {
        if let key = store.engine?.homeKey(cityPlaceID: cityPlaceID) {
            HomeEntry.peek(key, garage: { garageShown = true }, inside: { store.openHouse(key) })
                .navigationDestination(isPresented: $garageShown) { HomeGarageScenePage(homeKey: key) }
                .closesOnRetap(of: .build) { garageShown = false }
        }
    }
}

struct HouseScreen: View {
    let homeKey: String
    var visit: HouseVisit? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    var body: some View {
        Group {
            if let visit {
                FriendHomesPage(ownerID: visit.ownerID, name: visit.name, only: homeKey)
            } else if homeKey.isEmpty {
                HouseListPage()
            } else {
                HomePage(homeKey: homeKey) { dismiss() }
            }
        }
        .onAppear {
            guard visit == nil, online.isSignedIn else { return }
            Task { await HomeShowing.refresh(store: store, service: online.service, leaving: false) }
        }
        .task {
            if visit == nil { await HomeUpkeep.run(store: store, online: online) }
        }
    }
}

@MainActor
enum HomeUpkeep {
    static func run(store: GameStore, online: OnlineSession) async {
        if store.engine?.state.homesRecord.landSize != nil { store.act { (e: inout GameEngine) in e.forgetHomePlotSize() } }
        store.act { (e: inout GameEngine) in e.settleGarages() }
        guard online.isSignedIn else { return }
        await online.bookSettlements(store: store)
        await HomeSales.recover(store: store, service: online.service)
        await HomeRentals.sync(store: store, service: online.service)
    }
}

struct HomeCityChoice: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
}

struct HomeCard: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var line: String
    var price: String
    var countryCode: String
    var tier: Int
    var luxuryItemID: String
}

struct HomesBrowseSummary: ScreenSummary {
    var countries: [HomeCityChoice]
    var country: String
    var cities: [HomeCityChoice]
    var city: String
    var offers: [HomeCard]

    static func make(_ e: GameEngine, country wanted: String, city: String) -> HomesBrowseSummary {
        let home: String = e.homeCountry.code
        let countries: [HomeCityChoice] = e.data.countries.countries.map { HomeCityChoice(id: $0.code, name: $0.name) }
            .sorted { ($0.id == home ? 0 : 1, $0.name) < ($1.id == home ? 0 : 1, $1.name) }
        let country: String = countries.contains { $0.id == wanted } ? wanted : home
        let cities: [HomeCityChoice] = e.homeCities(countryCode: country).map { HomeCityChoice(id: $0.id, name: $0.name) }
        let chosen: String = cities.contains { $0.id == city } ? city : (cities.first?.id ?? "")
        let cur: Currency = e.homeCurrency
        let offers: [HomeCard] = e.homeOffers(countryCode: country, cityID: chosen).map { (o: HomeOffer) -> HomeCard in
            HomeCard(id: o.id, title: o.title, line: HomeCatalog.design(countryCode: o.countryCode, o.classID).title + " \u{00B7} \(o.district) \u{00B7} \(Int(o.area)) m\u{00B2} \u{00B7} " + HomeWords.spaces(o.driveSpaces + o.garageSpaces),
                     price: cur.compact(o.price), countryCode: o.countryCode, tier: HomeCatalog.homeClass(o.classID).tier, luxuryItemID: "")
        }
        return HomesBrowseSummary(countries: countries, country: country, cities: cities, city: chosen, offers: offers)
    }
}

struct HomesYoursSummary: ScreenSummary {
    var homes: [HomeCard]
    var plaques: [HomeCollectionRead]
    var weekly: String

    static func make(_ e: GameEngine) -> HomesYoursSummary {
        let cur: Currency = e.homeCurrency
        let owned: [Home] = e.homes()
        let cards: [HomeCard] = owned.map { (h: Home) -> HomeCard in
            HomeCard(id: h.id, title: h.title, line: [h.cityName, h.className, HomeWords.state(h)].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "),
                     price: cur.compact(h.value), countryCode: h.countryCode, tier: h.tier, luxuryItemID: h.luxuryItemID)
        }
        let cost: Double = owned.reduce(0) { $0 + e.homeWeeklyCost($1.id) }
        return HomesYoursSummary(homes: cards, plaques: e.homeCollections(), weekly: cur.compact(cost))
    }
}

enum HomeWords {
    static func facts(_ d: HomeDesign) -> String {
        ["\(Int(d.area)) m\u{00B2}", d.floors == 1 ? "1 floor" : "\(d.floors) floors", spaces(d.parking), d.hasPool ? "Pool" : ""]
            .filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
    }

    static func spaces(_ n: Int) -> String { n == 0 ? "No parking" : (n == 1 ? "1 car" : "\(n) cars") }

    static func plot(_ d: HomeDesign) -> String { "\(Int(d.plot)) m\u{00B2} plot" }

    static func state(_ h: Home) -> String {
        if h.isMain { return "You live here" }
        if h.isRented { return "Rented" }
        switch h.letting {
        case .none: return ""
        case .offered: return "Looking for a tenant"
        case .let_, .luxuryRented: return "Let"
        }
    }
}

struct HouseListPage: View {
    @Environment(GameStore.self) private var store
    @State private var opened: HomesRoute?

    var body: some View {
        list
            .mbScreen(title: "My home")
            .navigationDestination(item: $opened) { (route: HomesRoute) in HomesRouteView(route: route) { opened = nil } }
    }

    private func browse() {
        if store.appOpen(.marketplace) { store.openMarketHomes() } else { store.push(.homesForSale, hereWhenLocked: true) }
    }

    @ViewBuilder private var list: some View {
        if let s = store.summary("homes.yours", HomesYoursSummary.make) {
            MBScroll {
                if s.homes.isEmpty {
                    MBEmptyState.nothingYet(title: "No homes yet", actionTitle: "Browse homes") { browse() }
                } else {
                    Text("Running costs \(s.weekly) a week").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(s.homes) { (card: HomeCard) in
                        HomeCardRow(card: card) { store.openListedHome(card.id) }
                    }
                    Button("Browse homes") { browse() }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("homes-browse-market")
                }
                Button("Build a home") {
                    store.openHomesPage(.designs)
                }
                    .buttonStyle(MBSecondaryButtonStyle())
                    .accessibilityIdentifier("homes-build")
                HomeFlipList(country: store.engine?.homeCountry.code ?? "", part: .mine) { (id: String) in opened = .flip(id) }
                HomeCollections(plaques: s.plaques)
            }
            .accessibilityIdentifier("homes-yours")
        }
    }
}

struct HomesForSalePage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.mbTabActive) private var tabActive
    @State private var opened: HomesRoute?
    @State private var country = ""
    @State private var choosing = false

    var body: some View {
        let code: String = country.isEmpty ? (store.engine?.homeCountry.code ?? "") : country
        let countries: [(code: String, name: String)] = store.engine?.marketCountryChoices ?? []
        MBScroll {
            MarketHomesSection(country: code, chooseCountry: { choosing = true }, open: { (route: HomesRoute) in
                if !store.openHomesPage(route) { opened = route }
            })
        }
        .mbScreen(title: "Homes for sale")
        .mbBack(choosing ? { choosing = false } : nil)
        .swipeBackEnabled(canStep: { tabActive && choosing }, step: { choosing = false })
        .mbSheet(isPresented: $choosing, title: "Country", detent: .page) {
            VStack(spacing: 0) {
                ForEach(countries, id: \.code) { (c: (code: String, name: String)) in
                    MBChoiceRow(title: c.name, selected: c.code == code) {
                        country = c.code
                        choosing = false
                    }
                }
            }
        }
        .navigationDestination(item: $opened) { (route: HomesRoute) in HomesRouteView(route: route, country: code) { opened = nil } }
    }
}

extension GameStore {
    func openAllHomes() { push(.house(""), hereWhenLocked: true, above: true) }

    func openListedHome(_ id: String) { push(.house(id), hereWhenLocked: true, above: true) }

    @discardableResult func openHomesPage(_ page: HomesRoute) -> Bool {
        switch page {
        case .offer(let id): push(.homeOffer(id), hereWhenLocked: true)
        case .designs: push(.homeDesigns, hereWhenLocked: true)
        default: return false
        }
        return true
    }
}

struct HomeCollections: View {
    let plaques: [HomeCollectionRead]

    var body: some View {
        Text("Collections").mbText(.overline, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
        VStack(spacing: 0) {
            ForEach(plaques) { (p: HomeCollectionRead) in
                MBRow(title: p.id.title) {
                    Text(p.earned ? "Plaque" : "\(p.have) of \(p.target)").mbText(.rowFigure, color: p.earned ? MB.gain : MB.inkSoft)
                }
                MBHairline()
            }
        }
    }
}

struct HomesRouteView: View {
    let route: HomesRoute
    var country = ""
    let done: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        switch route {
        case .offer(let id): HomeOfferDeal(offerID: id, done: done)
        case .home(let key): HouseScreen(homeKey: key)
        case .listing(let id): HomeListingPage(listingID: id, country: country.isEmpty ? (store.engine?.homeCountry.code ?? "") : country) { (key: String) in open(key) }
        case .designs: HomeDesignsPage { (classID: HomeClassID, plot: BuildingKind) in
            store.buildHome(classID, plot: plot)
        }
        case .flip(let id): HomeFlipPage(flipID: id, country: country.isEmpty ? (store.engine?.homeCountry.code ?? "") : country)
        case .place(let row): PlaceSalePage(row: row)
        case .landBid(let land): StateLandBidPage(land: land)
        }
    }

    private func open(_ key: String) {
        done()
        let store: GameStore = store
        Task { @MainActor in
            await MBMotion.sleep(MBMotion.medium)
            store.openHouse(key)
        }
    }
}

struct HomeOfferDeal: View {
    let offerID: String
    let done: () -> Void
    @Environment(GameStore.self) private var store
    @State private var deal: ContractPurchase?

    var body: some View {
        HomeOfferPage(offerID: offerID) { deal = .home(offer: offerID) }
            .navigationDestination(item: $deal) { (purchase: ContractPurchase) in
                ContractDealPush(purchase: purchase) { (made: NavRoute) in
                    deal = nil
                    done()
                    Task { @MainActor in
                        await MBMotion.sleep(MBMotion.medium)
                        store.replaceFlow(with: made)
                    }
                }
            }
    }
}

enum MarketHomesFilter: String, CaseIterable, Hashable { case ready = "Ready built", players = "From players", plots = "Plots", rundown = "Run-down" }

struct MarketHomesSection: View {
    let country: String
    var query = ""
    let chooseCountry: () -> Void
    let open: (HomesRoute) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var filter: MarketHomesFilter = .ready
    @State private var city = ""
    @State private var listings: [HomeListingRow] = []
    @State private var buildings: [PlaceSaleRow] = []
    @State private var loaded = false
    @State private var failure: String?

    var body: some View {
        VStack(spacing: MB.Space.m) {
            MBHScroll {
                ForEach(MarketHomesFilter.allCases, id: \.self) { (f: MarketHomesFilter) in
                    MBChip(title: f.rawValue, isSelected: filter == f) { filter = f }
                        .accessibilityIdentifier("mk-homes-" + f.rawValue)
                }
            }
            switch filter {
            case .ready: ready
            case .players: players
            case .plots: plots
            case .rundown:
                countryHeader("Run-down homes")
                HomeFlipList(country: country, part: .offers) { (id: String) in open(.flip(id)) }
            }
        }
        .accessibilityIdentifier("homes-browse")
        .task(id: country) {
            await HomeUpkeep.run(store: store, online: online)
            await loadListings()
        }
    }

    private func loadListings() async {
        guard online.isSignedIn else { return }
        do {
            listings = try await HomeSales.read(country: country, service: online.service)
            buildings = try await online.service.placesForSale(country: country, kind: "buildingForSale")
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
        loaded = true
    }

    private func matches(_ text: String) -> Bool {
        let q: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return q.isEmpty || text.lowercased().contains(q)
    }

    private func countryHeader(_ headline: String) -> some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            Text(headline).mbText(.screenTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            MBChip(title: store.engine?.marketCountryName(country) ?? country, icon: .globe) { chooseCountry() }
        }
    }

    private var readySummary: HomesBrowseSummary? {
        let wanted: String = city
        let land: String = country
        return store.summary("homes.browse.\(land).\(wanted)", { HomesBrowseSummary.make($0, country: land, city: wanted) })
    }

    @ViewBuilder private var ready: some View {
        if let s = readySummary {
            countryHeader(Figures.counted(s.offers.count, "home for sale", "homes for sale"))
            MBHScroll {
                ForEach(s.cities) { (c: HomeCityChoice) in
                    MBChip(title: c.name, isSelected: c.id == s.city) { city = c.id }
                }
            }
            ForEach(s.offers.filter { matches($0.title + " " + $0.line) }) { (card: HomeCard) in
                HomeCardRow(card: card) { open(.offer(card.id)) }
            }
        }
    }

    @ViewBuilder private var players: some View {
        let found: [HomeListingRow] = listings.filter { matches($0.title + " " + $0.city) }
        let places: [PlaceSaleRow] = buildings.filter { matches($0.name) }
        if !online.isSignedIn {
            Text("Other players sell here").mbText(.screenTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
            Text("Sign in to see homes from players.").mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
            Button("Sign in") { _ = AccountGate.shared.stops(.cityPlace) }.buttonStyle(MBPrimaryButtonStyle())
            door("Ready built homes", "You can buy these now", "sale-door-ready") { filter = .ready }
            door("Plots", "Build a home of your own", "sale-door-plots") { filter = .plots }
        } else if let failure {
            countryHeader("The list did not load")
            Text(failure).mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
            Button("Try again") { Task { await loadListings() } }.buttonStyle(MBPrimaryButtonStyle())
            door("Ready built homes", "You can buy these now", "sale-door-ready") { filter = .ready }
        } else if !loaded {
            countryHeader("Looking for places")
        } else if found.isEmpty && places.isEmpty {
            countryHeader("No homes from players here yet")
            if let s = readySummary, !s.offers.isEmpty {
                HomeHeading(text: "Ready built, for sale today")
                ForEach(Array(s.offers.prefix(2))) { (card: HomeCard) in
                    HomeCardRow(card: card) { open(.offer(card.id)) }
                }
                Button("See all ready built homes") { filter = .ready }.buttonStyle(MBPrimaryButtonStyle())
            }
        } else {
            countryHeader(Figures.counted(found.count + places.count, "place for sale", "places for sale"))
            if !found.isEmpty {
                HomeHeading(text: "Homes")
                HomeCardGrid(items: found.map(\.card)) { (id: String) in open(.listing(id)) }
            }
            if !places.isEmpty {
                HomeHeading(text: "Buildings")
                HomeCardGrid(items: places.map(\.card)) { (id: String) in
                    if let row = places.first(where: { $0.id == id }) { open(.place(row)) }
                }
            }
        }
    }

    @ViewBuilder private var plots: some View {
        countryHeader("Plots to buy")
        PlayerPlaceCards(country: country, kind: "plot", title: "Plots from players", query: query, open: open)
        StateLandList(country: country, open: open)
        HStack(spacing: MB.Space.s) {
            Button("Build a home") { open(.designs) }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("homes-build")
            Button("Buy land") { store.push(.findLand(nil)) }
                .buttonStyle(MBSecondaryButtonStyle())
                .accessibilityIdentifier("mk-homes-land")
        }
    }

    private func door(_ title: String, _ detail: String, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { PlotMoreRow(icon: nil, title: title, detail: detail) }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
    }
}

struct MarketHomeListings: View {
    let open: (HomesRoute) -> Void
    @Environment(OnlineSession.self) private var online
    @State private var rows: [HomeListingRow] = []
    @State private var places: [PlaceSaleRow] = []
    @State private var failure: String?

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if let failure { MBEmptyState.error(title: failure, retry: { Task { await load() } }) }
            placeSection("Your places for sale", places.filter { $0.mine == true && $0.status != "sold" })
            placeSection("Places you want", places.filter { $0.mine != true && $0.status != "sold" })
            section("Your homes for sale", rows.filter { $0.mine && $0.status != "sold" })
            section("Homes you want", rows.filter { !$0.mine && $0.status != "sold" })
        }
        .task { await load() }
    }

    private func load() async {
        guard online.isSignedIn else { return }
        do {
            rows = try await online.service.myHomeListings()
            places = try await online.service.myPlaceSales()
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }

    @ViewBuilder private func placeSection(_ title: String, _ found: [PlaceSaleRow]) -> some View {
        if !found.isEmpty {
            HomeHeading(text: title)
            HomeCardGrid(items: found.map(\.card)) { (id: String) in
                if let row = found.first(where: { $0.id == id }) { open(.place(row)) }
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ found: [HomeListingRow]) -> some View {
        if !found.isEmpty {
            HomeHeading(text: title)
            HomeCardGrid(items: found.map(\.card)) { (id: String) in open(.listing(id)) }
        }
    }
}

struct HomeCardRow: View {
    let card: HomeCard
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HomePhoto(source: HomePictures.photo(countryCode: card.countryCode, tier: card.tier, luxuryItemID: card.luxuryItemID), ratio: 1.6, fills: true)
                HStack(alignment: .firstTextBaseline) {
                    Text(card.title).mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(card.price).mbText(.rowFigure, color: MB.ink)
                }
                Text(card.line).mbText(.caption, color: MB.inkSoft)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
