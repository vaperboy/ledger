import Foundation
import GameCore
import Countries

public enum OneName {
    static let key = "oneName"

    public struct Member: Equatable, Sendable, Identifiable {
        public var id: Int
        public var name: String
        public var oldName: String
        public var weeks: Int
        public var awareness: Double
        public var awarenessBefore: Double
    }

    public struct Offer: Equatable, Sendable {
        public var companyID: Int
        public var companyName: String
        public var tradeName: String
        public var newName: String
        public var awarenessNow: Double
        public var awarenessAfter: Double
        public var weeks: Int
    }

    public struct State: Equatable, Sendable {
        public var leadID: Int
        public var leadName: String
        public var leadAwareness: Double
        public var members: [Member]
        public var offer: Offer?
        public var sharedShare: Double
        public var damageShare: Double
    }

    private static func record(_ s: GameState) -> JSONValue { s.rest[key] ?? .null }

    static func canCarry(_ co: Company) -> Bool {
        co.status == .open && co.type != "club" && !co.value(CompanyKey.franchisee)["fran"].bool
    }

    static func memberIDs(_ s: GameState) -> [Int] { record(s)["m"].object.keys.compactMap { Int($0) }.sorted() }

    static func lead(_ s: GameState) -> Company? {
        if !record(s).isNull { return s.company(record(s)["lead"].int) }
        return s.companies.filter(canCarry).max { ($0.awareness, $1.id) < ($1.awareness, $0.id) }
    }

    static func sharedAwareness(_ s: GameState, _ co: Company, data: GameData) -> Double? {
        let r = record(s)
        guard !r.isNull, !r["m"][String(co.id)].isNull, let lead = s.company(r["lead"].int), lead.status.isLive else { return nil }
        return lead.awareness * data.balance.oneName.shared
    }

    static func brandWord(_ lead: Company, data: GameData) -> String {
        let words = lead.name.split(separator: " ").map(String.init)
        guard words.count > 1, let last = words.last?.lowercased() else { return lead.name }
        let trade = Set((data.catalog[lead.type]?.name ?? "").lowercased().split(separator: " ").map(String.init))
        let own = (data.balance.oneName.words[lead.type] ?? "").lowercased()
        return data.balance.oneName.endings.contains(last) || trade.contains(last) || own == last ? words.dropLast().joined(separator: " ") : lead.name
    }

    static func newName(_ co: Company, lead: Company, _ s: GameState, data: GameData) -> String {
        let trade = data.balance.oneName.words[co.type] ?? data.catalog[co.type]?.name ?? ""
        let base = brandWord(lead, data: data) + " " + trade
        let taken = Set(s.companies.filter { $0.status.isLive && $0.id != co.id }.map { $0.name.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        if let city = data.countries.city(co.cityID, preferring: co.countryCode)?.city.name, !taken.contains((base + " " + city).lowercased()) { return base + " " + city }
        var n = 2
        while taken.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    static func outlook(own: Double, lead: Double, weeks: Int, _ rules: Balance.OneName) -> Double {
        var x = own * rules.rebrandKeeps
        let shared = lead * rules.shared
        for _ in 0..<weeks { x = lifted(x, toward: shared, rules) }
        return x
    }

    static func lifted(_ x: Double, toward shared: Double, _ rules: Balance.OneName) -> Double {
        x < shared ? x + (shared - x) * rules.pull : x
    }

    public static func offer(_ s: GameState, companyID: Int, data: GameData) -> Offer? {
        guard let lead = lead(s), lead.status.isLive, let co = s.company(companyID), canCarry(co), canCarry(lead), co.id != lead.id,
              co.countryCode == lead.countryCode, record(s)["m"][String(co.id)].isNull else { return nil }
        let rules = data.balance.oneName
        return Offer(companyID: co.id, companyName: co.name, tradeName: data.catalog[co.type]?.name ?? "", newName: newName(co, lead: lead, s, data: data),
                     awarenessNow: co.awareness, awarenessAfter: outlook(own: co.awareness, lead: lead.awareness, weeks: rules.outlookWeeks, rules), weeks: rules.outlookWeeks)
    }

    public static func state(_ s: GameState, data: GameData) -> State? {
        guard let lead = lead(s), lead.status.isLive else { return nil }
        let r = record(s)
        let members: [Member] = memberIDs(s).compactMap { id in
            guard let co = s.company(id), co.status.isLive else { return nil }
            let m = r["m"][String(id)]
            return Member(id: id, name: co.name, oldName: m["from"].string, weeks: max(0, s.week - m["w"].int), awareness: co.awareness, awarenessBefore: m["aw"].double)
        }
        let offers = s.companies.compactMap { offer(s, companyID: $0.id, data: data) }
        let best = offers.max { ($0.awarenessAfter - $0.awarenessNow, $1.companyID) < ($1.awarenessAfter - $1.awarenessNow, $0.companyID) }
        guard !members.isEmpty || best != nil else { return nil }
        return State(leadID: lead.id, leadName: lead.name, leadAwareness: lead.awareness, members: members, offer: best,
                     sharedShare: data.balance.oneName.shared, damageShare: data.balance.oneName.damage)
    }

    public static func joined(_ s: inout GameState, companyID: Int, leadID: Int, oldName: String, awareness: Double) {
        guard let co = s.company(companyID), let lead = s.company(leadID) else { return }
        var r = record(s)
        if r.isNull { r = .object(["lead": .number(Double(leadID)), "n": .string(lead.name), "rep": .number(lead.reputation), "m": .object([:])]) }
        r["m"][String(companyID)] = .object(["w": .number(Double(s.week)), "from": .string(oldName), "n": .string(co.name), "rep": .number(co.reputation), "aw": .number(awareness)])
        s.rest[key] = r
    }

    public static func left(_ s: inout GameState, companyID: Int) {
        var r = record(s)
        guard !r.isNull else { return }
        var members = r["m"].object
        members[String(companyID)] = nil
        r["m"] = .object(members)
        if members.isEmpty { s.rest.removeValue(forKey: key) } else { s.rest[key] = r }
    }

    public static func oldName(_ s: GameState, companyID: Int) -> String? {
        let m = record(s)["m"][String(companyID)]
        return m.isNull ? nil : m["from"].string
    }

    static func weekly(_ s: inout GameState, data: GameData) {
        guard !record(s).isNull else { return }
        let leadID = record(s)["lead"].int
        guard let lead = s.company(leadID), lead.status.isLive, lead.name == record(s)["n"].string else { s.rest[key] = nil; return }
        for id in memberIDs(s) {
            let co = s.company(id)
            if co?.status.isLive != true || co?.name != record(s)["m"][String(id)]["n"].string { left(&s, companyID: id) }
        }
        var r = record(s)
        guard !r.isNull else { return }
        let rules = data.balance.oneName
        let members = memberIDs(s)
        let all = [leadID] + members
        func seen(_ id: Int) -> Double { id == leadID ? r["rep"].double : r["m"][String(id)]["rep"].double }
        let drops: [Int: Double] = Dictionary(uniqueKeysWithValues: all.map { id in
            let drop = seen(id) - (s.company(id)?.reputation ?? 0)
            return (id, drop >= rules.badWeek ? drop : 0)
        })
        let total = drops.values.reduce(0, +)
        for id in all {
            guard let i = s.companyIndex(id) else { continue }
            let hit = min(rules.worstWeek, (total - (drops[id] ?? 0)) * rules.damage)
            if hit > 0 { s.companies[i].reputation = clamp(s.companies[i].reputation - hit, 0, 100) }
            if id != leadID { s.companies[i].awareness = clamp(lifted(s.companies[i].awareness, toward: lead.awareness * rules.shared, rules), 0, 100) }
            if id == leadID { r["rep"] = .number(s.companies[i].reputation) } else { r["m"][String(id)]["rep"] = .number(s.companies[i].reputation) }
        }
        s.rest[key] = r
        if let worst = all.max(by: { (drops[$0] ?? 0, $1) < (drops[$1] ?? 0, $0) }), (drops[worst] ?? 0) > 0, let name = s.company(worst)?.name {
            s.note("A bad week at \(name) hurt the other companies under the same name.", tone: "bad", companyID: worst)
        }
    }
}
