import Foundation
import GameCore
import Countries
import Finance
import Businesses

public extension GameEngine {
    func closeNoticeTerms(companyID: Int) -> (notice: Double, depositBack: Double)? {
        let prem = state.premises(ofBusiness: companyID)
        guard prem.isRented else { return nil }
        return (PremisesLease.exitCost(state, businessID: companyID), prem.deposit)
    }
}
