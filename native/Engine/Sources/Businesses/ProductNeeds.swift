import Foundation
import GameCore

public enum ProductNeeds {
    struct Rule: Equatable {
        var words: [String]
        var equipment: [String]
        var roles: [String]
    }

    struct Table {
        var perStaff = 2
        var spreadPerExtra = 0.03
        var spreadFloor = 0.8
        var families: Set<String> = []
        var rules: [String: [Rule]] = [:]
    }

    static let table: Table = {
        var t = Table()
        guard let url = Bundle.module.url(forResource: "product_needs", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let j = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return t }
        t.perStaff = max(1, j["perStaff"].int)
        t.spreadPerExtra = j["spreadPerExtra"].double
        t.spreadFloor = j["spreadFloor"].double
        t.families = Set(j["headcountFamilies"].array.map(\.string))
        for (trade, rows) in j["trades"].object {
            t.rules[trade] = rows.array.map { Rule(words: $0["w"].array.map(\.string), equipment: $0["eq"].array.map(\.string), roles: $0["roles"].array.map(\.string)) }
        }
        return t
    }()

    public struct Need: Equatable, Sendable {
        public var equipment: [String]
        public var roles: [String]
        public var isEmpty: Bool { equipment.isEmpty && roles.isEmpty }
    }

    public static func need(trade: String, itemName: String) -> Need {
        let name = itemName.lowercased()
        var eq: [String] = [], roles: [String] = []
        for r in table.rules[trade] ?? [] where r.words.contains(where: { name.contains($0) }) {
            for e in r.equipment where !eq.contains(e) { eq.append(e) }
            for x in r.roles where !roles.contains(x) { roles.append(x) }
        }
        return Need(equipment: eq, roles: roles)
    }

    public static func tradeRules(_ trade: String) -> [(words: [String], need: Need)] {
        (table.rules[trade] ?? []).map { ($0.words, Need(equipment: $0.equipment, roles: $0.roles)) }
    }

    public static var perStaff: Int { table.perStaff }

    static func staffCount(_ s: GameState, _ co: Company) -> Int { s.staff(of: co).count }

    public static func limit(_ s: GameState, _ co: Company, _ bd: Trade) -> Int? {
        guard table.families.contains(bd.family), !bd.standardStaff.isEmpty else { return nil }
        return 1 + table.perStaff * max(1, staffCount(s, co))
    }

    public static func spreadFactor(_ co: Company, _ bd: Trade) -> Double {
        let n = SalesItems.listedCount(co, bd)
        guard n > 1 else { return 1 }
        return max(table.spreadFloor, 1 - table.spreadPerExtra * Double(n - 1))
    }

    public static func missingParts(_ s: GameState, _ co: Company, _ bd: Trade, _ need: Need, data: GameData) -> [String] {
        var out: [String] = []
        for id in need.equipment {
            guard let e = bd.allEquipment.first(where: { $0.id == id }) else { continue }
            if CapacityModel.equipmentCount(s, co, e) < 1 { out.append("the " + e.name.lowercased()) }
        }
        let have = Set(s.staff(of: co).map(\.role))
        for r in need.roles where !have.contains(r) {
            let name = data.catalog.tables.roles[r]?.name.lowercased() ?? r
            out.append("one " + name)
        }
        return out
    }

    static func sentence(_ missing: [String]) -> String {
        "Needs " + (missing.count == 1 ? missing[0] : missing.dropLast().joined(separator: ", ") + " and " + missing.last!) + "."
    }

    static func teamLimitReason(_ cap: Int) -> String { "Your team can run \(cap) at once. Hire one more person to run more." }

    public static func refusal(_ s: GameState, companyID: Int, itemName: String, isCore: Bool, data: GameData) -> String? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return nil }
        if !isCore {
            let missing = missingParts(s, co, bd, need(trade: bd.id, itemName: itemName), data: data)
            if !missing.isEmpty { return sentence(missing) }
        }
        if let cap = limit(s, co, bd), SalesItems.listedCount(co, bd) >= cap { return teamLimitReason(cap) }
        return nil
    }

    public static func stopReason(_ s: GameState, companyID: Int, itemName: String, isCore: Bool, data: GameData) -> String? {
        guard !isCore, let co = s.company(companyID), let bd = data.catalog[co.type] else { return nil }
        let missing = missingParts(s, co, bd, need(trade: bd.id, itemName: itemName), data: data)
        return missing.isEmpty ? nil : sentence(missing)
    }

    static func enforce(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, data: GameData) {
        let co = s.companies[i]
        let core = SalesItems.coreID(co)
        let hidden = SalesItems.hiddenIDs(co)
        let live = SalesItems.items(co, bd).filter { !hidden.contains($0.id) }
        var stopped: [(id: String, name: String, why: String)] = []
        for it in live where it.id != core {
            if let why = stopReason(s, companyID: co.id, itemName: it.name, isCore: false, data: data) { stopped.append((it.id, it.name, why)) }
        }
        let kept = live.filter { l in !stopped.contains { $0.id == l.id } }
        if let cap = limit(s, co, bd), kept.count > cap {
            for it in kept.reversed().prefix(kept.count - cap) where it.id != core { stopped.append((it.id, it.name, teamLimitReason(cap))) }
        }
        for x in stopped {
            SalesItems.setOffered(&s, companyID: co.id, itemID: x.id, on: false)
            s.note("\(x.name) stopped selling. \(x.why)", tone: "bad", companyID: co.id)
        }
    }
}
