import Foundation
import GameCore
import Countries
import Businesses

public struct DayReportCompany: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var currencyCode: String
    public var units: Int
    public var sales: Double
    public var profit: Double
    public var booked: ReportPnL
    public var cashChange: Double

    public var costs: Double { max(0, sales - profit) }
}

public struct DayReport: Equatable, Sendable {
    public var week: Int
    public var day: Int
    public var dateLabel: String
    public var currencyCode: String
    public var sales: Double
    public var profit: Double
    public var booked: ReportPnL
    public var moneyIn: Double
    public var moneyOut: Double
    public var cashChange: Double
    public var netWorthChange: Double
    public var cashEnd: Double
    public var units: Int
    public var companies: [DayReportCompany]
    public var good: [String]
    public var bad: [String]
    public var notes: [String]
    public var messages: [String]
    public var handled: [String]
    public var waiting: [String]

    public var costs: Double { max(0, sales - profit) }
    public var costLines: [ReportPnL.Line] { booked.costLines.filter { $0.amount > 0.005 } }
}

public extension GameEngine {
    func dayReport(from before: GameEngine, fresh: [Message]) -> DayReport {
        let home: Currency = homeCurrency
        let earlier: [Int: Company] = Dictionary(before.state.companies.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var group = ReportPnL()
        var sales = 0.0
        var profit = 0.0
        var companies: [DayReportCompany] = []
        for co in state.companies {
            let past: Company? = earlier[co.id]
            guard co.status.isLive || past != nil else { continue }
            var delta: [String: Double] = [:]
            for (k, v) in co.activity.total { delta[k] = v - (past?.activity.total[k] ?? 0) }
            let booked = ReportPnL(booksDelta: delta)
            let cashChange: Double = state.cash - before.state.cash
            let sold: JSONValue = DailyTrade.soldOn(co, week: state.week, day: state.day)
            let units: Int = sold.isNull ? 0 : Int(saturating: sold["u"].double.rounded())
            let revenue: Double = sold.isNull ? 0 : sold["r"].double
            let made: Double = co.status.isLive && past?.status.isLive == true ? DayAccrual.profitToday(co) : booked.netProfit
            if booked.isEmpty && abs(cashChange) < 0.005 && units == 0 && abs(made) < 0.005 && !co.status.isLive { continue }
            companies.append(DayReportCompany(id: co.id, name: co.name, currencyCode: currency(for: co).country.currencyCode,
                                              units: units, sales: revenue, profit: made, booked: booked, cashChange: cashChange))
            let rate: Double = currency(for: co).rate / max(home.rate, 0.000001)
            group = group + Self.scaled(booked, by: rate)
            sales += revenue * rate
            profit += made * rate
        }
        let moved = cashMoved(since: before.cashByEntity())
        let feed: [FeedLine] = state.feedToday()
        let nwBefore: Double = before.dayHistory.netWorth.last ?? netWorth.total
        let cashBefore: Double = before.dayHistory.cash.last ?? (dayHistory.cash.last ?? 0)
        let owner: [Message] = fresh.filter { $0.isOwnerAddressed && $0.status != "open" }
        return DayReport(
            week: state.week, day: state.day, dateLabel: GameCalendar.dateString(week: state.week, dayOffset: state.day),
            currencyCode: home.country.currencyCode, sales: sales, profit: profit, booked: group,
            moneyIn: moved.moneyIn, moneyOut: moved.moneyOut,
            cashChange: (dayHistory.cash.last ?? cashBefore) - cashBefore,
            netWorthChange: (dayHistory.netWorth.last ?? nwBefore) - nwBefore,
            cashEnd: dayHistory.cash.last ?? state.cash,
            units: companies.reduce(0) { $0 + $1.units },
            companies: companies,
            good: feed.filter { $0.tone == "good" }.map(\.text),
            bad: feed.filter { $0.tone == "bad" }.map(\.text),
            notes: feed.filter { $0.tone != "good" && $0.tone != "bad" }.map(\.text),
            messages: owner.map(\.title).filter { !$0.isEmpty },
            handled: fresh.filter { !$0.handledBy.isEmpty }.map { "\($0.handledBy): \($0.title)" },
            waiting: openDecisions.map(\.title).filter { !$0.isEmpty })
    }

    private static func scaled(_ p: ReportPnL, by rate: Double) -> ReportPnL {
        var r = ReportPnL()
        r.revenue = p.revenue * rate; r.costOfSales = p.costOfSales * rate; r.wages = p.wages * rate; r.rent = p.rent * rate
        r.marketing = p.marketing * rate; r.insurance = p.insurance * rate; r.other = p.other * rate; r.depreciation = p.depreciation * rate
        r.interest = p.interest * rate; r.fines = p.fines * rate; r.losses = p.losses * rate; r.tax = p.tax * rate
        return r
    }
}
