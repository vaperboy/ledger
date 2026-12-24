import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct BankPaymentDetails: Equatable, Sendable {
    public var holder: String
    public var accountName: String
    public var accountNumber: String
    public var bankName: String

    public init(holder: String, accountName: String, accountNumber: String, bankName: String) {
        self.holder = holder
        self.accountName = accountName
        self.accountNumber = accountNumber
        self.bankName = bankName
    }
}

public struct InsuranceOutcome: Equatable, Sendable {
    public var result: CoverResult
    public var number: String
    public var startText: String
    public var yearlyCost: Double
}

public extension GameEngine {

    func placeOffers() -> [PlaceMarket.Offer] { state.premisesOffers(data: data) }
    func placeDirectory() -> [PlaceMarket.Offer] { state.premisesDirectory(data: data) }
    func placeCandidates(for offer: PlaceMarket.Offer, another: Bool = false) -> [PlaceMarket.Candidate] { state.premisesCandidates(offer: offer, data: data, another: another) }
    func rentedPlaces() -> [PlaceMarket.Rented] { PlaceMarket.rented(state, data: data) }

    @discardableResult
    mutating func takePlace(companyID: Int, offer: PlaceMarket.Offer, buy: Bool, receiptCompanyID: Int, another: Bool = false) -> PlaceMarket.RentOutcome {
        if another && !canOpenLocations { return PlaceMarket.RentOutcome(result: .bad, reference: "") }
        var r = PlaceMarket.RentOutcome(result: .bad, reference: "")
        update { s, d, _ in r = s.takePremises(companyID: companyID, offer: offer, buy: buy, receiptCompanyID: receiptCompanyID, data: d, another: another) }
        return r
    }

    @discardableResult
    mutating func reassignPlace(from: Int, to: Int) -> PlaceMarket.MoveResult {
        var r = PlaceMarket.MoveResult.notPossible
        update { s, d, _ in r = PlaceMarket.reassign(&s, from: from, to: to, data: d) }
        return r
    }

    func placeTargets(from companyID: Int) -> [PlaceMarket.Candidate] { PlaceMarket.targets(state, from: companyID, data: data) }

    func receipts(companyID: Int) -> [Receipts.Row] { state.company(companyID).map { Receipts.rows($0) } ?? [] }

    @discardableResult
    mutating func buyInsurance(companyID: Int, product: String, level: CoverLevel = .full, receiptCompanyID: Int) -> InsuranceOutcome {
        var out = InsuranceOutcome(result: .unknown, number: "", startText: "", yearlyCost: 0)
        guard let cover = coverageOverview(companyID: companyID), let row = cover.policies.first(where: { $0.id == product }), !row.isOn,
              let kind = CoverKind(rawValue: product) else { return out }
        let rate = marketing.coverRate(kind)
        let yearly = (row.options.first { $0.level == level }?.weeklyPremium ?? row.weeklyPremium) * 52
        out.yearlyCost = yearly
        update { s, d, _ in
            out.result = Cover.buy(&s, companyID: companyID, kind, level: level, rate: rate, data: d)
            guard out.result == .done, let ci = s.companyIndex(companyID) else { return }
            let co = s.companies[ci]
            out.number = Advisers.policyRecord(co, product: product)?.number ?? ""
            out.startText = GameCalendar.dateString(week: s.week, dayOffset: s.day)
            Receipts.add(&s, receiptCompanyID: receiptCompanyID, number: out.number, kind: "policy", title: row.name + " policy",
                         detail: co.name + " \u{00B7} paid weekly from your account", amount: yearly, payer: co.name)
        }
        return out
    }

    func policyRecord(companyID: Int, product: String) -> (number: String, startText: String)? {
        guard let co = state.company(companyID), let r = Advisers.policyRecord(co, product: product) else { return nil }
        return (r.number, GameCalendar.dateString(week: r.week, dayOffset: r.day))
    }
}
