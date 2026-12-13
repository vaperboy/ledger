import Foundation
import GameCore
import Countries
import Employees
import Businesses

public extension GameEngine {

    func hiringEmployerCost(companyID: Int, personID: Int, monthlyWage: Double, terms: Hiring.Terms = Hiring.Terms()) -> EmployerCost.Breakdown? {
        EmployerCosts.hire(companyID: companyID, personID: personID, offered: monthlyWage, terms: terms, state: state, data: data)
    }

    func employerCost(companyID: Int, personID: Int) -> EmployerCost.Breakdown? {
        guard let co = state.company(companyID), let m = state.staff(of: co).first(where: { $0.id == personID }) else { return nil }
        return EmployerCosts.staff(m, company: co, state: state, data: data)
    }

    func companyEmployerCost(companyID: Int) -> EmployerCosts.CompanyCost? {
        state.company(companyID).map { EmployerCosts.company($0, state: state, data: data) }
    }

}
