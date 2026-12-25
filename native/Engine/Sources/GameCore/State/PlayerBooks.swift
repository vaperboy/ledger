import Foundation

public struct PlayerBooks: Equatable, Sendable {
    public static let historyMonths = 60

    public var totals = PeriodTotals()
    public var history: [MonthRecord] = []

    public init() {}

    init(json: JSONValue) {
        totals = PeriodTotals(json: json["totals"])
        history = json["history"].array.map { MonthRecord(raw: $0.object) }
    }

    var json: JSONValue {
        .object(["totals": totals.json, "history": .array(history.map { .object($0.raw) })])
    }

    public mutating func accrue(_ category: String, _ amount: Double) { totals.accrue(category, amount) }

    public var week: [String: Double] { totals.week }
    public var month: [String: Double] { totals.month }
    public var year: [String: Double] { totals.year }
    public var lastYear: [String: Double] { totals.lastYear }
    public var total: [String: Double] { totals.total }

    public subscript(period: BookPeriod) -> [String: Double] { totals[period] }

    public mutating func add(_ category: String, _ amount: Double) { totals.add(category, amount) }

    public func sales(_ period: BookPeriod) -> Double { totals.sales(period) }
    public func profit(_ period: BookPeriod) -> Double { totals.profit(period) }

    public mutating func startWeek() { totals.startWeek() }
    public mutating func startMonth() { totals.startMonth() }
    public mutating func startYear() { totals.startYear() }

    public func cash(atMonth monthIndex: Int) -> Double? { history.last { $0.monthIndex == monthIndex }?.cash }

    public mutating func closeMonth(monthIndex: Int, cash: Double) {
        history.append(MonthRecord(monthIndex: monthIndex, revenue: totals.sales(.month), profit: totals.profit(.month), cash: cash))
        if history.count > Self.historyMonths { history.removeFirst(history.count - Self.historyMonths) }
    }
}

public struct MonthRecord: JSONRecord {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }
    public init(monthIndex: Int, revenue: Double, profit: Double, cash: Double) {
        self.raw = ["m": .number(Double(monthIndex)), "rev": .number(revenue), "profit": .number(profit), "cash": .number(cash)]
    }
    public var monthIndex: Int { get { int("m") } set { set("m", newValue) } }
    public var revenue: Double { get { num("rev") } set { set("rev", newValue) } }
    public var profit: Double { get { num("profit") } set { set("profit", newValue) } }
    public var cash: Double { get { num("cash") } set { set("cash", newValue) } }
}
