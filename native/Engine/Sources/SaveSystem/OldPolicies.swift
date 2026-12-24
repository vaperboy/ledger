import Foundation
import GameCore
import Finance
import Businesses

enum OldPolicies {
    static let marker = "oldCover"
    static let held = "insOld"
    static let records = "polOld"
    static let stockYearlyRate = 0.012
    static let kinds = [
        "prop": CoverKind.fire, "liab": .claims, "prof": .claims, "key": .injury, "bi": .closed, "cyber": .cyber,
    ]

    static func setAside(_ state: [String: JSONValue]) -> [String: JSONValue] {
        var s = state
        var found = false
        var companies = s["cos"]?.array ?? []
        for i in companies.indices {
            var company = companies[i].object
            let old = company["ins"]?.object ?? [:]
            if old.values.contains(where: \.bool) {
                company[held] = .object(old)
                company[records] = company["polNo"] ?? .object([:])
                found = true
            }
            if company["ins"] != nil { company["ins"] = .object([:]) }
            company["polNo"] = nil
            company["insOwn"] = nil
            companies[i] = .object(company)
        }
        if s["cos"] != nil { s["cos"] = .array(companies) }
        let today = (s["week"]?.int ?? 0) * 7 + (s["day"]?.int ?? 0)
        if let claims = s["clm"]?.array {
            found = found || claims.contains { $0["paid"].isNull }
            s["clm"] = .array(claims.map { renamed($0, today: today) })
        }
        if found { s[marker] = .bool(true) }
        return s
    }

    private static func renamed(_ claim: JSONValue, today: Int) -> JSONValue {
        var out = claim
        let product = claim["p"].string
        if product == "stock" {
            out["p"] = .string((claim["t"].string == "Stock stolen" ? CoverKind.theft : .fire).rawValue)
        } else if let kind = kinds[product] {
            out["p"] = .string(kind.rawValue)
        }
        if claim["paid"].isNull {
            for key in ["d1", "d2", "d3"] { out[key] = .number(Double(today)) }
        }
        return out
    }

    static func close(_ s: inout GameState) {
        guard s.rest[marker] != nil else { return }
        s.rest[marker] = nil
        let refunded = refund(&s)
        let claimed = Claims.all(s).filter(\.isOpen).reduce(0) { $0 + $1.approved - $1.advanced }
        Claims.runDay(&s)
        var parts = ["Insurance is simpler now and your old policies have ended."]
        if refunded > 0 { parts.append("The unused part of this week's premium, {m:\(Int(refunded))}, is back in your accounts.") }
        if claimed > 0 { parts.append("Your open claims were settled in full, {m:\(Int(claimed))}.") }
        parts.append("Nothing is insured until you add a cover in Atlas.")
        s.addMessage(from: "Atlas Insurance", title: "Your old insurance has ended", body: parts.joined(separator: " "), tone: "n")
    }

    private static func refund(_ s: inout GameState) -> Double {
        var total = 0.0
        for i in s.companies.indices {
            let co = s.companies[i]
            let old = co.value(held).object
            guard !old.isEmpty else { continue }
            let amount = co.status.isLive ? unused(co, old, day: s.day, week: s.week) : 0
            s.companies[i].raw[held] = nil
            s.companies[i].raw[records] = nil
            guard amount > 0 else { continue }
            Payments.companyReceives(&s, companyID: co.id, amount: amount, category: nil, label: "Insurance premium returned")
            Payments.book(&s, companyID: co.id, category: "ins", amount: -amount)
            total += amount
        }
        return total
    }

    private static func unused(_ co: Company, _ old: [String: JSONValue], day: Int, week: Int) -> Double {
        let untilCompanyWeek = (co.id % 7 - day + 7) % 7
        let untilNewWeek = (7 - day) % 7
        var total = 0.0
        for (product, on) in old.sorted(by: { $0.key < $1.key }) where on.bool {
            var weekly = co.value(records)[product]["p"].double
            if weekly == 0, product == "stock" { weekly = jsRound(co.inventory * stockYearlyRate / 52 * Advisers.premiumFactor(co)) }
            if product != "stock", co.value(CompanyKey.flags)["premUntil"].double > Double(week) { weekly *= 1 + co.value(CompanyKey.flags)["premUp"].double }
            total += weekly * Double(product == "stock" ? untilNewWeek : untilCompanyWeek) / 7
        }
        return jsRound(total)
    }
}
