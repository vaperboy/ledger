import Foundation

public enum CompanyStatus: String, Sendable {
    case setup, open, closed, sold, bust
    public var isLive: Bool { self != .sold && self != .bust }
}

public struct Books: Equatable, Sendable {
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

    public mutating func add(_ category: String, _ amount: Double) {
        week[category, default: 0] += amount
        month[category, default: 0] += amount
        year[category, default: 0] += amount
        total[category, default: 0] += amount
    }

    public static func expenses(_ b: [String: Double]) -> Double {
        ["cogs", "wages", "rent", "mkt", "ins", "oth", "dep", "int", "fine", "loss", "acc", "fin"].reduce(0) { $0 + (b[$1] ?? 0) }
    }
    public static func profit(_ b: [String: Double]) -> Double { (b["rev"] ?? 0) - expenses(b) }
}

public struct Company: JSONRecord, Identifiable {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }

    public var id: Int { get { int("id") } set { set("id", newValue) } }
    public var type: String { get { str("type") } set { set("type", newValue) } }
    public var countryCode: String { get { str("country") } set { set("country", newValue) } }
    public var name: String { get { str("name") } set { set("name", newValue) } }
    public var cityID: String { get { str("city") } set { set("city", newValue) } }
    public var size: Double { get { num("size", 1) } set { set("size", newValue) } }
    public var status: CompanyStatus { get { CompanyStatus(rawValue: str("st", "setup")) ?? .setup } set { set("st", newValue.rawValue) } }
    public var foundedWeek: Int { get { int("w0") } set { set("w0", newValue) } }
    public var openedWeek: Int? { get { value("wOpen").isNull ? nil : int("wOpen") } set { raw["wOpen"] = newValue.map { .number(Double($0)) } ?? .null } }
    public package(set) var cash: Double { get { num("cash") } set { set("cash", newValue) } }
    public var ownership: Double { get { num("own", 100) } set { set("own", newValue) } }
    public var priceLevel: Double { get { num("price") } set { set("price", newValue) } }
    public var ownerHours: Double { get { num("ohrs", 40) } set { set("ohrs", newValue) } }
    public var ownerSkill: Double { get { num("oskill", 40) } set { set("oskill", newValue) } }
    public var reputation: Double { get { num("rep", 45) } set { set("rep", newValue) } }
    public var quality: Double { get { num("q", 45) } set { set("q", newValue) } }
    public var awareness: Double { get { num("aware", 25) } set { set("aware", newValue) } }
    public var inventory: Double { get { num("inv") } set { set("inv", newValue) } }
    public var managerID: Int? { get { value("mgr").isNull ? nil : int("mgr") } set { raw["mgr"] = newValue.map { .number(Double($0)) } ?? .null } }
    public var managerMonthlyWage: Double { get { num("mgrWage") } set { set("mgrWage", newValue) } }
    public var managerProfitBonus: Double { get { num("mgrBonus") } set { set("mgrBonus", newValue) } }
    public var shareCapital: Double { get { num("capital") } set { set("capital", newValue) } }
    public var injectedCapital: Double { get { num("inj") } set { set("inj", newValue) } }
    public var ownerNetFlow: Double { get { num("ownNet") } set { set("ownNet", newValue) } }
    public var retainedCash: Double { get { num("sur") } set { set("sur", newValue) } }
    public var weeksNegative: Int { get { int("negW") } set { set("negW", newValue) } }
    public var unpaidMonths: Int { get { int("unpaid") } set { set("unpaid", newValue) } }
    public var wageShortfall: Double { get { num("wageShort") } set { set("wageShort", newValue) } }
    public var lossCarryForward: Double { get { num("lossCarry") } set { set("lossCarry", newValue) } }
    public var lossCarryAtYearStart: Double? { get { value("lc0").isNull ? nil : num("lc0") } set { raw["lc0"] = newValue.map { .number($0) } ?? .null } }
    public var yearProfitSoFar: Double { get { num("ytdP") } set { set("ytdP", newValue) } }
    public var taxAccrued: Double { get { num("taxAcc") } set { set("taxAcc", newValue) } }
    public var taxDue: Bool { get { flag("taxDue") } set { set("taxDue", newValue) } }
    public var taxDueWeek: Int { get { int("taxDueW") } set { set("taxDueW", newValue) } }
    public var taxPrevYear: Double { get { num("taxPrev") } set { set("taxPrev", newValue) } }
    public var lastWeek: WeekResult {
        get { WeekResult(raw: value(CompanyKey.lastWeek).object) }
        set { raw[CompanyKey.lastWeek] = .object(newValue.raw) }
    }
    public var hasLastWeek: Bool { !value(CompanyKey.lastWeek).isNull }
    public var lastWeekUnits: Double { lastWeek.units }
    public var lastWeekRevenue: Double { lastWeek.revenue }
    public var lastWages: Double { get { num("lastWages") } set { set("lastWages", newValue) } }

    public var payables: [String: Double] {
        get { value("pay").object.mapValues { $0.double } }
        set { raw["pay"] = .object(newValue.mapValues { .number($0) }) }
    }
    public mutating func addPayable(_ key: String, _ amount: Double) {
        var p = payables
        p[key, default: 0] += amount
        payables = p
    }

    public var books: Books {
        get { Books(json: value("bk")) }
        set { raw["bk"] = newValue.json }
    }

    public var staff: [StaffMember] {
        get { records("staff") }
        set { setRecords("staff", newValue) }
    }
    public var receivables: [Receivable] {
        get { records("recv") }
        set { setRecords("recv", newValue) }
    }
    public var monthlyHistory: [MonthRecord] {
        get { records("hist") }
        set { setRecords("hist", newValue) }
    }
    public var transactions: [JSONValue] {
        get { value("tx").array }
        set { raw["tx"] = .array(newValue) }
    }
    public mutating func addTransaction(week: Int, amount: Double, label: String) {
        var t = transactions
        t.insert(.object(["w": .number(Double(week)), "a": .number(amount), "l": .string(label), "bal": .number(cash)]), at: 0)
        if t.count > 40 { t.removeLast(t.count - 40) }
        transactions = t
    }

    public var isOpenOrClosed: Bool { status == .open || status == .closed }
}

public struct WeekResult: JSONRecord {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }
    public init(units: Double, revenue: Double, accountRevenue: Double, cogs: Double, demand: Double, capacity: Double, utilization: Double, bottleneck: String?) {
        self.raw = ["units": .number(units), "rev": .number(revenue), "ab": .number(accountRevenue), "cogs": .number(cogs), "D": .number(demand),
                    "cap": .number(capacity), "util": .number(utilization), "bot": bottleneck.map { .string($0) } ?? .null]
    }
    public var units: Double { value("units").double }
    public var revenue: Double { value("rev").double }
    public var accountRevenue: Double { value("ab").double }
    public var cogs: Double { value("cogs").double }
    public var demand: Double { value("D").double }
    public var capacity: Double { value("cap").double }
    public var utilization: Double { value("util").double }
    public var reportedUnits: Double? { value("units").isNull ? nil : units }
    public var reportedRevenue: Double? { value("rev").isNull ? nil : revenue }
    public var reportedCapacity: Double? { value("cap").isNull ? nil : capacity }
    public var reportedUtilization: Double? { value("util").isNull ? nil : utilization }
    public var bottleneck: String { value("bot").string }
    public var outage: String { get { value("out").string } set { set("out", newValue) } }
}

public struct Receivable: JSONRecord {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }
    public init(amount: Double, dueWeek: Int, willDefault: Bool) {
        self.raw = ["a": .number(amount), "due": .number(Double(dueWeek)), "bad": .bool(willDefault)]
    }
    public var amount: Double { get { num("a") } set { set("a", newValue) } }
    public var dueWeek: Int { get { int("due") } set { set("due", newValue) } }
    public var willDefault: Bool { get { flag("bad") } set { set("bad", newValue) } }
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
