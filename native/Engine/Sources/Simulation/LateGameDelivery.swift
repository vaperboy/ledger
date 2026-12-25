import Foundation
import GameCore
import Production

public extension GameEngine {
    @discardableResult
    mutating func removeDeliveredGoods(_ good: String, quantity: Int, delivery: String) -> Bool {
        var applied = false
        update { s, _, _ in
            var value = s.rest[GameState.lateKey] ?? .object([:])
            var seen = value["dlv"].array
            guard quantity > 0, !seen.contains(where: { $0.string == delivery }) else { return }
            _ = s.consumeStock(good: GoodID(rawValue: good), quantity: Double(quantity))
            seen.append(.string(delivery))
            value["dlv"] = .array(Array(seen.suffix(50)))
            s.rest[GameState.lateKey] = value
            applied = true
        }
        return applied
    }
}
