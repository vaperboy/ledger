import GameCore
import Finance

public enum FleetGoods {
    static let table: [String: [String: String]] = [
        "taxi": ["car": "car"],
        "carrental": ["cars": "car", "lux": "car", "vans": "van"],
        "courier": ["van": "van"],
        "trucking": ["truck": "truck"]
    ]

    public static func good(tradeID: String, equipmentID: String) -> GoodID? {
        table[tradeID]?[equipmentID].map { GoodID(rawValue: $0) }
    }

    public static func settle(_ s: inout GameState, businessID: Int, good: GoodID, unitPrice: Double, data: GameData) {
        guard let i = s.companyIndex(businessID) else { return }
        let w = World(state: s, data: data)
        let listed = GoodsUse.unitPrice(good, s.companies[i], w)
        let value = listed > 0 ? unitPrice / listed * GoodsFlow.tradePrice(good, s.companies[i], w) : 0
        let used = GoodsFlow.consumeLine(&s, companyIndex: i, good: good, valueAtReference: value, express: false, w)
        let adjust = unitPrice - used.open
        guard abs(adjust) > 0.005 else { return }
        AccountingLedger.note(category: "veh", label: "Vehicle from supplier stock")
        Ledger.moveRaw(&s, adjust, businessID: businessID)
    }
}
