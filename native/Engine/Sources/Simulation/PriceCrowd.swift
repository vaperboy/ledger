import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct PriceCrowd: Equatable, Sendable {
    public static let people = 20
    public static let dearer = 1.1

    public var buy: Int
    public var hesitate: Int
    public var walk: Int { PriceCrowd.people - buy - hesitate }

    public init(unitsAtCheapest: Double, units: Double, unitsIfDearer: Double) {
        let most = max(unitsAtCheapest, units, 0)
        guard most > 0 else { buy = 0; hesitate = 0; return }
        let now = Int(saturating: jsRound(Double(PriceCrowd.people) * max(0, units) / most))
        let stay = Int(saturating: jsRound(Double(PriceCrowd.people) * max(0, min(units, unitsIfDearer)) / most))
        buy = min(now, stay)
        hesitate = max(0, now - stay)
    }
}

public enum PriceTier: String, CaseIterable, Sendable {
    case cheap, fair, premium

    public var factor: Double { self == .cheap ? 0.85 : self == .fair ? 1 : 1.15 }
    public var title: String { self == .cheap ? "Cheap" : self == .fair ? "Fair" : "Premium" }

    public func price(market: Double, range: ClosedRange<Double>, cent: Double) -> Double {
        let raw = market * factor
        let rounded = cent > 0 ? jsRound(raw / cent) * cent : raw
        return min(max(rounded, market * range.lowerBound), market * range.upperBound)
    }

    public static func feeling(price: Double, market: Double) -> PriceTier {
        guard market > 0 else { return .fair }
        let r = price / market
        return r < (1 + PriceTier.cheap.factor) / 2 ? .cheap : r > (1 + PriceTier.premium.factor) / 2 ? .premium : .fair
    }
}

public enum PriceDraft {
    public static func changed(_ draft: Double, from current: Double, range: ClosedRange<Double>, cent: Double) -> Bool {
        func whole(_ v: Double) -> Double {
            let rounded = cent > 0 ? (v / cent).rounded() * cent : v
            return min(max(rounded, range.lowerBound), range.upperBound)
        }
        return abs(whole(draft) - whole(current)) > max(cent, 1e-9) / 2
    }
}

public struct PriceParts: Equatable, Sendable {
    public var materials: Double
    public var staff: Double
    public var rent: Double
    public var running: Double
    public var tax: Double
    public var keep: Double
    public var hasWeek: Bool
}

public struct MenuItemView: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var price: Double
    public var units: Double
    public var profit: Double
}

public extension GameEngine {
    func priceParts(companyID: Int, price: Double, unitCost: Double) -> PriceParts {
        var parts = PriceParts(materials: unitCost, staff: 0, rent: 0, running: 0, tax: 0, keep: 0, hasWeek: false)
        if let co = state.company(companyID), co.lastWeek.revenue > 0 {
            let revenue = co.lastWeek.revenue
            let payroll = context.weeklyPayroll(co, state)
            let rent = state.totalWeeklyRent(of: co)
            let running = max(0, context.weeklyCost(co, state) - payroll - rent)
            parts.hasWeek = true
            parts.staff = price * payroll / revenue
            parts.rent = price * rent / revenue
            parts.running = price * running / revenue
            let before = price - parts.materials - parts.staff - parts.rent - parts.running
            parts.tax = max(0, before) * context.country(of: co, state).profitTax
        }
        parts.keep = price - parts.materials - parts.staff - parts.rent - parts.running - parts.tax
        return parts
    }

    func priceLossReason(companyID: Int, price: Double, unitCost: Double) -> String? {
        guard price > unitCost, let co = state.company(companyID), co.lastWeek.revenue > 0 else { return nil }
        let parts = priceParts(companyID: companyID, price: price, unitCost: unitCost)
        let weekKept = co.lastWeek.revenue * (1 - unitCost / price) - context.weeklyCost(co, state)
        guard parts.keep < 0, weekKept < 0 else { return nil }
        let biggest = [("wages cost the most", parts.staff), ("rent costs the most", parts.rent), ("the other running costs are the biggest", parts.running)]
            .max { $0.1 < $1.1 }?.0 ?? "wages cost the most"
        return "Each sale pays for its materials, but not for wages and rent too, and \(biggest)."
    }

    func menuPrices(companyID: Int, tier: PriceTier?) -> [MenuItemView] {
        let range = itemPriceRange(companyID: companyID)
        let cent = state.company(companyID).map { 0.01 * currency(for: $0).rate } ?? 0.01
        return salesItems(companyID: companyID).map { item in
            let price = tier.map { $0.price(market: item.marketPrice, range: range, cent: cent) } ?? item.price
            let units = itemForecast(companyID: companyID, itemID: item.id, price: price, discountPercent: item.discountPercent).units
            let cost = itemPage(companyID: companyID, itemID: item.id, price: price)?.unitCost ?? 0
            return MenuItemView(id: item.id, name: item.name, price: price, units: units,
                                profit: units * (price * (1 - item.discountPercent / 100) - cost))
        }
    }

    @discardableResult
    mutating func setMenuPrices(companyID: Int, prices: [String: Double]) -> [String] {
        var refused: [String] = []
        for (id, price) in prices.sorted(by: { $0.key < $1.key }) {
            guard let now = salesItems(companyID: companyID).first(where: { $0.id == id }), abs(now.price - price) > 1e-9 else { continue }
            if case .refused(let why) = setItemPrice(companyID: companyID, itemID: id, price: price) { refused.append(why) }
        }
        return refused
    }
}
