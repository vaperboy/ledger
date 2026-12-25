import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

extension GameEngine {
    mutating func runExchangeDay() {
        update { st, d, ctx in
            let look = st
            PublicExchange.runDay(&st, context: ctx) { id in look.company(id).map { Valuation.companyValue($0, state: look, trades: d.catalog) } }
            PublicCompany.results(&st, data: d, context: ctx)
        }
    }
}

public extension GameEngine {
    var exchangeMarket: [ExchangeRow] { PublicExchange.market(state, context: context) }
    var exchangeOrders: [ExchangeOpenOrder] { PublicExchange.openOrders(state) }
    var goingPublicMinimum: Double { PublicCompany.listingMinimum(state, context) }
    func exchangePriceHistory(companyID: Int) -> [Double] { ExchangeBook(state).instruments[PublicExchange.id(of: companyID)]?.history ?? [] }
    func exchangePriceDays(companyID: Int) -> [Int] { ExchangeBook(state).instruments[PublicExchange.id(of: companyID)].map { PublicExchange.historyDays($0) } ?? [] }
    func shareEvents(companyID: Int) -> [ShareEvent] { state.company(companyID).map { ShareLog.events($0) } ?? [] }
    func exchangeDividendPerShare(companyID: Int) -> Double { ExchangeBook(state).instruments[PublicExchange.id(of: companyID)]?.dividendPerShare ?? 0 }
    func leaderboardSubmission(playerID: String) -> LeaderboardSubmission {
        Leaderboards.submission(state, trades: data.catalog, currency: homeCurrency, playerID: playerID)
    }

    func shownLeaderboardRow(playerID: String) -> LeaderboardSubmission {
        var row = leaderboardSubmission(playerID: playerID)
        row.netWorth = netWorth.total
        return row
    }

    @discardableResult
    mutating func placeExchangeOrder(instrument: String, side: ExchangeSide, shares: Int, limit: Double) -> OrderResult {
        var r = OrderResult.refused(.unknown)
        update { s, _, ctx in r = PublicExchange.placeOrder(&s, instrument: instrument, side: side, shares: shares, limit: limit, currency: ctx.homeCurrency(s)) }
        return r
    }

    @discardableResult
    mutating func cancelExchangeOrder(id: Int) -> Bool {
        var ok = false
        update { s, _, _ in ok = PublicExchange.cancelOrder(&s, orderID: id) }
        return ok
    }
}
