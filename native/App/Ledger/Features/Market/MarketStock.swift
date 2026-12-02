import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct StockPageSummary: ScreenSummary {
    var row: ExchangeRow?
    var history: [Double]
    var orders: [ExchangeOpenOrder]
    var closeWord: String
    var day: Int

    static func make(_ e: GameEngine, id: String) -> StockPageSummary {
        let row: ExchangeRow? = e.exchangeMarket.first(where: { (r: ExchangeRow) -> Bool in r.id == id })
        return StockPageSummary(
            row: row,
            history: ExchangeBook(e.state).instruments[id]?.history ?? [],
            orders: e.exchangeOrders.filter { (o: ExchangeOpenOrder) -> Bool in o.instrument == id },
            closeWord: MarketBoardWords.closeWord(day: e.state.day),
            day: e.state.day
        )
    }
}

struct MarketStockPage: View {
    @Environment(GameStore.self) var store
    var instrumentID: String
    @State private var ticket: MarketOrderKind?

    var body: some View {
        Group {
            if let e = store.engine, let s = store.summary("stock.\(instrumentID)", { (g: GameEngine) -> StockPageSummary in StockPageSummary.make(g, id: instrumentID) }), let row = s.row {
                let cur: Currency = e.homeCurrency
                MBScroll {
                    VStack(spacing: MB.Space.m) {
                        hero(s, row, cur)
                        figures(row, cur)
                        orders(s, row, cur)
                    }
                    .padding(.horizontal, MB.Space.l)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Button("Buy or sell") { ticket = .exchange(instrumentID: instrumentID) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("ticket-open")
                        .padding(.horizontal, MB.Space.page)
                        .padding(.vertical, MB.Space.s)
                }
                .mbScreen(title: row.name, subtitle: "Market \u{00B7} Exchange", accent: PhoneApp.market.mbAccent)
                .mbSheet(item: $ticket, title: { (k: MarketOrderKind) -> String in k.title }, detent: .full) { (k: MarketOrderKind) in
                    MarketOrderTicket(kind: k)
                }
            } else {
                MBEmptyState.nothingFound(title: "This share is no longer on the exchange.")
                    .mbScreen(title: "Share", subtitle: "Market \u{00B7} Exchange", accent: PhoneApp.market.mbAccent)
            }
        }
    }

    private func hero(_ s: StockPageSummary, _ row: ExchangeRow, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeroFigure(label: "Last close", amount: row.close, currency: cur, unit: "",
                         delta: row.close - row.close / (1 + row.change), deltaCaption: "on the day")
            MBSparkline(points: Array(s.history.suffix(30)), tone: row.change >= 0 ? .gain : .loss)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
            MarketBandBar(low: row.low, high: row.high, dayLow: row.dayLow, dayHigh: row.dayHigh, close: row.close,
                          lowText: MBMoneyFormat.price(row.low, cur).text, highText: MBMoneyFormat.price(row.high, cur).text,
                          rangeText: MBMoneyFormat.price(row.dayLow, cur).text + " to " + MBMoneyFormat.price(row.dayHigh, cur).text,
                          spoken: "Price band " + MBMoneyFormat.price(row.low, cur).text + " to " + MBMoneyFormat.price(row.high, cur).text + ", close " + MBMoneyFormat.price(row.close, cur).text)
                .equatable()
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("stock-hero")
    }

    private func figures(_ row: ExchangeRow, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            figure("Value per share", MBMoneyFormat.price(row.nav, cur).text)
            figure("Price band", MBMoneyFormat.price(row.low, cur).text + " to " + MBMoneyFormat.price(row.high, cur).text)
            figure("Next close can land", MBMoneyFormat.price(row.dayLow, cur).text + " to " + MBMoneyFormat.price(row.dayHigh, cur).text)
            figure("Traded at last close", row.volume.formatted() + " shares")
            if row.mine > 0 { figure("Your shares", row.mine.formatted() + " \u{00B7} " + cur.tidyShort(row.value)) }
            Text("The closing price moves at most \(Int(saturating: ExchangeRules.dayMoveShare * 100))% a day and stays within \(Int(saturating: ExchangeRules.bandShare * 100))% of the value per share.")
                .mbText(.caption)
                .fixedSize(horizontal: false, vertical: true)
            if row.kind == "own", let b = row.blocked {
                Text(b.tidyText).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func figure(_ title: String, _ value: String) -> some View {
        MBRow(title: title, leading: { EmptyView() }, trailing: { Text(value).mbText(.rowFigure) })
    }

    @ViewBuilder private func orders(_ s: StockPageSummary, _ row: ExchangeRow, _ cur: Currency) -> some View {
        if !s.orders.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Open orders in this share").mbText(.cardTitle, color: MB.ink)
                VStack(spacing: 0) {
                    ForEach(Array(s.orders.enumerated()), id: \.element.id) { (pair: (offset: Int, element: ExchangeOpenOrder)) in
                        if pair.offset > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                        ExchangeOrderCard(order: pair.element, name: row.name, cur: cur, day: s.day) {
                            let ok: Bool? = store.act { (g: inout GameEngine) -> Bool in g.cancelExchangeOrder(id: pair.element.id) }
                            if ok == true { store.show("Order cancelled.") }
                        }
                    }
                }
                .mbCard(lift: .flat)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
