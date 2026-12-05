import Foundation
import GameCore

public enum Shelf {
    static let perishableFrom = 0.02

    static func isPerishable(_ bd: Trade) -> Bool { (bd.trait("perish") ?? 0) >= perishableFrom }
    static func bakesDaily(_ bd: Trade) -> Bool { isPerishable(bd) && bd.trait("stock") != nil }

    static func deliveryEvery(_ bd: Trade) -> Double {
        let st = bd.trait("stock") ?? 0
        return (st == 0 || st <= 2 || isPerishable(bd)) ? 1 : st <= 14 ? 3.5 : 7
    }
    static func isDeliveryDay(_ bd: Trade, weekday wd: Int) -> Bool {
        let e = deliveryEvery(bd)
        return e == 1 || (e == 3.5 ? (wd == 0 || wd == 3) : wd == 0)
    }
    static func daysUntilNextDelivery(_ bd: Trade, weekday wd: Int) -> Int {
        let e = deliveryEvery(bd)
        if e == 1 { return 1 }
        if e == 3.5 { return wd < 3 ? 3 - wd : 7 - wd }
        let g = 7 - wd
        return g == 0 ? 7 : g
    }

    static func openingStock(_ co: Company, _ bd: Trade, weekday wd: Int, demand D: Double) -> Double {
        guard DailyTrade.kind(bd) == .goods else { return 0 }
        guard co.value(CompanyKey.shelf).isNull || isDeliveryDay(bd, weekday: wd) else { return co.num(CompanyKey.shelf) }
        let sh = DailyTrade.shape(bd)
        var share = 0.0
        for i in 0..<daysUntilNextDelivery(bd, weekday: wd) { share += sh[(wd + i) % 7] }
        let last = co.value("dlast")
        let weekly: Double = (!last.isNull && last["u"].double != 0) ? last["u"].double + 0.6 * last["lost"].double : D
        let pol = co.value(CompanyKey.stockPolicy).isNull ? 1 : co.int(CompanyKey.stockPolicy)
        let cover = [1.0, 1.2, 1.5].indices.contains(pol) ? [1.0, 1.2, 1.5][pol] : 1.2
        return max(bd.hasTrait("perish") ? 0 : co.num(CompanyKey.shelf), (weekly * share * cover).rounded(.up))
    }

    @discardableResult
    static func deliver(_ co: inout Company, _ bd: Trade, weekday wd: Int, demand D: Double, ticket: Double, mgrQuality: Double,
                        random r: inout DeterministicRandom) -> Double {
        guard DailyTrade.kind(bd) == .goods else { return 0 }
        if !co.value(CompanyKey.shelf).isNull && !isDeliveryDay(bd, weekday: wd) { return 0 }
        let gap = daysUntilNextDelivery(bd, weekday: wd)
        let sh = DailyTrade.shape(bd)
        var share = 0.0
        for i in 0..<gap { share += sh[(wd + i) % 7] }
        let byManager = co.managerID != nil
        let weekly: Double
        if !byManager {
            let last = co.value("dlast")
            weekly = (!last.isNull && last["u"].double != 0) ? last["u"].double + 0.6 * last["lost"].double : D
        } else {
            weekly = D * max(0.5, 1 + r.gauss() * (1 - mgrQuality) * 0.25)
        }
        let expect = weekly * share
        let pol = co.value(CompanyKey.stockPolicy).isNull ? 1 : co.int(CompanyKey.stockPolicy)
        let cover = [1.0, 1.2, 1.5].indices.contains(pol) ? [1.0, 1.2, 1.5][pol] : 1.2
        let target = (expect * cover + (byManager ? max(0, expect).squareRoot() * 0.6 * mgrQuality : 0)).rounded(.up)
        var writeOff = 0.0
        if isPerishable(bd) && !co.value(CompanyKey.shelf).isNull {
            let spare = max(0, co.num(CompanyKey.shelf) - 0.35 * co.num("lastExp"))
            let unitCost = ticket * (bd.costOfSales == 0 ? 0.3 : bd.costOfSales)
            if spare > 0 && unitCost > 0 { writeOff = spare * unitCost * (bakesDaily(bd) ? 1 : 0.25) }
            co.set(CompanyKey.shelf, 0)
        }
        co.set(CompanyKey.shelf, max(co.num(CompanyKey.shelf), target))
        co.set("lastExp", expect)
        return writeOff
    }
}
