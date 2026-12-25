import Foundation

public struct StaffMember: JSONRecord, Identifiable {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }

    public var id: Int { get { int("id") } set { set("id", newValue) } }
    public var role: String { get { str("role") } set { set("role", newValue) } }
    public var monthlyWage: Double { get { num("wage") } set { set("wage", newValue) } }
    public var hiredWeek: Int { get { int("w0") } set { set("w0", newValue) } }
    public var lastRaiseWeek: Int { get { int("lr") } set { set("lr", newValue) } }
    public var payBasis: String { get { str("basis", "hour") } set { set("basis", newValue) } }
    public var skillGain: Double { get { num("skillGain") } set { set("skillGain", newValue) } }
    public var partTimeShare: Double { get { num("pt", 1) } set { set("pt", newValue) } }
    public var weeklyHours: Double? { get { value("hrs").isNull ? nil : num("hrs") } set { raw["hrs"] = newValue.map { .number($0) } ?? .null } }
    public var lastWeekHours: Double? { get { value("wkh").isNull ? nil : num("wkh") } set { if let newValue { raw["wkh"] = .number(newValue) } else { raw.removeValue(forKey: "wkh") } } }
    public var tiredness: Double { get { num("tired") } set { set("tired", newValue) } }
    public var sickUntilWeek: Int? { get { value("sick").isNull ? nil : int("sick") } set { raw["sick"] = newValue.map { .number(Double($0)) } ?? .null } }
    public var isOffSeason: Bool { flag("off") }
    public var noticeWeeks: Int { get { int("notice") } set { set("notice", newValue) } }
    public var commissionMode: String? { value("pay").isNull ? nil : value("pay")["m"].string }
    public var commissionRate: Double { value("pay")["rate"].double }
    public var happyUntilWeek: Int { get { int("happy") } set { set("happy", newValue) } }
    public var homeAsk: Double { get { num("homeAsk") / 100 } set { raw["homeAsk"] = newValue > 0 ? .number((newValue * 100).rounded()) : nil } }
    public var homeAskIsRent: Bool { get { flag("homeRent") } set { raw["homeRent"] = newValue ? .bool(true) : nil } }
    public var looksForCloserJob: Bool { get { flag("homeLooks") } set { raw["homeLooks"] = newValue ? .bool(true) : nil } }
    public var homeRent: Double? { get { value("hrent").isNull ? nil : value("hrent").double } set { raw["hrent"] = newValue.map { .number($0) } } }
    public var homeRentWas: Double? { get { value("hrentWas").isNull ? nil : value("hrentWas").double } set { raw["hrentWas"] = newValue.map { .number($0) } } }
    public var staffFlat: String? { get { value("flat").isNull ? nil : value("flat").string } set { raw["flat"] = newValue.map { .string($0) } } }
}

public struct Person: JSONRecord, Identifiable {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }

    public var id: Int { get { int("id") } set { set("id", newValue) } }
    public var name: String { get { str("name") } set { set("name", newValue) } }
    public var age: Int { get { int("age") } set { set("age", newValue) } }
    public var role: String { get { str("role") } set { set("role", newValue) } }
    public var skill: Double { get { num("skill") } set { set("skill", newValue) } }
    public var claimedSkill: Double { get { num("claimSkill") } set { set("claimSkill", newValue) } }
    public var askingMonthlyWage: Double { get { num("ask") } set { set("ask", newValue) } }
    public var employerID: Int {
        get { int("hired") }
        set { set("hired", newValue); if newValue != 0 && newValue != -9 { set("everHired", true) } }
    }
    public var everHired: Bool { flag("everHired") }
    public var uniformID: String { str("uni") }
    public var faceKey: String? { let s = str("face"); if s.isEmpty { return nil }; let u = str("uni"); return u.isEmpty ? s : s + ".u" + u }
    public var potential: Double? { get { value("pot").isNull ? nil : num("pot") } set { raw["pot"] = newValue.map { .number($0) } ?? .null } }
    public var trait: String? { value("trait").isNull ? nil : str("trait") }
}

extension StaffMember {
    public static let managerRole = "manager"
    public var isManager: Bool { role == Self.managerRole }
    public var profitShare: Double { get { num("bonus") } set { set("bonus", newValue) } }
}

extension StaffMember {
    public static let builderRole = "builder"
    public var isBuilder: Bool { role == Self.builderRole }
}
