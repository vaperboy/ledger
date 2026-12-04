import Foundation
import GameCore
import Finance

public enum SaveGrowth {
    public static let awardYearsKept = 30

    public static func cap(_ s: inout GameState) {
        capRest(&s.rest, week: s.week)
        for i in s.companies.indices where !s.companies[i].status.isLive { capClosedCompany(&s.companies[i].raw, week: s.week) }
    }

    public static func capped(_ state: [String: JSONValue]) -> [String: JSONValue] {
        var s = state
        let week = s["week"]?.int ?? 0
        capRest(&s, week: week)
        guard case .array(var companies)? = s["cos"] else { return s }
        for i in companies.indices {
            guard case .object(var co) = companies[i] else { continue }
            let status = CompanyStatus(rawValue: co["st"]?.string ?? "") ?? .setup
            guard !status.isLive else { continue }
            capClosedCompany(&co, week: week)
            companies[i] = .object(co)
        }
        s["cos"] = .array(companies)
        return s
    }

    static func capRest(_ rest: inout [String: JSONValue], week: Int) {
        if var weather = rest[StateKey.weatherEvents], case .array(let events) = weather["ev"] {
            let running = events.filter { $0["end"].int > week }
            if running.count != events.count { weather["ev"] = .array(running); rest[StateKey.weatherEvents] = weather }
        }
        if var awards = rest[StateKey.richListAwards], awards["years"].array.count > awardYearsKept {
            awards["years"] = .array(Array(awards["years"].array.suffix(awardYearsKept)))
            rest[StateKey.richListAwards] = awards
        }
    }

    static func capClosedCompany(_ co: inout [String: JSONValue], week: Int) {
        guard case .object(let weeks)? = co[CompanyKey.ledger] else { return }
        let recent = weeks.filter { (Int($0.key.dropFirst()) ?? week) > week - AccountingLedger.keepWeeks }
        if recent.count != weeks.count { co[CompanyKey.ledger] = .object(recent) }
    }
}
