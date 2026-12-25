import Foundation
import GameCore
import Employees

public enum QualityModel {
    public static func target(_ co: Company, _ bd: Trade, utilisation util: Double, _ w: World) -> Double {
        if let q = SpecialFamilies.qualityTarget(co, bd) { return q }
        let tables = w.catalog.tables
        var ss = 0.0, ns = 0.0
        for m in w.state.staff(of: co) { ss += StaffModel.skill(m, person: w.state.people[m.id], salesRoles: tables.salesRoles); ns += 1 }
        let own = co.managerID != nil ? 0.0 : 1.0
        let sk = (ns != 0 || own != 0) ? (ss + co.ownerSkill * own * 1.2) / (ns + own * 1.2) : co.ownerSkill
        var tq = 0.0, hq = 0.0
        for e in bd.equipment where e.affectsQuality {
            tq += 1
            if CapacityModel.equipmentAvailable(w.state, co, e) > 0 { hq += CapacityModel.equipmentCondition(w.state, co, e) * 0.8 + 0.2 }
        }
        let eqQ = tq != 0 ? 16 * hq / tq : 8
        var q = 28 + 0.3 * sk + eqQ + Knobs.effect(co, bd, "q", w, sum: true)
        if co.managerID != nil { q += 9 * ManagerModel.quality(co, bd, people: w.state.people) }
        if co.ownerHours > 46 && co.managerID == nil { q -= (co.ownerHours - 46) * 0.7 }
        q -= max(0, util - 0.97) * 40 + max(0, util - CompanyWeek.congestionStart) * 5 * (CompanyWeek.congestionFamilyShare[bd.family] ?? 0)
        q += moraleQuality(w.state.staff(of: co))
        q += LocalGoods.quality(co, bd)
        q += ManagerTargets.qualityCare(w.state, co, week: w.week)
        q += LocalGoods.qualityChange(w.state, co)
        return clamp(q, 5, 99)
    }

    static func moraleQuality(_ staff: [StaffMember]) -> Double {
        guard !staff.isEmpty else { return 0 }
        let total = staff.reduce(0.0) { $0 + ($1.value(StaffModel.moraleKey).isNull ? 0 : $1.num(StaffModel.moraleKey) - 1) }
        return total / Double(staff.count) * 60
    }
}
