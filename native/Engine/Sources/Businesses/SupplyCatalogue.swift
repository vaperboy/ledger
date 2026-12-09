import Foundation
import GameCore
import Countries
import Finance

public enum SupplyCatalogue {

    public struct Line: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var kind: String
        public var group: String
        public var category: String
        public var share: Double
        public var input: String?
        public var leadDays: Int
        public var termsDays: Int
        public var critical: Bool
        public var variable: Bool
        public var automatic: Bool
        public var isStock: Bool = false
        public var isCogs: Bool { category == "cogs" }
    }

    public static var groups: [String] { SupplyMap.groups }

    static func ownCostModel(_ bd: Trade) -> Bool {
        ["usedcar", "cardealer", "salmon", "startup", "travel", "insbroker", "finbroker", "wholesale"].contains(bd.id) || !["venue", "retail", "prod", "logi", "svc"].contains(bd.family)
    }

    static func input(_ need: SupplyMap.Need, _ spec: SupplyMap.LineSpec) -> String? {
        if !spec.automatic, need.salesShare != nil, IntercompanySupply.kind(need.line) != nil { return need.line }
        return nil
    }

    public static func lines(_ co: Company, _ bd: Trade) -> [Line] {
        let hasGoods = Suppliers.hasGoods(bd, co)
        var out: [Line] = []
        for n in SupplyMap.needs(bd.id) {
            guard let share = n.costShare, let spec = SupplyMap.line(n.line) else { continue }
            let category = n.category ?? spec.category
            if category == "cogs" {
                if n.isStock { guard hasGoods || (bd.costOfSales >= 0.03 && !ownCostModel(bd)) else { continue } }
                else { guard bd.costOfSales >= 0.03, !ownCostModel(bd) else { continue } }
            }
            out.append(Line(id: n.line, name: n.label ?? spec.name, kind: spec.name, group: spec.group, category: category, share: share, input: input(n, spec),
                            leadDays: spec.lead, termsDays: spec.terms, critical: spec.critical, variable: spec.variable,
                            automatic: spec.automatic, isStock: n.isStock))
        }
        let others = out.filter { $0.isCogs && !$0.isStock }.reduce(0) { $0 + $1.share }
        if let g = out.firstIndex(where: { $0.isStock && $0.isCogs && $0.share == 0 }) { out[g].share = max(0.3, 1 - others) }
        return out
    }

    public static func stockLine(_ co: Company, _ bd: Trade) -> Line? { lines(co, bd).first { $0.isStock } }

    public struct Offer: Identifiable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var owner: String
        public var priceFactor: Double
        public var reliability: Double
        public var termsDays: Int
        public var leadDays: Int
        public var relationshipWord: String?
    }

    public static func reliabilityWord(_ r: Double) -> String { r < 0.9 ? "Patchy" : r < 0.96 ? "Steady" : "Dependable" }

    public static func contractOffer(_ s: GameState, _ co: Company, line: Line) -> Offer? {
        guard !line.automatic else { return nil }
        if let k = line.input, IntercompanySupply.link(s, buyer: co.id, kind: k) != nil || AccountSupply.link(s, buyer: co.id, kind: k) != nil { return nil }
        return PlayerSupply.contract(s, buyer: co.id, line: line.id).map { PlayerSupply.offer($0, line: line) }
    }

    public static func cogsEffect(_ s: GameState, _ co: Company, _ bd: Trade) -> Double {
        var m = 1.0
        for line in lines(co, bd) where line.isCogs {
            guard let o = contractOffer(s, co, line: line) else { continue }
            m += line.share * (o.priceFactor - 1)
        }
        return clamp(m, 0.7, 1.6)
    }

    static func activity(_ line: Line, util: Double) -> Double {
        line.variable ? min(1.2, max(0.85, 1 + 0.3 * (util / 0.6 - 1))) : 1
    }

    public static func availability(_ s: GameState, _ co: Company, _ bd: Trade, week: Int) -> Double {
        var f = 1.0
        for line in lines(co, bd) where line.critical && PlayerSupply.contract(s, buyer: co.id, line: line.id) != nil {
            if PlayerSupply.missed(s, buyer: co.id, line: line.id, week: week) { f *= line.share >= 0.5 ? 0.75 : 0.88 }
        }
        return f
    }

    public static func missedRecently(_ s: GameState, _ co: Company, line: Line) -> Bool {
        guard line.critical, PlayerSupply.contract(s, buyer: co.id, line: line.id) != nil else { return false }
        return (0..<4).contains { n in PlayerSupply.missed(s, buyer: co.id, line: line.id, week: s.week - n) }
    }

    static func settleOverhead(_ s: inout GameState, _ i: Int, _ bd: Trade, base: Double, util: Double) -> Double {
        let co = s.companies[i]
        let all = lines(co, bd)
        var share = 0.0, immediate = 0.0, invoiced = 0.0
        var spend: [String: Double] = [:]
        for line in all where !line.isCogs {
            let o = contractOffer(s, co, line: line)
            let part = base * line.share * (o?.priceFactor ?? 1) * activity(line, util: util) * (line.id == "power" ? EnergyMarket.costFactor(s) : 1)
            share += line.share
            spend[line.id] = part
            guard let o else { continue }
            if o.termsDays == 0 { immediate += part } else { invoiced += part }
        }
        let named = all.filter { !$0.isCogs }.reduce(0.0) { $0 + spend[$1.id, default: 0] }
        let total = base * max(0, 1 - share) + named
        let plain = total - immediate - invoiced
        if plain > 0 { Payments.companyPays(&s, companyID: co.id, amount: plain, category: "oth") }
        if immediate > 0 { Payments.companyPays(&s, companyID: co.id, amount: immediate, category: "oth", label: "Supplies paid on delivery") }
        if invoiced > 0 {
            let a = jsRound(invoiced)
            var c = s.companies[i]
            c.addPayable("other", a)
            var b = c.activity; b.add("oth", a); c.activity = b
            s.books.add("oth", a)
            var f30 = c.value("f30"); f30["oth"] = .number(f30["oth"].double + a); c.set("f30", f30)
            s.companies[i] = c
        }
        let cogsWeek = s.companies[i].lastWeek.cogs
        let cl = all.filter { $0.isCogs }
        let weights: [String: Double] = Dictionary(uniqueKeysWithValues: cl.map { l in (l.id, l.share * (contractOffer(s, co, line: l)?.priceFactor ?? 1)) })
        let wsum = cl.reduce(0.0) { $0 + (weights[$1.id] ?? 0) }
        if wsum > 0 {
            for l in cl { spend[l.id] = cogsWeek * (weights[l.id] ?? 0) / wsum }
        }
        let rec = s.companies[i].value("scw")
        var next: [String: JSONValue] = [:]
        for (k, v) in spend { next[k] = .array([.number(v), .number(rec[k].array.first?.double ?? v)]) }
        s.companies[i].set("scw", .object(next))
        return total
    }

    public static func weeklySpend(_ co: Company, line: String) -> (now: Double, before: Double)? {
        let v = co.value("scw")[line].array
        guard v.count == 2 else { return nil }
        return (v[0].double, v[1].double)
    }

    public static func needUnits(_ co: Company, _ bd: Trade, line: String, costIndex: Double) -> Int {
        var weekly = weeklySpend(co, line: line)?.now ?? 0
        if weekly <= 0, let n = SupplyMap.need(bd.id, line: line), let share = n.salesShare { weekly = co.lastWeekRevenue * share }
        if weekly <= 0 { weekly = co.lastWeekRevenue * 0.02 }
        return SupplyNeed.units(weekly: weekly, costIndex: costIndex)
    }
}
