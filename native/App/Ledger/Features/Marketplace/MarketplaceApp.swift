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
        case .auctionListing: return "Put it up for auction"
        case .home: return "Home"
        case .look(let route): return route.title
        }
    }
}

enum MarketSection: String, CaseIterable, Hashable {
    case browse = "Browse", auctions = "Auctions", bargains = "Bargains", deals = "Deals", sell = "Sell", mine = "My listings"

    var mode: MarketMode? {
        switch self {
        case .browse: return .browse
        case .deals: return .deals
        case .sell: return .sell
        case .mine: return .mine
        case .bargains: return .bargains
        case .auctions: return nil
        }
    }
}

enum MarketMode: String, CaseIterable, Hashable {
    case browse = "Browse", bargains = "Bargains", deals = "Deals", sell = "Sell", mine = "My listings"

    var section: MarketSection {
        switch self {
        case .browse: return .browse
        case .bargains: return .bargains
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
    @State private var dealsOnly = false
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
        dealsOnly = false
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
        case .item, .inventory, .material:
            reading(r)
        case .filter:
            MarketFilterPage(category: $category, sort: $sort, recentOnly: $recentOnly, onlineOnly: $onlineOnly,
                             countryCode: $countryCode)
                .environment(store)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        case .needs:
            taskPage(r) { needsSheet }
        case .deliveries:
            taskPage(r) { MarketDeliveriesPage() }
        case .look(let route):
            taskPage(r) { LookRoutePage(route: route, close: { opened = nil }) }
        case .trade(let item):
            trade(item, route: r)
        case .deal(let id, _, let toSign):
            taskPage(r) { DealScreen(dealID: id, model: players, toSign: toSign, onClose: { opened = nil }) }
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
            TradeSellPickerPage { (t: TradeSellTarget) in
                taskPage(.trade(.sell(t))) { TradeListingEditor(target: t, listed: { selection.marketMode = .mine }) }
            }
            .environment(store)
            .environment(\.popupClose, { opened = nil })
            .mbPhoneStyle(PhoneApp.marketplace.look)
        case .country:
            MarketCountryPage(countryCode: $countryCode, done: { opened = nil })
                .environment(store)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
    }

    private func reading(_ r: MarketplaceRoute) -> some View {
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
            default:
                EmptyView()
            }
        }
        .marketScreen(title: heading(r), subtitle: subheading(r))
        .mbPhoneStyle(PhoneApp.marketplace.look)
    }

    private func heading(_ r: MarketplaceRoute) -> String {
        if case .material(let good) = r { return MarketWords.good(good) }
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
        case .bargains:
            MarketBargainsPage(openAuctions: { selection.open(.auctions) })
        case .deals:
            MarketDealsView(model: players, open: { (d: MarketDeal, toSign: Bool) in open(.deal(id: d.id, name: d.otherName, toSign: toSign)) })
        case .sell:
            MarketSellView(model: players, onSell: { (target: TradeSheet) in open(.trade(target)) }, onOpenItem: { (id: String) in open(.inventory(id)) })
        case .mine:
            MarketMyListings(open: { (item: MarketItem) in open(item) }, sellSomething: { open(.trade(.picker)) }, openDeliveries: { open(.deliveries) }, model: players, openHome: { (route: HomesRoute) in open(.home(route)) })
        }
    }

    private var filterOn: Bool { recentOnly || onlineOnly || category != nil || sort != .newest }

    private var categoryChips: some View {
        MBHScroll(bleeds: false) {
            MBChip(title: "All", isSelected: category == nil) { category = nil }
                .accessibilityIdentifier("mk-cat-all")
            ForEach(MarketCategory.allCases, id: \.self) { (c: MarketCategory) in
                MBChip(title: c.rawValue, isSelected: category == c) { category = category == c ? nil : c }
                    .accessibilityIdentifier(category == c ? "mk-chip-on" : chipID(c))
            }
        }
    }

    private func chipID(_ c: MarketCategory) -> String {
        switch c {
        case .homes: return "mk-homes"
        case .looks: return "mk-looks"
        default: return "mk-cat-" + c.rawValue.lowercased()
        }
    }

    @ViewBuilder private var activeFilters: some View {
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
        n == 0 ? "Search the whole Marketplace" : (n == 1 ? "Search 1 listing" : "Search \(n.whole) listings")
    }

    @ViewBuilder private var browsePage: some View {
        let code: String = browsedCountry
        if let summary = store.summary("mk.browse.\(code)", { MarketEngineSummary.make($0, countryCode: code) }) {
            browseScroll(shelves: heldShelves(summary.items, code: code))
        } else {
            skeleton
        }
    }

    private func heldShelves(_ items: [MarketItem], code: String) -> MarketShelves {
        let scope: String = "\(store.revision)|\(code)|\(playersStamp)|\(String(describing: focus))|\(String(describing: category))"
        let key: String = scope + "|\(recentOnly)|\(onlineOnly)|\(dealsOnly)|\(sort.rawValue)|\(query)"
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
        let shown: [MarketItem] = dealsOnly ? found.filter { (i: MarketItem) -> Bool in i.off > 0 } : found
        let deals: [MarketItem] = narrowed ? [] : MarketBrowse.deals(found, limit: 4)
        let dealIDs: Set<String> = Set(deals.map { (i: MarketItem) -> String in i.id })
        let rest: [MarketItem] = shown.filter { (i: MarketItem) -> Bool in !dealIDs.contains(i.id) }
        return MarketShelves(total: all.count, shown: shown.count, deals: deals, rest: rest)
    }

    private func browseScroll(shelves: MarketShelves) -> some View {
        VStack(spacing: 0) {
            categoryChips.padding(.vertical, MB.Space.xs)
            browseList(shelves: shelves)
        }
    }

    private func browseList(shelves: MarketShelves) -> some View {
        MBScroll {
            shopBlock
            MarketSearchBar(query: $query, placeholder: searchPrompt(shelves.total), filterOn: filterOn, filter: { open(.filter) })
            activeFilters
            if category != .homes && category != .looks { dealShelf(shelves) }
            if category == .homes {
                MarketHomesSection(country: browsedCountry, query: query, sort: sort, chooseCountry: { open(.trade(.country)) }, open: openHomes)
                if !shelves.rest.isEmpty {
                    MarketSectionTitle(title: "Buildings and plots from private sellers")
                    grid(shelves.rest)
                }
            } else if category == .looks {
                LookBrowse(query: query, sort: sort)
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
        let homes: [HomeCard] = foundHomes
        if shelves.shown == 0 && homes.isEmpty {
            emptyState(totalCount: shelves.total)
        } else if !shelves.rest.isEmpty {
            grid(shelves.rest)
        }
        if !homes.isEmpty {
            MarketSectionTitle(title: "Homes for sale")
            ForEach(homes) { (card: HomeCard) in
                HomeCardRow(card: card) { openHomes(.offer(card.id)) }
            }
        }
    }

    private var foundHomes: [HomeCard] {
        guard category == nil, focus == nil, !dealsOnly, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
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

    private var materialsList: some View {
        VStack(spacing: MB.Space.l) {
            HStack {
                Spacer(minLength: MB.Space.s)
                MBChip(title: store.engine?.marketCountryName(browsedCountry) ?? "", icon: .globe) { open(.trade(.country)) }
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
