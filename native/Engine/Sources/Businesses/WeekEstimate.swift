import Foundation
import GameCore
import Countries
import Employees
import Finance

package enum WeekEstimate {
    struct Costs {
        var correction: Double
    }

    private static func costShare(_ s: GameState, _ co: Company, _ bd: Trade, _ w: World) -> Double {
        CompanyWeek.costRate(co, bd, w, state: s) * LocalGoods.costFactor(co, bd) / Pricing.markup(co, bd, w)
    }

    static func costs(_ s: GameState, companyID: Int, data: GameData) -> Costs {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return Costs(correction: 1) }
        let week = co.lastWeek
        let expected = costShare(s, co, bd, World(state: s, data: data))
        guard co.hasLastWeek, week.revenue > 0, week.cogs > 0, expected > 0 else { return Costs(correction: 1) }
        return Costs(correction: clamp(week.cogs / week.revenue / expected, 0.8, 1.6))
    }

    package static func sold(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let units = min(DemandModel.compute(co, bd, w).customers, CapacityModel.compute(co, bd, w).capacity)
        guard bd.family == "venue", bd.hasTrait("sub") else { return units }
        let churn = (bd.trait("churn") ?? 0) * (1.5 - co.quality / 100)
        return units * 0.065 / (0.065 + max(0, churn))
    }

    static func result(_ s: GameState, companyID: Int, costs: Costs, data: GameData) -> Double? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], CompanyWeek.sellsByDemand(bd) else { return nil }
        let w = World(state: s, data: data)
        let price = Pricing.ticket(co, bd, w) * (bd.hasTrait("rateIdx") ? s.economy.freight : 1)
        let kept = price * (1 - costShare(s, co, bd, w) * costs.correction)
        let payroll = Payroll.weeklyCost(s.payrollMembers(of: co), country: w.country(co), capScale: w.inflationIndex)
        return sold(co, bd, w) * kept - payroll - CompanyCosts.fixedOverhead(co, bd, w) - s.totalWeeklyRent(of: co)
    }

    static func gain(from before: GameState, to after: GameState, companyID: Int, data: GameData) -> Double? {
        let costs = costs(before, companyID: companyID, data: data)
        guard let a = result(before, companyID: companyID, costs: costs, data: data), let b = result(after, companyID: companyID, costs: costs, data: data) else { return nil }
        return b - a
    }

    static func repairsAvoided(_ s: GameState, companyID: Int, equipmentID: String, data: GameData) -> Double {
        guard let co = s.company(companyID) else { return 0 }
        let currency = World(state: s, data: data).currency(co)
        return s.equipmentUnits(of: companyID)[equipmentID].array.reduce(0) { sum, u in
            if Double(s.week) < u["warr"].double || u["down"].double > 0 { return sum }
            let now = EquipmentUnits.machineBreakChance(u, condition: u["tc"].double, week: s.week)
            let after = EquipmentUnits.machineBreakChance(u, condition: min(1, u["tc"].double + EquipmentMarket.serviceLift), week: s.week)
            return sum + max(0, now - after) * EquipmentUnits.usualRepairCost(price: u["price"].double, currency: currency)
        }
    }
}
