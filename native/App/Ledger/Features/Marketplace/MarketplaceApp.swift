import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import Simulation

enum MarketplaceRoute: Hashable {
    case item(String)
    case inventory(String)
    case material(String)
    case filter
    case needs
    case deliveries
    case trade(TradeSheet)
    case deal(id: String, name: String, toSign: Bool)
    case auction(String)
    case bargains
    case sellPicker(SellTab)
    case owned
    case leases
    case looksToSell
    case auctionListing(ArtifactItem)
    case home(HomesRoute)
    case look(LookRoute)

    var title: String {
        switch self {
        case .item: return "Listing"
        case .inventory: return "Your item"
        case .material: return "Material"
        case .filter: return "Filter"
        case .needs: return "What you need"
        case .deliveries: return "On the way to you"
        case .trade(.sell(_)): return "Put it up for sale"
        case .trade(.picker): return "What do you want to sell?"
        case .trade(.country): return "Browse a country"
        case .deal(_, let name, _): return "Deal with " + name
        case .auction: return "Auction"
        case .bargains: return "Bargains"
        case .sellPicker: return "What do you want to sell?"
        case .owned: return "Things you own"
        case .leases: return "On a lease"
        case .looksToSell: return "Looks"
        case .auctionListing: return "Put it up for auction"
        case .home: return "Home"
        case .look(let route): return route.title
        }
    }
}

enum MarketSection: String, CaseIterable, Hashable {
    case browse = "Browse", auctions = "Auctions", deals = "Deals", sell = "Sell", mine = "My listings"

    var mode: MarketMode? {
        switch self {
        case .browse: return .browse
        case .deals: return .deals
        case .sell: return .sell
        case .mine: return .mine
        case .auctions: return nil
        }
    }
}

enum MarketMode: String, CaseIterable, Hashable {
    case browse = "Browse", deals = "Deals", sell = "Sell", mine = "My listings"

    var section: MarketSection {
        switch self {
        case .browse: return .browse
        case .deals: return .deals
        case .sell: return .sell
        case .mine: return .mine
        }
    }
}

private struct MarketShelves {
    let total: Int
    let shown: Int
    let fresh: [MarketItem]
    let rest: [MarketItem]
}

private final class MarketShelfBox {
    var held: (key: String, shelves: MarketShelves)?
}

struct MarketplaceApp: View {
    @State private var shelfBox = MarketShelfBox()
    @State private var playersStamp = 0
    @Environment(\.mbTabActive) private var tabActive
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(PhoneTabSelection.self) private var selection
    @ObservedObject private var players = PlayerMarketModel.shared
    @Environment(\.dynamicTypeSize) private var type

    @State private var opened: MarketplaceRoute?
    @State private var category: MarketCategory?
    @State private var sort: MarketSort = .newest
    @State private var query = ""
    @State private var recentOnly = false
    @State private var onlineOnly = false
    @State private var countryCode: String?
    @DayKept("auctions") private var auctionPart: AuctionsApp.Part = .live
    @State private var landing = false
    @State private var focus: MarketEquipmentFocus?
    @State private var playerItems: [MarketItem] = []
    @State private var newOnly = false
    @State private var remembered: [String: MarketItem] = [:]

    @Environment(\.mbHeaderHelp) private var help

    private var mode: MarketMode { selection.marketMode }

    private var sectionHelp: MBHeaderHelp? {
        currentSection == .auctions ? MBHeaderHelp(title: "Auction rules", text: AuctionsApp.rulesText, key: help?.key ?? "") : help
    }

    private var currentSection: MarketSection { selection.tab == .auctions ? .auctions : selection.marketMode.section }

    private var shownSections: [MarketSection] {
        guard let e = store.engine else { return MarketSection.allCases }
        return MarketSection.shown(auctionsOpen: PhoneTab.auctions.visibility(e) == .open || selection.tab == .auctions)
    }

    private var browsedCountry: String { countryCode ?? store.engine?.marketHomeCountryCode ?? "" }

    var body: some View {
        content
            .marketScreen(title: "Marketplace", pinned: {
                MarketTabs(current: currentSection, items: shownSections.filter { (m: MarketSection) -> Bool in m != .sell }, deals: players.openDeals,
                           choose: { (m: MarketSection) in selection.open(m) }, pages: shownSections)
                    .padding(.bottom, MB.Space.xs)
            }, trailing: {
                MarketSellButton(selected: currentSection == .sell) { selection.open(.sell) }
            })
            .environment(\.mbHeaderHelp, sectionHelp)
            .environment(\.openLook, { (route: LookRoute) in opened = .look(route) })
            .navigationDestination(item: $opened) { (r: MarketplaceRoute) in destination(r) }
            .task { await players.watch(online) }
            .task(id: tabActive) { if tabActive { await keepBusinessesFresh() } }
            .task { landOnEquipment() }
            .task { landOnHomes(); landOnLook() }
            .onChange(of: store.appRequest) { _, _ in landOnHomes(); landOnLook() }
            .onAppear { recomputePlayers() }
            .onChange(of: players.listings) { _, _ in recomputePlayers() }
            .onChange(of: MBReceiptCenter.shared.current) { old, new in
                guard old != nil, new == nil, landing else { return }
                landing = false
                selection.marketMode = .sell
            }
    }

    private func after(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds / MBMotion.speed) { MainActor.assumeIsolated { body() } }
    }

    private func openHomes(_ route: HomesRoute) {
        if !store.openHomesPage(route) { open(.home(route)) }
    }

    private func open(_ target: MarketplaceRoute) {
        MBHaptics.play(.tick)
        opened = target
        after(0.38) { MBHaptics.play(.open) }
    }

    private func openPlayerListing(_ id: String) {
        if let e = store.engine, let l = (players.state.listings + players.listings).first(where: { (x: PlayerListing) -> Bool in x.id == id }),
           let item = MarketBrowse.playerItems([l], e, now: Date().timeIntervalSince1970).first {
            open(item)
        } else {
            open(.item("p" + id))
        }
    }

    private func open(_ item: MarketItem) {
        remembered[item.id] = item
        open(.item(item.id))
    }

    private func keepBusinessesFresh() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: PlayerMarketModel.foregroundSeconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await PlayerMarketGateway.shared.refresh(store: store)
        }
    }

    private func landOnEquipment() {
        guard let request = store.takeMarketEquipmentRequest() else { return }
        shopFor(companyID: request.companyID, equipmentID: request.equipmentID)
    }

    private func landOnLook() {
        guard let look = store.takeMarketLookRequest() else { return }
        selection.marketMode = .sell
        open(.look(.sell(look)))
    }

    private func landOnHomes() {
        guard store.takeMarketHomesRequest() else { return }
        selection.marketMode = .browse
        query = ""
        category = .homes
    }

    private func shopFor(companyID: Int, equipmentID: String) {
        guard let e = store.engine, let co = e.state.company(companyID),
              let spec = e.data.catalog[co.type]?.allEquipment.first(where: { (s: EquipmentSpec) -> Bool in s.id == equipmentID }) else { return }
        let wanted = MarketEquipmentFocus(equipmentID: spec.id, tradeID: co.type, vehicleModels: spec.vehicleModels ?? [], name: spec.name)
        _ = store.act { (g: inout GameEngine) -> Int in g.machineOffers(tradeID: co.type, equipmentID: spec.id, countryCode: co.countryCode).count }
        let refreshed: GameEngine = store.engine ?? e
        let matching: [MarketItem] = MarketBrowse.engineItems(refreshed, countryCode: co.countryCode).filter { (i: MarketItem) -> Bool in
            !i.mine && wanted.matches(family: i.family, listingTradeID: i.tradeID)
        }
        countryCode = co.countryCode
        category = nil
        query = ""
        recentOnly = false
        newOnly = false
        focus = wanted
        selection.marketMode = .browse
        if case .listing(let id) = MarketLanding.decide(matchingListingIDs: matching.map { (i: MarketItem) -> String in i.id }), let item = matching.first(where: { (i: MarketItem) -> Bool in i.id == id }) { open(item) }
    }

    private func shop(_ summary: MarketShopSummary) {
        if summary.needs.count == 1, let only = summary.needs.first {
            shopFor(companyID: summary.companyID, equipmentID: only.id)
        } else {
            open(.needs)
        }
    }

    private var needsSheet: some View {
        let summary = store.summary("mk.shop") { MarketShopSummary.make($0) }
        return VStack(spacing: MB.Space.xs) {
            ForEach(summary?.needs ?? []) { (need: MarketShopNeed) in
                Button {
                    let company: Int = summary?.companyID ?? 0
                    let equipment: String = need.id
                    opened = nil
                    after(MBMotion.medium) { shopFor(companyID: company, equipmentID: equipment) }
                } label: {
                    MBRow(title: need.name, subtitle: need.detail, chevron: true)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("mk-need-" + need.id)
            }
        }
        .padding(MB.Space.page)
    }

    private func recomputePlayers() {
        guard let e = store.engine else { return }
        playerItems = MarketBrowse.playerItems(players.listings, e, now: Date().timeIntervalSince1970)
        playersStamp &+= 1
    }

    static func shoppers(_ e: GameEngine) -> [Company] {
        e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
    }

    static func shopper(_ e: GameEngine, _ companyID: Int) -> Company? {
        if let c = e.state.company(companyID), c.status.isLive { return c }
        return shoppers(e).first
    }

    @ViewBuilder private var content: some View {
        if store.engine != nil {
            MBPager(items: shownSections,
                    selection: Binding(get: { currentSection }, set: { (m: MarketSection) in selection.open(m) })) { (m: MarketSection) in
                sectionPage(m)
            }
        } else {
            skeleton
        }
    }

    private var skeleton: some View {
        MBScroll {
            ForEach(0..<3, id: \.self) { (_: Int) in MBSkeletonCard(kind: .wide) }
        }
    }

    @ViewBuilder private func destination(_ r: MarketplaceRoute) -> some View {
        switch r {
        case .home(let route):
            HomesRouteView(route: route, country: browsedCountry) { opened = nil }
                .mbPhoneStyle(PhoneApp.marketplace.look)
        case .item, .material:
            reading(r)
        case .inventory(let id):
            InventoryItemPage(model: players, itemID: id, listed: { opened = nil; selection.marketMode = .mine }, openListing: { (listing: String) in openPlayerListing(listing) })
                .environment(store)
                .environment(online)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        case .filter:
            MarketFilterPage(category: $category, sort: $sort, recentOnly: $recentOnly, onlineOnly: $onlineOnly,
                             countryCode: $countryCode, count: { (c: MarketCategory?, recent: Bool, sellers: Bool) -> Int in matching(c, recent, sellers) }, done: { opened = nil })
                .environment(store)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        case .needs:
            taskPage(r) { needsSheet }
        case .deliveries:
            taskPage(r) { MarketDeliveriesPage() }
        case .bargains:
            pushed(r) { MarketBargainsPage(openAuctions: { opened = nil; selection.open(.auctions) }) }
        case .sellPicker(let tab):
            sellPicker(tab)
        case .owned:
            pushed(r) { MarketOwnedPage(openItem: { (id: String) in opened = .inventory(id) }) }
        case .leases:
            pushed(r) { MarketLeasePage() }
        case .looksToSell:
            pushed(r) { MarketLooksToSellPage() }
        case .look(let route):
            taskPage(r) { LookRoutePage(route: route, close: { opened = nil }) }
        case .trade(let item):
            trade(item, route: r)
        case .deal(let id, _, let toSign):
            DealScreen(dealID: id, model: players, toSign: toSign, onClose: { opened = nil })
                .environment(store)
                .environment(online)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        case .auction(let id):
            taskPage(r) { AuctionPopup(auctionID: id, onDone: { opened = nil }) }
        case .auctionListing(let item):
            taskPage(r) {
                ListingCard(item: item) { (listed: Bool) in
                    if listed { auctionPart = .mine }
                    opened = nil
                }
            }
        }
    }

    private func taskPage<Content: View>(_ r: MarketplaceRoute, @ViewBuilder content: () -> Content) -> some View {
        MBTaskPage(title: r.title, subtitle: "Marketplace") { content() }
            .environment(store)
            .environment(online)
            .environment(\.popupClose, { opened = nil })
            .environment(\.mbAccent, PhoneApp.marketplace.look.accentPair)
            .mbPhoneStyle(PhoneApp.marketplace.look)
    }

    @ViewBuilder private func trade(_ item: TradeSheet, route: MarketplaceRoute) -> some View {
        switch item {
        case .sell(let target):
            taskPage(route) { TradeListingEditor(target: target, listed: { selection.marketMode = .mine }) }
        case .picker:
            sellPicker(.machines)
        case .country:
            MarketCountryPage(countryCode: $countryCode, done: { opened = nil })
                .environment(store)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
    }

    private func sellPicker(_ start: SellTab) -> some View {
        TradeSellPickerPage(start: start, seeForSale: { opened = nil; selection.marketMode = .browse }) { (t: TradeSellTarget) in
            taskPage(.trade(.sell(t))) { TradeListingEditor(target: t, listed: { opened = nil; selection.marketMode = .mine }) }
        }
        .environment(store)
        .environment(\.popupClose, { opened = nil })
        .mbPhoneStyle(PhoneApp.marketplace.look)
    }

    private func pushed<Content: View>(_ r: MarketplaceRoute, @ViewBuilder content: () -> Content) -> some View {
        content()
            .environment(store)
            .environment(online)
            .environment(\.openLook, { (route: LookRoute) in opened = .look(route) })
            .marketScreen(title: r.title)
            .mbPhoneStyle(PhoneApp.marketplace.look)
    }

    private func reading(_ r: MarketplaceRoute) -> some View {
        Group {
            switch r {
            case .item(let id):
                if let item = current(id) {
                    MarketListingPage(model: players, item: item, onClose: { opened = nil }, onBought: { (toSell: Bool) in
                        landing = toSell
                        opened = nil
                    }, onOwned: { opened = .owned }, onDeal: { (d: MarketDeal) in opened = .deal(id: d.id, name: d.otherName, toSign: false) })
                    .id(item.id)
                } else {
                    MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Back", action: { opened = nil })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            case .material(let good):
                MaterialPage(good: GoodID(rawValue: good), countryCode: browsedCountry)
            default:
                EmptyView()
            }
        }
        .marketScreen(title: heading(r), subtitle: subheading(r))
        .mbPhoneStyle(PhoneApp.marketplace.look)
    }

    private func heading(_ r: MarketplaceRoute) -> String {
        if case .material(let good) = r { return MarketWords.good(good) }
        if case .item(let id) = r, let item = current(id) {
            if item.playerListingID != nil { return item.title }
            if item.mine { return "Your listing" }
        }
        return r.title
    }

    private func subheading(_ r: MarketplaceRoute) -> String {
        guard case .material = r, let name = store.engine?.marketCountryName(browsedCountry) else { return "Marketplace" }
        return "Marketplace, " + name
    }

    private func current(_ id: String) -> MarketItem? {
        let code: String = browsedCountry
        let fresh: MarketItem? = store.summary("mk.browse.\(code)") { MarketEngineSummary.make($0, countryCode: code) }?.items.first { (i: MarketItem) -> Bool in i.id == id }
        return fresh ?? playerItems.first { (i: MarketItem) -> Bool in i.id == id } ?? remembered[id]
    }

    @ViewBuilder private func sectionPage(_ section: MarketSection) -> some View {
        switch section {
        case .browse:
            browsePage
        case .auctions:
            LevelGuard(feature: .auctions) {
                AuctionsApp(open: { (id: String) in opened = .auction(id) }, list: { (item: ArtifactItem) in opened = .auctionListing(item) })
            }
        case .deals:
            MarketDealsView(model: players, open: { (d: MarketDeal, toSign: Bool) in open(.deal(id: d.id, name: d.otherName, toSign: toSign)) },
                            seeForSale: { selection.marketMode = .browse }, seeOwned: { open(.owned) }, seeListing: { (id: String) in openPlayerListing(id) })
        case .sell:
            MarketSellView(model: players, onSell: { (target: TradeSheet) in open(.trade(target)) }, open: { (route: MarketplaceRoute) in open(route) },
                           seeForSale: { selection.marketMode = .browse })
        case .mine:
            MarketMyListings(open: { (item: MarketItem) in open(item) }, sellSomething: { open(.trade(.picker)) }, openDeliveries: { open(.deliveries) }, model: players, openHome: { (route: HomesRoute) in open(.home(route)) })
        }
    }

    private var filterOn: Bool { recentOnly || onlineOnly || category != nil || sort != .newest }

    private var narrowed: Bool {
        filterOn || focus != nil || newOnly || !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func searchPrompt(_ n: Int) -> String {
        if category == .materials { return "Search materials" }
        if narrowed { return n == 1 ? "Search 1 listing" : "Search \(n.whole) listings" }
        return n == 0 ? "Search" : (n == 1 ? "Search 1 thing" : "Search \(n.whole) things")
    }

    @ViewBuilder private var activeFilters: some View {
        if narrowed {
            WrapRow(spacing: MB.Space.s) {
                if let category {
                    filterChip(category.rawValue, "mk-chip-on") { self.category = nil }
                }
                if let focus {
                    filterChip(focus.name, "mk-focus") { self.focus = nil }
                }
                if newOnly { filterChip("New today", "mk-chip-new") { newOnly = false } }
                if recentOnly { filterChip("Last 3 days", "mk-chip-recent") { recentOnly = false } }
                if onlineOnly { filterChip("Online", "mk-chip-online") { onlineOnly = false } }
                if category == .materials {
                    MBChip(title: store.engine?.marketCountryName(browsedCountry) ?? "", icon: .globe, isSelected: true) { open(.trade(.country)) }
                        .accessibilityIdentifier("mk-country-chip")
                }
            }
        }
    }

    private func filterChip(_ title: String, _ id: String, clear: @escaping () -> Void) -> some View {
        MBChip(title: title, icon: .close, isSelected: true, action: clear)
            .accessibilityLabel("Showing " + title + ". Remove")
            .accessibilityIdentifier(id)
    }

    private func clearFilters() {
        category = nil
        sort = .newest
        recentOnly = false
        onlineOnly = false
        newOnly = false
        focus = nil
        query = ""
    }

    private func matching(_ category: MarketCategory?, _ recent: Bool, _ onlineSellers: Bool) -> Int {
        let code: String = browsedCountry
        let engine: [MarketItem] = store.summary("mk.browse.\(code)") { MarketEngineSummary.make($0, countryCode: code) }?.items ?? []
        return MarketBrowse.visible(engine + playerItems, category: category, query: "", recentOnly: recent, onlineOnly: onlineSellers, sort: .newest).count
    }

    @ViewBuilder private var browsePage: some View {
        let code: String = browsedCountry
        if let summary = store.summary("mk.browse.\(code)", { MarketEngineSummary.make($0, countryCode: code) }) {
            browseList(shelves: heldShelves(summary.items, code: code))
        } else {
            skeleton
        }
    }

    private func heldShelves(_ items: [MarketItem], code: String) -> MarketShelves {
        let scope: String = "\(store.revision)|\(code)|\(playersStamp)|\(String(describing: focus))|\(String(describing: category))"
        let key: String = scope + "|\(recentOnly)|\(onlineOnly)|\(newOnly)|\(sort.rawValue)|\(query)"
        if let held = shelfBox.held, held.key == key { return held.shelves }
        let made: MarketShelves = browseShelves(items + playerItems)
        shelfBox.held = (key, made)
        return made
    }

    private func browseShelves(_ all: [MarketItem]) -> MarketShelves {
        let scoped: [MarketItem] = focus.map { (f: MarketEquipmentFocus) -> [MarketItem] in
            all.filter { (i: MarketItem) -> Bool in f.matches(family: i.family, listingTradeID: i.tradeID) }
        } ?? all
        let found: [MarketItem] = MarketBrowse.visible(scoped, category: category, query: query, recentOnly: recentOnly, onlineOnly: onlineOnly, sort: sort)
        let shown: [MarketItem] = newOnly ? found.filter { (i: MarketItem) -> Bool in i.daysListed == 0 } : found
        let fresh: [MarketItem] = narrowed ? [] : Array(shown.filter { (i: MarketItem) -> Bool in i.daysListed == 0 && !i.mine }.prefix(4))
        let freshIDs: Set<String> = Set(fresh.map { (i: MarketItem) -> String in i.id })
        let rest: [MarketItem] = shown.filter { (i: MarketItem) -> Bool in !freshIDs.contains(i.id) }
        return MarketShelves(total: narrowed ? shown.count : all.count, shown: shown.count, fresh: fresh, rest: rest)
    }

    private var ownSection: Bool { category == .homes || category == .looks || category == .materials }

    private func browseList(shelves: MarketShelves) -> some View {
        MBScroll {
            browseTitle(shelves)
            MarketSearchBar(query: $query, placeholder: searchPrompt(shelves.total), filterOn: filterOn, filter: { open(.filter) })
            activeFilters
            if category == .homes {
                MarketHomesSection(country: browsedCountry, query: query, sort: sort, chooseCountry: { open(.trade(.country)) }, open: openHomes)
                if !shelves.rest.isEmpty {
                    MarketSectionTitle(title: "Buildings and plots from private sellers")
                    grid(shelves.rest)
                }
            } else if category == .looks {
                LookBrowse(query: query, sort: sort)
            } else if category == .materials {
                MaterialsList(countryCode: browsedCountry, query: query, open: { (good: GoodID) in open(.material(good.rawValue)) })
            } else {
                listingShelf(shelves)
            }
        }
        .refreshable { await refreshAll() }
        .accessibilityIdentifier("mk-grid")
    }

    @ViewBuilder private func browseTitle(_ shelves: MarketShelves) -> some View {
        if category == .materials {
            MarketPageTitle(title: "Materials in " + (store.engine?.marketCountryName(browsedCountry) ?? ""), line: "Price today, and the change in 4 of your weeks.")
        } else if !ownSection && narrowed && shelves.shown == 0 {
            MarketPageTitle(title: "Nothing matches these filters", line: MarketWords.nothing(category: category, recentOnly: recentOnly, onlineOnly: onlineOnly, query: query))
        } else if !ownSection && narrowed {
            MarketPageTitle(title: MarketWords.found(shelves.shown, category: category, sort: sort))
        } else if !narrowed, let shopping = store.summary("mk.shop", { MarketShopSummary.make($0) }), !shopping.needs.isEmpty {
            MarketShopBlock(summary: shopping) { shop(shopping) }
        }
    }

    @ViewBuilder private func listingShelf(_ shelves: MarketShelves) -> some View {
        let homes: [HomeCard] = foundHomes
        if shelves.shown == 0 && homes.isEmpty {
            emptyState(totalCount: shelves.total)
        } else {
            if !narrowed { MarketBargainShelf(openAll: { open(.bargains) }) }
            if !shelves.fresh.isEmpty {
                MarketSectionTitle(title: "New today", actionTitle: "See all", actionID: "mk-new-all") { newOnly = true }
                grid(shelves.fresh)
                if !shelves.rest.isEmpty { MarketSectionTitle(title: "All listings") }
            }
            if !shelves.rest.isEmpty { grid(shelves.rest) }
        }
        if !homes.isEmpty {
            MarketSectionTitle(title: "Homes for sale")
            ForEach(homes) { (card: HomeCard) in
                HomeCardRow(card: card) { openHomes(.offer(card.id)) }
            }
        }
    }

    private var foundHomes: [HomeCard] {
        guard category == nil, focus == nil, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let land: String = browsedCountry
        let offers: [HomeCard] = store.summary("homes.every.\(land)", { HomesBrowseSummary.everyOffer($0, country: land) })?.offers ?? []
        return HomeCard.ordered(HomeCard.found(offers, query: query), by: sort)
    }

    private func grid(_ items: [MarketItem]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.m, alignment: .top), count: type.isAccessibilitySize ? 1 : 2),
                  alignment: .leading, spacing: MB.Space.l) {
            ForEach(Array(items.enumerated()), id: \.element.id) { (index: Int, item: MarketItem) in
                Button { open(item) } label: { MarketCard(item: item) }
                    .buttonStyle(MBPressStyle())
                    .marketShelf(index)
                    .accessibilityIdentifier("mk-listing-" + item.id)
            }
        }
    }

    @ViewBuilder private func emptyState(totalCount: Int) -> some View {
        if narrowed {
            Button("Show everything") { clearFilters() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("mk-show-all")
        } else if !players.loaded && online.isSignedIn && totalCount == 0 {
            ForEach(0..<4, id: \.self) { (_: Int) in MBSkeletonCard(kind: .half) }
        } else {
            MBEmptyState.nothingYet(title: "Nothing is for sale here right now. New listings appear on their own as players list them.")
        }
    }

    private func refreshAll() async {
        async let feed: Void = players.refresh(online)
        async let world: Void = PlayerMarketGateway.shared.refresh(store: store)
        _ = await (feed, world)
    }
}
