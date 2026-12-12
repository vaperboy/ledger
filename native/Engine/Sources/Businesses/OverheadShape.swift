import Foundation
import GameCore
import Finance

public enum OverheadShape {
    struct Shares { var power: Double; var variable: Double }

    static let table: [String: Shares] = {
        guard let url = Bundle.module.url(forResource: "overhead_shape", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return [:] }
        return json["trades"].object.mapValues { Shares(power: $0["power"].double, variable: $0["variable"].double) }
    }()

    public static func powerShare(_ tradeID: String) -> Double { table[tradeID]?.power ?? 0 }

    static func activity(util: Double) -> Double {
        min(1.2, max(0.85, 1 + 0.3 * (util / 0.6 - 1)))
    }

    public static func powerActivity(util: Double) -> Double { activity(util: util) }

    static func settle(_ s: inout GameState, _ i: Int, _ bd: Trade, base: Double, util: Double) -> Double {
        let shares = table[bd.id] ?? Shares(power: 0, variable: 0)
        let busy = activity(util: util)
        let total = base * (1 - shares.power - shares.variable) + base * shares.power * busy * EnergyMarket.costFactor(s) + base * shares.variable * busy
        if total > 0 { Payments.companyPays(&s, companyID: s.companies[i].id, amount: total, category: "oth") }
        return total
    }
}
