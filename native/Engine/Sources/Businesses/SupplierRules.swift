import Foundation
import GameCore

public enum SupplierRules {
    struct Tables {
        var orderMargin = 1.3
        var termWeeks = 13
        var nearlyFullShare = 0.85
        var silentWeeks = 3
    }

    static let tables: Tables = {
        var t = Tables()
        guard let url = Bundle.module.url(forResource: "supplier_terms", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let j = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return t }
        t.orderMargin = j["orderMargin"].double
        t.termWeeks = j["termWeeks"].int
        t.nearlyFullShare = j["nearlyFullShare"].double
        t.silentWeeks = j["silentWeeksLimit"].int
        return t
    }()

    public static var silentWeeksLimit: Int { tables.silentWeeks }
    public static var termWeeks: Int { tables.termWeeks }
    public static var nearlyFullShare: Double { tables.nearlyFullShare }

    public static func weeklyOrder(need: Double) -> Int { max(1, Int((max(1, need) * tables.orderMargin).rounded(.up))) }

    public static func isActive(_ s: GameState) -> Bool { FeatureUnlocks.isUnlocked(.suppliers, s) }

    public static func groupRate(members: Int) -> Double {
        guard members > 1 else { return 0 }
        return GroupPurchasing.rate(members: members, cap: GroupPurchasing.hardCap)
    }

    public static func cents(_ x: Double) -> Double { (x * 100).rounded() / 100 }
}
