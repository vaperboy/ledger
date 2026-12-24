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
    case home(HomesRoute)

    var title: String {
        switch self {
        case .item: return "Listing"
        case .inventory: return "Your item"
        case .material: return "Material"
        case .home: return "Home"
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
    let deals: [MarketItem]
    let rest: [MarketItem]
}

struct MarketplaceApp: View {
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
    @State private var filtering = false
    @State private var sheet: TradeSheet?
    @State private var landing = false
    @State private var focus: MarketEquipmentFocus?
    @State private var playerItems: [MarketItem] = []
    @State private var dealsOnly = false
    @State private var needsOpen = false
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
                           choose: { (m: MarketSection) in selection.open(m) })
                    .padding(.bottom, MB.Space.xs)
            }, trailing: {
                MarketSellButton(selected: currentSection == .sell) { selection.open(.sell) }
            })
            .environment(\.mbHeaderHelp, sectionHelp)
            .navigationDestination(item: $opened) { (r: MarketplaceRoute) in destination(r) }
            .mbSheet(isPresented: $filtering, title: "Filter", detent: .fit) {
                MarketFilterSheet(category: $category, sort: $sort, recentOnly: $recentOnly, onlineOnly: $onlineOnly,
                                  countryName: store.engine?.marketCountryName(browsedCountry) ?? "",
                                  chooseCountry: {
                                      filtering = false
                                      sheet = .country
                                  })
            }
            .mbSheet(isPresented: $needsOpen, title: "What you need", detent: .fit) { needsSheet }
            .mbSheet(item: $sheet, title: sheetTitle, detent: .full) { (item: TradeSheet) in sheetBody(item).environment(store) }
            .task { await players.watch(online) }
            .task { await keepBusinessesFresh() }
            .task { landOnEquipment() }
            .task { landOnHomes() }
            .onChange(of: store.appRequest) { _, _ in landOnHomes() }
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

    private func open(_ target: MarketplaceRoute) {
        MBHaptics.play(.tick)
        opened = target
        after(0.38) { MBHaptics.play(.open) }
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
        dealsOnly = false
        focus = wanted
        selection.marketMode = .browse
        if case .listing(let id) = MarketLanding.decide(matchingListingIDs: matching.map { (i: MarketItem) -> String in i.id }), let item = matching.first(where: { (i: MarketItem) -> Bool in i.id == id }) { open(item) }
    }

    private func shop(_ summary: MarketShopSummary) {
        if summary.needs.count == 1, let only = summary.needs.first {
            shopFor(companyID: summary.companyID, equipmentID: only.id)
        } else {
            needsOpen = true
        }
    }

    private var needsSheet: some View {
        let summary = store.summary("mk.shop") { MarketShopSummary.make($0) }
        return VStack(spacing: MB.Space.xs) {
            ForEach(summary?.needs ?? []) { (need: MarketShopNeed) in
                Button {
                    needsOpen = false
                    shopFor(companyID: summary?.companyID ?? 0, equipmentID: need.id)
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
        if case .home(let route) = r {
            HomesRouteView(route: route, country: browsedCountry) { opened = nil }
                .mbPhoneStyle(PhoneApp.marketplace.look)
        } else {
            page(r)
        }
    }

    @ViewBuilder private func page(_ r: MarketplaceRoute) -> some View {
        Group {
            switch r {
            case .item(let id):
                if let item = current(id) {
                    MarketListingPage(model: players, item: item, onClose: { opened = nil }, onBought: { (toSell: Bool) in
                        landing = toSell
                        opened = nil
                    })
                    .id(item.id)
                } else {
                    MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Back", action: { opened = nil })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            case .inventory(let id):
                InventoryItemPage(model: players, itemID: id)
            case .material(let good):
                MaterialPage(good: GoodID(rawValue: good), countryCode: browsedCountry)
            case .home:
                EmptyView()
            }
        }
        .marketScreen(title: r.title, subtitle: "Marketplace")
        .mbPhoneStyle(PhoneApp.marketplace.look)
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
            LevelGuard(feature: .auctions) { AuctionsApp() }
        case .deals:
            MarketDealsView(model: players)
        case .sell:
            MarketSellView(model: players, onSell: { (target: TradeSheet) in sheet = target }, onOpenItem: { (id: String) in open(.inventory(id)) })
        case .mine:
            MarketMyListings(open: { (item: MarketItem) in open(item) }, sellSomething: { sheet = .picker }, model: players, openHome: { (route: HomesRoute) in open(.home(route)) })
        }
    }

    private func sheetTitle(_ item: TradeSheet) -> String {
        switch item {
        case .sell: return "Put it up for sale"
        case .picker: return "What do you want to sell?"
        case .country: return "Browse a country"
        }
    }

    @ViewBuilder private func sheetBody(_ item: TradeSheet) -> some View {
        switch item {
        case .sell(let target): TradeListingEditor(target: target, listed: { selection.marketMode = .mine })
        case .picker: TradeSellPicker(choose: { (t: TradeSellTarget) in sheet = .sell(t) })
        case .country: countrySheet
        }
    }

    private var countrySheet: some View {
        VStack(spacing: MB.Space.xs) {
            ForEach(store.engine?.marketCountryChoices ?? [], id: \.code) { (c: (code: String, name: String)) in
                MBChoiceRow(title: c.name, selected: c.code == browsedCountry) {
                    countryCode = c.code
                    sheet = nil
                }
                .accessibilityIdentifier("mk-country-" + c.code)
            }
        }
        .padding(MB.Space.page)
    }

    private var filterOn: Bool { recentOnly || onlineOnly || category != nil || sort != .newest }

    @ViewBuilder private var activeFilters: some View {
        if let category {
            MBChip(title: category.rawValue, icon: .close, isSelected: true) { self.category = nil }
                .accessibilityLabel("Showing " + category.rawValue + ". Show all listings")
                .accessibilityIdentifier("mk-chip-on")
        }
        if let focus {
            MBChip(title: focus.name, icon: .close, isSelected: true) { self.focus = nil }
                .accessibilityLabel("Showing " + focus.name + ". Show all listings")
                .accessibilityIdentifier("mk-focus")
        }
        if dealsOnly {
            MBChip(title: "Deals", icon: .close, isSelected: true) { dealsOnly = false }
                .accessibilityLabel("Showing deals. Show all listings")
                .accessibilityIdentifier("mk-deals-only")
        }
    }

    private var narrowed: Bool {
        category != nil || focus != nil || dealsOnly || recentOnly || onlineOnly || sort != .newest || !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func searchPrompt(_ n: Int) -> String {
        n == 0 ? "Search the whole Marketplace" : (n == 1 ? "Search 1 listing" : "Search \(n.formatted()) listings")
    }

    @ViewBuilder private var browsePage: some View {
        let code: String = browsedCountry
        if let summary = store.summary("mk.browse.\(code)", { MarketEngineSummary.make($0, countryCode: code) }) {
            browseScroll(shelves: browseShelves(summary.items + playerItems))
        } else {
            skeleton
        }
    }

    private func browseShelves(_ all: [MarketItem]) -> MarketShelves {
        let scoped: [MarketItem] = focus.map { (f: MarketEquipmentFocus) -> [MarketItem] in
            all.filter { (i: MarketItem) -> Bool in f.matches(family: i.family, listingTradeID: i.tradeID) }
        } ?? all
        let found: [MarketItem] = MarketBrowse.visible(scoped, category: category, query: query, recentOnly: recentOnly, onlineOnly: onlineOnly, sort: sort)
        let shown: [MarketItem] = dealsOnly ? found.filter { (i: MarketItem) -> Bool in i.off > 0 } : found
        let deals: [MarketItem] = narrowed ? [] : MarketBrowse.deals(found, limit: 4)
        let dealIDs: Set<String> = Set(deals.map { (i: MarketItem) -> String in i.id })
        let rest: [MarketItem] = shown.filter { (i: MarketItem) -> Bool in !dealIDs.contains(i.id) }
        return MarketShelves(total: all.count, shown: shown.count, deals: deals, rest: rest)
    }

    private func browseScroll(shelves: MarketShelves) -> some View {
        MBScroll {
            shopBlock
            MarketSearchBar(query: $query, placeholder: searchPrompt(shelves.total), filterOn: filterOn, filter: { filtering = true })
            activeFilters
            if category == nil && !narrowed {
                Button { category = .homes } label: { MBRow(title: "Homes", subtitle: "Ready built, from players, plots and run-down", chevron: true) }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("mk-homes")
            }
            if category != .homes { dealShelf(shelves) }
            if category == .homes {
                MarketHomesSection(country: browsedCountry, query: query, chooseCountry: { sheet = .country }, open: { (route: HomesRoute) in open(.home(route)) })
            } else if category == .materials {
                materialsList
            } else {
                listingShelf(shelves)
            }
        }
        .refreshable { await refreshAll() }
        .accessibilityIdentifier("mk-grid")
    }

    @ViewBuilder private var shopBlock: some View {
        if let shopping = store.summary("mk.shop", { MarketShopSummary.make($0) }), !shopping.needs.isEmpty, !narrowed {
            MarketShopBlock(summary: shopping) { shop(shopping) }
        }
    }

    @ViewBuilder private func dealShelf(_ shelves: MarketShelves) -> some View {
        if !shelves.deals.isEmpty {
            MarketSectionTitle(title: "Deals this week", actionTitle: "See all", actionID: "mk-deals-all") { dealsOnly = true }
            grid(shelves.deals)
        }
        if !shelves.deals.isEmpty && !shelves.rest.isEmpty {
            MarketSectionTitle(title: "All listings")
        }
    }

    @ViewBuilder private func listingShelf(_ shelves: MarketShelves) -> some View {
        if shelves.shown == 0 {
            emptyState(totalCount: shelves.total)
        } else if !shelves.rest.isEmpty {
            grid(shelves.rest)
        }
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

    private var materialsList: some View {
        VStack(spacing: MB.Space.l) {
            HStack {
                Spacer(minLength: MB.Space.s)
                MBChip(title: store.engine?.marketCountryName(browsedCountry) ?? "", icon: .globe) { sheet = .country }
                    .accessibilityIdentifier("mk-country-chip")
            }
            MaterialsList(countryCode: browsedCountry, query: query, open: { (good: GoodID) in open(.material(good.rawValue)) })
        }
    }

    @ViewBuilder private func emptyState(totalCount: Int) -> some View {
        if !players.loaded && online.isSignedIn && totalCount == 0 {
            ForEach(0..<4, id: \.self) { (_: Int) in MBSkeletonCard(kind: .half) }
        } else if totalCount == 0 {
            MBEmptyState.nothingYet(title: "Nothing is for sale here right now. New listings appear on their own as players list them.")
        } else if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            MBEmptyState.nothingFound(title: "Nothing matches \u{201C}" + query.trimmingCharacters(in: .whitespaces) + "\u{201D}. Try another word.", actionTitle: "Clear search", action: { query = "" })
        } else {
            MBEmptyState.nothingFound(title: "Nothing matches these filters.", actionTitle: "Show everything", action: {
                category = nil
                dealsOnly = false
                recentOnly = false
                onlineOnly = false
                focus = nil
            })
        }
    }

    private func refreshAll() async {
        async let feed: Void = players.refresh(online)
        async let world: Void = PlayerMarketGateway.shared.refresh(store: store)
        _ = await (feed, world)
    }
}
