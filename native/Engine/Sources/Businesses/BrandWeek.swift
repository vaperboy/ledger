import Foundation
import GameCore
import Finance

public enum BrandWeek {
    public static func run(_ s: inout GameState, data: GameData, context fc: FinanceContext) {
        BrandReach.reachWeek(&s, data: data)
        Franchising.weekly(&s, data: data, context: fc)
        SupplyTerms.weekly(&s, data: data, context: fc)
        AccountSupply.weekly(&s)
        ManagerModel.weekly(&s, data: data)
    }
}
