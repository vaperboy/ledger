import Foundation
import GameCore
import Businesses

public struct LineStaffShortage: Equatable, Sendable {
    public var role: String
    public var roleName: String
    public var stopped: Int
    public var missing: Int
}

public struct TeamOpening: Equatable, Sendable {
    public var role: String
    public var name: String
    public var count: Int
    public var suggested: Bool
}

public extension GameEngine {
    func teamOpenings(companyID: Int) -> [TeamOpening] {
        let empty = staffingPlan(companyID: companyID)
            .filter { $0.vacancies > 0 && !$0.seasonal && $0.role != StaffingPlan.managerRole }
            .map { TeamOpening(role: $0.role, name: $0.roleName, count: $0.vacancies, suggested: false) }
        if !empty.isEmpty { return empty }
        return recommendedRoles(companyID: companyID)
            .filter { $0.isCore && !$0.filled }
            .map { TeamOpening(role: $0.id, name: $0.name, count: 1, suggested: true) }
    }

    func noStaffWords(companyID: Int) -> String? {
        guard let co = state.company(companyID), state.staff(of: co).isEmpty, let bd = data.catalog[co.type],
              let need = CompanySetup.minimumTeam(co, bd), need.count > 0 else { return nil }
        return co.managerID == nil ? "No staff yet" : "No workers yet"
    }

    func lineStaffShortage(companyID: Int) -> LineStaffShortage? {
        let short = FarmFactory.staffShortage(state, companyID: companyID)
        guard short.stopped > 0, let co = state.company(companyID), let role = data.catalog[co.type]?.standardStaff.first?.role else { return nil }
        return LineStaffShortage(role: role, roleName: data.catalog.tables.roles[role]?.name ?? role, stopped: short.stopped, missing: short.missing)
    }

    func staffingPlan(companyID: Int) -> [StaffingPlan.Row] { StaffingPlan.plan(state, companyID: companyID, data: data) }
    func staffPlaces(companyID: Int) -> StaffingPlan.Places? { StaffingPlan.places(staffingPlan(companyID: companyID)) }

    func findingFee(companyID: Int, role: String, seasonal: Bool = false) -> Double {
        StaffingPlan.findingFee(state, companyID: companyID, role: role, seasonal: seasonal, data: data)
    }
    func usualHeadcount(companyID: Int, role: String) -> Int { StaffingPlan.usualTarget(state, companyID: companyID, role: role, data: data) }
    func staffingBusyMonths(companyID: Int) -> [Int] { StaffingPlan.busyMonths(state, companyID: companyID, data: data) }
    func managerAsksBeforeHiring(companyID: Int) -> Bool { StaffingPlan.managerAsksFirst(state, companyID: companyID, data: data) }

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
