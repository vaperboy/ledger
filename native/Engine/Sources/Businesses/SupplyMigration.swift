import Foundation
import GameCore
import Countries

public enum SupplyMigration {
    static let flag = "supmap"
    public static let version = 2

    static func retired(_ id: String) -> Bool { id.hasPrefix("V-") || id.hasPrefix("S-") }

    public static func needed(_ s: GameState) -> Bool { (s.rest[flag] ?? .null).int < version }

    public static func newLine(_ old: String, trade: String) -> String? {
        switch old {
        case "goods", "mat": return SupplyMap.stockLine(trade)?.line
        case "repair": return SupplyMap.needs(trade).first { ["upkeep", "machines", "carserv"].contains($0.line) }?.line
        case "pack", "supplies", "parts", "software", "power": return nil
        default: return SupplyMap.need(trade, line: old) != nil ? old : nil
        }
    }

    @discardableResult
    public static func run(_ s: inout GameState) -> Int {
        guard needed(s) else { return 0 }
        var changed = 0
        for i in s.companies.indices {
            let co = s.companies[i]
            let trade = co.type
            let sc = co.value("sc").object
            if !sc.isEmpty {
                var next: [String: JSONValue] = [:]
                for (old, v) in sc {
                    guard let line = newLine(old, trade: trade) else { continue }
                    let id = v.string
                    if id.hasPrefix("P:") { next[line] = v }
                }
                s.companies[i].set("sc", .object(next)); changed += 1
            }
            var src = co.value("src")
            if !src.isNull, retired(src["v"].string) {
                src["v"] = .string("auto"); s.companies[i].set("src", src); changed += 1
            }
            let fix = co.value("fixv")
            if !fix.isNull, retired(fix.string) {
                s.companies[i].set("fixv", .string("auto")); changed += 1
            }
            var items = co.value("itemsv2").object
            var itemsChanged = false
            for (k, r) in items where retired(r["v"].string) {
                var x = r
                x["v"] = .null
                items[k] = x; itemsChanged = true
            }
            if itemsChanged { s.companies[i].set("itemsv2", .object(items)); changed += 1 }
            var sdl = co.value("sdl")
            if !sdl.isNull {
                for scope in ["goods", "fix"] where retired(sdl[scope]["v"].string) {
                    var o = sdl.object; o.removeValue(forKey: scope); sdl = .object(o)
                }
                let cool = sdl["cool"].object
                if !cool.isEmpty {
                    var next: [String: JSONValue] = [:]
                    for (k, v) in cool where !retired(k) { next[k] = v }
                    sdl["cool"] = .object(next)
                }
                s.companies[i].set("sdl", sdl)
            }
            let snx = co.value("snx").object
            if !snx.isEmpty {
                var next: [String: JSONValue] = [:]
                for (k, v) in snx where !retired(k) { next[k] = v }
                s.companies[i].set("snx", .object(next))
            }
            var fr = co.value("franchise")
            if fr["fran"].bool {
                for input in ["goods", "repair"] where retired(fr["supStd"][input]["id"].string) {
                    fr["supStd"][input]["id"] = .string("auto")
                }
                s.companies[i].set("franchise", fr)
            }
            if !co.value("scw").isNull { s.companies[i].set("scw", .null) }
        }
        if var a = s.rest["agree"] {
            for scope in ["goods", "fix"] where retired(a[scope].string) { a[scope] = .null }
            s.rest["agree"] = a
        }
        if let chains = s.rest["chains"]?.array {
            s.rest["chains"] = .array(chains.map { (ch: JSONValue) -> JSONValue in
                var c = ch
                var sup = c["rules"]["sup"].object
                for (k, v) in sup where retired(v["id"].string) { sup.removeValue(forKey: k) }
                if !c["rules"]["sup"].isNull { c["rules"]["sup"] = .object(sup) }
                return c
            })
        }
        if var rec = s.rest["psup"] {
            rec["c"] = .array(rec["c"].array.compactMap { (c: JSONValue) -> JSONValue? in
                guard let co = s.company(c["b"].int), let line = newLine(c["ln"].string, trade: co.type) else { return nil }
                var x = c; x["ln"] = .string(line); return x
            })
            rec["l"] = .array(rec["l"].array.map { (l: JSONValue) -> JSONValue in
                var x = l
                let supplied = SupplyMap.linesSupplied(by: l["td"].string)
                if !supplied.contains(l["ln"].string) {
                    if l["ln"].string == "goods", let first = supplied.first { x["ln"] = .string(first); x["lnm"] = .string(SupplyMap.line(first)?.name ?? first) }
                    else { x["st"] = .bool(true) }
                }
                return x
            })
            s.rest["psup"] = rec
        }
        s.rest[flag] = .number(Double(version))
        return changed
    }
}
