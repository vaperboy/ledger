import Foundation

public enum BookPeriod: Sendable {
    case week, month, year, lastYear, allTime
}

public struct PeriodTotals: Equatable, Sendable {
    public var week: [String: Double] = [:]
    public var month: [String: Double] = [:]
    public var year: [String: Double] = [:]
    public var lastYear: [String: Double] = [:]
    public var total: [String: Double] = [:]

    public init() {}

    init(json: JSONValue) {
        func d(_ k: String) -> [String: Double] { json[k].object.mapValues { $0.double } }
        week = d("w"); month = d("m"); year = d("y"); lastYear = d("ly"); total = d("t")
    }

    var json: JSONValue {
        func v(_ d: [String: Double]) -> JSONValue { .object(d.mapValues { .number($0) }) }
        return .object(["w": v(week), "m": v(month), "y": v(year), "ly": v(lastYear), "t": v(total)])
    }

    public subscript(period: BookPeriod) -> [String: Double] {
        switch period {
        case .week: return week
        case .month: return month
        case .year: return year
        case .lastYear: return lastYear
        case .allTime: return total
        }
    }

    public mutating func add(_ category: String, _ amount: Double) {
        week[category, default: 0] += amount
        month[category, default: 0] += amount
        year[category, default: 0] += amount
        total[category, default: 0] += amount
    }

    public mutating func accrue(_ category: String, _ amount: Double) {
        month[category, default: 0] += amount
        year[category, default: 0] += amount
        total[category, default: 0] += amount
    }

    public mutating func startWeek() { week = [:] }
    public mutating func startMonth() { month = [:] }
    public mutating func startYear() { lastYear = year; year = [:] }

    public func sales(_ period: BookPeriod) -> Double { self[period]["rev"] ?? 0 }
    public func profit(_ period: BookPeriod) -> Double { Self.profit(self[period]) }
    public func profitAfterTax(_ period: BookPeriod) -> Double { Self.profitAfterTax(self[period]) }

    public static let expenseCategories = ["cogs", "wages", "rent", "mkt", "ins", "oth", "dep", "int", "fine", "loss", "acc", "fin"]

    public static func expenses(_ b: [String: Double]) -> Double { expenseCategories.reduce(0) { $0 + (b[$1] ?? 0) } }
    public static func profit(_ b: [String: Double]) -> Double { (b["rev"] ?? 0) - expenses(b) }
    public static func profitAfterTax(_ b: [String: Double]) -> Double { profit(b) - (b["tax"] ?? 0) }
}

public struct PeriodCounter: Equatable, Sendable {
    public var week = 0.0
    public var month = 0.0
    public var year = 0.0
    public var lastYear = 0.0
    public var total = 0.0

    public init() {}

    init(json: JSONValue) {
        week = json["w"].double; month = json["m"].double; year = json["y"].double; lastYear = json["ly"].double; total = json["t"].double
    }

    var json: JSONValue {
        .object(["w": .number(week), "m": .number(month), "y": .number(year), "ly": .number(lastYear), "t": .number(total)])
    }

    public subscript(period: BookPeriod) -> Double {
        switch period {
        case .week: return week
        case .month: return month
        case .year: return year
        case .lastYear: return lastYear
        case .allTime: return total
        }
    }

    public mutating func add(_ amount: Double) {
        week += amount; month += amount; year += amount; total += amount
    }

    public mutating func startWeek() { week = 0 }
    public mutating func startMonth() { month = 0 }
    public mutating func startYear() { lastYear = year; year = 0 }
}
