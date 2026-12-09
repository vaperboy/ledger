import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {
    static func stepWord(_ v: Double) -> String { v == 0 ? "the chain price" : "\(Int(abs(v))) step\(abs(v) > 1 ? "s" : "") \(v > 0 ? "above" : "below") the chain price" }

    static func priceWish(_ co: Company) -> (value: Double, dir: String, why: String)? {
        let H = co.value("wh56").array.suffix(4)
        guard H.count == 4 else { return nil }
        let d = H.reduce(0) { $0 + $1["d"].double } / 4, u = H.reduce(0) { $0 + $1["u"].double } / 4
        let off = co.value(CompanyKey.storeRules)["price"].double
        if d > 1.25 && u >= 0.95 && off < 2 { return (off + 1, "up", "far more customers than we can serve (about \(Int(saturating: jsRound(d * 100)))% of what we can do), and the store is full") }
        if d < 0.6 && u < 0.55 && off > -2 { return (off - 1, "down", "the store is only about \(Int(saturating: jsRound(u * 100)))% busy") }
        if off != 0 && d >= 0.8 && d <= 1.1 { return (0, "back", "customers and capacity are back in balance") }
        return nil
    }

    static func priceRequestsWeekly(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices where s.companies[i].status == .open {
            let lw = s.companies[i].lastWeek
            var wh = s.companies[i].value("wh56").array
            wh.append(.object(["u": .number(lw.utilization), "d": .number(lw.capacity > 0 ? min(9, lw.demand / lw.capacity) : 9)]))
            s.companies[i].set("wh56", .array(Array(wh.suffix(12))))
            let co = s.companies[i]
            guard let mid = co.managerID, let m = s.people[mid], let ch = Chains.chain(s, of: co) else { continue }
            if s.week - (co.value("cpx56")["w"].isNull ? -99 : co.value("cpx56")["w"].int) < 8 { continue }
            if s.inbox.contains(where: { $0.actionID == "cpx56" && $0.companyID == co.id && $0.status == "open" }) { continue }
            guard let r = priceWish(co) else { continue }
            s.companies[i].set("cpx56", .object(["w": .number(Double(s.week))]))
            if r.dir == "back" { Chains.setStoreRule(&s, companyID: co.id, rule: .priceSteps(0)); s.note("\(m.name) moved \(co.name) back to the chain price: \(r.why).", tone: "n", companyID: co.id); continue }
            s.addMessage(kind: "ask", from: m.name, title: "Price at \(co.name): \(stepWord(r.value))?", body: "We follow \(ch["name"].string)'s price. Over the last four weeks \(r.why). I would like to go \(r.dir == "up" ? "one step higher, so fewer people queue and each sale earns more" : "one step lower, to win back customers"). Every store in the chain keeps its own price only with your permission.",
                         companyID: co.id, tone: "n", status: "open", options: [.option("Allow it", stepWord(r.value)), .option("Keep the chain price", "The store stays with the others.")], action: "cpx56",
                         data: .object(["co": .number(Double(co.id)), "v": .number(r.value)]), expiresWeek: s.week + 3)
        }
    }
}
