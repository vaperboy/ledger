import Foundation
import GameCore
import Businesses

public enum SupplyNews {
    static let linkWarnWeeks = 8

    static func remember(_ s: inout GameState, _ i: Int, _ key: String) {
        var o = s.companies[i].value("snw")
        if o.isNull { o = .object([:]) }
        o[key] = .number(Double(s.week))
        s.companies[i].set("snw", o)
    }

    static func lastWeek(_ co: Company, _ key: String) -> Int {
        let v = co.value("snw")[key]
        return v.isNull ? Int.min / 2 : v.int
    }

    public static func spawn(_ s: inout GameState, companyIndex i: Int) {
        guard s.companies.indices.contains(i), s.companies[i].status == .open else { return }
        supplierSide(&s, companyIndex: i)
    }

    static func supplierSide(_ s: inout GameState, companyIndex i: Int) {
        let co = s.companies[i]
        var seen = co.value("snl")
        var changed = false
        for l in PlayerSupply.listings(s) where l.companyID == co.id && !l.stopped && !l.paused {
            let cap = SupplyGuards.effectiveCapacity(l)
            let full = cap - l.committedUnits < max(1, l.minOrder)
            let prev = seen[l.id]
            let before = prev["c"].int
            if !prev.isNull {
                if full && !prev["f"].bool {
                    EventEngine.addModifier(&s, i, key: "cogsup", multiplier: 1.02, weeks: 2)
                    s.addMessage(kind: "info", from: co.name, title: "\(l.lineName) is fully booked",
                                 body: "All \(cap) units a week of your \(l.lineName.lowercased()) are taken, so new buyers are turned away. Running flat out costs about 2% more for 2 weeks. A higher price or more capacity would earn more.",
                                 companyID: co.id, tone: "good")
                } else if before > 0 && l.committedUnits * 4 <= before * 3 {
                    EventEngine.addModifier(&s, i, key: "cogsup", multiplier: 1.02, weeks: 4)
                    s.addMessage(kind: "info", from: co.name, title: "Buyers cut back on \(l.lineName.lowercased())",
                                 body: "Orders for your \(l.lineName.lowercased()) fell from \(before) to \(l.committedUnits) units a week, so a buyer ended or cut a contract. Fixed costs stay, so unit costs run about 2% higher for 4 weeks.",
                                 companyID: co.id, tone: "bad")
                }
            }
            seen[l.id] = .object(["c": .number(Double(l.committedUnits)), "f": .bool(full)])
            changed = true
        }
        if changed { s.companies[i].set("snl", seen) }
        for link in IntercompanySupply.links(s) where link.supplierID == co.id && link.lastShare < 0.9 {
            let key = "g\(link.id)"
            guard s.week - lastWeek(s.companies[i], key) >= linkWarnWeeks, let buyer = s.company(link.buyerID) else { continue }
            remember(&s, i, key)
            let what = IntercompanySupply.kind(link.kindID)?.name.lowercased() ?? "supplies"
            s.addMessage(kind: "info", from: co.name, title: "\(co.name) is short on capacity",
                         body: "\(co.name) could cover only \(Int(saturating: (link.lastShare * 100).rounded()))% of the \(what) that \(buyer.name) needs. \(buyer.name) bought the rest outside at higher prices.",
                         companyID: co.id, tone: "bad")
        }
    }
}
