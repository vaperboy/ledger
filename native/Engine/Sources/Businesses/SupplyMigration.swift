import Foundation
import GameCore
import Countries

public enum SupplyMigration {
    static let flag = "supmap"
    public static let version = 3

    public static func needed(_ s: GameState) -> Bool { (s.rest[flag] ?? .null).int < version }

    public static func newLine(_ old: String, trade: String) -> String? {
        switch old {
        case "goods", "mat": return SupplyMap.stockLine(trade)?.line
        case "repair": return SupplyMap.needs(trade).first { ["upkeep", "machines", "carserv"].contains($0.line) }?.line
        case "pack", "supplies", "parts", "software", "power": return nil
        default: return SupplyMap.need(trade, line: old) != nil ? old : nil
        }
    }

    static let retiredCompanyKeys = ["sc", "scw", "src", "fixv", "sdl", "snx", "pterm", "lt", "supCutI", "supCutB"]
    static let retiredScopes = ["goods", "repair", "fix"]

    @discardableResult
    public static func run(_ s: inout GameState) -> Int {
        guard needed(s) else { return 0 }
        var changed = 0
        for i in s.companies.indices {
            for key in retiredCompanyKeys where s.companies[i].raw[key] != nil {
                s.companies[i].raw.removeValue(forKey: key); changed += 1
            }
            var items = s.companies[i].value(CompanyKey.items).object
            var itemsChanged = false
            for (k, r) in items where !r["v"].isNull {
                var o = r.object
                o.removeValue(forKey: "v")
                items[k] = .object(o); itemsChanged = true
            }
            if itemsChanged { s.companies[i].set(CompanyKey.items, .object(items)); changed += 1 }
            var fr = s.companies[i].value(CompanyKey.franchisee)
            if fr["fran"].bool, !fr["supStd"].isNull {
                var std = fr["supStd"].object
                for scope in retiredScopes { std.removeValue(forKey: scope) }
                fr["supStd"] = .object(std)
                s.companies[i].set(CompanyKey.franchisee, fr)
            }
        }
        if var lg = s.rest[StateKey.leagues], !lg["ship"].isNull {
            for sh in lg["ship"].array {
                if let i = s.companyIndex(sh["co"].int), s.companies[i].status.isLive { s.companies[i].inventory += max(0, sh["goods"].double) }
            }
            var o = lg.object
            o.removeValue(forKey: "ship"); o.removeValue(forKey: "n")
            lg = .object(o)
            s.rest[StateKey.leagues] = lg
            changed += 1
        }
        if var a = s.rest["agree"] {
            var o = a.object
            for scope in retiredScopes { o.removeValue(forKey: scope) }
            a = .object(o)
            s.rest["agree"] = a
        }
        if let chains = s.rest[StateKey.chains]?.array {
            s.rest[StateKey.chains] = .array(chains.map { (ch: JSONValue) -> JSONValue in
                var c = ch
                if !c["rules"]["sup"].isNull {
                    var sup = c["rules"]["sup"].object
                    for scope in retiredScopes { sup.removeValue(forKey: scope) }
                    c["rules"]["sup"] = .object(sup)
                }
                return c
            })
        }
        if var rec = s.rest[StateKey.playerSupply] {
            rec["c"] = .array(rec["c"].array.compactMap { (c: JSONValue) -> JSONValue? in
                guard let co = s.company(c["b"].int), let line = newLine(c["ln"].string, trade: co.type) else { return nil }
                var x = c.object
                x["ln"] = .string(line); x.removeValue(forKey: "pt"); x.removeValue(forKey: "qt")
                return .object(x)
            })
            rec["l"] = .array(rec["l"].array.map { (l: JSONValue) -> JSONValue in
                var x = l.object
                x.removeValue(forKey: "pt"); x.removeValue(forKey: "qt")
                let supplied = SupplyMap.linesSupplied(by: l["td"].string)
                if !supplied.contains(l["ln"].string) {
                    if l["ln"].string == "goods", let first = supplied.first { x["ln"] = .string(first); x["lnm"] = .string(SupplyMap.line(first)?.name ?? first) }
                    else { x["st"] = .bool(true) }
                }
                return .object(x)
            })
            s.rest[StateKey.playerSupply] = rec
        }
        s.rest[flag] = .number(Double(version))
        return changed
    }
}
