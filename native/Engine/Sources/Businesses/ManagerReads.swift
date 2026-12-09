import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {
    static let teamStatNames: [String: String] = ["ops": "Running things", "people": "People", "sales": "Sales", "fin": "Money", "risk": "Risk sense"]

    public static func playerCurrency(_ s: GameState, _ data: GameData) -> Currency {
        let w = World(state: s, data: data)
        return Currency(country: w.countries[s.homeCountryCode]!, rates: w.rates)
    }
    static func firstName(_ n: String) -> String { n.split(separator: " ").first.map(String.init) ?? n }
    public static func leadership(_ n: Person?) -> Double {
        guard let n = n, !n.value("stats").isNull else { return 0.5 }
        let st = n.value("stats")
        return (st["ops"].double + st["people"].double + st["sales"].double + st["fin"].double + st["risk"].double) / 500
    }
    static func person(_ s: GameState, _ rec: JSONValue) -> Person? { rec.isNull ? nil : s.people[rec["npc"].int] }
    static func skill01(_ n: Person?, _ stat: String) -> Double {
        guard let n = n, !n.value("stats").isNull else { return 0 }
        let v = n.value("stats")[stat]
        return clamp((v.isNull ? 55 : v.double) / 100, 0.15, 1)
    }

    public static func managerTitle(_ co: Company?, data: GameData) -> String {
        co.flatMap { data.catalog[$0.type] }.map { title($0) } ?? "General manager"
    }

    static func needsManager(_ s: GameState, _ co: Company, data: GameData) -> Bool {
        guard co.managerID == nil, co.status == .open || co.status == .setup, co.ownerHours <= 0, let bd = data.catalog[co.type], bd.family != "club" else { return false }
        return true
    }
}
