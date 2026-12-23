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

    var body: some View {
        let engine: GameEngine? = store.engine
        let needs: [BuildNeedRead] = countryCode == engine?.state.homeCountryCode ? (engine?.buildNeeds() ?? []) : []
        let typed: String = query.trimmingCharacters(in: .whitespaces)
        let rows: [GoodsRowRead] = (engine?.goodsRows(countryCode: countryCode) ?? []).filter { (r: GoodsRowRead) -> Bool in typed.isEmpty || r.name.localizedCaseInsensitiveContains(typed) }
        VStack(spacing: MB.Space.l) {
            if !needs.isEmpty { needsCard(needs) }
            if rows.isEmpty {
                MBEmptyState.nothingFound(title: "No material matches.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { (index: Int, row: GoodsRowRead) in
                        if index > 0 { MBHairline().padding(.leading, MB.Space.m) }
                        materialRow(row)
                    }
                }
                .padding(.vertical, MB.Space.xs)
                .frame(maxWidth: .infinity)
                .mbGlassPanel(radius: MB.Radius.card)
            }
        }
    }

    private func needsCard(_ needs: [BuildNeedRead]) -> some View {
        let total: Double = needs.reduce(0) { $0 + Double($1.quantity) * $1.unitPrice }
        let cash: Double = store.engine?.state.cash ?? 0
        return BuildSection(title: "Your build needs") {
            Text(needs.count == 1 ? "1 material" : "\(needs.count) materials").mbText(.cardTitle)
            Text(needs.map { "\($0.name) \($0.quantity)" }.joined(separator: ", ")).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBConfirmButton(title: "Buy them all for \(store.compact(total))", doneTitle: "Ordered", identifier: "materials-buy-all") { buyAll() }
                .disabled(cash < total)
            if cash < total { Text(BuildRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution).accessibilityIdentifier("build-why-not") }
        }
    }

    private func materialRow(_ row: GoodsRowRead) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(row.good)
        } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(row.name).mbText(.name, color: MB.ink)
                    Text("\(row.level.title): \(row.forSale) for sale, \(row.wanted.buildQuantity) wanted a week").mbText(.caption, color: row.level == .scarce ? MB.caution : MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(store.unitPrice(row.price)).mbText(.rowFigure, color: MB.inkBright)
                    if let change = row.monthChange { Text(MaterialWords.month(change)).mbText(.micro, color: MB.inkSoft) }
                }
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("material-row-" + row.good.rawValue)
    }

    private func buyAll() {
        store.buildAction("Materials ordered. They arrive in five days.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in e.importBuildNeeds() })
    }
}

enum MaterialWords {
    static func month(_ change: Double) -> String {
        "\(change >= 0 ? "+" : "\u{2212}")\(Figures.percent(abs(change), decimals: 0)) this month"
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
                balanceCard(page.row)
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
    }

    private func priceCard(_ page: GoodsPageRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(page.row.name).mbText(.cardTitle)
            Text("Marketplace, \(store.engine?.marketCountryName(countryCode) ?? countryCode)").mbText(.caption, color: MB.inkSoft)
            HStack(alignment: .firstTextBaseline) {
                Text(store.unitPrice(page.row.price)).mbText(.heroFigure, color: MB.inkBright)
                Spacer()
                if let change = page.row.monthChange { Text(MaterialWords.month(change)).mbText(.caption, color: MB.inkSoft) }
            }
            MBGlowChart(points: page.history, range: .year, labels: page.history.indices.map { (i: Int) -> String in i == page.history.count - 1 ? "Now" : "" },
                        valueLabels: ["", "", "", ""], emptyText: "The chart starts after a week", title: "Price each week")
                .frame(height: MBGlowChart.height)
        }
        .padding(MB.Space.l)
        .mbGlassPanel(radius: MB.Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("material-price")
    }

    private func balanceCard(_ row: GoodsRowRead) -> some View {
        let top: Double = max(row.wanted, row.made, 1)
        return BuildSection(title: "A week") {
            BuildFigureLine(label: "Wanted", value: "\(row.wanted.buildQuantity) \(row.unit.title)")
            MBProgressBar(fraction: row.wanted / top, tint: MB.caution)
            BuildFigureLine(label: "Made", value: "\(row.made.buildQuantity) \(row.unit.title)")
            MBProgressBar(fraction: row.made / top, tint: MB.gain)
            Text(row.level.reason).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func buyCard(_ page: GoodsPageRead) -> some View {
        let seller: GoodsSellerRead? = page.sellers.first { (s: GoodsSellerRead) -> Bool in s.id == sellerID } ?? page.sellers.first { (s: GoodsSellerRead) -> Bool in s.isImport }
        let most: Int = max(1, seller?.available ?? 100_000)
        let units: Int = min(max(1, Int(saturating: amount)), most)
        let total: Double = seller.map { (s: GoodsSellerRead) -> Double in
            s.isImport ? (store.engine?.importQuote(good, quantity: units, countryCode: countryCode)?.total ?? 0) : Double(units) * s.unitPrice
        } ?? 0
        let cash: Double = store.engine?.state.cash ?? 0
        return BuildSection(title: "Buy from") {
            ForEach(page.sellers) { (s: GoodsSellerRead) in
                MBChoiceRow(title: s.name, subtitle: "\(s.available.map { "Player, \($0) for sale" } ?? "Always available") \u{00B7} \(TradeWords.arrival(days: s.days))",
                            trailing: store.unitPrice(s.unitPrice), selected: s.id == seller?.id) { sellerID = s.id }
                    .accessibilityIdentifier(s.isImport ? "material-seller-import" : "material-seller-\(s.id)")
            }
            HStack {
                Text("How many").mbText(.body, color: MB.inkSoft)
                Spacer()
                MBStepper(value: Binding(get: { Double(units) }, set: { (v: Double) in amount = v }), range: 1...Double(most), unit: page.row.unit.title, label: "Quantity to buy")
                    .accessibilityIdentifier("material-quantity")
            }
            Button("Buy \(units) for \(store.compact(total))") { if let seller { buy(seller, units) } }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(seller == nil || buying || cash < total)
                .accessibilityIdentifier("material-buy")
            if cash < total { Text(BuildRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution).accessibilityIdentifier("build-why-not") }
        }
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
