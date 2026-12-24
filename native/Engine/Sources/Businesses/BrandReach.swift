import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum BrandReach {

    public struct Reach: Equatable, Sendable {
        public var outlets: Int
        public var countries: Int
        public var label: String
        public var awarenessCap: Double
        public var nextAt: Int
        public var demandFactor: Double
        public var rebate: Double
    }

    public static func reach(_ s: GameState, _ co: Company, data: GameData) -> Reach {
        let w = World(state: s, data: data)
        let n = Competition.chainOutlets(co, w)
        var cs = Set<String>()
        for c in s.companies where c.type == co.type && c.status.isLive { cs.insert(c.countryCode) }
        for c in s.companies where c.type == co.type && c.status.isLive { for m in c.value("fr")["masters"].array { cs.insert(m["c"].string) } }
        let k = cs.count
        let label = n >= 60 && k >= 3 ? "Worldwide" : n >= 25 && k >= 2 ? "International" : n >= 10 ? "National" : n >= 3 ? "Regional" : "Local"
        let next = ["Local": 3, "Regional": 10, "National": 25, "International": 60, "Worldwide": 0][label] ?? 0
        let l2 = log2(Competition.reachingOutlets(co, w))
        return Reach(outlets: n, countries: k, label: label, awarenessCap: clamp(36 + 17 * l2, 36, 100), nextAt: next, demandFactor: 1 + 0.03 * l2, rebate: n > 1 ? min(0.035, 0.008 * l2) : 0)
    }

    static func rebate(_ s: inout GameState, _ id: Int, _ amount: Double) {
        let a = amount.rounded()
        if a <= 0 { return }
        Payments.companyReceives(&s, companyID: id, amount: a, category: nil, label: nil)
        Payments.book(&s, companyID: id, category: "cogs", amount: -a)
    }

    static func reachWeek(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices {
            let co = s.companies[i]
            guard co.status == .open, co.type != "club" else { continue }
            let lw = co.lastWeek
            if co.type == "cardealer", lw.revenue > 0, let pl = s.companies.first(where: { $0.type == "factory" && $0.status == .open && $0.id != co.id && $0.countryCode == co.countryCode && $0.value("knob")["line"].int >= 1 }) {
                let rev = lw.revenue
                let discount = min(rev * 0.06, lw.cogs * 0.12).rounded()
                rebate(&s, co.id, discount)
                if discount > 0 { Payments.companyReceives(&s, companyID: pl.id, amount: discount, category: "rev", label: "Wholesale to \(co.name)") }
                let cap = clamp(36 + 17 * log2(Competition.reachingOutlets(co, World(state: s, data: data))), 36, 100)
                s.companies[i].awareness = max(s.companies[i].awareness, min(cap, pl.awareness * 0.5))
            }
            let r = reach(s, s.companies[i], data: data)
            let lw2 = s.companies[i].lastWeek
            if r.rebate > 0 && lw2.revenue > 0 && lw2.cogs > 0 {
                rebate(&s, co.id, min(lw2.revenue * r.rebate, lw2.cogs * 0.15))
            }
        }
    }
}
