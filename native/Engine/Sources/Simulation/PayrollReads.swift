import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses

public struct PayrollAlert: Equatable, Sendable, Identifiable {
    public var id: Int { companyID }
    public var companyID: Int
    public var companyName: String
    public var amount: Double
    public var dateText: String
    public var reason: String
    public var isLate: Bool
}

public extension GameEngine {
    func payrollAlerts() -> [PayrollAlert] {
        let t = Payday.dayNumber(week: state.week, day: state.day)
        return state.liveCompanies.compactMap { co -> PayrollAlert? in
            let cfg = Payday.config(co, today: t)
            let owed = state.bills.owed("wages", by: co.id)
            guard cfg.lateSince != nil, owed >= 1 else { return nil }
            return PayrollAlert(companyID: co.id, companyName: co.name, amount: max(owed, state.bills.wageShortfall(of: co.id)),
                                dateText: Payday.dateText(Payday.nextPay(co, config: cfg, today: t)),
                                reason: "Your account did not cover it.", isLate: true)
        }
    }

    func moveHomeQuote(companyID: Int) -> (isOwned: Bool, proceeds: Double, shortfall: Double)? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type], PremisesExtras.isHomeTrade(bd) else { return nil }
        let prem = state.premises(of: co)
        guard prem.hasPlace else { return nil }
        if prem.owned {
            let debt = state.loans.first { $0.id == prem.loanID }?.balance ?? 0
            return (true, max(0, prem.value - debt), max(0, debt - prem.value))
        }
        return (false, prem.deposit, 0)
    }
}
