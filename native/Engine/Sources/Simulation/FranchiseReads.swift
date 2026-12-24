import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Employees

public struct FranchiseOutlook: Equatable, Sendable {
    public var yes: Bool
    public var cashShort: Bool
    public var paysNow: Double
    public var reading: Franchising.TalkReading
}

public extension GameEngine {
    func franchiseJoinFee(companyID: Int, feeFactor: Double) -> Double {
        guard let co = state.company(companyID) else { return 0 }
        return co.value("fr")["fee"].double * feeFactor * BrandValues.feeFactor(BrandValues.company(state, co).score)
    }

    func franchiseOutlook(companyID: Int, applicantID: Int, terms: Franchising.TalkTerms) -> FranchiseOutlook? {
        guard let co = state.company(companyID), let a = Franchising.applicants(co).first(where: { $0.id == applicantID }) else { return nil }
        let answer = Franchising.talkAnswer(state, company: co, applicant: a, terms: terms, data: data, context: context)
        let sums = Franchising.talkSums(state, company: co, applicant: a, terms: terms, data: data)
        let margin = Franchising.talkMargin(state, company: co, applicant: a, terms: terms, data: data, context: context)
        let rounds = Franchising.patienceDots(for: a.personality) - a.patience
        let bias = Double(FaceCatalog.stableHash("talk-\(a.id)-\(a.name)") % 2001) / 1000 - 1
        return FranchiseOutlook(yes: answer.ok, cashShort: state.cash < sums.youPutIn,
                                paysNow: franchiseJoinFee(companyID: companyID, feeFactor: terms.feeFactor),
                                reading: Franchising.talkReading(margin: margin, rounds: rounds, bias: bias))
    }

    func franchiseUnitIncome(companyID: Int, unitID: Int) -> Double {
        let f = franchiseSystem(companyID: companyID)
        guard let u = f["units"].array.first(where: { $0["id"].int == unitID }) else { return 0 }
        let royalty = u["roy"].isNull ? f["roy"].double : u["roy"].double
        let support = u["supp"].isNull ? f["supp"].int : u["supp"].int
        let share = u["share"].isNull ? f["share"].double : u["share"].double
        let shares = support == 2 || (u["share"].double > 0 && support > 0)
        return u["rev"].double * royalty + (shares ? u["prof"].double * share : 0)
    }

    func franchiseApplicantFace(companyID: Int, applicantID: Int) -> String? {
        guard let co = state.company(companyID), let a = Franchising.applicants(co).first(where: { $0.id == applicantID }), !a.isPlayer else { return nil }
        return FaceBook.portrait(id: a.id, name: a.name, age: a.age, countryCode: co.countryCode, state: state)?.string
    }

    @discardableResult
    mutating func declineFranchiseApplicant(companyID: Int, applicantID: Int) -> Bool {
        var ok = false
        update { s, _, _ in ok = Franchising.decline(&s, companyID: companyID, applicantID: applicantID) }
        return ok
    }

    func abroadNameCarried(companyID: Int) -> Double {
        state.company(companyID).map { Abroad.carriedAwareness($0) } ?? 0
    }
}
