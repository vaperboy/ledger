import Foundation
import GameCore
import Finance
import Businesses

public extension GameEngine {

    func rivalPriceCut(companyID: Int, rivalID: Int) -> (pct: Int, end: Int, answered: String?)? { RivalPriceCut.priceCut(state, companyID: companyID, rivalID: rivalID) }

    @discardableResult
    mutating func answerPriceCut(companyID: Int, rivalID: Int, answer: RivalPriceCut.Counter) -> RivalPriceCut.CounterResult {
        var r = RivalPriceCut.CounterResult.failed("Nothing happened.")
        update { s, d, c in r = RivalPriceCut.answerPriceCut(&s, companyID: companyID, rivalID: rivalID, answer: answer, data: d, context: c) }
        return r
    }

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
