import SwiftUI
import GameCore
import Property
import Countries
import Simulation

enum HomesTab: String, CaseIterable, Hashable { case browse = "Browse", yours = "Yours", flip = "Flip", garage = "Garage" }

enum HomesRoute: Hashable, Identifiable {
    case offer(String)
    case home(String)
    case listing(String)
    case designs
    case flip(String)
    var id: Self { self }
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

struct HomesApp: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    @DayKept("homes") private var tab: HomesTab = .browse
    @State private var city = ""
    @State private var country = ""
    @State private var opened: HomesRoute?
    @State private var listings: [HomeListingRow] = []

    var body: some View {
        page
            .mbScreen(title: "Homes", pinned: {
                MBSegmented(selection: $tab, items: HomesTab.allCases, title: { (t: HomesTab) -> String in t.rawValue }, label: "Homes pages")
                    .padding(.horizontal, MB.Space.page)
            }, trailing: { EmptyView() })
            .navigationDestination(item: $opened) { (route: HomesRoute) in destination(route) }
            .onAppear {
                if store.engine?.state.homesRecord.landSize != nil { store.act { (e: inout GameEngine) in e.forgetHomePlotSize() } }
                take()
                takeBuilt()
                if online.isSignedIn { Task { await HomeShowing.refresh(store: store, service: online.service, leaving: false) } }
            }
            .onChange(of: store.appRequest) { _, _ in take() }
            .task(id: "\(store.engine?.state.week ?? 0).\(country)") { await refresh() }
            .onChange(of: store.engine?.builtHome()) { _, _ in takeBuilt() }
            .onDisappear {
                if opened == nil, online.isSignedIn { Task { await HomeShowing.refresh(store: store, service: online.service, leaving: true) } }
            }
    }

    private func take() {
        guard let key = store.takeHomeRequest() else { return }
        tab = .yours
        opened = .home(key)
    }

    private func takeBuilt() {
        guard let key = store.engine?.builtHome() else { return }
        store.act { (e: inout GameEngine) in e.clearBuiltHome() }
        tab = .yours
        opened = .home(key)
    }

    private func refresh() async {
        guard online.isSignedIn, let home = store.engine?.homeCountry.code else { return }
        await online.bookSettlements(store: store)
        await HomeSales.recover(store: store, service: online.service)
        await HomeRentals.sync(store: store, service: online.service)
        listings = await HomeSales.forSale(country: country.isEmpty ? home : country, service: online.service)
    }

    @ViewBuilder private func destination(_ route: HomesRoute) -> some View {
        switch route {
        case .offer(let id): HomeOfferPage(offerID: id) { (key: String) in opened = .home(key) }
        case .home(let key): HomePage(homeKey: key) { opened = nil }
        case .designs: HomeDesignsPage { (classID: HomeClassID, plot: BuildingKind) in
            opened = nil
            store.buildHome(classID, plot: plot)
        }
        case .flip(let id): HomeFlipPage(flipID: id, country: store.engine?.homeCountry.code ?? "")
        case .listing(let id): HomeListingPage(listing: listings.first { $0.id == id }) { (key: String) in opened = .home(key) }
        }
    }

    @ViewBuilder private var page: some View {
        switch tab {
        case .browse: browse
        case .yours: yours
        case .flip: HomeFlipList(country: store.engine?.homeCountry.code ?? "") { (id: String) in opened = .flip(id) }
        case .garage: HomeGaragePage()
        }
    }

    @ViewBuilder private var browse: some View {
        let wanted: String = city
        let land: String = country
        if let s = store.summary("homes.browse.\(land).\(wanted)", { HomesBrowseSummary.make($0, country: land, city: wanted) }) {
            MBScroll {
                MBHScroll {
                    ForEach(s.countries) { (c: HomeCityChoice) in
                        MBChip(title: c.name, isSelected: c.id == s.country) {
                            country = c.id
                            city = ""
                        }
                    }
                }
                MBHScroll {
                    ForEach(s.cities) { (c: HomeCityChoice) in
                        MBChip(title: c.name, isSelected: c.id == s.city) { city = c.id }
                    }
                }
                Button("Build a home") { opened = .designs }
                    .buttonStyle(MBSecondaryButtonStyle())
                    .accessibilityIdentifier("homes-build")
                ForEach(s.offers) { (card: HomeCard) in
                    HomeCardRow(card: card) { opened = .offer(card.id) }
                }
                if !listings.isEmpty {
                    Text("From players").mbText(.overline, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(listings) { (l: HomeListingRow) in
                        Button { opened = .listing(l.id) } label: {
                            MBRow(title: l.title, subtitle: l.seller ?? "", chevron: true) {
                                Text(store.engine?.homeCurrency.compact(l.price) ?? "").mbText(.rowFigure, color: MB.ink)
                            }
                        }
                        .buttonStyle(MBRowButtonStyle())
                    }
                }
            }
            .accessibilityIdentifier("homes-browse")
        }
    }

    @ViewBuilder private var yours: some View {
        if let s = store.summary("homes.yours", HomesYoursSummary.make) {
            MBScroll {
                if s.homes.isEmpty {
                    MBEmptyState.nothingYet(title: "No homes yet", actionTitle: "Browse homes") { tab = .browse }
                } else {
                    Text("Running costs \(s.weekly) a week").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(s.homes) { (card: HomeCard) in
                        HomeCardRow(card: card) { opened = .home(card.id) }
                    }
                }
                Text("Collections").mbText(.overline, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 0) {
                    ForEach(s.plaques) { (p: HomeCollectionRead) in
                        MBRow(title: p.id.title) {
                            Text(p.earned ? "Plaque" : "\(p.have) of \(p.target)").mbText(.rowFigure, color: p.earned ? MB.gain : MB.inkSoft)
                        }
                        MBHairline()
                    }
                }
            }
            .accessibilityIdentifier("homes-yours")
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
