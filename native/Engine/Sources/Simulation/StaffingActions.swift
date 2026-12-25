import Foundation
import GameCore
import Businesses

public struct LineStaffShortage: Equatable, Sendable {
    public var role: String
    public var roleName: String
    public var stopped: Int
    public var missing: Int
}

public extension GameEngine {
    func lineStaffShortage(companyID: Int) -> LineStaffShortage? {
        let short = FarmFactory.staffShortage(state, companyID: companyID)
        guard short.stopped > 0, let co = state.company(companyID), let role = data.catalog[co.type]?.standardStaff.first?.role else { return nil }
        return LineStaffShortage(role: role, roleName: data.catalog.tables.roles[role]?.name ?? role, stopped: short.stopped, missing: short.missing)
    }

    func staffingPlan(companyID: Int) -> [StaffingPlan.Row] { StaffingPlan.plan(state, companyID: companyID, data: data) }
    func staffPlaces(companyID: Int) -> StaffingPlan.Places? { StaffingPlan.places(staffingPlan(companyID: companyID)) }

    @discardableResult
    mutating func setHeadcountTarget(companyID: Int, role: String, target: Int, seasonal: Bool = false) -> Bool {
        var ok = false
        update { s, data, _ in ok = StaffingPlan.setTarget(&s, companyID: companyID, role: role, target: target, seasonal: seasonal, data: data) }
        return ok
    }

    @discardableResult
    mutating func resetHeadcountTarget(companyID: Int, role: String, seasonal: Bool = false) -> Bool {
        var ok = false
        update { s, _, _ in ok = StaffingPlan.resetTarget(&s, companyID: companyID, role: role, seasonal: seasonal) }
        return ok
    }
}
