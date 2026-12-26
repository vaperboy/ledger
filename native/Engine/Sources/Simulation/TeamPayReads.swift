import Foundation
import GameCore
import Countries
import Employees
import Businesses

public struct TeamCost: Equatable, Sendable {
    public var total: Double
    public var pay: Double
    public var taxAndInsurance: Double
    public var hours: Double
    public var other: Double { max(0, total - pay - taxAndInsurance) }
    public var overhead: Double { max(0, total - pay) }
}

public struct PayLine: Equatable, Sendable, Identifiable {
    public var id: Int
    public var isManager: Bool
    public var role: String
    public var pay: Double
    public var hours: Double
    public var cityPay: Double?

    public var percentFromCity: Int? {
        guard let cityPay, cityPay > 0 else { return nil }
        return Int(saturating: ((pay / cityPay - 1) * 100).rounded())
    }

    public static func furthestBelow(_ lines: [PayLine]) -> PayLine? {
        lines.filter { ($0.percentFromCity ?? 0) < 0 }
            .min { ($0.percentFromCity ?? 0, $0.id) < ($1.percentFromCity ?? 0, $1.id) }
    }
}

public struct DeskUse: Equatable, Sendable {
    public var kind: String
    public var capacity: Int
    public var free: Int
    public var personIDs: [Int]
    public var youSit: Bool
}

public struct LeastPayCheck: Equatable, Sendable {
    public struct Lowest: Equatable, Sendable {
        public var id: Int
        public var isManager: Bool
        public var role: String
        public var pay: Double
        public var above: Double
    }

    public var fullWeek: Double?
    public var below: Int
    public var lowest: Lowest?
}

public extension GameEngine {
    func teamCost(companyID: Int) -> TeamCost? {
        guard let co = state.company(companyID) else { return nil }
        let c = EmployerCosts.company(co, state: state, data: data)
        var all = Array(c.people.values)
        if let m = c.manager { all.append(m) }
        return TeamCost(total: c.totalMonthly, pay: all.reduce(0) { $0 + $1.grossMonthlyWage },
                        taxAndInsurance: all.reduce(0) { $0 + $1.employerTaxesAndContributions + $1.insurance },
                        hours: all.reduce(0) { $0 + $1.contractedHoursPerWeek })
    }

    func payLines(companyID: Int) -> [PayLine] {
        guard let co = state.company(companyID) else { return [] }
        let c = EmployerCosts.company(co, state: state, data: data)
        var lines: [PayLine] = state.staff(of: co).map { m in
            PayLine(id: m.id, isManager: false, role: m.role, pay: m.monthlyWage, hours: c.people[m.id]?.contractedHoursPerWeek ?? 0,
                    cityPay: staffCityPay(companyID: companyID, staffID: m.id))
        }
        if let mid = co.managerID {
            lines.append(PayLine(id: mid, isManager: true, role: StaffingPlan.managerRole, pay: state.managerWage(ofBusiness: co.id),
                                 hours: c.manager?.contractedHoursPerWeek ?? 0, cityPay: goingRate(for: .manager, companyID: companyID)))
        }
        return lines
    }

    func deskUse(companyID: Int) -> DeskUse? {
        guard let co = state.company(companyID), let w = workplaces(companyID: companyID), let cap = w.capacity, let free = w.free else { return nil }
        var ids = state.staff(of: co).filter { Workplaces.needsPlace(role: $0.role) }.map(\.id)
        if let mid = co.managerID { ids.insert(mid, at: 0) }
        return DeskUse(kind: w.placeKind, capacity: cap, free: free, personIDs: ids, youSit: co.managerID == nil && co.ownerHours > 0)
    }

    func leastPayCheck(companyID: Int) -> LeastPayCheck {
        guard let co = state.company(companyID) else { return LeastPayCheck(fullWeek: nil, below: 0, lowest: nil) }
        let w = World(state: state, data: data)
        let rules = w.labour(co)
        let full = rules.hasMinimum ? rules.fullWeekMinimum(rate: w.currency(co).rate, inflationIndex: w.inflationIndex) : nil
        var people: [(lowest: LeastPayCheck.Lowest, floor: Double)] = state.staff(of: co).filter { $0.commissionMode != "com" }.map { m in
            let floor = w.minimumWage(co, hours: m.weeklyHours ?? StaffModel.fullWeekHours)
            return (LeastPayCheck.Lowest(id: m.id, isManager: false, role: m.role, pay: m.monthlyWage, above: m.monthlyWage - floor), floor)
        }
        if let mid = co.managerID {
            let pay = state.managerWage(ofBusiness: co.id)
            let floor = w.minimumWage(co)
            if pay > 0 { people.append((LeastPayCheck.Lowest(id: mid, isManager: true, role: StaffingPlan.managerRole, pay: pay, above: pay - floor), floor)) }
        }
        return LeastPayCheck(fullWeek: full, below: full == nil ? 0 : people.filter { $0.lowest.pay < $0.floor - 0.5 }.count,
                             lowest: people.map(\.lowest).min { ($0.pay, $0.id) < ($1.pay, $1.id) })
    }
}
