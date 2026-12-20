import Foundation
import GameCore
import Finance
import Businesses

public extension GameEngine {

    @discardableResult
    mutating func referenceCheckCandidate(personID: Int) -> OfficeChecks.ReferenceResult {
        var r = OfficeChecks.ReferenceResult.unknownPerson
        update { s, d, _ in r = OfficeChecks.referenceCheckCandidate(&s, personID: personID, data: d) }
        return r
    }

    @discardableResult
    mutating func reviewManagerNow(companyID: Int) -> OfficeChecks.ReviewResult {
        var r = OfficeChecks.ReviewResult.noManager
        update { s, d, _ in r = OfficeChecks.reviewManagerNow(&s, companyID: companyID, data: d) }
        return r
    }
}
