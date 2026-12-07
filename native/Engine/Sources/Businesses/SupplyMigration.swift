import Foundation
import GameCore
import Countries

public enum SupplyMigration {
    static let flag = "supmap"
    public static let version = 4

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
        let from = (s.rest[flag] ?? .null).int
        var changed = from < 3 ? mapLines(&s) : 0
        changed += openEnded(&s)
        s.rest[flag] = .number(Double(version))
        return changed
    }

    static func openEnded(_ s: inout GameState) -> Int {
        var changed = 0
        for i in s.companies.indices where s.companies[i].raw["stockPol"] != nil {
            s.companies[i].raw.removeValue(forKey: "stockPol"); changed += 1
        }
        for i in s.companies.indices where !s.companies[i].value(CompanyKey.storeRules)["stock"].isNull {
            var o = s.companies[i].value(CompanyKey.storeRules).object
            o.removeValue(forKey: "stock")
            s.companies[i].set(CompanyKey.storeRules, .object(o)); changed += 1
        }
        if let chains = s.rest[StateKey.chains]?.array {
            s.rest[StateKey.chains] = .array(chains.map { (ch: JSONValue) -> JSONValue in
                guard !ch["rules"]["stockPol"].isNull else { return ch }
                var c = ch
                var r = c["rules"].object
                r.removeValue(forKey: "stockPol")
                c["rules"] = .object(r)
                return c
            })
        }
        if var rec = s.rest[StateKey.playerSupply] {
            rec["c"] = .array(rec["c"].array.map { (c: JSONValue) -> JSONValue in
                var x = c.object
                if x.removeValue(forKey: "ed") != nil { changed += 1 }
                if x["gn"] == nil { x["gn"] = .string(SupplyGenerosity.normal.rawValue) }
                return .object(x)
            })
            s.rest[StateKey.playerSupply] = rec
        }
        if let offers = s.rest["sofr"] {
            let kept: [JSONValue] = offers["o"].array.map { (o: JSONValue) -> JSONValue in
                var x = o.object
                if x["st"]?.string == "countered" { x["st"] = .string("declined") }
                x.removeValue(forKey: "uf"); x.removeValue(forKey: "wk"); x.removeValue(forKey: "c")
                if x["gn"] == nil { x["gn"] = .string(SupplyGenerosity.normal.rawValue) }
                return .object(x)
            }
            if kept.isEmpty { s.rest.removeValue(forKey: "sofr") } else { s.rest["sofr"] = .object(["o": .array(kept)]) }
            changed += 1
        }
        if var desk = s.rest["desk"], !desk.object.isEmpty {
            for (key, d) in desk.object where !d["reqs"].isNull {
                var one = d
                one["reqs"] = .array(d["reqs"].array.map { (r: JSONValue) -> JSONValue in
                    var x = r.object
                    let weeks = r["wk"].int
                    if r["st"].string == "accepted", !r["end"].isNull {
                        x["sw"] = .number(Double(r["end"].int - weeks))
                        x["end"] = .null
                    }
                    if r["st"].string == "countered" { x["st"] = .string("declined") }
                    x.removeValue(forKey: "wk"); x.removeValue(forKey: "c")
                    return .object(x)
                })
                var rules = one["rules"].object
                rules.removeValue(forKey: "f")
                if !one["rules"].isNull { one["rules"] = .object(rules) }
                desk[key] = one
                changed += 1
            }
            s.rest["desk"] = desk
        }
        return changed
    }

    static func mapLines(_ s: inout GameState) -> Int {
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
        return changed
    }
}
