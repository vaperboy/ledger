import Foundation

public enum CompanyStatus: String, Sendable {
    case setup, open, closed, sold, bust
    public var isLive: Bool { self != .sold && self != .bust }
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

    public var activity: ActivityFigures {
        get { ActivityFigures(json: value("act")) }
        set { raw["act"] = newValue.json }
    }

    public var staff: [StaffMember] {
        get { records("staff") }
        set { setRecords("staff", newValue) }
    }
    public var receivables: [Receivable] {
        get { records("recv") }
        set { setRecords("recv", newValue) }
    }
    public var activityHistory: [ActivityMonth] {
        get { activity.history }
        set { var a = activity; a.history = newValue; activity = a }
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
