import Foundation

public struct ActivityFigures: Equatable, Sendable {
    public static let historyMonths = 60

    public var totals = PeriodTotals()
    public var units = PeriodCounter()
    public var customers = PeriodCounter()
    public var retained = 0.0
    public var history: [ActivityMonth] = []

    public init() {}

    init(json: JSONValue) {
        totals = PeriodTotals(json: json["totals"])
        units = PeriodCounter(json: json["units"])
        customers = PeriodCounter(json: json["customers"])
        retained = json["retained"].double
        history = json["history"].array.map { ActivityMonth(raw: $0.object) }
    }

    var json: JSONValue {
        .object(["totals": totals.json, "units": units.json, "customers": customers.json, "retained": .number(retained),
                 "history": .array(history.map { .object($0.raw) })])
    }

    public var week: [String: Double] {
        get { totals.week }
        set { totals.week = newValue }
    }
    public var month: [String: Double] {
        get { totals.month }
        set { totals.month = newValue }
    }
    public var year: [String: Double] {
        get { totals.year }
        set { totals.year = newValue }
    }
    public var lastYear: [String: Double] {
        get { totals.lastYear }
        set { totals.lastYear = newValue }
    }
    public var total: [String: Double] {
        get { totals.total }
        set { totals.total = newValue }
    }

    public subscript(period: BookPeriod) -> [String: Double] { totals[period] }

    public func sales(_ period: BookPeriod) -> Double { totals.sales(period) }
    public func estimatedProfit(_ period: BookPeriod) -> Double { totals.profit(period) }

    public mutating func add(_ category: String, _ amount: Double) { totals.add(category, amount) }
    public mutating func addUnits(_ amount: Double) { units.add(amount) }
    public mutating func addCustomers(_ amount: Double) { customers.add(amount) }
    public mutating func moveRetained(_ amount: Double) { retained = max(0, retained + amount) }

    public mutating func startWeek() { totals.startWeek(); units.startWeek(); customers.startWeek() }
    public mutating func startMonth() { totals.startMonth(); units.startMonth(); customers.startMonth() }
    public mutating func startYear() { totals.startYear(); units.startYear(); customers.startYear() }

    public mutating func closeMonth(monthIndex: Int) {
        var record = ActivityMonth(monthIndex: monthIndex, revenue: totals.sales(.month), profit: totals.profit(.month), retained: retained)
        record.categories = totals.month
        history.append(record)
        if history.count > Self.historyMonths { history.removeFirst(history.count - Self.historyMonths) }
    }
}

public struct ActivityMonth: JSONRecord {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }
    public init(monthIndex: Int, revenue: Double, profit: Double, retained: Double) {
        self.raw = ["m": .number(Double(monthIndex)), "rev": .number(revenue), "profit": .number(profit), "ret": .number(retained)]
    }
    public var monthIndex: Int { get { int("m") } set { set("m", newValue) } }
    public var revenue: Double { get { num("rev") } set { set("rev", newValue) } }
    public var profit: Double { get { num("profit") } set { set("profit", newValue) } }
    public var retained: Double { get { num("ret") } set { set("ret", newValue) } }
    public var categories: [String: Double] {
        get { value("cats").object.mapValues { $0.double } }
        set { set("cats", .object(newValue.mapValues { .number($0) })) }
    }
    public var insolvent: Bool { get { flag("insol") } set { set("insol", newValue) } }
}
