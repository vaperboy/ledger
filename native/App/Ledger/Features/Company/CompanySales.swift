import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum NoteTone: Equatable, Sendable { case gain, loss, neutral }

struct ItemRowSummary: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var isService: Bool
    var artKeys: [String]
    var subtitle: String
    var price: Double
    var note: String
    var tone: NoteTone
    var isOffered = true
    var blocked = false
    var perDay: Double? = nil
    var daysLeft: Double? = nil
}

struct SalesSummary: ScreenSummary {
    var week: Double
    var revenue: [Double]
    var caption: String
    var marketing: Double
    var supportsAddons: Bool
    var service: Bool
    var items: [ItemRowSummary]
    var supplies: [StockOutlookRow] = []
    var revenueNote: String? = nil
    var outsideHelp = false
    var ingredients: [StockOutlookRow] = []

    static func make(_ e: GameEngine, companyID: Int) -> SalesSummary {
        guard let co = e.state.company(companyID) else {
            return SalesSummary(week: 0, revenue: [], caption: "", marketing: 0, supportsAddons: false, service: false, items: [])
        }
        let cur: Currency = e.currency(for: co)
        let sales: [SalesItem] = e.salesItems(companyID: companyID)
        let history: SalesHistoryRead = e.salesHistory(companyID: companyID)
        let best: SalesItem? = sales.max { (a: SalesItem, b: SalesItem) -> Bool in a.recentRevenue < b.recentRevenue }
        let noCap: Bool = e.operationsFigures(companyID: companyID)?.weeks.last.map { $0.capacity <= 0 && $0.demand > 0 } ?? false
        let brand: String = BrandWords.plain(score: e.brandValue(companyID: companyID))
        let spend: Double = co.value("mkt").object.values.reduce(0) { $0 + $1["b"].double }
        let choices: [SalesItemChoice] = e.salesItemChoices(companyID: companyID)
        let stock: [String: StockOutlookRow] = Dictionary(e.stockOutlook(companyID: companyID, supplies: false).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let used: Set<String> = Set((GoodsFlow.plan(co)?.weights ?? []).map { "supply." + $0.good.rawValue })
        let ingredients: [StockOutlookRow] = e.levelOpen(.suppliers) ? e.stockOutlook(companyID: companyID, supplies: true).filter { used.contains($0.id) } : []
        let ingredientDays: Double? = ingredients.compactMap { $0.daysLeft }.min()
        let offeredRows: [ItemRowSummary] = sales.map { (it: SalesItem) -> ItemRowSummary in
            let page: ItemPageData? = e.itemPage(companyID: companyID, itemID: it.id)
            let reading: (text: String, tone: NoteTone) = page.map { (p: ItemPageData) -> (text: String, tone: NoteTone) in
                switch p.live.outcome {
                case .profit: return ("profit " + itemAmount(p.live.amount, cur), .gain)
                case .loss: return ("loss " + itemAmount(abs(p.live.amount), cur), .loss)
                case .breakEven: return ("break-even", .neutral)
                }
            } ?? ("", .neutral)
            let off: String = it.discountPercent > 0 ? "\(Figures.percentPoints(it.discountPercent, decimals: 0)) off" : ""
            let words: String = [SalesWords.status(page?.statusWord ?? "On sale", isService: it.isService), SalesWords.pace(weeklyUnits: it.recentUnits, numbers: NumberStyle.home)]
                .compactMap { $0 }.joined(separator: " \u{00B7} ")
            return ItemRowSummary(id: it.id, name: it.name, isService: it.isService, artKeys: ProductArt.keys(co, name: it.name), subtitle: [words, off].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "),
                                  price: it.price, note: reading.text, tone: reading.tone, perDay: it.recentUnits / 7, daysLeft: stock[it.id]?.daysLeft ?? ingredientDays)
        }
        let rows: [ItemRowSummary] = choices.isEmpty ? offeredRows : choices.map { (c: SalesItemChoice) -> ItemRowSummary in
            offeredRows.first { (r: ItemRowSummary) -> Bool in r.id == c.id }
                ?? ItemRowSummary(id: c.id, name: c.name, isService: c.isService, artKeys: ProductArt.keys(co, name: c.name), subtitle: c.reason ?? "Not on sale", price: 0, note: "", tone: .neutral, isOffered: false, blocked: c.reason != nil)
        }
        let onSale: Int = rows.filter { (i: ItemRowSummary) -> Bool in i.isOffered }.count
        let caption: String = noCap ? "No one could be served" : Self.caption(brand: brand, bestSeller: (best?.recentRevenue ?? 0) > 0 ? best?.name : nil, onSale: onSale)
        return SalesSummary(week: e.lastSevenDays(co).sales, revenue: history.points, caption: caption, marketing: spend,
                            supportsAddons: DealerAddons.supports(co),
                            service: !rows.isEmpty && rows.allSatisfy { (i: ItemRowSummary) -> Bool in i.isService },
                            items: rows,
                            supplies: e.levelOpen(.suppliers) ? e.stockOutlook(companyID: companyID, supplies: true).filter { $0.kind == .supply } : [],
                            revenueNote: history.note,
                            outsideHelp: e.levelOpen(.suppliers) && e.buysOutsideHelp(companyID: companyID),
                            ingredients: ingredients)
    }

    static func firstToRunOut(rows: [ItemRowSummary], supplies: [StockOutlookRow]) -> String? {
        let items: [(String, Double)] = rows.compactMap { (r: ItemRowSummary) -> (String, Double)? in
            r.isOffered ? r.daysLeft.map { (r.name, $0) } : nil
        }
        let goods: [(String, Double)] = supplies.compactMap { (g: StockOutlookRow) -> (String, Double)? in g.daysLeft.map { (g.name, $0) } }
        guard let first = (items + goods).min(by: { $0.1 < $1.1 }), first.1 < 4 else { return nil }
        return first.0 + ": " + daysWords(first.1).lowercased()
    }

    static func daysWords(_ d: Double) -> String {
        if d < 1 { return "Under a day left" }
        if d >= 99 { return "99+ days left" }
        return Figures.counted(Int(saturating: d.rounded(.down)), "day", "days") + " left"
    }

    static func caption(brand: String, bestSeller: String?, onSale: Int) -> String {
        guard let bestSeller, onSale >= 2 else { return brand }
        return brand + " \u{00B7} best seller " + bestSeller
    }
}

enum SalesSheet: Identifiable, Hashable {
    case newItem(Bool)
    case price(String)
    case allPrices(String)
    case more

    var id: String {
        switch self {
        case .newItem(let s): return "new\(s)"
        case .price(let i): return "price" + i
        case .allPrices(let t): return "all" + t
        case .more: return "more"
        }
    }

    func title(_ e: GameEngine?, companyID: Int) -> String {
        switch self {
        case .newItem(let s): return s ? "Add a service" : "Add a product"
        case .price(let id): return e?.salesItems(companyID: companyID).first { $0.id == id }?.name ?? "Price"
        case .allPrices: return "All prices"
        case .more: return "More"
        }
    }
}

struct CompanySales: View {
    @Environment(\.mbTabActive) var tabActive
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var sheet: SalesSheet?

    var body: some View {
        let s: SalesSummary = store.summary("sales\(company.id)", live: tabActive) { (e: GameEngine) -> SalesSummary in SalesSummary.make(e, companyID: company.id) }
            ?? SalesSummary.make(engine, companyID: company.id)
        let cur: Currency = engine.currency(for: company)
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            productsArea(s, cur)
            MBMoreLine(hint: LaterFeatures.offers(.discounts) ? "Who sets prices, a sale, feedback" : "Who sets prices, feedback", id: "sales-more") { sheet = .more }
        }
        .navigationDestination(item: $sheet) { (p: SalesSheet) in
            SalesTaskPage(page: p, company: company, sheet: $sheet)
        }
    }

    private var usualLot: Bool { company.type != UsedCarDealer.tradeID && company.type != CarDealer.tradeID }

    @ViewBuilder private func productsArea(_ s: SalesSummary, _ cur: Currency) -> some View {
        if company.type == UsedCarDealer.tradeID {
            UsedCarYardSection(engine: engine, company: company)
            CompanyInventorySection(companyID: company.id, tradeID: company.type)
        } else if company.type == CarDealer.tradeID {
            CarDealerSection(engine: engine, company: company)
        } else {
            let words: OfferWords = engine.offerWords(companyID: company.id)
            if s.items.isEmpty {
                MBEmptyState(drawing: .emptyProducts, title: "Nothing on sale yet. Add \(SalesWords.withArticle(words.one)) to start taking money.",
                             actionTitle: "Add \(SalesWords.withArticle(words.one))", action: { sheet = .newItem(s.service) })
                    .mbCard()
                    .accessibilityIdentifier("empty-products")
            } else {
                headline(s)
                OfferedItemsSection(companyID: company.id, rows: s.items, cur: cur, onOpen: { (id: String) in sheet = .price(id) })
                if LaterFeatures.offers(.allPrices) { allPrices(words) }
                if company.status == .open { addNew(s) }
                if company.type == "carrepair" { CompanyInventorySection(companyID: company.id, tradeID: company.type) }
                if let first = runningOut(s)?.name, orderDue != nil {
                    Button("Order \(first.lowercased())") { MBHaptics.play(.tick); store.openCompany(company.id, section: .suppliers) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("sales-order")
                }
            }
        }
    }

    private func runningOut(_ s: SalesSummary) -> (name: String, days: Double)? {
        let offered: [(String, Double)] = s.items.filter { $0.isOffered }.compactMap { r in r.daysLeft.map { (r.name, $0) } }
        guard !s.items.filter({ $0.isOffered }).isEmpty else { return nil }
        let goods: [(String, Double)] = s.ingredients.compactMap { g in g.daysLeft.map { (g.name, $0) } }
        return (goods + offered).filter { $0.1 < 7 }.min { $0.1 < $1.1 }.map { (name: $0.0, days: $0.1) }
    }

    @ViewBuilder private func headline(_ s: SalesSummary) -> some View {
        let offered: [ItemRowSummary] = s.items.filter { $0.isOffered }
        if offered.isEmpty {
            CompanyHeadline(text: "Nothing is on sale.", line: "Switch on what you want to sell. Until then nothing is sold.")
        } else if let out = runningOut(s) {
            CompanyHeadline(text: "\(out.name) runs out \(SupplyWords.when(Int(saturating: max(0, out.days).rounded(.down))))")
        } else {
            CompanyHeadline(text: Self.selling(offered, words: engine.offerWords(companyID: company.id)), line: "Tap one to set its price.")
        }
    }

    static func selling(_ offered: [ItemRowSummary], words: OfferWords) -> String {
        if let best = offered.max(by: { ($0.perDay ?? 0) < ($1.perDay ?? 0) }), (best.perDay ?? 0) > 0 {
            return "\(best.name) sells \(OfferedItemsSection.pace(perDay: best.perDay))."
        }
        return "\(offered.count) \(offered.count == 1 ? words.one : words.many) on sale, none sold yet."
    }

    private func addNew(_ s: SalesSummary) -> some View {
        Button { MBHaptics.play(.tick); sheet = .newItem(s.service) } label: {
            MBRow(title: "Add something new", subtitle: asked(s), chevron: true, leading: { MBIconView(.plus, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("sales-add-item")
    }

    private func asked(_ s: SalesSummary) -> String? {
        engine.newItemOptions(companyID: company.id, isService: s.service).options.first.map { "People nearby ask for \($0.name.lowercased())" }
    }

    private var orderDue: String? {
        guard company.status == .open, let outlook = engine.supplyOutlook(companyID: company.id), outlook.byHand, !outlook.short.isEmpty else { return nil }
        return SupplyWords.headline(outlook) + " " + SupplyWords.detail(outlook)
    }

    private func allPrices(_ words: OfferWords) -> some View {
        let tier: String = SalesSummary.tier(engine, companyID: company.id)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("All prices").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(tier.isEmpty ? "mixed" : tier == PriceTier.fair.rawValue ? "like the others" : tier == PriceTier.cheap.rawValue ? "below the others" : "above the others")
                    .mbText(.caption, color: MB.inkSoft)
            }
            MBSegmented(selection: Binding<String>(get: { tier }, set: { (t: String) in sheet = .allPrices(t) }), items: PriceTier.allCases.map(\.rawValue),
                        title: { (t: String) -> String in PriceTier(rawValue: t)?.title ?? t }, style: .tabs, label: "All prices",
                        identifier: { (t: String) -> String in "sales-all-" + t })
        }
    }
}

extension SalesSummary {
    static func tier(_ e: GameEngine, companyID: Int) -> String {
        let items: [SalesItem] = e.salesItems(companyID: companyID).filter { (i: SalesItem) -> Bool in i.marketPrice > 0 }
        guard let first = items.first else { return "" }
        let tier: PriceTier = PriceTier.feeling(price: first.price, market: first.marketPrice)
        return items.allSatisfy { (i: SalesItem) -> Bool in PriceTier.feeling(price: i.price, market: i.marketPrice) == tier } ? tier.rawValue : ""
    }
}

private struct SalesTaskPage: View {
    @Environment(GameStore.self) var store
    var page: SalesSheet
    var company: Company
    @Binding var sheet: SalesSheet?
    @State private var pricePage = PriceSheetPage.price

    var body: some View {
        MBTaskPage(title: page.title(store.engine, companyID: company.id), subtitle: company.name) {
            switch page {
            case .newItem(let service):
                NewItemSheet(companyID: company.id, isService: service, onClose: { sheet = nil },
                             onAdded: { (name: String) in
                                 let id: String? = store.engine?.salesItems(companyID: company.id).first(where: { (i: SalesItem) -> Bool in i.name == name })?.id
                                 if let id { sheet = .price(id) }
                             })
            case .price(let id):
                ItemPriceSheet(companyID: company.id, itemID: id, onClose: { sheet = nil }, sheetPage: $pricePage)
            case .allPrices(let tier):
                if let e = store.engine {
                    PriceMenuPage(companyID: company.id, cur: e.currency(for: company), onBack: { sheet = nil }, onClose: { sheet = nil }, initialTier: tier)
                }
            case .more:
                SalesMorePage(company: company, sheet: $sheet)
            }
        }
        .mbBack(pricePage == .price ? nil : { pricePage = pricePage.parent })
        .swipeBackEnabled(canStep: { pricePage != .price }, step: { pricePage = pricePage.parent })
        .environment(\.mbQuietHeader, true)
        .modifier(CompanyColours(companyID: company.id))
    }
}

private struct SalesMorePage: View {
    @Environment(GameStore.self) var store
    var company: Company
    @Binding var sheet: SalesSheet?

    var body: some View {
        if let e = store.engine, let co = e.state.company(company.id) {
            let s: SalesSummary = SalesSummary.make(e, companyID: co.id)
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                setter(e, co)
                salesCard(s, cur)
                if let discount = e.discountRead(companyID: co.id), LaterFeatures.offers(.discounts) || discount.percent > 0 { CompanyDiscountCard(companyID: co.id, read: discount) }
                shortcut("Marketing", s.marketing > 0 ? cur.compact(s.marketing) + " a week" : "No campaigns", .bell, "sales-marketing") {
                    sheet = nil
                    store.openCompany(co.id, section: .marketing)
                }
                if s.supportsAddons && co.type != CarDealer.tradeID {
                    shortcut("Sale extras", "", .shield, "sales-addons") {
                        sheet = nil
                        store.push(.dealerAddons(co.id))
                    }
                }
                if s.outsideHelp {
                    shortcut("Outside help", "Bought as needed", .truck, "outside-help") {
                        sheet = nil
                        store.openCompany(co.id, section: .suppliers)
                    }
                }
                MBFeedbackRow(place: co.name)
            }
        }
    }

    @ViewBuilder private func setter(_ e: GameEngine, _ co: Company) -> some View {
        if let helper = e.priceHelper(companyID: co.id) {
            let name: String = helper == .advisor ? "your market advisor" : helper.label
            let id: Int = co.id
            MBRow(title: "Let \(name) set prices", subtitle: "Switch off to set them yourself", leading: {
                MBIconView(.team, size: MB.Icon.m, color: MB.brass)
            }, trailing: {
                MBSwitch(isOn: Binding<Bool>(get: { !SalesItems.pricesTakenBack(co) }, set: { (on: Bool) in
                    store.change { (g: inout GameEngine) -> SettingResult in on ? g.handPricesBack(companyID: id) : g.takePricesBack(companyID: id) }
                }), label: "Let \(name) set prices")
                .accessibilityIdentifier("sales-price-setter")
            })
        }
    }

    private func salesCard(_ s: SalesSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Sales, last 7 days").mbText(.overline, color: MB.inkSoft)
            MBRollingFigure(value: s.week, currency: cur, role: .bigFigure, kind: .amount)
            if !s.revenue.isEmpty {
                MBSparkline(points: s.revenue)
                    .frame(height: 40)
                if let note = s.revenueNote { Text(note).mbText(.micro, color: MB.inkSoft) }
            }
            if !s.caption.isEmpty { Text(s.caption).mbText(.caption, color: MB.inkSoft) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func shortcut(_ title: String, _ detail: String, _ icon: MBIcon, _ id: String, _ action: @escaping () -> Void) -> some View {
        CompanyRowLink(title: title, detail: detail, id: id, leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) }, action: action)
    }
}
