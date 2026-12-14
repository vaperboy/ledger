import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import Simulation

enum MarketplaceRoute: Hashable {
    case listing(String)
    case playerListing(String)
    case item(String)

    var title: String {
        switch self {
        case .listing, .playerListing: return "Listing"
        case .item: return "Your item"
        }
    }
}

enum MarketSection: String, CaseIterable, Hashable {
    case trade = "Trade", buy = "Buy", auctions = "Auctions", deals = "Deals", sell = "Sell"

    var mode: MarketMode? {
        switch self {
        case .trade: return .trade
        case .buy: return .buy
        case .deals: return .deals
        case .sell: return .sell
        case .auctions: return nil
        }
    }
}

enum MarketMode: String, CaseIterable, Hashable {
    case trade = "Trade", buy = "Buy", deals = "Deals", sell = "Sell"

    var section: MarketSection {
        switch self {
        case .trade: return .trade
        case .buy: return .buy
        case .deals: return .deals
        case .sell: return .sell
        }
    }
}

enum MarketSource: String, CaseIterable, Hashable {
    case nearby = "Near you", players = "Players"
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
        MBSegmented(selection: Binding(get: { current }, set: { pick($0) }), items: items, title: { (m: MarketSection) -> String in m.rawValue },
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

    private func pick(_ section: MarketSection) {
        if let mode = section.mode {
            selection.marketMode = mode
            selection.tab = .buy
        } else {
            selection.tab = .auctions
        }
    }
}

struct MarketSectionSwipe: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(PhoneTabSelection.self) private var selection

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { (drag: DragGesture.Value) in
                    let across: CGFloat = drag.translation.width
                    guard abs(across) > 60, abs(across) > abs(drag.translation.height) * 2 else { return }
                    go(forward: across < 0)
                }
        )
    }

    private func go(forward: Bool) {
        guard let e = store.engine else { return }
        let current: MarketSection = selection.tab == .auctions ? .auctions : selection.marketMode.section
        let shown: [MarketSection] = MarketSection.shown(auctionsOpen: PhoneTab.auctions.visibility(e) == .open || selection.tab == .auctions)
        guard let target = MarketSection.step(from: current, forward: forward, shown: shown) else { return }
        MBHaptics.play(.select)
        if let mode = target.mode {
            selection.marketMode = mode
            selection.tab = .buy
        } else {
            selection.tab = .auctions
        }
    }
}

extension View {
    func marketSectionSwipe() -> some View { modifier(MarketSectionSwipe()) }
}

struct MarketCashSummary: ScreenSummary {
    var hasCompany = false
    var companyID = 0
    var payers: [BrandPayer] = []
    var companyName = ""
    var companyCash: Double = 0
    var companyCode = ""
    var personalCash: Double = 0
    var homeCode = ""

    static func make(_ e: GameEngine, companyID: Int) -> MarketCashSummary {
        var s = MarketCashSummary(personalCash: e.state.cash, homeCode: e.homeCurrency.country.currencyCode)
        if let co = MarketplaceApp.shopper(e, companyID) {
            s.hasCompany = true
            s.companyID = co.id
            s.payers = MarketplaceApp.shoppers(e).map { (c: Company) -> BrandPayer in
                BrandPayer(id: c.id, name: c.name, cash: e.state.cash, after: e.state.cash, currencyCode: e.currency(for: c).country.currencyCode, shortBy: 0)
            }
            s.companyName = co.name
            s.companyCash = e.state.cash
            s.companyCode = e.currency(for: co).country.currencyCode
        }
        return s
    }
}

struct MarketGridSummary: ScreenSummary {
    var hasCompany = false
    var companyID = 0
    var tiles: [MarketTile] = []
    var lotText: String?
    var lotTight = false

    static func make(_ e: GameEngine, companyID: Int, filter: MarketplaceApp.Filter, sort: MarketplaceApp.Sort, query: String,
                     recentOnly: Bool, focus: MarketEquipmentFocus? = nil) -> MarketGridSummary {
        guard let co = MarketplaceApp.shopper(e, companyID) else { return MarketGridSummary() }
        let cur: Currency = e.currency(for: co)
        var kept: [(listing: MarketListing, category: MarketplaceApp.Filter)] = MarketplaceBridge.listings(e, companyID: co.id).map {
            (l: MarketListing) -> (listing: MarketListing, category: MarketplaceApp.Filter) in (listing: l, category: MarketplaceApp.category(l.family))
        }
        if filter != .all { kept = kept.filter { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> Bool in x.category == filter } }
        if let focus { kept = kept.filter { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> Bool in focus.matches(family: x.listing.family, listingTradeID: x.listing.tradeID) } }
        if recentOnly { kept = kept.filter { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> Bool in x.listing.daysListed <= 3 } }
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            kept = kept.filter { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> Bool in
                let l: MarketListing = x.listing
                return l.title.lowercased().contains(q) || l.sellerName.lowercased().contains(q)
            }
        }
        let sorted: [MarketListing] = kept.map { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> MarketListing in x.listing }.sorted { (a: MarketListing, b: MarketListing) -> Bool in
            switch sort {
            case .newest: return a.daysListed != b.daysListed ? a.daysListed < b.daysListed : a.title < b.title
            case .low: return a.askingPrice != b.askingPrice ? a.askingPrice < b.askingPrice : a.title < b.title
            case .high: return a.askingPrice != b.askingPrice ? a.askingPrice > b.askingPrice : a.title < b.title
            }
        }
        let code: String = cur.country.currencyCode
        let tiles: [MarketTile] = sorted.map { (l: MarketListing) -> MarketTile in
            let ago: Int = l.daysListed
            let agoText: String = ago == 0 ? "today" : (ago == 1 ? "yesterday" : "\(ago) days ago")
            return MarketTile(id: l.id, title: l.title, kindLine: l.kind == .goods ? "\(l.quantity) for sale" : ((l.ageYears == 0 ? "New" : "Used") + (l.quantity > 1 ? " \u{00B7} \(l.quantity) available" : "")), amount: l.askingPrice, currencyCode: code, detailLine: "\(l.sellerName) \u{00B7} \(agoText)",
                              seller: l.sellerName, initials: ArtLibrary.initials(l.sellerName), colour: AvatarCatalog.colour(for: l.sellerName), isGovernment: l.sellerKind == .government,
                              fresh: ago == 0, note: "",
                              photo: MarketPhoto.source(listing: l))
        }
        var lotText: String?
        var lotTight = false
        if co.type == UsedCarDealer.tradeID, let lot = e.usedCarLot(companyID: co.id) {
            lotText = "Lot \(lot.used) of \(lot.spaces) used"
            lotTight = lot.free == 0
        }
        return MarketGridSummary(hasCompany: true, companyID: co.id, tiles: tiles, lotText: lotText, lotTight: lotTight)
    }
}

struct PlayersGridSummary: Equatable {
    var tiles: [MarketTile] = []

    static func make(listings: [PlayerListing], kind: String?, recentOnly: Bool, onlineOnly: Bool, query: String, sort: MarketplaceApp.Sort,
                     now: Double, e: GameEngine) -> PlayersGridSummary {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        var kept: [PlayerListing] = listings.filter { (l: PlayerListing) -> Bool in kind == nil || l.kind == kind }
        if recentOnly { kept = kept.filter { (l: PlayerListing) -> Bool in now - l.postedAt <= 3 * 86_400 } }
        if onlineOnly { kept = kept.filter { (l: PlayerListing) -> Bool in l.sellerOnline } }
        if !q.isEmpty {
            kept = kept.filter { (l: PlayerListing) -> Bool in l.title.lowercased().contains(q) || l.sellerName.lowercased().contains(q) }
        }
        var priced: [(listing: PlayerListing, amount: Double)] = kept.map { (l: PlayerListing) -> (listing: PlayerListing, amount: Double) in
            (listing: l, amount: e.internalAmount(l.price, currency: l.currency))
        }
        priced.sort { (a: (listing: PlayerListing, amount: Double), b: (listing: PlayerListing, amount: Double)) -> Bool in
            switch sort {
            case .newest: return a.listing.postedAt != b.listing.postedAt ? a.listing.postedAt > b.listing.postedAt : a.listing.title < b.listing.title
            case .low: return a.amount != b.amount ? a.amount < b.amount : a.listing.title < b.listing.title
            case .high: return a.amount != b.amount ? a.amount > b.amount : a.listing.title < b.listing.title
            }
        }
        let tiles: [MarketTile] = priced.map { (x: (listing: PlayerListing, amount: Double)) -> MarketTile in
            let l: PlayerListing = x.listing
            return MarketTile(id: l.id, title: l.title, kindLine: ListingFormat.condition(of: l), online: l.sellerOnline, amount: x.amount, currencyCode: l.currency,
                              detailLine: ListingFormat.detail(l), seller: l.sellerName, initials: ArtLibrary.initials(l.sellerName),
                              colour: l.avatarColour ?? AvatarCatalog.colour(for: l.sellerName), fresh: now - l.postedAt < 86_400,
                              note: l.mine ? "Your listing" : "", photo: MarketPhoto.source(family: l.family, art: "", seed: l.itemID))
        }
        return PlayersGridSummary(tiles: tiles)
    }
}

struct MarketListingSummary: ScreenSummary {
    var listing: MarketListing?
    var companyID = 0
}

struct MarketplaceApp: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(PhoneTabSelection.self) private var selection

    enum Filter: String, CaseIterable, Hashable {
        case all = "All", cars = "Cars", vans = "Vans and trucks", equipment = "Equipment", furniture = "Furniture", other = "Other"
    }

    enum Sort: String, CaseIterable, Hashable {
        case newest = "Newest", low = "Price low to high", high = "Price high to low"
    }

    private static let playerKinds: [String] = ["All", "Cars", "Vans and trucks", "Planes", "Boats", "Equipment", "Luxury"]

    @StateObject private var players = PlayerMarketModel()
    @State private var opened: MarketplaceRoute?
    @State private var source: MarketSource = .nearby
    @State private var playerKind = "All"
    @State private var companyID = 0
    @State private var filter: Filter = .all
    @State private var sort: Sort = .newest
    @State private var query = ""
    @State private var recentOnly = false
    @State private var onlineOnly = false
    @State private var picking = false
    @State private var sorting = false
    @State private var filtering = false
    @State private var landing = false
    @State private var focus: MarketEquipmentFocus?
    @State private var playersGrid = PlayersGridSummary()
    private let storeSession = StoreSession.shared

    private var mode: MarketMode { selection.marketMode }

    var body: some View {
        content
            .mbScreen(title: "Marketplace", accent: PhoneApp.marketplace.mbAccent, pinned: {
                MarketplaceBar(deals: players.openDeals)
                    .padding(.bottom, MB.Space.xs)
            }, trailing: { EmptyView() })
            .navigationDestination(item: $opened) { (r: MarketplaceRoute) in destination(r) }
            .mbSheet(isPresented: $picking, title: "New listing", detent: .half) {
                MarketPickItemSheet(model: players, onPick: { (id: String) in
                    picking = false
                    open(.item(id))
                })
                .environment(store)
            }
            .mbSheet(isPresented: $sorting, title: "Sort", detent: .fit) { sortSheet }
            .mbSheet(isPresented: $filtering, title: "Filter", detent: .fit) { filterSheet }
            .task(id: mode) { if (mode == .deals || mode == .sell) && !players.loaded { await players.refresh(online) } }
            .task(id: source) { if source == .players && !players.loaded { await players.refresh(online) } }
            .task { if !storeSession.loaded { await storeSession.load() } }
            .task { landOnEquipment() }
            .onAppear { recomputePlayers() }
            .onChange(of: players.listings) { _, _ in recomputePlayers() }
            .onChange(of: playerKind) { _, _ in recomputePlayers() }
            .onChange(of: recentOnly) { _, _ in recomputePlayers() }
            .onChange(of: onlineOnly) { _, _ in recomputePlayers() }
            .onChange(of: query) { _, _ in recomputePlayers() }
            .onChange(of: sort) { _, _ in recomputePlayers() }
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

    private func landOnEquipment() {
        guard let request = store.takeMarketEquipmentRequest(), let e = store.engine,
              let co = e.state.company(request.companyID), let spec = e.data.catalog[co.type]?.allEquipment.first(where: { (s: EquipmentSpec) -> Bool in s.id == request.equipmentID }) else { return }
        let wanted = MarketEquipmentFocus(equipmentID: spec.id, tradeID: co.type, vehicleModels: spec.vehicleModels ?? [], name: spec.name)
        let matching: [String] = MarketplaceBridge.listings(e, companyID: co.id).filter { (l: MarketListing) -> Bool in
            wanted.matches(family: l.family, listingTradeID: l.tradeID)
        }.map { (l: MarketListing) -> String in l.id }
        companyID = co.id
        source = .nearby
        filter = .all
        query = ""
        recentOnly = false
        focus = wanted
        selection.marketMode = .buy
        if case .listing(let id) = MarketLanding.decide(matchingListingIDs: matching) { open(.listing(id)) }
    }

    private func recomputePlayers() {
        guard let e = store.engine else { return }
        let now: Double = Date().timeIntervalSince1970
        playersGrid = PlayersGridSummary.make(listings: players.listings, kind: ListingFormat.kindFilter(playerKind), recentOnly: recentOnly,
                                              onlineOnly: onlineOnly, query: query, sort: sort, now: now, e: e)
    }

    static func shoppers(_ e: GameEngine) -> [Company] {
        e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
    }

    static func shopper(_ e: GameEngine, _ companyID: Int) -> Company? {
        if let c = e.state.company(companyID), c.status.isLive { return c }
        return shoppers(e).first
    }

    static func category(_ family: String) -> Filter {
        let f: String = family.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { (w: String) -> Bool in f.contains(w) } }
        if has(["van", "truck", "bus", "pickup", "trailer", "tractor", "mixer", "tow", "ambulance"]) { return .vans }
        if has(["car", "taxi", "limousine", "suv", "estate", "bike", "scooter", "motorbike"]) { return .cars }
        if has(["desk", "chair", "table", "furniture", "sofa", "shelf", "shelving", "cabinet", "bed", "wardrobe", "counter"]) { return .furniture }
        if !ArtLibrary.itemKeys(group: "", familyKey: family).isEmpty { return .equipment }
        return .other
    }

    @ViewBuilder private var content: some View {
        if let e = store.engine {
            MBPager(items: MarketSection.shown(auctionsOpen: PhoneTab.auctions.visibility(e) == .open),
                    selection: Binding(get: { selection.marketMode.section }, set: { (m: MarketSection) in openSection(m) })) { (m: MarketSection) in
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
            case .listing(let id): listingDetail(id)
            case .playerListing(let id): PlayerListingPage(model: players, listingID: id)
            case .item(let id): InventoryItemPage(model: players, itemID: id)
            }
        }
        .mbScreen(title: r.title, subtitle: "Marketplace", accent: PhoneApp.marketplace.mbAccent)
    }

    @ViewBuilder private func listingDetail(_ id: String) -> some View {
        let cid: Int = companyID
        let s = store.summary("mk.listing.\(cid).\(id)") { (e: GameEngine) -> MarketListingSummary in
            guard let co = MarketplaceApp.shopper(e, cid) else { return MarketListingSummary() }
            let found: MarketListing? = MarketplaceBridge.listings(e, companyID: co.id).first { (l: MarketListing) -> Bool in l.id == id }
            return MarketListingSummary(listing: found, companyID: co.id)
        }
        if let s, let l = s.listing, let e = store.engine, let co = e.state.company(s.companyID) {
            MarketplaceListingPage(listing: l, cur: e.currency(for: co), companyID: s.companyID,
                                   onBought: {
                                       landing = true
                                       opened = nil
                                   })
                .id(l.id + String(s.companyID))
        } else {
            MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Back", action: { opened = nil })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private var buyingFor: some View {
        let cid: Int = companyID
        if mode == .buy && source == .nearby, let s = store.summary("mk.cash.\(cid)", { MarketCashSummary.make($0, companyID: cid) }), s.payers.count > 1 {
            BrandPayerMenu(choices: s.payers, selected: s.companyID) { (id: Int) in companyID = id }
        }
    }

    private func openSection(_ section: MarketSection) {
        if let mode = section.mode {
            selection.marketMode = mode
        } else {
            selection.tab = .auctions
        }
    }

    @ViewBuilder private func sectionPage(_ section: MarketSection) -> some View {
        if let mode = section.mode { modePage(mode) } else { Color.clear }
    }

    @ViewBuilder private func modePage(_ m: MarketMode) -> some View {
        switch m {
        case .trade: TradeMarketView()
        case .buy: buyPage
        case .deals: MarketDealsView(model: players)
        case .sell:
            MarketSellView(model: players, gold: storeSession.gold, onChoose: { picking = true }, onOpenItem: { (id: String) in open(.item(id)) })
        }
    }

    private var filterOn: Bool {
        source == .nearby ? (recentOnly || filter != .all) : (recentOnly || onlineOnly || playerKind != "All")
    }

    private var tools: some View {
        HStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBIconView(.magnifier, size: 18, color: MB.inkSoft)
                MBField(text: $query)
                    .overlay(alignment: .leading) {
                        if query.isEmpty {
                            Text("Search").mbText(.body, color: MB.inkFaint).padding(.leading, MB.Space.fieldInset).allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Search")
                    .accessibilityIdentifier("mk-search")
            }
            .frame(maxWidth: .infinity)
            MBRoundButton(icon: .sort, label: "Sort") { sorting = true }
                .accessibilityIdentifier("mk-sort")
            MBRoundButton(icon: .filter, label: "Filter", lit: filterOn) { filtering = true }
                .overlay(alignment: .topTrailing) { if filterOn { MBNewDot() } }
                .accessibilityIdentifier("mk-filter")
        }
    }

    private func sourceBar(_ count: Int, lot: (text: String, tight: Bool)? = nil) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(countLine(count)).mbText(.cardTitle)
            if let lot { MBStatusPill(text: lot.text, state: lot.tight ? .tight : .ok).accessibilityIdentifier("mk-lot-line") }
            Spacer(minLength: MB.Space.s)
            Text(source.rawValue).mbText(.caption, color: MB.inkSoft)
        }
    }

    private var sortSheet: some View {
        VStack(spacing: MB.Space.xs) {
            ForEach(Sort.allCases, id: \.self) { (s: Sort) in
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
            Text("Listings from").mbText(.overline, color: MB.inkSoft)
            MBSegmented(selection: $source, items: MarketSource.allCases, title: { (m: MarketSource) -> String in m.rawValue }, style: .range,
                        label: "Listing source", identifier: { (m: MarketSource) -> String in "mk-source-" + m.rawValue })
            Text("Kind").mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.s)
            if source == .nearby {
                ForEach(Filter.allCases, id: \.self) { (f: Filter) in
                    MBChoiceRow(title: f.rawValue, selected: f == filter) { filter = f }
                        .accessibilityIdentifier("mk-filter-" + f.rawValue)
                }
            } else {
                ForEach(Self.playerKinds, id: \.self) { (k: String) in
                    MBChoiceRow(title: k, selected: k == playerKind) { playerKind = k }
                        .accessibilityIdentifier("mk-kind-" + k)
                }
            }
            MBRow(title: "Posted in the last 3 days") { MBSwitch(isOn: $recentOnly, label: "Posted in the last 3 days") }
            if source == .players {
                MBRow(title: "Online sellers only") { MBSwitch(isOn: $onlineOnly, label: "Online sellers only") }
            }
        }
        .padding(MB.Space.page)
    }

    private func countLine(_ n: Int) -> String { n == 1 ? "1 listing" : "\(n) listings" }

    private func grid(_ tiles: [MarketTile], open target: @escaping (String) -> MarketplaceRoute, prefix: String) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
            ForEach(tiles) { (t: MarketTile) in
                Button { open(target(t.id)) } label: { MarketCard(tile: t) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier(prefix + t.id)
            }
        }
    }

    @ViewBuilder private var buyPage: some View {
        switch source {
        case .nearby: nearbyPage
        case .players: playersPage
        }
    }

    @ViewBuilder private var nearbyPage: some View {
        let cid: Int = companyID
        let f: Filter = filter
        let so: Sort = sort
        let q: String = query
        let r: Bool = recentOnly
        let fo: MarketEquipmentFocus? = focus
        let key: String = "mk.grid.\(cid).\(f.rawValue).\(so.rawValue).\(q).\(r).\(fo?.equipmentID ?? "")"
        let s = store.summary(key) { MarketGridSummary.make($0, companyID: cid, filter: f, sort: so, query: q, recentOnly: r, focus: fo) }
        if let s {
            if s.hasCompany {
                MBScroll {
                    buyingFor
                    tools
                    if let focus {
                        MBChip(title: focus.name, icon: .close, isSelected: true) { self.focus = nil }
                            .accessibilityLabel("Showing " + focus.name + ". Show all listings")
                            .accessibilityIdentifier("mk-focus")
                    }
                    sourceBar(s.tiles.count, lot: s.lotText.map { (text: $0, tight: s.lotTight) })
                    if s.tiles.isEmpty {
                        MBEmptyState.nothingFound(title: "Nothing matches. New listings appear as the days go by.",
                                     actionTitle: filter == .all ? nil : "Show all listings", action: filter == .all ? nil : { filter = .all })
                    } else {
                        grid(s.tiles, open: { (id: String) -> MarketplaceRoute in .listing(id) }, prefix: "mk-listing-")
                    }
                }
                .accessibilityIdentifier("mk-grid")
            } else {
                MBEmptyState.nothingYet(title: "Nothing to buy for yet. Marketplace sells to your companies.", action: nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            skeleton
        }
    }

    private var playersPage: some View {
        MBScroll {
            tools
            sourceBar(playersGrid.tiles.count)
            if !online.isSignedIn {
                MBEmptyState.nothingYet(title: "Sign in to see what other players are selling.")
            } else if playersGrid.tiles.isEmpty {
                if !players.loaded {
                    ForEach(0..<4, id: \.self) { (_: Int) in MBSkeletonCard(kind: .half) }
                } else if players.loadFailed {
                    MBEmptyState.error(title: OnlineWords.loadFailed, retry: { Task { await players.refresh(online) } })
                } else {
                    MBEmptyState.nothingYet(title: "Nothing here yet. Be the first to list something.")
                }
            } else {
                grid(playersGrid.tiles, open: { (id: String) -> MarketplaceRoute in .playerListing(id) }, prefix: "mk-player-")
            }
        }
        .refreshable { await players.refresh(online) }
        .accessibilityIdentifier("mk-players")
    }
}
