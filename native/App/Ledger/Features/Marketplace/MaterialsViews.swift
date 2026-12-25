import SwiftUI
import GameCore
import Countries
import PlayerMarket
import Production
import Simulation

struct MaterialsList: View {
    let countryCode: String
    let query: String
    var open: (GoodID) -> Void
    @Environment(GameStore.self) private var store
    @ObservedObject private var prices = GoodsPriceFeed.shared

    var body: some View {
        let engine: GameEngine? = store.engine
        let needs: [BuildNeedRead] = engine?.buildNeeds(countryCode: countryCode) ?? []
        let typed: String = query.trimmingCharacters(in: .whitespaces)
        let rows: [GoodsRowRead] = (engine?.goodsRows(countryCode: countryCode) ?? []).filter { (r: GoodsRowRead) -> Bool in typed.isEmpty || r.name.localizedCaseInsensitiveContains(typed) }
        VStack(spacing: MB.Space.m) {
            if prices.unread {
                Text("Prices not updated. Showing the last ones.").marketType(13, 600, MB.caution).accessibilityIdentifier("material-prices-old")
            }
            if !needs.isEmpty { needsCard(needs) }
            if rows.isEmpty {
                MBEmptyState.nothingFound(title: "No material matches.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, row: GoodsRowRead) in
                        if index > 0 { MBHairline() }
                        MaterialRow(row: row, open: { open(row.good) }).marketShelf(index)
                    }
                }
            }
        }
        .task { await PlayerMarketGateway.shared.syncPrices(store: store) }
    }

    private func needsCard(_ needs: [BuildNeedRead]) -> some View {
        let total: Double = needs.reduce(0) { $0 + Double($1.quantity) * $1.unitPrice }
        let cash: Double = store.engine?.state.cash ?? 0
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Your build needs").marketType(15, 700).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                Text(needs.count == 1 ? "1 material" : "\(needs.count) materials").marketType(13, 700, MB.brass)
            }
            Text(needs.map { "\($0.name) \($0.quantity)" }.joined(separator: ", ")).marketType(13, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBConfirmButton(title: "Buy them all for \(store.compact(total))", doneTitle: "Ordered", identifier: "materials-buy-all") { buyAll() }
                .disabled(cash < total)
            if cash < total { Text(BuildRefusal.notEnoughCash.message).marketType(13, 400, MB.caution).accessibilityIdentifier("build-why-not") }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func buyAll() {
        let code: String = countryCode
        store.buildAction("Materials ordered. They arrive in five days.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in e.importBuildNeeds(countryCode: code) })
    }
}

struct MaterialRow: View {
    let row: GoodsRowRead
    var open: (() -> Void)? = nil
    @Environment(GameStore.self) private var store

    var body: some View {
        if let open {
            Button {
                MBHaptics.play(.tick)
                open()
            } label: {
                content
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("material-row-" + row.good.rawValue)
        } else {
            content
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("material-row-" + row.good.rawValue)
        }
    }

    private var content: some View {
        HStack(spacing: MB.Space.m) {
            MarketThumb(source: MarketPhoto.good(row.good.rawValue, name: row.name), icon: .cart)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(row.name).marketType(15, 700)
                Text("\(row.level.title): \(row.forSale) for sale, \(row.wanted.buildQuantity) wanted a week").marketType(12, 400, row.level == .scarce ? MB.caution : MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text(store.unitPrice(row.price)).marketType(15, 700)
                if let change = row.monthChange { Text(MaterialWords.month(change)).marketType(12, 700, change >= 0 ? MB.gain : MB.loss) }
            }
            if open != nil { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
        .contentShape(Rectangle())
    }
}

enum MaterialWords {
    static func month(_ change: Double) -> String {
        "\(change >= 0 ? "+" : "\u{2212}")\(Figures.percent(abs(change), decimals: 0)) since 4 of your weeks ago"
    }
}

extension GoodsLevel {
    var title: String {
        switch self {
        case .scarce: return "Scarce"
        case .balanced: return "Balanced"
        case .plenty: return "Plenty"
        }
    }

    var reason: String {
        switch self {
        case .scarce: return "Buyers want more than is being made, so the price is rising."
        case .balanced: return "Making and buying are about even."
        case .plenty: return "More is being made than buyers want, so the price is falling."
        }
    }
}

struct MaterialPage: View {
    let good: GoodID
    let countryCode: String
    @Environment(GameStore.self) private var store
    @State private var sellerID: Int = -1
    @State private var amount: Double = 1
    @State private var buying = false

    var body: some View {
        let page: GoodsPageRead? = store.engine?.goodsPage(good, countryCode: countryCode)
        MBScroll {
            if let page {
                priceCard(page)
                buyCard(page)
                if let recipe = page.recipeID {
                    Button("Make it yourself") { store.push(.productionPlan(recipe)) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("material-plan")
                }
            } else {
                MBEmptyState.nothingYet(title: "This material is not traded here.")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let page {
                buyAction(order(page))
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.s)
            }
        }
    }

    private struct Order {
        var seller: GoodsSellerRead?
        var most: Int
        var units: Int
        var total: Double
    }

    private func order(_ page: GoodsPageRead) -> Order {
        let seller: GoodsSellerRead? = page.sellers.first { (s: GoodsSellerRead) -> Bool in s.id == sellerID } ?? page.sellers.first { (s: GoodsSellerRead) -> Bool in s.isImport }
        let most: Int = max(1, seller?.available ?? 100_000)
        let units: Int = min(max(1, Int(saturating: amount)), most)
        let total: Double = seller.map { (s: GoodsSellerRead) -> Double in
            s.isImport ? (store.engine?.importQuote(good, quantity: units, countryCode: countryCode)?.total ?? 0) : Double(units) * s.unitPrice
        } ?? 0
        return Order(seller: seller, most: most, units: units, total: total)
    }

    private func buyAction(_ order: Order) -> some View {
        let cash: Double = store.engine?.state.cash ?? 0
        return VStack(spacing: MB.Space.xs) {
            Button("Buy \(order.units) for \(store.compact(order.total))") { if let seller = order.seller { buy(seller, order.units) } }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(order.seller == nil || buying || cash < order.total)
                .accessibilityIdentifier("material-buy")
            if cash < order.total { Text(BuildRefusal.notEnoughCash.message).marketType(13, 400, MB.caution).accessibilityIdentifier("build-why-not") }
        }
    }

    private func priceCard(_ page: GoodsPageRead) -> some View {
        let row: GoodsRowRead = page.row
        let top: Double = max(row.wanted, row.made, 1)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(store.unitPrice(row.price)).marketType(28, 800).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                if let change = row.monthChange { Text(MaterialWords.month(change)).marketType(13, 700, change >= 0 ? MB.gain : MB.loss) }
            }
            MBGlowChart(points: page.history, range: .year, labels: page.history.indices.map { (i: Int) -> String in i == page.history.count - 1 ? "Now" : "" },
                        valueLabels: priceMarks(page.history), emptyText: "The chart starts after one of your weeks", title: "Price in each of your weeks")
                .frame(height: MBGlowChart.height)
            RealTimeLabel("The price is shared and moves in real time. The chart notes it once in each of your weeks.", identifier: "material-price-clock")
            Text("Each week").marketType(15, 700)
            demandLine("Wanted", row.wanted, row.unit, fraction: row.wanted / top, tint: MB.caution)
            demandLine("Made", row.made, row.unit, fraction: row.made / top, tint: MB.gain)
            Text(row.level.reason).marketType(13, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("material-price")
    }

    private func priceMarks(_ points: [Double]) -> [String] {
        let low: Double = points.min() ?? 0
        let high: Double = points.max() ?? 0
        let pad: Double = max(high - low, abs(high) * 0.002, 1) * 0.08
        let top: Double = high + pad
        let step: Double = (top - (low - pad)) / 3
        return (0..<4).map { (i: Int) -> String in store.unitPrice(max(0, top - step * Double(i))) }
    }

    private func demandLine(_ label: String, _ units: Double, _ unit: GoodUnit, fraction: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).marketType(13, 400, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text("\(units.buildQuantity) \(unit.title)").marketType(13, 700)
            }
            MBProgressBar(fraction: fraction, tint: tint)
        }
        .accessibilityElement(children: .combine)
    }

    private func buyCard(_ page: GoodsPageRead) -> some View {
        let current: Order = order(page)
        let seller: GoodsSellerRead? = current.seller
        let most: Int = current.most
        let units: Int = current.units
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MarketSectionTitle(title: "Buy from")
            ForEach(page.sellers) { (s: GoodsSellerRead) in
                MBChoiceRow(title: s.name, subtitle: "\(s.available.map { "Player, \($0) for sale" } ?? "Always available") \u{00B7} \(TradeWords.arrival(days: s.days))",
                            trailing: store.unitPrice(s.unitPrice), selected: s.id == seller?.id) { sellerID = s.id }
                    .accessibilityIdentifier(s.isImport ? "material-seller-import" : "material-seller-\(s.id)")
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("How many").marketType(15, 700)
                    Spacer()
                    MBStepper(value: Binding(get: { Double(units) }, set: { (v: Double) in amount = v }), range: 1...Double(most), unit: page.row.unit.title, label: "Quantity to buy")
                        .accessibilityIdentifier("material-quantity")
                }
                if let seller {
                    HStack {
                        Text("Arrives").marketType(13, 400, MB.inkSoft)
                        Spacer()
                        GameDaysLabel(TradeWords.arrival(days: seller.days), color: MB.ink)
                    }
                }
            }
            .mbCard()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func buy(_ seller: GoodsSellerRead, _ units: Int) {
        if let listingID = seller.listingID {
            buying = true
            Task {
                let result: MarketActionResult = await PlayerMarketGateway.shared.buy(store: store, listingID: listingID, quantity: units)
                buying = false
                if case .refused(let why) = result {
                    MBHaptics.play(.refuse)
                    store.show(why, tone: "warn")
                } else {
                    MBHaptics.play(.sealThud)
                    store.show("Bought. It is on its way.", tone: "good")
                }
            }
        } else {
            let code: String = countryCode
            let item: GoodID = good
            if let result = store.act({ (e: inout GameEngine) -> Result<ImportQuote, MarketError> in e.importGoods(item, quantity: units, countryCode: code) }) {
                switch result {
                case .success:
                    MBHaptics.play(.sealThud)
                    store.show("Ordered. It arrives in five days.", tone: "good")
                case .failure(let why):
                    MBHaptics.play(.refuse)
                    store.show(why.refusalText, tone: "warn")
                }
            }
        }
    }
}
