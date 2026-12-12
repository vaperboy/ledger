import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public extension GameEngine {

    mutating func askBuyer(companyID: Int, offerID: Int, question: String) { update { s, _, _ in CompanySale.talkAsk(&s, companyID: companyID, offerID: offerID, question: question) } }
    @discardableResult
    mutating func counterBuyer(companyID: Int, offerID: Int, price: Double) -> CompanySale.TalkResult {
        var r = CompanySale.TalkResult.unchanged
        update { s, _, _ in r = CompanySale.talkCounter(&s, companyID: companyID, offerID: offerID, price: price) }
        return r
    }

    var founderRecord: Funding.Record { Funding.record(state) }
    @discardableResult
    mutating func declineSaleOffer(companyID: Int, offerID: Int) -> SettingResult {
        applySetting(probe: { s in .object(["offers": .number(Double(CompanySale.listing(s, companyID: companyID)?.offers.count ?? -1))]) }) { s, _, _ in CompanySale.decline(&s, companyID: companyID, offerID: offerID) }
    }
    func isListed(companyID: Int) -> Bool { PublicRules.isListed(state, companyID: companyID) }

    func owners(companyID: Int) -> [Shareholders.Holder] { Shareholders.holders(state, companyID: companyID) }
    func ownersPower(companyID: Int) -> (kind: Shareholders.Power, text: String)? { state.company(companyID).map { Shareholders.power($0) } }
    func dividendPolicy(companyID: Int) -> String { state.company(companyID).map { Shareholders.policy($0) } ?? "none" }
    func lastDividendDecision(companyID: Int) -> (week: Int, paid: Double, profit: Double)? {
        guard let d = state.company(companyID)?.value("dq27"), !d.isNull else { return nil }
        return (d["w"].int, d["paid"].double, d["pr"].double)
    }
    @discardableResult
    mutating func setDividendPolicy(companyID: Int, policy: String) -> SettingResult {
        applySetting(refuse: { s in
            if s.company(companyID) == nil { return "That company no longer exists." }
            if let why = JointVenture.payoutBlock(s, companyID: companyID) { return why }
            return Shareholders.policies.contains(policy) ? nil : "That is not a dividend policy."
        }, probe: { $0.company(companyID)?.value("dp27") ?? .null }) { s, _, _ in Shareholders.setPolicy(&s, companyID: companyID, policy: policy) }
    }
    func buyBackPrice(companyID: Int, holder: String) -> Double? { Shareholders.buyBackPrice(state, companyID: companyID, holder: holder, data: data) }
    @discardableResult
    mutating func buyBackStake(companyID: Int, holder: String) -> Bool { var ok = false; update { s, d, _ in ok = Shareholders.buyBack(&s, companyID: companyID, holder: holder, data: d) }; return ok }

    @discardableResult
    mutating func acceptBuyerOffer(companyID: Int, offerID: Int) -> Double? {
        var r: Double?
        update { s, d, c in r = CompanySale.accept(&s, companyID: companyID, offerID: offerID, data: d, context: c) }
        return r
    }

    func capTable(companyID: Int) -> CapTable.Table? { state.company(companyID).map { CapTable.table($0) } }
    var privateEquityOffersOnTable: [PrivateEquity.Offer] { PrivateEquity.offersOnTable(state) }

    mutating func privateEquityOffers() -> [PrivateEquity.Offer] { var out: [PrivateEquity.Offer] = []; update { s, _, c in out = PrivateEquity.offers(&s, context: c) }; return out }
    var privateEquityFunds: [PrivateEquity.Fund] { PrivateEquity.funds(state) }
    func secondaryPrice(fundID: Int) -> Double { PrivateEquity.secondaryPrice(state, fundID: fundID) }
    func secondaryDiscount(fundID: Int) -> Double { PrivateEquity.secondaryDiscount(state, fundID: fundID) }
    @discardableResult
    mutating func commitToFund(offerID: String, amount: Double) -> PrivateEquity.CommitResult {
        var r = PrivateEquity.CommitResult.gone
        update { s, d, c in r = PrivateEquity.commit(&s, offerID: offerID, amount: amount, data: d, context: c) }
        return r
    }
    @discardableResult
    mutating func sellFundStake(fundID: Int) -> Double? { var r: Double?; update { s, _, _ in r = PrivateEquity.sellStake(&s, fundID: fundID) }; return r }

    var bigMeetingOffer: BigMeeting.Offer? { BigMeeting.offer(state) }
    var bigMeetingStakes: [BigMeeting.Stake] { BigMeeting.stakes(state) }
    func bigMeetingFinancing(price: Double) -> (own: Double, borrow: Double) { BigMeeting.financing(state, price: price, context: context) }
    func bigMeetingRatesWarning() -> Bool { BigMeeting.offer(state).map { BigMeeting.ratesWarning(state, $0) } ?? false }
    @discardableResult
    mutating func acceptBigMeetingOffer() -> BigMeeting.AcceptResult { var r = BigMeeting.AcceptResult.noOffer; update { s, _, c in r = BigMeeting.accept(&s, context: c) }; return r }
    @discardableResult
    mutating func counterBigMeetingOffer() -> Bool? { var r: Bool?; update { s, _, _ in r = BigMeeting.counter(&s) }; return r }
    @discardableResult
    mutating func walkAwayFromBigMeeting() -> SettingResult {
        applySetting(probe: { $0.rest[StateKey.bigOffer] ?? .null }) { s, _, _ in BigMeeting.walkAway(&s) }
    }
    var groupStakes: [GroupDeals.Stake] { GroupDeals.stakes(state) }
}
