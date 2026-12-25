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

struct MyHome: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var line: String
    var value: String
    var status: String
    var statusGood: Bool
    var countryCode: String
    var tier: Int
    var luxuryItemID: String
    var about: String
}

struct HomeForSale: Equatable, Sendable {
    var title: String
    var price: String
    var countryCode: String
    var tier: Int
}

struct HomesYoursSummary: ScreenSummary {
    var homes: [MyHome]
    var lived: MyHome?
    var plaques: [HomeCollectionRead]
    var weekly: String
    var sample: HomeForSale?

    var others: [MyHome] { homes.filter { $0.id != lived?.id } }

    static func make(_ e: GameEngine) -> HomesYoursSummary {
        let cur: Currency = e.homeCurrency
        let owned: [Home] = e.homes()
        let cards: [MyHome] = owned.map { (h: Home) -> MyHome in card(h, cur) }
        let main: Home? = owned.first { $0.isMain }
        let cost: Double = owned.reduce(0) { $0 + e.homeWeeklyCost($1.id) }
        var sample: HomeForSale?
        if owned.isEmpty, let city = e.homeCities(countryCode: e.homeCountry.code).first,
           let offer = e.homeOffers(countryCode: e.homeCountry.code, cityID: city.id).first {
            sample = HomeForSale(title: offer.title, price: cur.amount(offer.price), countryCode: offer.countryCode, tier: HomeCatalog.homeClass(offer.classID).tier)
        }
        return HomesYoursSummary(homes: cards, lived: cards.first { $0.id == main?.id }, plaques: e.homeCollections(), weekly: cur.amount(cost), sample: sample)
    }

    private static func card(_ h: Home, _ cur: Currency) -> MyHome {
        let kind: String = h.className.lowercased()
        let article: String = "aeiou".contains(kind.first ?? "x") ? "An" : "A"
        var about: String = article + " " + kind + (h.cityName.isEmpty ? "." : " in " + h.cityName + ".")
        if h.isRented, let rent = h.tenancy?.lease.monthlyRent {
            about += " You rent it for \(cur.amount(rent)) a month."
        } else {
            about += " It is yours, worth \(cur.amount(h.value))."
        }
        var status: String = ""
        var good: Bool = false
        if h.isRented {
            status = "You rent it"
        } else {
            switch h.letting {
            case .none: break
            case .offered: status = "Looking for a tenant"
            case .let_, .luxuryRented:
                status = "Rented out"
                good = true
            }
        }
        return MyHome(id: h.id, title: h.title, line: [h.cityName, kind].filter { !$0.isEmpty }.joined(separator: ", "),
                      value: h.isRented ? "" : cur.amount(h.value), status: status, statusGood: good,
                      countryCode: h.countryCode, tier: h.tier, luxuryItemID: h.luxuryItemID, about: about)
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
    @State private var repairs = false

    var body: some View {
        list
            .mbScreen(title: "My home")
            .navigationDestination(isPresented: $repairs) { HomeRepairsPage().mbDayNightLook() }
            .closesOnRetap(of: .build) { repairs = false }
            .mbDayNightLook()
    }

    private func browse() { store.openHomesMarket() }

    @ViewBuilder private var list: some View {
        if let s = store.summary("homes.yours", HomesYoursSummary.make) {
            MBScroll {
                if s.homes.isEmpty {
                    none(s)
                } else {
                    owned(s)
                }
            }
            .accessibilityIdentifier("homes-yours")
        }
    }

    @ViewBuilder private func none(_ s: HomesYoursSummary) -> some View {
        if let sale = s.sample {
            HomeHeroPicture(source: HomePictures.photo(countryCode: sale.countryCode, tier: sale.tier))
                .overlay(alignment: .top) { MapPriceTag(title: sale.title + ", for sale", price: sale.price, fits: true).padding(.top, MB.Space.l) }
        }
        PlaceHeadline(title: "No homes yet.", sentence: "Rent or buy one. Then you can live in it, furnish it or let others rent it.")
        Button("Browse homes") { browse() }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("homes-browse-market")
        VStack(spacing: 0) {
            PlaceLinkRow(icon: .home, title: "Build a home", detail: "On a plot you own", identifier: "homes-build") { store.openHomesPage(.designs) }
            repairsRow("Fix a run-down home, fill a collection")
        }
    }

    @ViewBuilder private func owned(_ s: HomesYoursSummary) -> some View {
        if let hero = s.lived ?? s.homes.first {
            HomeHeroPicture(source: HomePictures.photo(countryCode: hero.countryCode, tier: hero.tier, luxuryItemID: hero.luxuryItemID))
            PlaceHeadline(title: s.lived == nil ? "You have \(Figures.counted(s.homes.count, "home", "homes"))." : "You live at \(hero.title).",
                          sentence: s.lived == nil ? "Open one to go inside." : hero.about)
            if s.lived != nil {
                Button("Go inside") { store.openListedHome(hero.id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("homes-go-inside")
            }
        }
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(s.lived == nil ? "Your homes" : "Your other homes").mbFace(15, 800, MB.gain)
                Spacer(minLength: MB.Space.s)
                Text(s.homes.count == 1 ? "It costs \(s.weekly) a week" : "All \(s.homes.count) cost \(s.weekly) a week")
                    .mbFace(13, 500, MB.inkSoft)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.bottom, MB.Space.xs)
            ForEach(s.others) { (home: MyHome) in
                MBHairline()
                MyHomeRow(home: home) { store.openListedHome(home.id) }
            }
        }
        HStack(spacing: MB.Space.m) {
            Button("Browse homes") { browse() }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("homes-browse-market")
            Button("Build a home") { store.openHomesPage(.designs) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("homes-build")
        }
        let plaques: Int = s.plaques.filter(\.earned).count
        repairsRow(plaques == 0 ? "Fix a run-down home, fill a collection" : Figures.counted(plaques, "plaque", "plaques") + " won")
    }

    private func repairsRow(_ detail: String) -> some View {
        PlaceLinkRow(icon: .wrench, title: "Repairs and collections", detail: detail, identifier: "homes-repairs") { repairs = true }
    }
}

struct HomeHeroPicture: View {
    let source: ArtSource?
    var ratio: CGFloat = 1.35
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HomePhoto(source: source, ratio: ratio, fills: true)
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [palette.ground.opacity(0), palette.ground], startPoint: .top, endPoint: .bottom)
                    .frame(height: 70)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, -MB.Space.page)
    }
}

struct MyHomeRow: View {
    let home: MyHome
    let open: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            HStack(spacing: MB.Space.m) {
                HomePhoto(source: HomePictures.photo(countryCode: home.countryCode, tier: home.tier, luxuryItemID: home.luxuryItemID), ratio: 1, fills: true)
                    .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text(home.title).mbFace(16, 800, MB.ink).lineLimit(2)
                        Spacer(minLength: MB.Space.s)
                        Text(home.value).mbFace(16, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    Text(home.line).mbFace(13, 500, MB.inkSoft)
                    if !home.status.isEmpty { Text(home.status).mbFace(13, 700, home.statusGood ? MB.gain : MB.inkSoft) }
                }
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .padding(.vertical, MB.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("home-row-" + home.id)
    }
}

struct MapPriceTag: View {
    var title: String = ""
    var price: String
    var fits: Bool
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            if !title.isEmpty { Text(title).mbFace(13, 700, MB.ink).lineLimit(1) }
            Text(price).mbFace(13, 800, fits ? MB.gain : MB.ink, .figure).lineLimit(1)
        }
        .minimumScaleFactor(0.6)
        .padding(.horizontal, MB.Space.s)
        .padding(.vertical, MB.Space.xs)
        .background(Capsule().fill(palette.surface))
        .padding(.horizontal, MB.Space.xs)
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
    func openHomesMarket(start: MarketHomesFilter? = nil) {
        homesMarketStart = start
        if appOpen(.marketplace) { openMarketHomes() } else { push(.homesForSale, hereWhenLocked: true) }
    }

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
        .onChange(of: store.homesMarketStart, initial: true) { _, wanted in
            guard let wanted else { return }
            filter = wanted
            store.homesMarketStart = nil
        }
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
