import Foundation
import GameCore

public protocol MarketPurchasing: Sendable {
    func buyMachines(_ s: inout GameState, businessID: Int, equipmentID: String, quantity: Int, data: GameData) -> Int
    func buyOpeningGoods(_ s: inout GameState, businessID: Int, data: GameData) -> Double
}
