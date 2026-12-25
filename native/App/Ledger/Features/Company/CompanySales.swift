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
    var help: BoughtInHelpRead? = nil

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
        let offeredRows: [ItemRowSummary] = sales.map { (it: SalesItem) -> ItemRowSummary in
            let page: ItemPageData? = e.itemPage(companyID: companyID, itemID: it.id)
            let reading: (text: String, tone: NoteTone) = page.map { (p: ItemPageData) -> (text: String, tone: NoteTone) in
                switch p.live.outcome {
                case .profit: return ("profit " + itemAmount(p.live.amount, cur), .gain)
                case .loss: return ("loss " + itemAmount(p.live.amount, cur), .loss)
                case .breakEven: return ("break-even", .neutral)
                }
            } ?? ("", .neutral)
            let off: String = it.discountPercent > 0 ? "\(Figures.percentPoints(it.discountPercent, decimals: 0)) off" : ""
            let words: String = [SalesWords.status(page?.statusWord ?? "On sale", isService: it.isService), SalesWords.pace(weeklyUnits: it.recentUnits, numbers: NumberStyle.home)]
                .compactMap { $0 }.joined(separator: " \u{00B7} ")
            return ItemRowSummary(id: it.id, name: it.name, isService: it.isService, artKeys: ProductArt.keys(co, name: it.name), subtitle: [words, off].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "),
                                  price: it.price, note: reading.text, tone: reading.tone, perDay: it.recentUnits / 7, daysLeft: stock[it.id]?.daysLeft)
        }
        let rows: [ItemRowSummary] = choices.isEmpty ? offeredRows : choices.map { (c: SalesItemChoice) -> ItemRowSummary in
            offeredRows.first { (r: ItemRowSummary) -> Bool in r.id == c.id }
                ?? ItemRowSummary(id: c.id, name: c.name, isService: c.isService, artKeys: ProductArt.keys(co, name: c.name), subtitle: c.reason ?? "Not on sale", price: 0, note: "", tone: .neutral, isOffered: false)
        }
        let onSale: Int = rows.filter { (i: ItemRowSummary) -> Bool in i.isOffered }.count
        let caption: String = noCap ? "No one could be served" : Self.caption(brand: brand, bestSeller: (best?.recentRevenue ?? 0) > 0 ? best?.name : nil, onSale: onSale)
        return SalesSummary(week: e.lastSevenDays(co).sales, revenue: history.points, caption: caption, marketing: spend,
                            supportsAddons: DealerAddons.supports(co),
                            service: !rows.isEmpty && rows.allSatisfy { (i: ItemRowSummary) -> Bool in i.isService },
                            items: rows,
                            supplies: e.levelOpen(.suppliers) ? e.stockOutlook(companyID: companyID, supplies: true).filter { $0.kind == .supply } : [],
                            revenueNote: history.note,
                            help: e.levelOpen(.suppliers) ? e.boughtInHelp(companyID: companyID) : nil)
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
    @State private var showHire = false

    var body: some View {
        let s: SalesSummary = store.summary("sales\(company.id)", live: tabActive) { (e: GameEngine) -> SalesSummary in SalesSummary.make(e, companyID: company.id) }
            ?? SalesSummary.make(engine, companyID: company.id)
        let cur: Currency = engine.currency(for: company)
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            productsArea(s, cur)
            MBMoreLine(hint: "Who sets prices, a sale, feedback", id: "sales-more") { sheet = .more }
        }
        .navigationDestination(item: $sheet) { (p: SalesSheet) in
            SalesTaskPage(page: p, company: company, sheet: $sheet, showHire: $showHire)
        }
        .navigationDestination(isPresented: $showHire) { HireWorkersView(companyID: company.id, startRole: "advisor") }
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
                MBEmptyState(drawing: .emptyProducts, title: "Nothing on sale yet. Add a \(words.one) to start taking money.",
                             actionTitle: "Add a \(words.one)", action: { sheet = .newItem(s.service) })
                    .mbCard()
                    .accessibilityIdentifier("empty-products")
            } else {
                let on: Int = s.items.filter { $0.isOffered }.count
                CompanyHeadline(text: "\(on) of \(s.items.count) \(on == 1 ? "is" : "are") on sale.", line: "Switch one on to sell it. Tap a name to set its price.")
                if let due = orderDue {
                    Text(due).mbText(.cardTitle, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("stock-order-due")
                }
                OfferedItemsSection(companyID: company.id, rows: s.items, cur: cur, onOpen: { (id: String) in sheet = .price(id) })
                allPrices(words)
                if company.status == .open {
                    Button("Add a \(words.one)") { MBHaptics.play(.tick); sheet = .newItem(s.service) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("sales-add-item")
                }
                CompanyAddOns(companyID: company.id, cur: cur)
                if company.type == "carrepair" { CompanyInventorySection(companyID: company.id, tradeID: company.type) }
            }
        }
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
    @Binding var showHire: Bool
    @State private var pricePage = PriceSheetPage.price

    var body: some View {
        MBTaskPage(title: page.title(store.engine, companyID: company.id), subtitle: company.name) {
            switch page {
            case .newItem(let service):
                NewItemSheet(companyID: company.id, isService: service, onClose: { sheet = nil },
                             onHireAdvisor: { sheet = nil; showHire = true },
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
                if let discount = e.discountRead(companyID: co.id) { CompanyDiscountCard(companyID: co.id, read: discount) }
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
                if let help = s.help { helpLine(help, e, co, cur) }
                MBFeedbackRow(place: co.name)
            }
        }
    }

    private func helpLine(_ help: BoughtInHelpRead, _ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let hours: [SupplierGoodRow] = SupplierListModel.missingFirst(e.supplierGoods(companyID: co.id).filter(\.isService))
        let who: String = help.providers.isEmpty ? "bought when needed" : help.providers.joined(separator: ", ")
        return NavigationLink { SuppliesMoreScreen(companyID: co.id, hours: hours) } label: {
            MBRow(title: "Bought-in help", subtitle: SupplierWords.money(help.monthly, cur) + " a month \u{00B7} " + who, chevron: true, leading: {
                MBIconView(.truck, size: MB.Icon.m, color: MB.brass)
            })
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("outside-help")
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
