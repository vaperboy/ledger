import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum TechCategory: String, CaseIterable, Hashable, Sendable {
    case software = "Software", services = "Services", hardware = "IT equipment", payment = "Terminals", machines = "Machines", tools = "Tools", vehicles = "Vehicles", office = "Furniture"

    var mbIcon: MBIcon {
        switch self {
        case .software: return .laptop
        case .services: return .team
        case .hardware: return .laptop
        case .payment: return .bank
        case .machines: return .wrench
        case .tools: return .wrench
        case .vehicles: return .truck
        case .office: return .building
        }
    }

    static func of(_ n: EquipmentMarket.Need) -> TechCategory {
        if n.isVehicle { return .vehicles }
        if n.isSoftware { return .software }
        if n.kind == "svc" { return .services }
        if n.kind == "it" { return .hardware }
        if n.kind == "pos" { return .payment }
        if n.kind == "tool" { return .tools }
        if n.kind == "furn" { return .office }
        return .machines
    }
}

enum TechShelf: Hashable, Sendable {
    case all, sale, dept(TechCategory)

    var title: String {
        switch self {
        case .all: return "All items"
        case .sale: return "On sale"
        case .dept(let c): return c.rawValue
        }
    }

    static func every(_ present: [TechCategory]) -> [TechShelf] {
        [.all, .sale] + present.map { (c: TechCategory) -> TechShelf in .dept(c) }
    }
}

enum PriceSort: String, CaseIterable, Hashable, Sendable {
    case needs = "Needed first", low = "Price: low to high", high = "Price: high to low", deal = "Biggest discount", az = "A to Z", life = "Longest life", warranty = "Longest warranty"
}

enum TechProTab: Hashable, CaseIterable {
    case store, products, owned, orders

    var title: String {
        switch self {
        case .store: return "Store"
        case .products: return "Products"
        case .owned: return "My items"
        case .orders: return "My orders"
        }
    }
}

struct TechTileStatus: Equatable, Sendable {
    var text: String
    var state: MBStatusPill.State
}

struct TechTileSummary: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var priceLine: String
    var deal: Int
    var status: TechTileStatus
    var photo: ArtSource?
    var icon: MBIcon
    var rank: Int
    var fromPrice: Double
    var lifeYears: Double
    var warrantyYears: Double
    var category: TechCategory
    var kindName: String
}

enum TechProTiles {
    static func rank(_ n: EquipmentMarket.Need) -> Int {
        let have: Double = n.have + n.leased
        if n.required && have < 1 { return 0 }
        if n.need > 0 && have < n.need { return 1 }
        if have > 0 { return 3 }
        return 2
    }

    static func status(_ n: EquipmentMarket.Need) -> TechTileStatus {
        let have: Double = n.have + n.leased
        let haveText: String = String(Int(saturating: have.rounded()))
        switch rank(n) {
        case 0: return TechTileStatus(text: "Missing", state: .bad)
        case 1: return TechTileStatus(text: "\(haveText) of \(Int(n.need))", state: .tight)
        case 3: return TechTileStatus(text: "In place", state: .ok)
        default: return TechTileStatus(text: "Upgrade", state: .closed)
        }
    }

    static func photo(_ n: EquipmentMarket.Need, trade: String, model: String) -> ArtSource? {
        n.isVehicle ? ArtAsset.source(TechPhotos.vehicle(model: model)) : ArtAsset.source(ArtAsset.equipment(n.equipmentID, trade: trade))
    }

    static func tiles(_ e: GameEngine, _ co: Company, _ needs: [EquipmentMarket.Need], _ cur: Currency) -> [TechTileSummary] {
        let specs: [EquipmentSpec] = e.data.catalog[co.type]?.allEquipment ?? []
        var models: [String: String] = [:]
        for s in specs { models[s.id] = s.vehicleModels?.first ?? "" }
        return needs.map { (n: EquipmentMarket.Need) -> TechTileSummary in
            let line: String = n.subscription ? "from " + cur.short(n.fromPrice / max(1, n.lifeYears) / 12) + "/mo" : "from " + cur.short(n.fromPrice)
            let cat: TechCategory = TechCategory.of(n)
            return TechTileSummary(id: n.equipmentID, name: n.name, priceLine: line, deal: n.dealPercent, status: status(n),
                                   photo: photo(n, trade: co.type, model: models[n.equipmentID] ?? ""), icon: cat.mbIcon, rank: rank(n),
                                   fromPrice: n.fromPrice, lifeYears: n.lifeYears, warrantyYears: n.warrantyYears, category: cat, kindName: EquipmentMarket.kindName(n.kind))
        }
    }

    static func payers(_ e: GameEngine) -> [BrandPayer] {
        e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }.map { (c: Company) -> BrandPayer in
            BrandPayer(id: c.id, name: c.name, cash: c.cash, after: c.cash, currencyCode: e.currency(for: c).country.currencyCode, shortBy: 0)
        }
    }
}

struct TechProStoreSummary: ScreenSummary {
    var companyName: String
    var cash: Double
    var currencyCode: String
    var fitted: Int
    var needed: Int
    var title: String
    var isBlackFriday: Bool
    var topDeal: Int
    var departments: [TechCategory]
    var deals: [TechTileSummary]
    var top: [TechTileSummary]
    var totalTiles: Int
    var tradeName: String
    var payers: [BrandPayer]

    static func make(_ e: GameEngine, companyID: Int) -> TechProStoreSummary {
        guard let co = e.state.company(companyID) else {
            return TechProStoreSummary(companyName: "", cash: 0, currencyCode: "", fitted: 0, needed: 0, title: "All set", isBlackFriday: false, topDeal: 0,
                                       departments: [], deals: [], top: [], totalTiles: 0, tradeName: "", payers: [])
        }
        let cur: Currency = e.currency(for: co)
        let needs: [EquipmentMarket.Need] = e.equipmentNeeds(companyID: companyID)
        let tiles: [TechTileSummary] = TechProTiles.tiles(e, co, needs, cur)
        let missing: Int = tiles.filter { (t: TechTileSummary) -> Bool in t.rank <= 1 }.count
        let title: String = missing == 0 ? "All set" : (missing == 1 ? "1 thing to buy" : "\(missing) things to buy")
        let present: Set<TechCategory> = Set(tiles.map { (t: TechTileSummary) -> TechCategory in t.category })
        let onSale: [TechTileSummary] = tiles.filter { (t: TechTileSummary) -> Bool in t.deal > 0 }.sorted { (a: TechTileSummary, b: TechTileSummary) -> Bool in a.deal > b.deal }
        let top: [TechTileSummary] = Array(tiles.sorted { (a: TechTileSummary, b: TechTileSummary) -> Bool in a.rank < b.rank }.prefix(4))
        return TechProStoreSummary(companyName: co.name, cash: co.cash, currencyCode: cur.country.currencyCode, fitted: tiles.count - missing, needed: tiles.count, title: title,
                                   isBlackFriday: StoreDeals.isBlackFridayWeek(e.state.week), topDeal: onSale.first?.deal ?? 0,
                                   departments: TechCategory.allCases.filter { (c: TechCategory) -> Bool in present.contains(c) },
                                   deals: Array(onSale.prefix(2)), top: top, totalTiles: tiles.count, tradeName: e.tradeName(co), payers: TechProTiles.payers(e))
    }
}

struct TechProShelfSummary: ScreenSummary {
    var tiles: [TechTileSummary]
    var departments: [TechCategory]
    var countLine: String
    var sortKey: String

    static func make(_ e: GameEngine, companyID: Int, shelf: TechShelf, sort: PriceSort, query: String) -> TechProShelfSummary {
        guard let co = e.state.company(companyID) else { return TechProShelfSummary(tiles: [], departments: [], countLine: "0 items", sortKey: "") }
        let cur: Currency = e.currency(for: co)
        let all: [TechTileSummary] = TechProTiles.tiles(e, co, e.equipmentNeeds(companyID: companyID), cur)
        let words: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list: [TechTileSummary] = all.filter { (t: TechTileSummary) -> Bool in
            let inShelf: Bool
            switch shelf {
            case .all: inShelf = true
            case .sale: inShelf = t.deal > 0
            case .dept(let c): inShelf = t.category == c
            }
            return inShelf && (words.isEmpty || t.name.lowercased().contains(words) || t.kindName.lowercased().contains(words))
        }
        let sorted: [TechTileSummary] = list.sorted { (a: TechTileSummary, b: TechTileSummary) -> Bool in
            switch sort {
            case .needs: return a.rank != b.rank ? a.rank < b.rank : a.name < b.name
            case .low: return a.fromPrice != b.fromPrice ? a.fromPrice < b.fromPrice : a.name < b.name
            case .high: return a.fromPrice != b.fromPrice ? a.fromPrice > b.fromPrice : a.name < b.name
            case .deal: return a.deal != b.deal ? a.deal > b.deal : a.name < b.name
            case .az: return a.name < b.name
            case .life: return a.lifeYears != b.lifeYears ? a.lifeYears > b.lifeYears : a.name < b.name
            case .warranty: return a.warrantyYears != b.warrantyYears ? a.warrantyYears > b.warrantyYears : a.name < b.name
            }
        }
        let present: Set<TechCategory> = Set(all.map { (t: TechTileSummary) -> TechCategory in t.category })
        return TechProShelfSummary(tiles: sorted, departments: TechCategory.allCases.filter { (c: TechCategory) -> Bool in present.contains(c) },
                                   countLine: sorted.count == 1 ? "1 item" : "\(sorted.count) items", sortKey: sorted.map { (t: TechTileSummary) -> String in t.id }.joined(separator: "|"))
    }
}

struct TechProCheckoutSummary: ScreenSummary {
    struct LineView: Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var subtitle: String
        var price: String
        var note: String
        var photo: ArtSource?
    }

    struct Option: Equatable, Identifiable, Sendable {
        var delivery: StoreOrders.Delivery
        var title: String
        var price: String
        var arrives: String
        var id: String { delivery.rawValue }
    }

    var lines: [LineView]
    var options: [Option]
    var chosen: StoreOrders.Delivery
    var available: Bool
    var needsShipping: Bool
    var chargeNow: Double
    var monthly: Double
    var monthlyText: String
    var shippingText: String
    var arrives: String
    var payers: [BrandPayer]
    var askBelow: Double
    var dateText: String
    var currencyCode: String
    var companyName: String
    var receiptLines: [MBReceiptLine]
    var carrier: String

    static func make(_ e: GameEngine, companyID: Int, lines: [StoreOrders.Line], delivery: StoreOrders.Delivery) -> TechProCheckoutSummary {
        guard let co = e.state.company(companyID) else {
            return TechProCheckoutSummary(lines: [], options: [], chosen: delivery, available: false, needsShipping: false, chargeNow: 0, monthly: 0, monthlyText: "", shippingText: "",
                                          arrives: "", payers: [], askBelow: 0, dateText: "", currencyCode: "", companyName: "", receiptLines: [], carrier: "")
        }
        let cur: Currency = e.currency(for: co)
        let needs: [EquipmentMarket.Need] = e.equipmentNeeds(companyID: companyID)
        let tiles: [TechTileSummary] = TechProTiles.tiles(e, co, needs, cur)
        let std: StoreOrders.Quote? = e.storeQuote(companyID: companyID, lines: lines, delivery: .standard)
        let exp: StoreOrders.Quote? = e.storeQuote(companyID: companyID, lines: lines, delivery: .express)
        let ship: StoreOrders.ShippingOptions = e.storeShipping()
        let own: StoreOrders.Quote? = ship.ownCompanyID != nil ? e.storeQuote(companyID: companyID, lines: lines, delivery: .own) : nil
        let pick: StoreOrders.Quote? = (delivery == .own ? own : (delivery == .express ? exp : std)) ?? std
        let views: [LineView] = lines.map { (l: StoreOrders.Line) -> LineView in
            let q: StoreOrders.LineQuote? = e.storeQuote(companyID: companyID, lines: [l], delivery: .standard)?.lines.first
            let photo: ArtSource? = tiles.first { (t: TechTileSummary) -> Bool in t.id == l.equipmentID }?.photo
            guard let q else { return LineView(id: l.id, name: "Not on offer", subtitle: "Remove it to go on", price: "", note: "", photo: photo) }
            return LineView(id: l.id, name: q.name, subtitle: q.subtitle, price: linePrice(q, cur), note: lineNote(q, cur), photo: photo)
        }
        var opts: [Option] = []
        if let own, let name = ship.ownCompanyName {
            opts.append(Option(delivery: .own, title: "Own delivery", price: own.shipping == 0 ? "Free" : cur.short(own.shipping), arrives: "\(name) \u{00B7} arrives \(own.deliveryText)"))
        }
        if let std { opts.append(Option(delivery: .standard, title: "Standard", price: cur.short(std.shipping), arrives: "\(std.days) \(std.days == 1 ? "day" : "days") \u{00B7} arrives \(std.deliveryText)")) }
        if let exp { opts.append(Option(delivery: .express, title: "Express", price: cur.short(exp.shipping), arrives: "\(exp.days) \(exp.days == 1 ? "day" : "days") \u{00B7} arrives \(exp.deliveryText)")) }
        let monthly: Double = (pick?.lines ?? []).reduce(0) { (sum: Double, l: StoreOrders.LineQuote) -> Double in sum + l.monthly }
        var receipt: [MBReceiptLine] = (pick?.lines ?? []).map { (l: StoreOrders.LineQuote) -> MBReceiptLine in MBReceiptLine(id: l.id, name: l.name, amount: l.chargeNow) }
        receipt.append(MBReceiptLine(id: "delivery", name: "Delivery", amount: pick?.shipping ?? 0))
        let arrives: String = pick.map { (q: StoreOrders.Quote) -> String in q.days == 0 ? "Arrives today" : "Arrives \(q.deliveryText)" } ?? ""
        return TechProCheckoutSummary(lines: views, options: opts, chosen: pick?.delivery ?? .standard, available: pick != nil && !views.contains { (v: LineView) -> Bool in v.price.isEmpty },
                                      needsShipping: std?.needsShipping ?? false, chargeNow: pick?.chargeNow ?? 0, monthly: monthly, monthlyText: cur.short(monthly),
                                      shippingText: (pick?.shipping ?? 0) == 0 ? "Free" : cur.short(pick?.shipping ?? 0), arrives: arrives, payers: TechProTiles.payers(e),
                                      askBelow: ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: cur), dateText: BrandMoney.dateText(week: e.state.week, day: 0),
                                      currencyCode: cur.country.currencyCode, companyName: co.name, receiptLines: receipt, carrier: pick?.carrier ?? "")
    }

    static func key(_ companyID: Int, _ delivery: StoreOrders.Delivery, _ basket: [StoreOrders.Line]) -> String {
        "tp.checkout.\(companyID).\(delivery.rawValue).\(basket.map(\.id).joined(separator: "|"))"
    }

    private static func linePrice(_ q: StoreOrders.LineQuote, _ cur: Currency) -> String {
        q.monthly > 0 ? cur.short(q.monthly) + "/mo" : cur.short(q.goods)
    }

    private static func lineNote(_ q: StoreOrders.LineQuote, _ cur: Currency) -> String {
        switch q.payment {
        case .lease: return "Lease, nothing due now"
        case .finance: return "Finance, \(cur.short(q.chargeNow)) down"
        case .cash: return q.monthly > 0 ? "First month due now" : (q.digital ? "Arrives at once" : "")
        }
    }
}

struct TechProOrdersSummary: ScreenSummary {
    struct Row: Equatable, Identifiable, Sendable {
        var id: String
        var items: String
        var company: String
        var carrier: String
        var deliveryText: String
        var delivered: Bool
        var fresh: Bool
    }

    var rows: [Row]

    static func make(_ e: GameEngine, fresh: (Int) -> Bool) -> TechProOrdersSummary {
        var rows: [Row] = []
        for c in e.state.companies {
            let isFresh: Bool = fresh(c.id)
            for r in e.storeOrders(companyID: c.id) {
                rows.append(Row(id: r.id, items: r.items.joined(separator: ", "), company: c.name, carrier: r.carrier, deliveryText: r.deliveryText, delivered: r.delivered, fresh: r.delivered && isFresh))
            }
        }
        return TechProOrdersSummary(rows: rows)
    }
}

struct TechProApp: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }

    enum Step: Equatable { case browse, item, checkout }

    @State var step: Step = .browse
    @State var tab: TechProTab = .store
    @State var companyID = 0
    @State var shelf: TechShelf = .all
    @State var sort: PriceSort = .needs
    @State var query = ""
    @State var itemID = ""
    @State var supplierKey = ""
    @State var mode: TechProMode = .buy
    @State var quantity = 0
    @State var finance = false
    @State var basketFrom: Step = .browse
    @State var basket: [StoreOrders.Line] = []
    @State var delivery: StoreOrders.Delivery = .standard
    @State var pending: PendingAction?
    @State var sorting = false

    var body: some View {
        page
            .mbConfirm($pending)
            .mbSheet(isPresented: $sorting, title: "Sort", detent: .fit) { sortSheet }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tp-app")
            .mbScreen(title: "TechPro", accent: PhoneApp.techPro.mbAccent, pinned: { payerMenu }) { trailing }
            .mbBack(step == .browse ? nil : { back() })
            .swipeBackEnabled(canStep: { step != .browse }, step: { back() })
            .onAppear { start() }
            .onChange(of: store.appRequest) { _, _ in take() }
    }

    @ViewBuilder private var trailing: some View {
        HStack(spacing: MB.Space.s) {
            if !basket.isEmpty && step != .checkout {
                MBRoundButton(icon: .cart, label: basket.count == 1 ? "Basket, 1 item" : "Basket, \(basket.count) items", size: 32, lit: true) { openCheckout() }
                    .accessibilityIdentifier("tp-checkout")
            }
            if let s = store.summary("tp.store.\(companyID)", { (e: GameEngine) -> TechProStoreSummary in TechProStoreSummary.make(e, companyID: companyID) }), !s.companyName.isEmpty {
                MBCashPill(label: "Cash", amount: s.cash, currencyCode: s.currencyCode, spokenOwner: s.companyName)
            }
        }
    }

    @ViewBuilder private var payerMenu: some View {
        if let s = store.summary("tp.store.\(companyID)", { (e: GameEngine) -> TechProStoreSummary in TechProStoreSummary.make(e, companyID: companyID) }), s.payers.count > 1 {
            BrandPayerMenu(prefix: step == .checkout ? "Paid by" : "Buying for", choices: s.payers, selected: companyID) { (id: Int) in select(id) }
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.xs)
        }
    }

    @ViewBuilder private var page: some View {
        if let e = store.engine, current(e) != nil {
            switch step {
            case .browse: browsePage
            case .item: itemPage
            case .checkout:
                if basket.isEmpty {
                    MBEmptyState(drawing: .emptyBasket, title: "Your basket is empty.", actionTitle: "Go to the store", action: { step = .browse; tab = .store })
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .padding(.top, MB.Space.xxl)
                        .accessibilityIdentifier("empty-basket")
                } else {
                    checkoutPage
                }
            }
        } else {
            MBEmptyState.nothingYet(title: "The store sells to your companies. Start one first.", actionTitle: "Start a company", action: { store.push(.newCompany) })
        }
    }

    private var browsePage: some View {
        VStack(spacing: MB.Space.m) {
            MBSegmented(selection: $tab, items: TechProTab.allCases, title: { (t: TechProTab) -> String in t.title }, style: .tabs, label: "TechPro")
                .padding(.horizontal, MB.Space.page)
                .accessibilityIdentifier("tp-tabs")
                .mbReceiptTarget("tp-tab-orders")
            MBPager(items: TechProTab.allCases, selection: $tab) { (t: TechProTab) in
                switch t {
                case .store: storeTab
                case .products: productsTab
                case .owned: TechProOwnedView(companyID: companyID) { (id: String) in if id.isEmpty { tab = .store } else { showItem(id) } }
                case .orders: ordersTab
                }
            }
        }
    }

    @ViewBuilder private var storeTab: some View {
        if let s = store.summary("tp.store.\(companyID)", { (e: GameEngine) -> TechProStoreSummary in TechProStoreSummary.make(e, companyID: companyID) }) {
            MBScroll {
                hero(s)
                departmentRow(s)
                if !s.deals.isEmpty {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        Text("Deals this week").mbText(.cardTitle)
                        tileGrid(s.deals)
                    }
                }
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("For \(s.tradeName.lowercased()) businesses").mbText(.cardTitle)
                    tileGrid(s.top)
                    Button("See all \(s.totalTiles)") { shelf = .all; sort = .needs; tab = .products }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("tp-see-all")
                }
            }
            .accessibilityIdentifier("tp-store")
        } else {
            Color.clear
        }
    }

    @ViewBuilder private func hero(_ s: TechProStoreSummary) -> some View {
        if s.isBlackFriday {
            heroBody(s).mbFeatureCard()
        } else {
            heroBody(s).mbCard(tint: PhoneApp.techPro.mbAccent.color)
        }
    }

    private func heroBody(_ s: TechProStoreSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if s.isBlackFriday { Text("Black Friday \u{00B7} up to \(s.topDeal)% off").mbText(.cardTitle, color: MB.brassInk) }
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: Double(s.fitted) / Double(max(1, s.needed)), label: "Kit in place", tone: s.fitted == s.needed ? .gain : .brass, size: .s64)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(s.title).mbText(.screenTitle)
                    Text("\(s.fitted) of \(s.needed) in place").mbText(.caption)
                }
                Spacer(minLength: 0)
            }
            Button("Shop what you need") { shelf = .all; sort = .needs; tab = .products }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("tp-shop-now")
        }
        .padding(MB.Space.l)
    }

    private func departmentRow(_ s: TechProStoreSummary) -> some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(s.departments, id: \.self) { (c: TechCategory) in
                MBChip(title: c.rawValue, icon: c.mbIcon) { shelf = .dept(c); tab = .products }
                    .accessibilityIdentifier("tp-category-\(c.rawValue)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func tileGrid(_ tiles: [TechTileSummary]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
            ForEach(tiles) { (t: TechTileSummary) in
                TechTile(tile: t) { showItem(t.id) }
            }
        }
        .animation(MBMotion.enter, value: tiles.map { (t: TechTileSummary) -> String in t.id })
    }

    func current(_ e: GameEngine) -> Company? {
        if let c = e.state.company(companyID), c.status.isLive { return c }
        return e.state.companies.first { (c: Company) -> Bool in c.status.isLive }
    }

    private func start() {
        if let e = store.engine, let c = current(e), companyID != c.id { companyID = c.id }
        take()
    }

    private func take() {
        guard let r = store.takeTechProRequest(), let e = store.engine, let c = e.state.company(r.companyID), c.status.isLive else { return }
        applyCompany(c.id)
        tab = .store
        if r.equipmentID.isEmpty {
            step = .browse
        } else {
            showItem(r.equipmentID)
        }
    }

    private func applyCompany(_ id: Int) {
        basket = []
        companyID = id
    }

    func select(_ id: Int) {
        guard id != companyID else { return }
        if basket.isEmpty {
            companyID = id
            return
        }
        let old: String = store.engine?.state.company(companyID)?.name ?? "the other company"
        let name: String = store.engine?.state.company(id)?.name ?? "this company"
        pending = PendingAction(title: "Shop for \(name)?", message: "Your basket holds items for \(old). It is emptied when you change company.", button: "Change company") {
            applyCompany(id)
        }
    }

    func back() {
        switch step {
        case .browse: dismiss()
        case .item: step = .browse
        case .checkout: step = basketFrom
        }
    }

    func showItem(_ equipmentID: String) {
        itemID = equipmentID
        supplierKey = ""
        mode = .buy
        quantity = 0
        finance = false
        step = .item
    }

    func openCheckout() {
        if step != .checkout { basketFrom = step }
        if let e = store.engine { delivery = e.storeShipping().ownCompanyID != nil ? .own : .standard }
        step = .checkout
    }

    func addToBasket(_ line: StoreOrders.Line) {
        if let i = basket.firstIndex(where: { (l: StoreOrders.Line) -> Bool in l.id == line.id }) {
            guard line.kind == .new else {
                store.show("That is already in your basket.", tone: "warn")
                return
            }
            basket[i].quantity = min(50, basket[i].quantity + line.quantity)
        } else {
            withAnimation(MBMotion.enter) { basket.insert(line, at: 0) }
        }
        quantity = 0
    }

    @ViewBuilder private var itemPage: some View {
        let key: String = "tp.item.\(companyID).\(itemID).\(supplierKey).\(mode).\(quantity).\(finance)"
        if let s = store.summary(key, { (e: GameEngine) -> TechProItemSummary in
            TechProItemSummary.make(e, companyID: companyID, equipmentID: itemID, supplierKey: supplierKey, mode: mode, quantity: quantity, finance: finance)
        }) {
            TechProProduct(summary: s, supplierKey: $supplierKey, mode: $mode, quantity: $quantity, finance: $finance, onAdd: { (l: StoreOrders.Line) in addToBasket(l) }, onBack: { back() })
                .id(itemID + String(companyID))
        }
    }
}
