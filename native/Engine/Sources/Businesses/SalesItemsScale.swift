import Foundation
import GameCore
import Countries

public extension SalesItems {
    static func averageMultiplier(_ co: Company) -> Double {
        guard let list = loaded(co) else { return 1 }
        let hidden = hiddenIDs(co)
        let onSale = list.filter { !hidden.contains($0.id) }
        let weight = onSale.reduce(0.0) { $0 + $1.revenueWeight }
        guard weight > 0 else { return 1 }
        return onSale.reduce(0.0) { $0 + $1.revenueWeight * $1.priceMultiplier } / weight
    }

    static func priceLevelEquivalent(_ co: Company) -> Double { (averageMultiplier(co) - 1) * 5 }

    static func canScalePrices(_ co: Company, _ bd: Trade, by factor: Double) -> Bool {
        let hidden = hiddenIDs(co)
        let limits = range(for: bd)
        return items(co, bd).contains { item in
            guard !hidden.contains(item.id) else { return false }
            return abs(clamp(item.priceMultiplier * factor, limits.lowerBound, limits.upperBound) - item.priceMultiplier) > 1e-9
        }
    }

    @discardableResult
    static func scaleAllPrices(_ s: inout GameState, companyID: Int, by factor: Double, data: GameData) -> Bool {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return false }
        let hidden = hiddenIDs(co)
        let limits = range(for: bd)
        var changed = false
        mutate(&s, companyID: companyID, data: data) { list in
            for k in list.indices where !hidden.contains(list[k].id) {
                let next = clamp(list[k].priceMultiplier * factor, limits.lowerBound, limits.upperBound)
                if abs(next - list[k].priceMultiplier) > 1e-9 { list[k].priceMultiplier = next; changed = true }
            }
        }
        return changed
    }

    static func setAllPrices(_ s: inout GameState, companyID: Int, multiplier: Double, data: GameData) {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return }
        let hidden = hiddenIDs(co)
        let limits = range(for: bd)
        mutate(&s, companyID: companyID, data: data) { list in
            for k in list.indices where !hidden.contains(list[k].id) { list[k].priceMultiplier = clamp(multiplier, limits.lowerBound, limits.upperBound) }
        }
    }
}
