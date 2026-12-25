import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct StockPageSummary: ScreenSummary {
    var row: ExchangeRow?
    var series: PriceSeries
    var orders: [ExchangeOpenOrder]
    var closeWord: String
    var day: Int

    static func make(_ e: GameEngine, id: String) -> StockPageSummary {
        let row: ExchangeRow? = e.exchangeMarket.first(where: { (r: ExchangeRow) -> Bool in r.id == id })
        return StockPageSummary(
            row: row,
            series: e.priceSeries(PriceBook.exchangeKey(id)),
            orders: e.exchangeOrders.filter { (o: ExchangeOpenOrder) -> Bool in o.instrument == id },
            closeWord: MarketBoardWords.closeWord(day: e.state.day),
            day: e.state.day
        )
    }
}

struct MarketStockPage: View {
    @Environment(GameStore.self) var store
    var instrumentID: String
    @State private var next: MarketRoute?
    @State private var range: MarketRange = .month

    var body: some View {
        Group {
            if let e = store.engine, let s = store.summary("stock.\(instrumentID)", { (g: GameEngine) -> StockPageSummary in StockPageSummary.make(g, id: instrumentID) }), let row = s.row {
                let cur: Currency = e.homeCurrency
                MBScroll {
                    hero(s, row, cur)
                    figures(row, cur)
                    orders(s, row, cur)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HStack(spacing: MB.Space.m) {
                        Button("Buy") { next = .trade(instrumentID, .buy) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                            .accessibilityIdentifier("ticket-open")
                        Button("Sell") { next = .trade(instrumentID, .sell) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .large))
                            .disabled(row.mine <= 0)
                            .accessibilityIdentifier("ticket-open-sell")
                    }
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.s)
                }
                .mbScreen(title: row.name, subtitle: "Exchange", accent: PhoneApp.market.mbAccent)
                .navigationDestination(item: $next) { (r: MarketRoute) in MarketDestination(route: r) }
            } else {
                MBEmptyState.nothingFound(title: "This share is no longer on the exchange.")
                    .mbScreen(title: "Share", subtitle: "Exchange", accent: PhoneApp.market.mbAccent)
            }
        }
    }

    private func hero(_ s: StockPageSummary, _ row: ExchangeRow, _ cur: Currency) -> some View {
        let day: Double = row.close - row.close / (1 + row.change)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MarketValueRow(label: "Last close", change: MarketFormat.percent(row.change, decimals: 2) + " on the day", trend: day, detail: nil, detailTrend: 0) {
                MarketPriceFigure(value: row.close, currency: cur, role: .dashFigure)
            }
            PriceChart(series: s.series, currency: cur, title: "Price chart", range: $range)
            MarketBandBar(low: row.low, high: row.high, dayLow: row.dayLow, dayHigh: row.dayHigh, close: row.close,
                          lowText: MBMoneyFormat.price(row.low, cur).text, highText: MBMoneyFormat.price(row.high, cur).text,
                          rangeText: MBMoneyFormat.price(row.dayLow, cur).text + " to " + MBMoneyFormat.price(row.dayHigh, cur).text,
                          spoken: "Price band " + MBMoneyFormat.price(row.low, cur).text + " to " + MBMoneyFormat.price(row.high, cur).text + ", close " + MBMoneyFormat.price(row.close, cur).text)
                .equatable()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stock-hero")
    }

    private func figures(_ row: ExchangeRow, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            figure("Value per share", MBMoneyFormat.price(row.nav, cur).text)
            figure("Price band", MBMoneyFormat.price(row.low, cur).text + " to " + MBMoneyFormat.price(row.high, cur).text)
            figure("Next close can land", MBMoneyFormat.price(row.dayLow, cur).text + " to " + MBMoneyFormat.price(row.dayHigh, cur).text)
            figure("Traded at last close", row.volume.formatted() + " shares")
            if row.mine > 0 { figure("Your shares", row.mine.formatted() + " \u{00B7} " + cur.compact(row.value)) }
            Text("The closing price moves at most \(Figures.percent(ExchangeRules.dayMoveShare, decimals: 0)) a day and stays within \(Figures.percent(ExchangeRules.bandShare, decimals: 0)) of the value per share.")
                .mbText(.caption)
                .fixedSize(horizontal: false, vertical: true)
            if row.kind == "own", let b = row.blocked {
                Text(b).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func figure(_ title: String, _ value: String) -> some View {
        MBRow(title: title, leading: { EmptyView() }, trailing: { Text(value).mbText(.rowFigure) })
    }

    @ViewBuilder private func orders(_ s: StockPageSummary, _ row: ExchangeRow, _ cur: Currency) -> some View {
        if !s.orders.isEmpty {
            InvestSection("Open orders in this share") {
                MBRowStack(inset: 0) {
                    ForEach(s.orders, id: \.id) { (order: ExchangeOpenOrder) in
                        ExchangeOrderCard(order: order, name: row.name, cur: cur, day: s.day) {
                            let ok: Bool? = store.act { (g: inout GameEngine) -> Bool in g.cancelExchangeOrder(id: order.id) }
                            if ok == true { store.show("Order cancelled.") }
                        }
                    }
                }
            }
        }
    }
}
