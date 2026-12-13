import Foundation
import GameCore

public enum SupplierRules {
    public struct Lead: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var days: Int
        var price: Double
    }

    public struct Length: Equatable, Identifiable, Sendable {
        public var weeks: Int
        var price: Double
        public var id: Int { weeks }
        public var name: String { "\(weeks) weeks" }
    }

    public struct Choice: Equatable, Sendable {
        public var leadID: String
        public var lengthWeeks: Int
        public var generosity: SupplyGenerosity
        public init(leadID: String = "next", lengthWeeks: Int = 13, generosity: SupplyGenerosity = .normal) {
            self.leadID = leadID; self.lengthWeeks = lengthWeeks; self.generosity = generosity
        }
    }

    struct Tables {
        var maxDiscount = 0.12
        var leads: [Lead] = []
        var lengths: [Length] = []
        var orderCap: [Double] = [1.1, 1.3, 1.6]
        var orderPrice: [Double] = [0, -0.01, -0.02]
        var cancelFeeWeeks = 2.0
        var silentWeeks = 3
    }

    static let tables: Tables = {
        var t = Tables()
        guard let url = Bundle.module.url(forResource: "supplier_terms", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let j = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return t }
        t.maxDiscount = j["maxDiscount"].double
        t.leads = j["lead"].array.map { Lead(id: $0["id"].string, name: $0["name"].string, days: $0["days"].int, price: $0["price"].double) }
        t.lengths = j["length"].array.map { Length(weeks: $0["weeks"].int, price: $0["price"].double) }
        let order = j["order"].array.sorted { $0["level"].int < $1["level"].int }
        if order.count == 3 { t.orderCap = order.map { $0["cap"].double }; t.orderPrice = order.map { $0["price"].double } }
        t.cancelFeeWeeks = j["cancelFeeWeeks"].double
        t.silentWeeks = j["silentWeeksLimit"].int
        return t
    }()

    public static var leads: [Lead] { tables.leads }
    public static var lengths: [Length] { tables.lengths }
    public static var silentWeeksLimit: Int { tables.silentWeeks }
    public static var cancelFeeWeeks: Double { tables.cancelFeeWeeks }

    public static func lead(_ id: String) -> Lead? { tables.leads.first { $0.id == id } }
    public static func orderCap(_ g: SupplyGenerosity) -> Double { tables.orderCap[g.level] }

    public static func isActive(_ s: GameState) -> Bool { FeatureUnlocks.isUnlocked(.suppliers, s) }

    public static func askingPrice(listed: Double, _ choice: Choice) -> Double {
        let lead = lead(choice.leadID)?.price ?? 0
        let length = tables.lengths.first { $0.weeks == choice.lengthWeeks }?.price ?? 0
        let order = tables.orderPrice[choice.generosity.level]
        return cents(max(floorPrice(listed: listed), listed * (1 + lead + length + order)))
    }

    public static func floorPrice(listed: Double) -> Double { cents(listed * (1 - tables.maxDiscount)) }

    public static func cancelFee(unitPrice: Double, unitsPerWeek: Int) -> Double { cents(unitPrice * Double(unitsPerWeek) * tables.cancelFeeWeeks) }

    public static func groupRate(members: Int) -> Double {
        guard members > 1 else { return 0 }
        return GroupPurchasing.rate(members: members, cap: GroupPurchasing.hardCap)
    }

    public static func cents(_ x: Double) -> Double { (x * 100).rounded() / 100 }
}
