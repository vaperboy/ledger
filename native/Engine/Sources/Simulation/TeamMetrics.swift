import Foundation
import GameCore
import Countries
import Employees
import Businesses

public struct TeamMetrics: Equatable, Sendable {
    public var workers: Int
    public var averageHourlyRate: Double
    public var totalHoursPerWeek: Double
    public var totalHoursPerMonth: Double
    public var totalMonthlyCost: Double
    public var totalAnnualCost: Double
    public var grossMonthlyWages: Double
}

public extension GameEngine {
    func teamMetrics(companyID: Int) -> TeamMetrics? {
        guard let co = state.company(companyID) else { return nil }
        let c = EmployerCosts.company(co, state: state, data: data)
        var all = Array(c.people.values)
        if let m = c.manager { all.append(m) }
        let hours = all.reduce(0) { $0 + $1.contractedHoursPerWeek }
        let monthHours = all.reduce(0) { $0 + $1.expectedHoursPerMonth }
        let gross = all.reduce(0) { $0 + $1.grossMonthlyWage }
        return TeamMetrics(workers: all.count, averageHourlyRate: monthHours > 0 ? gross / monthHours : 0, totalHoursPerWeek: hours, totalHoursPerMonth: monthHours,
                           totalMonthlyCost: c.totalMonthly, totalAnnualCost: c.totalAnnual, grossMonthlyWages: gross)
    }
}

public struct PayFigures: Equatable, Sendable {
    public var pay: Double
    public var withEmployerCosts: Double
}

public extension GameEngine {
    func payFigures(_ overview: TeamOverview) -> PayFigures {
        var figures = PayFigures(pay: 0, withEmployerCosts: 0)
        for line in overview.companies {
            figures.pay += line.monthlyWages
            figures.withEmployerCosts += teamMetrics(companyID: line.id)?.totalMonthlyCost ?? line.monthlyWages
        }
        for member in overview.members where member.companyID == nil {
            figures.pay += member.monthlyWage
            figures.withEmployerCosts += EmployerCost.monthly(wage: member.monthlyWage, country: homeCountry).totalMonthly
        }
        return figures
    }
}
