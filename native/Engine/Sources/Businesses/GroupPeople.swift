import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum GroupPeople {
    struct Loc {
        var read: (GameState) -> JSONValue
        var write: (inout GameState, (inout JSONValue) -> Void) -> Void
    }

    static func locate(_ s: GameState, _ id: Int) -> Loc? {
        if s.headOfficeStaff().contains(where: { $0.id == id }) {
            return Loc(read: { st in st.headOfficeStaff().first { $0.id == id }.map { JSONValue.object($0.raw) } ?? .null },
                       write: { st, f in st.updateHeadOfficeStaff(personID: id, f) })
        }
        return nil
    }

    public static func isGroupPerson(_ s: GameState, _ id: Int) -> Bool { locate(s, id) != nil }

    public static func wage(_ s: GameState, personID: Int) -> Double? { locate(s, personID).map { $0.read(s)["wage"].double } }
    public static func level(_ s: GameState, personID: Int) -> Int { locate(s, personID).map { Authority.of($0.read(s)).rawValue } ?? 0 }
    public static func percent(_ s: GameState, personID: Int) -> Double { s.people[personID].map { $0.value("gp").isNull ? 100 : $0.num("gp") } ?? 100 }
    public static func expenseItems(_ s: GameState, personID: Int) -> [String] {
        (s.people[personID]?.value("gx").object ?? [:]).filter { $0.value.double != 0 }.map { $0.key }.sorted()
    }

    static func currency(_ s: GameState, _ data: GameData) -> Currency { ManagerModel.playerCurrency(s, data) }

    @discardableResult
    public static func raise(_ s: inout GameState, personID: Int, percent: Double, data: GameData) -> Bool {
        guard percent > 0, let loc = locate(s, personID) else { return false }
        let cur = currency(s, data)
        loc.write(&s) { $0["wage"] = .number(cur.roundedStep($0["wage"].double * (1 + percent), about: 100)) }
        StaffPromises.noticeChange(&s, companyID: 0)
        return true
    }

    @discardableResult
    public static func promote(_ s: inout GameState, personID: Int, data: GameData) -> Bool {
        guard let loc = locate(s, personID), var n = s.people[personID] else { return false }
        let cur = currency(s, data)
        loc.write(&s) { Authority.write(Authority(rawValue: min(2, Authority.of($0).rawValue + 1)) ?? .fullTrust, into: &$0); $0["wage"] = .number(cur.roundedStep($0["wage"].double * 1.05, about: 100)) }
        n.set("gpro", n.int("gpro") + 1)
        s.people[personID] = n
        StaffPromises.noticeChange(&s, companyID: 0)
        return true
    }

    @discardableResult
    public static func setLevel(_ s: inout GameState, personID: Int, level: Int) -> Bool {
        guard let loc = locate(s, personID) else { return false }
        loc.write(&s) { Authority.write(Authority(rawValue: min(2, max(0, level))) ?? .withinBudget, into: &$0) }
        StaffPromises.noticeChange(&s, companyID: 0)
        return true
    }

    @discardableResult
    public static func train(_ s: inout GameState, personID: Int, data: GameData) -> Bool {
        guard locate(s, personID) != nil, var n = s.people[personID] else { return false }
        let cost = currency(s, data).scaledPrice(6000)
        guard Payments.liquid(s) >= cost else { return false }
        Payments.playerPays(&s, cost, label: "Course for \(n.name)")
        n.set("crsN", n.int("crsN") + 1)
        s.people[personID] = n
        MarketEvents.log(&s, .recognition, title: "\(n.name) finished a course", detail: "Training paid for by you.", tone: "good", employeeID: personID)
        StaffPromises.noticeChange(&s, companyID: 0)
        return true
    }

    @discardableResult
    public static func setExpense(_ s: inout GameState, personID: Int, item: String, on: Bool) -> Bool {
        guard locate(s, personID) != nil, StaffExpenses.item(item) != nil, var n = s.people[personID] else { return false }
        var gx = n.value("gx"); if gx.isNull { gx = .object([:]) }
        gx[item] = .number(on ? 1 : 0)
        n.set("gx", gx)
        s.people[personID] = n
        StaffPromises.noticeChange(&s, companyID: 0)
        return true
    }

    @discardableResult
    public static func setPercent(_ s: inout GameState, personID: Int, percent: Double) -> Bool {
        guard Hiring.workingPercentRange.contains(percent), let loc = locate(s, personID), var n = s.people[personID] else { return false }
        let old = percentage(n)
        loc.write(&s) { $0["wage"] = .number($0["wage"].double * percent / old) }
        n.set("gp", percent)
        s.people[personID] = n
        StaffPromises.noticeChange(&s, companyID: 0)
        return true
    }
    static func percentage(_ n: Person) -> Double { n.value("gp").isNull ? 100 : n.num("gp") }

    static func weekly(_ s: inout GameState, data: GameData) {
        let cur = currency(s, data)
        for n in s.people.values.sorted(by: { $0.id < $1.id }) where !n.value("gx").isNull && n.employerID != 0 && n.employerID != Hiring.goneElsewhere {
            var cost = 0.0
            for (k, v) in n.value("gx").object.sorted(by: { $0.key < $1.key }) where v.double != 0 { cost += StaffExpenses.item(k).map { cur.scaledPrice($0.monthlyCost) } ?? 0 }
            if cost > 0 { Payments.playerPays(&s, cost * 12 / 52, label: "Expenses: \(n.name)") }
        }
    }
}
