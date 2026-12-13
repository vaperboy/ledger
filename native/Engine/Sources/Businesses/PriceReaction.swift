import Foundation
import GameCore
import Countries

extension Rivals {
    static let undercutGap = 0.08
    static let undercutWeeks = 2
    static let reactionCooldown = 8

    static func lowestOwnPrice(_ co: Company, myP: Double, bd: Trade) -> Double {
        let items = SalesItems.items(co, bd).filter { $0.unitShare >= 0.1 }
        let low = items.map { $0.effectiveMultiplier }.min() ?? 1
        return myP * min(1, low)
    }

    static func reactionScore(_ r: JSONValue, aggression: Double) -> Double {
        let bonus: Double = { switch strategyOf(r) { case "cheap": return 0.15; case "expander": return 0.1; case "premium": return -0.15; case "quality": return -0.1; default: return 0 } }()
        return 0.5 * r["size"].double + 0.6 * aggression + bonus
    }

}
