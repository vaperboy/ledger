import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct WorldTradeSummary: ScreenSummary {
    struct Deal: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var gain: Double
        var home: Double
        var there: Double
        var freight: Double
        var customs: Double
        var net: Double
        var days: Int
    }

    struct Short: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var line: String
        var price: Double
        var change: Double?
    }

    struct Duty: Equatable, Sendable, Identifiable {
        var id: String
        var label: String
        var value: String
    }

    struct Rate: Equatable, Sendable, Identifiable {
        var id: String
        var units: Int
        var value: Double
    }

    var buys: [Deal]
    var deals: [Deal]
    var quoted: Bool
    var short: [Short]
    var duties: [Duty]
    var rates: [Rate]
    var homeName: String

    static func make(_ e: GameEngine) -> WorldTradeSummary {
        let home: Country = e.homeCountry
        let rows: [GoodsRowRead] = e.goodsRows(countryCode: home.code)
        var deals: [Deal] = []
        var buys: [Deal] = []
        var quoted: Bool = false
        for row in rows {
            if let offer = e.importOffers(row.good, to: home.code).first, let country = e.data.countries[offer.from], row.price - offer.landed > 0 {
                buys.append(Deal(id: row.id, title: "Buy \(row.name.lowercased()) in \(country.name)", gain: row.price - offer.landed, home: row.price, there: offer.price,
                                 freight: offer.freight, customs: offer.duty, net: offer.landed, days: offer.days))
            }
            guard let best = e.exportQuotes(row.good, from: home.code).first, let country = e.data.countries[best.to] else { continue }
            quoted = true
            let gain: Double = best.net - row.price
            guard gain > 0 else { continue }
            deals.append(Deal(id: row.id, title: "Sell \(row.name.lowercased()) in \(country.name)", gain: gain, home: row.price, there: best.price,
                              freight: best.freight, customs: best.duty, net: best.net, days: best.days))
        }
        deals.sort { (a: Deal, b: Deal) -> Bool in a.gain / max(1, a.home) > b.gain / max(1, b.home) }
        buys.sort { (a: Deal, b: Deal) -> Bool in a.gain / max(1, a.home) > b.gain / max(1, b.home) }
        let short: [Short] = rows.filter { (r: GoodsRowRead) -> Bool in r.level == .scarce }
            .sorted { (a: GoodsRowRead, b: GoodsRowRead) -> Bool in a.wanted - a.made > b.wanted - b.made }
            .prefix(6)
            .map { (r: GoodsRowRead) -> Short in
                Short(id: r.id, name: r.name, line: "\(r.made.buildQuantity) made, \(r.wanted.buildQuantity) wanted a week", price: r.price, change: r.monthChange)
            }
        let rules: Businesses.TradeRules = TradeRoutes.rules
        let kinds: [(String, String)] = [("raw", "Customs on raw goods"), ("processed", "Customs on processed goods"), ("finished", "Customs on finished goods")]
        var duties: [Duty] = kinds.compactMap { (kind: (String, String)) -> Duty? in
            rules.duty[kind.0].map { (share: Double) -> Duty in Duty(id: kind.0, label: kind.1, value: Figures.percent(share, decimals: 0)) }
        }
        duties.append(Duty(id: "near", label: "Customs inside \(home.region)", value: Figures.percent(rules.nearDutyFactor, decimals: 0) + " of the rate"))
        duties.append(Duty(id: "handling", label: "Handling, added to freight", value: Figures.percent(rules.handling, decimals: 0) + " of the price"))
        let exchange: ExchangeRates = ExchangeRates(drift: e.state.exchangeRates.values)
        var seen: Set<String> = [home.currencyCode]
        var rates: [Rate] = []
        for country in e.data.countries.countries.sorted(by: { (a: Country, b: Country) -> Bool in a.currencyCode < b.currencyCode }) {
            guard seen.insert(country.currencyCode).inserted else { continue }
            let one: Double = exchange.rate(country)
            let units: Int = one / max(0.000001, exchange.rate(home)) < 0.1 ? 100 : 1
            rates.append(Rate(id: country.currencyCode, units: units, value: one * Double(units)))
        }
        return WorldTradeSummary(buys: Array(buys.prefix(3)), deals: Array(deals.prefix(6)), quoted: quoted, short: Array(short), duties: duties, rates: rates, homeName: home.name)
    }
}

struct WorldTradePage: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        if let s = store.summary("world.trade", { WorldTradeSummary.make($0) }) {
            MBScroll {
                Text("Best deals between \(s.homeName) and other countries today, after freight and customs.")
                    .mbText(.body, color: MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if s.deals.isEmpty && s.buys.isEmpty {
                    Text(s.quoted ? "No country pays more than at home today." : "Prices abroad show when you are online.")
                        .mbText(.body, color: MB.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mbCard()
                        .accessibilityIdentifier("world-trade-empty")
                }
                ForEach(s.buys) { (d: WorldTradeSummary.Deal) in deal(d, buying: true) }
                ForEach(s.deals) { (d: WorldTradeSummary.Deal) in deal(d, buying: false) }
                if !s.deals.isEmpty || !s.buys.isEmpty {
                    Text("A big order moves the price more.")
                        .mbText(.caption, color: MB.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    RealTimeLabel("When you sell abroad, each country takes only so much. Room comes back over \(RealTimeWords.days(7)).", identifier: "world-trade-room")
                }
                if !s.short.isEmpty { short(s) }
                customs(s)
                rates(s)
            }
            .accessibilityIdentifier("world-trade")
            .task { await PlayerMarketGateway.shared.syncPrices(store: store) }
        }
    }

    private func deal(_ d: WorldTradeSummary.Deal, buying: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(d.title).mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text("\(buying ? "Save" : "Earn") \(store.unitPrice(d.gain)) \(buying ? "each" : "more each")").mbText(.bodyStrong, color: MB.gain)
            }
            if buying {
                GameDaysLabel("\(store.unitPrice(d.home)) at home. Bought there, it arrives " + GameDaysWords.after(d.days))
            } else {
                Text("\(store.unitPrice(d.home)) at home, paid at once").mbText(.caption, color: MB.inkSoft)
            }
            line("Price there", store.unitPrice(d.there))
            line("Freight", (buying ? "" : "\u{2212}") + store.unitPrice(d.freight))
            line("Customs", (buying ? "" : "\u{2212}") + store.unitPrice(d.customs))
            line(buying ? "You pay" : "You get", store.unitPrice(d.net))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier((buying ? "world-buy-" : "world-deal-") + d.id)
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.bodyStrong, color: MB.ink).monospacedDigit()
        }
    }

    private func short(_ s: WorldTradeSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("\(s.homeName) is short of").mbText(.cardTitle, color: MB.ink)
            LazyVStack(spacing: 0) {
                ForEach(s.short) { (g: WorldTradeSummary.Short) in
                    MBRow(title: g.name, subtitle: g.line) {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            Text(store.unitPrice(g.price)).mbText(.rowFigure, color: MB.ink)
                            if let change = g.change { Text(MaterialWords.month(change)).mbText(.caption, color: change >= 0 ? MB.loss : MB.gain) }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("world-short")
    }

    private func customs(_ s: WorldTradeSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Customs").mbText(.cardTitle, color: MB.ink)
            ForEach(s.duties) { (d: WorldTradeSummary.Duty) in line(d.label, d.value) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("world-customs")
    }

    private func rates(_ s: WorldTradeSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Exchange rates").mbText(.cardTitle, color: MB.ink)
            ForEach(s.rates) { (r: WorldTradeSummary.Rate) in line("\(r.units) \(r.id)", store.unitPrice(r.value)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("world-exchange")
    }
}
