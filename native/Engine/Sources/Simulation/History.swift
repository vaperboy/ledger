import Foundation
import GameCore
import Finance
import Businesses

public struct HistoryChange: Equatable, Sendable {
    public var amount: Double
    public var share: Double?
    public var days: Int

    static func over(_ series: [Double], now: Double, days: Int) -> HistoryChange? {
        let span = min(days, series.count - 1)
        guard span > 0 else { return nil }
        let before = series[series.count - 1 - span]
        let amount = jsRound(now) - before
        return HistoryChange(amount: amount, share: abs(before) > 1 ? amount / abs(before) : nil, days: span)
    }
}

public struct DayHistory: Equatable, Sendable {
    public var netWorth: [Double] = []
    public var cash: [Double] = []
    public var invested: [Double] = []
    public var companies: [Double] = []
    public var perCompany: [Int: [Double]] = [:]
    public var weeklyNetWorth: [Double] = []
    public static let limit = 140
    public static let weekLimit = 520

    public init() {}
    public init(_ v: JSONValue) {
        func arr(_ k: String) -> [Double] { v[k].array.map { $0.double } }
        netWorth = arr("nw"); cash = arr("cash"); invested = arr("inv"); companies = arr("co"); weeklyNetWorth = arr("nwW")
        for (k, series) in v["coEach"].object { if let id = Int(k) { perCompany[id] = series.array.map { $0.double } } }
    }
    var json: JSONValue {
        .object(["nw": .array(netWorth.map { .number($0) }), "cash": .array(cash.map { .number($0) }),
                 "inv": .array(invested.map { .number($0) }), "co": .array(companies.map { .number($0) }),
                 "nwW": .array(weeklyNetWorth.map { .number($0) }),
                 "coEach": .object(Dictionary(perCompany.map { (String($0.key), JSONValue.array($0.value.map { .number($0) })) }, uniquingKeysWith: { (a, _) in a }))])
    }
    mutating func append(_ nw: NetWorth, cash c: Double, newWeek: Bool, companyValues: [Int: Double] = [:]) {
        if newWeek || weeklyNetWorth.isEmpty {
            weeklyNetWorth.append(jsRound(nw.total))
            if weeklyNetWorth.count > Self.weekLimit { weeklyNetWorth.removeFirst() }
        }
        netWorth.append(jsRound(nw.total)); cash.append(jsRound(c)); invested.append(jsRound(nw.investments)); companies.append(jsRound(nw.companies))
        if netWorth.count > Self.limit { netWorth.removeFirst(); cash.removeFirst(); invested.removeFirst(); companies.removeFirst() }
        for (id, v) in companyValues {
            var series = perCompany[id] ?? []
            series.append(jsRound(v))
            if series.count > Self.limit { series.removeFirst(series.count - Self.limit) }
            perCompany[id] = series
        }
        for id in Array(perCompany.keys) where companyValues[id] == nil { perCompany[id] = nil }
    }

    public static func change(_ series: [Double], days: Int) -> (amount: Double, share: Double?)? {
        guard series.count >= 2, let last = series.last else { return nil }
        let ref = series[max(0, series.count - 1 - days)]
        let d = last - ref
        return (d, abs(ref) > 1 ? d / abs(ref) : nil)
    }
}

public extension GameEngine {
    var dayHistory: DayHistory { DayHistory(state.rest["dayHist"] ?? .null) }

    func netWorthChange(days: Int) -> HistoryChange? { HistoryChange.over(dayHistory.netWorth, now: netWorth.total, days: days) }

    func companiesChange(days: Int) -> HistoryChange? { HistoryChange.over(dayHistory.companies, now: netWorth.companies, days: days) }

    mutating func resetHistory() {
        update { s, _, _ in s.rest["dayHist"] = nil }
        recordDay()
    }

    func netWorthSeries(days: Int) -> [Double] {
        let h = dayHistory
        var series: [Double]
        if days <= h.netWorth.count || h.weeklyNetWorth.count < 3 {
            series = Array(h.netWorth.suffix(days))
        } else {
            series = Array(h.weeklyNetWorth.suffix(max(2, days / 7))) + [h.netWorth.last ?? 0]
        }
        if series.isEmpty { return [netWorth.total] }
        series[series.count - 1] = netWorth.total
        return series
    }

    var isBeforeFirstTradingDay: Bool {
        let live: [Company] = state.liveCompanies
        let seen: [Int: [Double]] = dayHistory.perCompany
        return !live.isEmpty && live.allSatisfy { (co: Company) -> Bool in seen[co.id] == nil }
    }

    mutating func startHistoryFromToday() {
        var h = dayHistory
        guard isBeforeFirstTradingDay, !h.netWorth.isEmpty else { return }
        let now: NetWorth = netWorth
        h.netWorth[h.netWorth.count - 1] = jsRound(now.total)
        h.cash[h.cash.count - 1] = jsRound(state.cash)
        h.invested[h.invested.count - 1] = jsRound(now.investments)
        h.companies[h.companies.count - 1] = jsRound(now.companies)
        let json = h.json
        update { s, _, _ in s.rest["dayHist"] = json }
    }

    mutating func recordDay() {
        var h = dayHistory
        var values: [Int: Double] = [:]
        for co in state.companies where co.status.isLive { values[co.id] = Valuation.companyValue(co, state: state, trades: data.catalog) }
        h.append(netWorth, cash: state.cash, newWeek: state.day == 0, companyValues: values)
        let json = h.json
        update { s, data, _ in
            s.transient.cashOfDay = s.transient.cashSinceDayEnd
            s.transient.cashSinceDayEnd = []
            s.rest["dayHist"] = json
            PriceBook.record(&s, data: data)
        }
    }
}
