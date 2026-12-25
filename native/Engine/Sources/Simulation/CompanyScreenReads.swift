import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct ClosureQuote: Equatable, Sendable {
    public var rent: Double
    public var wages: Double
    public var other: Double
    public var regularsLost: Double
}

public extension GameEngine {
    func closureQuote(companyID: Int, weeks: Int, giveUpRent: Bool) -> ClosureQuote? {
        guard let co = state.company(companyID), co.status == .open, weeks > 0 else { return nil }
        let leaving: Bool = giveUpRent && state.premises(ofBusiness: companyID).isRented
        var trial = self
        var before: [String: Double] = [:]
        var after: [String: Double] = [:]
        var regularsLost: Double = 0
        trial.update { s, data, _ in
            guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type] else { return }
            if leaving { s.releasePremises(ofBusiness: companyID) }
            s.companies[i].status = .closed
            s.companies[i].set(CompanyKey.closedWeeksLeft, weeks)
            s.companies[i].set("closeTot", weeks)
            s.companies[i].set("subPause", false)
            before = s.companies[i].activity.total
            let known: Double = s.companies[i].awareness
            for _ in 0..<weeks { CompanyWeek.closedWeek(&s, i, bd, data) }
            after = s.companies[i].activity.total
            regularsLost = known > 0 ? max(0, known - s.companies[i].awareness) / known : 0
        }
        func added(_ key: String) -> Double { (after[key] ?? 0) - (before[key] ?? 0) }
        return ClosureQuote(rent: added("rent"), wages: added("wages"), other: added("oth") + added("acc"), regularsLost: regularsLost)
    }

    func daysToOpeningCheck(companyID: Int) -> Int? {
        guard let co = state.company(companyID), co.status == .setup, let bd = data.catalog[co.type], CompanyWeek.isSupported(bd) else { return nil }
        let wait: Int = (GameCalendar.slot(ofCompany: co.id) - state.day + 7) % 7
        return wait == 0 ? 7 : wait
    }

    func closeNoticeTerms(companyID: Int) -> (notice: Double, depositBack: Double)? {
        let prem = state.premises(ofBusiness: companyID)
        guard prem.isRented else { return nil }
        return (PremisesLease.exitCost(state, businessID: companyID), prem.deposit)
    }
}
