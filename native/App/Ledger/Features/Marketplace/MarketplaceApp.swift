import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import Simulation

enum MarketplaceRoute: Hashable {
    case item(String)
    case inventory(String)

    var title: String {
        switch self {
        case .item: return "Listing"
        case .inventory: return "Your item"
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

struct MarketplaceBar: View {
    var deals: Int = 0

    @Environment(GameStore.self) private var store
    @Environment(PhoneTabSelection.self) private var selection

    private var items: [MarketSection] {
        guard let e = store.engine else { return MarketSection.allCases }
        return MarketSection.shown(auctionsOpen: PhoneTab.auctions.visibility(e) == .open || selection.tab == .auctions)
    }

    private var current: MarketSection { selection.tab == .auctions ? .auctions : selection.marketMode.section }

    var body: some View {
        MBSegmented(selection: Binding(get: { current }, set: { selection.open($0) }), items: items, title: { (m: MarketSection) -> String in m.rawValue },
                    style: .tabs, label: "Marketplace sections", identifier: { (m: MarketSection) -> String in "phone-tab-" + m.rawValue },
                    badges: [.deals: deals])
            .overlay {
                HStack(spacing: 0) {
                    ForEach(items, id: \.self) { (m: MarketSection) in
                        if m == .sell {
                            Color.clear.mbReceiptTarget("mk-tab-sell")
                        } else {
                            Color.clear
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .padding(.horizontal, MB.Space.page)
    }
}

struct MarketplaceApp: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(PhoneTabSelection.self) private var selection
    @ObservedObject private var players = PlayerMarketModel.shared

    @State private var opened: MarketplaceRoute?
    @State private var category: MarketCategory?
    @State private var sort: MarketSort = .newest
    @State private var query = ""
    @State private var recentOnly = false
    @State private var onlineOnly = false
    @State private var countryCode: String?
    @State private var picking = false
    @State private var sorting = false
    @State private var filtering = false
    @State private var sheet: TradeSheet?
    @State private var landing = false
    @State private var focus: MarketEquipmentFocus?
    @State private var playerItems: [MarketItem] = []
    @State private var remembered: [String: MarketItem] = [:]
    private let storeSession = StoreSession.shared

    private var mode: MarketMode { selection.marketMode }

    private var currentSection: MarketSection { selection.tab == .auctions ? .auctions : selection.marketMode.section }

    private var shownSections: [MarketSection] {
        guard let e = store.engine else { return MarketSection.allCases }
        return MarketSection.shown(auctionsOpen: PhoneTab.auctions.visibility(e) == .open || selection.tab == .auctions)
    }

    private var browsedCountry: String { countryCode ?? store.engine?.marketHomeCountryCode ?? "" }

    var body: some View {
        content
            .mbScreen(title: "Marketplace", accent: PhoneApp.marketplace.mbAccent, pinned: {
                MarketplaceBar(deals: players.openDeals)
                    .padding(.bottom, MB.Space.xs)
            }, trailing: { if currentSection == .auctions { AuctionsCashPill() } })
            .navigationDestination(item: $opened) { (r: MarketplaceRoute) in destination(r) }
            .mbSheet(isPresented: $picking, title: "New listing", detent: .half) {
                MarketPickItemSheet(model: players, onPick: { (id: String) in
                    picking = false
                    open(.inventory(id))
                })
                .environment(store)
            }
            .mbSheet(isPresented: $sorting, title: "Sort", detent: .fit) { sortSheet }
            .mbSheet(isPresented: $filtering, title: "Filter", detent: .fit) { filterSheet }
            .mbSheet(item: $sheet, title: sheetTitle, detent: .full) { (item: TradeSheet) in sheetBody(item).environment(store) }
            .task { await players.watch(online) }
            .task { await keepBusinessesFresh() }
            .task { if !storeSession.loaded { await storeSession.load() } }
            .task { landOnEquipment() }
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
        guard let request = store.takeMarketEquipmentRequest(), let e = store.engine,
              let co = e.state.company(request.companyID), let spec = e.data.catalog[co.type]?.allEquipment.first(where: { (s: EquipmentSpec) -> Bool in s.id == request.equipmentID }) else { return }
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
        focus = wanted
        selection.marketMode = .browse
        if case .listing(let id) = MarketLanding.decide(matchingListingIDs: matching.map { (i: MarketItem) -> String in i.id }), let item = matching.first(where: { (i: MarketItem) -> Bool in i.id == id }) { open(item) }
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
            }
        }
        .mbScreen(title: r.title, subtitle: "Marketplace", accent: PhoneApp.marketplace.mbAccent)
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
            MarketSellView(model: players, gold: storeSession.gold, onChoose: { picking = true }, onSell: { (target: TradeSheet) in sheet = target }, onOpenItem: { (id: String) in open(.inventory(id)) })
        case .mine:
            MarketMyListings(open: { (item: MarketItem) in open(item) }, sellSomething: { sheet = .picker }, model: players)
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

    private var filterOn: Bool { recentOnly || onlineOnly }

    private var searchBar: some View {
        HStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBIconView(.magnifier, size: 18, color: MB.inkSoft)
                MBField(text: $query)
                    .overlay(alignment: .leading) {
                        if query.isEmpty {
                            Text("Search the whole Marketplace").mbText(.body, color: MB.inkFaint).padding(.leading, MB.Space.fieldInset).allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Search")
                    .accessibilityIdentifier("mk-search")
                if !query.isEmpty {
                    Button {
                        MBHaptics.play(.tick)
                        query = ""
                    } label: {
                        MBIconView(.close, size: 16, color: MB.inkSoft).frame(width: MB.Space.touch, height: MB.Space.touch)
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityLabel("Clear search")
                    .accessibilityIdentifier("mk-search-clear")
                }
            }
            .frame(maxWidth: .infinity)
            MBRoundButton(icon: .sort, label: "Sort") { sorting = true }
                .accessibilityIdentifier("mk-sort")
            MBRoundButton(icon: .filter, label: "Filter", lit: filterOn) { filtering = true }
                .overlay(alignment: .topTrailing) { if filterOn { MBNewDot() } }
                .accessibilityIdentifier("mk-filter")
        }
    }

    private var categoryChips: some View {
        MBHScroll {
            MBChip(title: "All", isSelected: category == nil) { category = nil }
                .accessibilityIdentifier("mk-chip-All")
            ForEach(MarketCategory.allCases, id: \.self) { (c: MarketCategory) in
                MBChip(title: c.rawValue, isSelected: category == c) { category = category == c ? nil : c }
                    .accessibilityIdentifier("mk-chip-" + c.rawValue)
            }
        }
    }

    private var sortSheet: some View {
        VStack(spacing: MB.Space.xs) {
            ForEach(MarketSort.allCases, id: \.self) { (s: MarketSort) in
                MBChoiceRow(title: s.rawValue, selected: s == sort) {
                    sort = s
                    sorting = false
                }
            }
        }
        .padding(MB.Space.page)
    }

    private var filterSheet: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: "Posted in the last 3 days") { MBSwitch(isOn: $recentOnly, label: "Posted in the last 3 days") }
            MBRow(title: "Online sellers only") { MBSwitch(isOn: $onlineOnly, label: "Online sellers only") }
            Button {
                filtering = false
                sheet = .country
            } label: {
                MBRow(title: "Country", subtitle: store.engine?.marketCountryName(browsedCountry) ?? "", chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("mk-country")
        }
        .padding(MB.Space.page)
    }

    private func countLine(_ n: Int) -> String { n == 1 ? "1 listing" : "\(n) listings" }

    @ViewBuilder private var browsePage: some View {
        let code: String = browsedCountry
        let summary = store.summary("mk.browse.\(code)") { MarketEngineSummary.make($0, countryCode: code) }
        if let summary {
            let all: [MarketItem] = summary.items + playerItems
            let scoped: [MarketItem] = focus.map { (f: MarketEquipmentFocus) -> [MarketItem] in
                all.filter { (i: MarketItem) -> Bool in f.matches(family: i.family, listingTradeID: i.tradeID) }
            } ?? all
            let shown: [MarketItem] = MarketBrowse.visible(scoped, category: category, query: query, recentOnly: recentOnly, onlineOnly: onlineOnly, sort: sort)
            MBScroll {
                searchBar
                categoryChips
                if let focus {
                    MBChip(title: focus.name, icon: .close, isSelected: true) { self.focus = nil }
                        .accessibilityLabel("Showing " + focus.name + ". Show all listings")
                        .accessibilityIdentifier("mk-focus")
                }
                HStack(spacing: MB.Space.s) {
                    Text(countLine(shown.count)).mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    MBChip(title: summary.countryName, icon: .globe) { sheet = .country }
                        .accessibilityIdentifier("mk-country-chip")
                }
                if shown.isEmpty {
                    emptyState(totalCount: all.count)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], alignment: .leading, spacing: MB.Space.l) {
                        ForEach(shown) { (item: MarketItem) in
                            Button { open(item) } label: { MarketCard(item: item) }
                                .buttonStyle(MBPressStyle())
                                .accessibilityIdentifier("mk-listing-" + item.id)
                        }
                    }
                }
            }
            .refreshable { await refreshAll() }
            .accessibilityIdentifier("mk-grid")
        } else {
            skeleton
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
