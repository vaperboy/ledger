import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum Funding {

    public struct Record: Equatable { public var exits = 0, fails = 0, raised = 0.0 }
    public static func record(_ s: GameState) -> Record {
        let f = s.rest["founder"] ?? .null
        return Record(exits: f["exits"].int, fails: f["fails"].int, raised: f["raised"].double)
    }
    static func bump(_ s: inout GameState, _ key: String, _ amount: Double = 1) {
        var f = s.rest["founder"] ?? .object(["exits": 0, "fails": 0, "raised": 0])
        f[key] = .number(f[key].double + amount)
        s.rest["founder"] = f
    }

    static func personName(_ s: inout GameState, countryCode: String, data: GameData) -> String {
        let c = data.countries.resolve(countryCode, orHome: s.homeCountryCode)
        let f = c.firstNames.isEmpty ? ["Alex"] : c.firstNames, l = c.lastNames.isEmpty ? ["Berg"] : c.lastNames
        return s.random.pick(f) + " " + s.random.pick(l)
    }
    static func fundName(_ s: inout GameState, countryCode: String, data: GameData, suffix: String? = nil) -> String {
        let c = data.countries.resolve(countryCode, orHome: s.homeCountryCode)
        let l = c.lastNames.isEmpty ? ["Berg"] : c.lastNames
        return s.random.pick(l) + " " + (suffix ?? s.random.pick(["Capital", "Partners", "Equity", "Investments", "Ventures"]))
    }

    static func addHolder(_ s: inout GameState, _ i: Int, name: String, pct: Double, paid: Double, extra: [String: JSONValue] = [:]) {
        var list = s.companies[i].value(CompanyKey.shareholders).array
        var h: [String: JSONValue] = ["name": .string(name), "pct": .number(pct), "in": .number(paid), "sat": 60, "w0": .number(Double(s.week))]
        for (k, v) in extra { h[k] = v }
        list.append(.object(h))
        s.companies[i].set(CompanyKey.shareholders, .array(list))
    }
    static func addBoardSeats(_ s: inout GameState, _ i: Int, _ n: Int) {
        var f = s.companies[i].value(CompanyKey.flags)
        f["boardSeat"] = .number(f["boardSeat"].double + Double(n))
        s.companies[i].set(CompanyKey.flags, f)
    }
}
