import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum MarketplaceRoute: Equatable {
    case grid
    case listing(String)
    case playerListing(String)
    case item(String)
}

struct MarketCashSummary: ScreenSummary {
    var hasCompany = false
    var companyName = ""
    var companyCash: Double = 0
    var companyCode = ""
    var personalCash: Double = 0
    var homeCode = ""

    static func make(_ e: GameEngine, companyID: Int) -> MarketCashSummary {
        var s = MarketCashSummary(personalCash: e.state.cash, homeCode: e.homeCurrency.country.currencyCode)
        if let co = MarketplaceApp.shopper(e, companyID) {
            s.hasCompany = true
            s.companyName = co.name
            s.companyCash = co.cash
            s.companyCode = e.currency(for: co).country.currencyCode
        }
        return s
    }
}

struct MarketGridSummary: ScreenSummary {
    var hasCompany = false
    var companyID = 0
    var tiles: [MarketTile] = []
    var payers: [BrandPayer] = []
    var lotText: String?
    var lotTight = false

    static func make(_ e: GameEngine, companyID: Int, filter: MarketplaceApp.Filter, sort: MarketplaceApp.Sort, query: String,
                     recentOnly: Bool, refused: Set<String>) -> MarketGridSummary {
        guard let co = MarketplaceApp.shopper(e, companyID) else { return MarketGridSummary() }
        let cur: Currency = e.currency(for: co)
        let today: Int = e.state.day
        var kept: [(listing: MarketListing, category: MarketplaceApp.Filter)] = MarketplaceBridge.listings(e, companyID: co.id).map {
            (l: MarketListing) -> (listing: MarketListing, category: MarketplaceApp.Filter) in (listing: l, category: MarketplaceApp.category(l.family))
        }
        if filter != .all { kept = kept.filter { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> Bool in x.category == filter } }
        if recentOnly { kept = kept.filter { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> Bool in today - x.listing.postedDay <= 3 } }
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            kept = kept.filter { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> Bool in
                let l: MarketListing = x.listing
                return l.title.lowercased().contains(q) || l.city.lowercased().contains(q) || l.sellerName.lowercased().contains(q)
            }
        }
        let sorted: [MarketListing] = kept.map { (x: (listing: MarketListing, category: MarketplaceApp.Filter)) -> MarketListing in x.listing }.sorted { (a: MarketListing, b: MarketListing) -> Bool in
            switch sort {
            case .newest: return a.postedDay != b.postedDay ? a.postedDay > b.postedDay : a.title < b.title
            case .low: return a.askingPrice != b.askingPrice ? a.askingPrice < b.askingPrice : a.title < b.title
            case .high: return a.askingPrice != b.askingPrice ? a.askingPrice > b.askingPrice : a.title < b.title
            }
        }
        let code: String = cur.country.currencyCode
        let tiles: [MarketTile] = sorted.map { (l: MarketListing) -> MarketTile in
            let ago: Int = max(0, today - l.postedDay)
            let agoText: String = ago == 0 ? "today" : (ago == 1 ? "yesterday" : "\(ago) days ago")
            return MarketTile(id: l.id, title: l.title, kindLine: "Used", amount: l.askingPrice, currencyCode: code, detailLine: "\(l.city) \u{00B7} \(agoText)",
                              seller: l.sellerName, initials: ArtLibrary.initials(l.sellerName), colour: AvatarCatalog.colour(for: l.sellerName),
                              fresh: ago == 0, note: refused.contains(l.id) ? "Not selling to you" : "",
                              photo: MarketPhoto.source(family: l.family, art: l.art, seed: l.id))
        }
        let payers: [BrandPayer] = MarketplaceApp.shoppers(e).map { (c: Company) -> BrandPayer in
            BrandPayer(id: c.id, name: c.name, cash: c.cash, after: c.cash, currencyCode: e.currency(for: c).country.currencyCode, shortBy: 0, note: "")
        }
        var lotText: String?
        var lotTight = false
        if co.type == UsedCarDealer.tradeID, let lot = e.usedCarLot(companyID: co.id) {
            lotText = "Lot \(lot.used) of \(lot.spaces) used"
            lotTight = lot.free == 0
        }
        return MarketGridSummary(hasCompany: true, companyID: co.id, tiles: tiles, payers: payers, lotText: lotText, lotTight: lotTight)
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
    var today = 0
}

struct MarketplaceApp: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online

    enum Filter: String, CaseIterable, Hashable {
        case all = "All", cars = "Cars", vans = "Vans and trucks", equipment = "Equipment", furniture = "Furniture", other = "Other"
    }

    enum Sort: String, CaseIterable, Hashable {
        case newest = "Newest", low = "Price low to high", high = "Price high to low"
    }

    enum Mode: String, CaseIterable, Hashable {
        case nearby = "Near you", players = "Players", deals = "Deals", sell = "Sell"
    }

    private static let playerKinds: [String] = ["All", "Cars", "Vans and trucks", "Planes", "Boats", "Equipment", "Luxury"]

    @StateObject private var players = PlayerMarketModel()
    @State private var route: MarketplaceRoute = .grid
    @State private var mode: Mode = .nearby
    @State private var playerKind = "All"
    @State private var companyID = 0
    @State private var filter: Filter = .all
    @State private var sort: Sort = .newest
    @State private var refusedIDs: Set<String> = []
    @State private var query = ""
    @State private var recentOnly = false
    @State private var onlineOnly = false
    @State private var picking = false
    @State private var sorting = false
    @State private var filtering = false
    @State private var landing = false
    @State private var playersGrid = PlayersGridSummary()
    @Namespace private var photos
    private let storeSession = StoreSession.shared

    var body: some View {
        content
            .mbScreen(title: "Marketplace", accent: PhoneApp.marketplace.mbAccent, showsBack: route == .grid) { cashPill }
            .mbSheet(isPresented: $picking, title: "New listing", detent: .half) {
                MarketPickItemSheet(model: players, onPick: { (id: String) in
                    picking = false
                    open(.item(id))
                })
                .environment(store)
            }
            .mbSheet(isPresented: $sorting, title: "Sort", detent: .fit) { sortSheet }
            .mbSheet(isPresented: $filtering, title: "Filter", detent: .fit) { filterSheet }
            .swipeBackEnabled(canStep: { route != .grid }, step: { back() })
            .task(id: mode) { if mode != .nearby && !players.loaded { await players.refresh(online) } }
            .task { if !storeSession.loaded { await storeSession.load() } }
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
                mode = .sell
            }
    }

    private func after(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds / MBMotion.speed) { MainActor.assumeIsolated { body() } }
    }

    private func open(_ target: MarketplaceRoute) {
        MBHaptics.play(.tick)
        withAnimation(MBMotion.zoom) { route = target }
        after(0.38) { MBHaptics.play(.open) }
    }

    private func back() {
        guard route != .grid else { return }
        withAnimation(MBMotion.zoom) { route = .grid }
        after(0.42) { MBHaptics.play(.close) }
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
        if store.engine != nil {
            ZStack {
                feed
                    .opacity(route == .grid ? 1 : 0)
                    .allowsHitTesting(route == .grid)
                    .accessibilityHidden(route != .grid)
                    .animation(MBMotion.exit, value: route)
                if route != .grid {
                    detail.transition(.opacity)
                }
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

    @ViewBuilder private var detail: some View {
        switch route {
        case .grid:
            EmptyView()
        case .listing(let id):
            listingDetail(id)
        case .playerListing(let id):
            PlayerListingPage(model: players, listingID: id, namespace: photos, onClose: { back() })
        case .item(let id):
            InventoryItemPage(model: players, itemID: id, onClose: { back() })
        }
    }

    @ViewBuilder private func listingDetail(_ id: String) -> some View {
        let cid: Int = companyID
        let s = store.summary("mk.listing.\(cid).\(id)") { (e: GameEngine) -> MarketListingSummary in
            guard let co = MarketplaceApp.shopper(e, cid) else { return MarketListingSummary() }
            let found: MarketListing? = MarketplaceBridge.listings(e, companyID: co.id).first { (l: MarketListing) -> Bool in l.id == id }
            return MarketListingSummary(listing: found, companyID: co.id, today: e.state.day)
        }
        if let s, let l = s.listing, let e = store.engine, let co = e.state.company(s.companyID) {
            MarketplaceListingPage(listing: l, cur: e.currency(for: co), companyID: s.companyID, today: s.today, refusedHere: refusedIDs.contains(l.id),
                                   namespace: photos, onRefused: { (rid: String) in _ = refusedIDs.insert(rid) },
                                   onBought: {
                                       landing = true
                                       back()
                                   },
                                   onBack: { back() })
                .id(l.id + String(s.companyID))
        } else {
            MBEmptyState(drawing: .nothingFound, title: "This listing is gone.", actionTitle: "Back", action: { back() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private var cashPill: some View {
        let cid: Int = companyID
        let s = store.summary("mk.cash.\(cid)") { MarketCashSummary.make($0, companyID: cid) }
        if let s {
            let isListing: Bool = { if case .listing = route { return true } else { return false } }()
            if s.hasCompany && (isListing || (route == .grid && mode == .nearby)) {
                MBCashPill(label: "Cash", amount: s.companyCash, currencyCode: s.companyCode, spokenOwner: s.companyName)
            } else {
                MBCashPill(label: "Cash", amount: s.personalCash, currencyCode: s.homeCode, spokenOwner: "you")
            }
        }
    }

    private var feed: some View {
        VStack(spacing: 0) {
            tabs
            chipRow
            SegmentPager(items: Mode.allCases, selection: $mode) { (m: Mode) in modePage(m) }
        }
    }

    private func modeTitle(_ m: Mode) -> String {
        m == .deals && players.openDeals > 0 ? "Deals \(players.openDeals)" : m.rawValue
    }

    private var tabs: some View {
        MBSegmented(selection: $mode, items: Mode.allCases, title: { (m: Mode) -> String in modeTitle(m) }, style: .tabs, label: "Marketplace sections")
            .overlay {
                HStack(spacing: 0) {
                    ForEach(Mode.allCases, id: \.self) { (m: Mode) in
                        if m == .sell {
                            Color.clear.mbReceiptTarget("mk-tab-sell").accessibilityIdentifier("mk-mode-\(m.rawValue)")
                        } else {
                            Color.clear.accessibilityIdentifier("mk-mode-\(m.rawValue)")
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.s)
    }

    @ViewBuilder private var chipRow: some View {
        if mode == .nearby {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(Filter.allCases, id: \.self) { (f: Filter) in
                        MBChip(title: f.rawValue, isSelected: filter == f) {
                            MBHaptics.play(.select)
                            filter = f
                        }
                        .accessibilityIdentifier("mk-filter-\(f.rawValue)")
                    }
                }
                .padding(.horizontal, MB.Space.page)
            }
            .scrollIndicators(.hidden)
            .padding(.top, MB.Space.s)
        } else if mode == .players {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(Self.playerKinds, id: \.self) { (k: String) in
                        MBChip(title: k, isSelected: playerKind == k) {
                            MBHaptics.play(.select)
                            playerKind = k
                        }
                        .accessibilityIdentifier("mk-kind-\(k)")
                    }
                }
                .padding(.horizontal, MB.Space.page)
            }
            .scrollIndicators(.hidden)
            .padding(.top, MB.Space.s)
        }
    }

    @ViewBuilder private func modePage(_ m: Mode) -> some View {
        switch m {
        case .nearby: nearbyPage
        case .players: playersPage
        case .deals: MarketDealsView(model: players)
        case .sell:
            MarketSellView(model: players, gold: storeSession.gold, onChoose: { picking = true }, onOpenItem: { (id: String) in open(.item(id)) })
        }
    }

    private var filterOn: Bool { recentOnly || (mode == .players && onlineOnly) }

    private var tools: some View {
        HStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBIconView(.magnifier, size: 18, color: MB.inkSoft)
                MBField(text: $query)
                    .overlay(alignment: .leading) {
                        if query.isEmpty {
                            Text("Search").mbText(.body, color: MB.inkFaint).padding(.leading, 14).allowsHitTesting(false)
                        }
                    }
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

    private var sortSheet: some View {
        VStack(spacing: MB.Space.xs) {
            ForEach(Sort.allCases, id: \.self) { (s: Sort) in
                Button {
                    MBHaptics.play(.select)
                    sort = s
                    sorting = false
                } label: {
                    MBRow(title: s.rawValue) {
                        if s == sort { MBIconView(.check, size: 18, color: MB.brass) }
                    }
                }
                .buttonStyle(MBPressStyle())
            }
        }
        .padding(MB.Space.page)
    }

    private var filterSheet: some View {
        VStack(spacing: MB.Space.xs) {
            MBRow(title: "Posted in the last 3 days") { MBSwitch(isOn: $recentOnly, label: "Posted in the last 3 days") }
            if mode == .players {
                MBRow(title: "Online sellers only") { MBSwitch(isOn: $onlineOnly, label: "Online sellers only") }
            }
        }
        .padding(MB.Space.page)
    }

    private func countLine(_ n: Int) -> String { n == 1 ? "1 listing" : "\(n) listings" }

    private func grid(_ tiles: [MarketTile], open target: @escaping (String) -> MarketplaceRoute, prefix: String) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
            ForEach(tiles) { (t: MarketTile) in
                Button { open(target(t.id)) } label: { MarketCard(tile: t, namespace: photos) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier(prefix + t.id)
            }
        }
    }

    @ViewBuilder private var nearbyPage: some View {
        let cid: Int = companyID
        let f: Filter = filter
        let so: Sort = sort
        let q: String = query
        let r: Bool = recentOnly
        let refused: Set<String> = refusedIDs
        let key: String = "mk.grid.\(cid).\(f.rawValue).\(so.rawValue).\(q).\(r).\(refused.sorted().joined(separator: ","))"
        let s = store.summary(key) { MarketGridSummary.make($0, companyID: cid, filter: f, sort: so, query: q, recentOnly: r, refused: refused) }
        if let s {
            if s.hasCompany {
                MBScroll {
                    if s.payers.count > 1 {
                        BrandPayerChips(choices: s.payers, selected: s.companyID) { (id: Int) in companyID = id }
                    }
                    tools
                    HStack(spacing: MB.Space.s) {
                        Text(countLine(s.tiles.count)).mbText(.cardTitle)
                        Spacer(minLength: MB.Space.s)
                        if let lot = s.lotText { MBStatusPill(text: lot, state: s.lotTight ? .tight : .ok).accessibilityIdentifier("mk-lot-line") }
                    }
                    if s.tiles.isEmpty {
                        MBEmptyState(drawing: .nothingFound, title: "Nothing matches. New listings appear as the days go by.",
                                     actionTitle: filter == .all ? nil : "Show all listings", action: filter == .all ? nil : { filter = .all })
                    } else {
                        grid(s.tiles, open: { (id: String) -> MarketplaceRoute in .listing(id) }, prefix: "mk-listing-")
                    }
                }
                .accessibilityIdentifier("mk-grid")
            } else {
                MBEmptyState(drawing: .nothingYet, title: "Nothing to buy for. Start a company first.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            skeleton
        }
    }

    private var playersPage: some View {
        MBScroll {
            tools
            if online.isSignedIn {
                HStack {
                    Text(countLine(playersGrid.tiles.count)).mbText(.cardTitle)
                    Spacer(minLength: 0)
                }
            }
            if !online.isSignedIn {
                MBEmptyState(drawing: .nothingYet, title: "Sign in to see what other players are selling.")
            } else if playersGrid.tiles.isEmpty {
                if !players.loaded {
                    OnlineListState(phase: .loading) { Task { await players.refresh(online) } }
                } else if players.loadFailed {
                    MBEmptyState(drawing: .nothingFound, title: OnlineWords.loadFailed, actionTitle: "Try again", action: { Task { await players.refresh(online) } }, kind: .error)
                } else {
                    MBEmptyState(drawing: .nothingYet, title: "Nothing here yet. Be the first to list something.")
                }
            } else {
                grid(playersGrid.tiles, open: { (id: String) -> MarketplaceRoute in .playerListing(id) }, prefix: "mk-player-")
            }
        }
        .refreshable { await players.refresh(online) }
        .accessibilityIdentifier("mk-players")
    }
}
