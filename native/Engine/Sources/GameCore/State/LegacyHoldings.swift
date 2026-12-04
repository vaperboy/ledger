import Foundation

extension GameState {
    mutating func dissolveHoldings() {
        let ids = Set(companies.filter { $0.type == "hold" }.map(\.id))
        guard !ids.isEmpty else { return }
        let prices = rest["fundPx"] ?? .null
        var credit = 0.0
        for h in companies where ids.contains(h.id) {
            let fm = h.value("fm")
            credit += fm["idxU"].double * Self.legacyFundPrice(prices, "idx")
            for (sym, position) in fm["fx"].object { credit += position["q"].double * Self.legacyFundPrice(prices, sym) }
            credit += fm["rs"].array.reduce(0) { $0 + $1["val"].double * $1["pct"].double / 100 }
        }
        for i in companies.indices where !ids.contains(companies[i].id) {
            if ids.contains(companies[i].int("hold")) { companies[i].raw.removeValue(forKey: "hold") }
            let lines = companies[i].value(CompanyKey.shareholders).array
            let moved = lines.filter { ids.contains($0["hid"].int) }
            guard !moved.isEmpty else { continue }
            companies[i].ownership = min(100, companies[i].ownership + moved.reduce(0) { $0 + $1["pct"].double })
            companies[i].set(CompanyKey.shareholders, .array(lines.filter { !ids.contains($0["hid"].int) }))
        }
        for k in loans.indices where ids.contains(loans[k].companyID) { loans[k].companyID = 0 }
        companies.removeAll { ids.contains($0.id) }
        if credit > 0 {
            cash += credit
            cashFlow["me", default: 0] += credit
        }
    }

    mutating func retireStartupStakes() {
        guard let records = rest["startups"]?.array else { return }
        rest["startups"] = nil
        let refund = records.filter { $0["st"].string == "live" }.reduce(0) { $0 + $1["in"].double }
        guard refund > 0 else { return }
        cash += refund
        cashFlow["me", default: 0] += refund
    }

    mutating func dropFinanceManagers() {
        guard var o = rest[StateKey.headOffice], o["staff"].array.contains(where: { $0["role"].string == "fin" }) else { return }
        for x in o["staff"].array where x["role"].string == "fin" {
            let id = x["id"].int
            if var n = people[id] { n.employerID = 0; people[id] = n }
        }
        o["staff"] = .array(o["staff"].array.filter { $0["role"].string != "fin" })
        rest[StateKey.headOffice] = o
    }

    private static func legacyFundPrice(_ prices: JSONValue, _ symbol: String) -> Double {
        prices[symbol].isNull ? 100 : prices[symbol].double
    }
}
