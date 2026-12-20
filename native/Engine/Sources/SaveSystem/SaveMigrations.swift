import Foundation
import GameCore

public struct SaveMigration: Sendable {
    public let name: String
    public let apply: @Sendable ([String: JSONValue]) -> [String: JSONValue]

    public init(_ name: String, _ apply: @escaping @Sendable ([String: JSONValue]) -> [String: JSONValue]) {
        self.name = name
        self.apply = apply
    }
}

public enum SaveMigrations {
    public static let steps: [SaveMigration] = [
        SaveMigration("close-old-company-sales") { state in
            var s = state
            guard let listings = s[StateKey.saleListings]?.array else { return s }
            var closed: [JSONValue] = []
            let names = Dictionary(uniqueKeysWithValues: (s["cos"]?.array ?? []).compactMap { c -> (Int, String)? in c["id"].isNull ? nil : (c["id"].int, c["name"].string) })
            for l in listings where !l["co"].isNull {
                closed.append(.object(["co": .number(Double(l["co"].int)), "name": .string(names[l["co"].int] ?? "your company")]))
            }
            s[StateKey.saleListings] = nil
            if !closed.isEmpty { s[StateKey.closedSaleListings] = .array((s[StateKey.closedSaleListings]?.array ?? []) + closed) }
            return s
        },
        SaveMigration("retire-old-rivals") { state in
            var s = state
            for key in ["rivals", "g27", "rvs", "rivSeq", "mwatch", "st27"] { s[key] = nil }
            let retiredMarketKeys = ["riv", "hire", "vac", "gone", "str16"]
            if var markets = s[StateKey.cityMarkets]?.object {
                for (key, var m) in markets.map({ ($0.key, $0.value.object) }) {
                    for k in retiredMarketKeys { m[k] = nil }
                    markets[key] = .object(m)
                }
                s[StateKey.cityMarkets] = .object(markets)
            }
            if var companies = s["cos"]?.array {
                for i in companies.indices {
                    var company = companies[i].object, flags = company["flags"]?.object ?? [:]
                    if let previous = flags["pw"]?["prev"], !previous.isNull { company["price"] = previous }
                    if let previous = flags["match27"]?["prev"], !previous.isNull { company["price"] = previous }
                    for k in ["pw", "match27", "brand27", "lastCall"] { flags[k] = nil }
                    if company["flags"] != nil { company["flags"] = .object(flags) }
                    companies[i] = .object(company)
                }
                s["cos"] = .array(companies)
            }
            let retiredDecisions: Set<String> = ["rival_call", "e_merger", "e_distress", "t_auction", "c_JP_succ"]
            let retiredActions: Set<String> = ["rvswar", "g27poach"]
            if let inbox = s["inbox"]?.array {
                s["inbox"] = .array(inbox.filter { m in
                    guard m["status"].string == "open" else { return true }
                    return !retiredDecisions.contains(m["ev"].string) && !retiredActions.contains(m["act"].string)
                })
            }
            return s
        },
    ]
}
