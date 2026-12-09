import Foundation
import GameCore
import Countries
import Finance
import Businesses

public extension GameEngine {
    func closeNoticeTerms(companyID: Int) -> (notice: Double, depositBack: Double)? {
        guard let co = state.company(companyID) else { return nil }
        let prem = co.value(CompanyKey.premises)
        guard prem["m2"].double > 0, !prem["owned"].bool else { return nil }
        return (prem["rent"].double * prem["m2"].double / 12 * 3, prem["dep"].double)
    }
}
