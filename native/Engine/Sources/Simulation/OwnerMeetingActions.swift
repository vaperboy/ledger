import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public extension GameEngine {
    func ownerCounterparts(companyID: Int) -> [OwnerMeetings.Counterpart] { OwnerMeetings.counterparts(state, companyID: companyID) }
    func ownerTopics(companyID: Int, personID: Int) -> [OwnerMeetings.Topic] { OwnerMeetings.topics(state, companyID: companyID, personID: personID) }
    func ownerScene(companyID: Int, personID: Int, topic: String) -> OwnerMeetings.Scene? { OwnerMeetings.scene(state, companyID: companyID, personID: personID, topic: topic, data: data) }
    @discardableResult
    mutating func ownerChoose(companyID: Int, personID: Int, topic: String, choice: String) -> OwnerMeetings.Outcome? {
        var r: OwnerMeetings.Outcome?; let m = marketing
        update { s, d, _ in r = OwnerMeetings.choose(&s, companyID: companyID, personID: personID, topic: topic, choice: choice, data: d, marketing: m) }
        return r
    }
    func companyDirective(companyID: Int) -> String? { state.company(companyID).flatMap { OwnerMeetings.directive($0) } }
    func ceoVote(companyID: Int) -> ManagerModel.BoardVote { ManagerModel.boardVote(state, kind: "ceo", companyID: companyID, advisory: true) }
    @discardableResult
    mutating func proposeCEOChange(companyID: Int) -> ManagerModel.CEOChange {
        var r = ManagerModel.CEOChange.refused("There is nobody to replace.")
        update { s, d, _ in r = ManagerModel.proposeCEOChange(&s, companyID: companyID, data: d) }
        return r
    }
}

public extension GameEngine {
    func maximumDividend(companyID: Int) -> Double { state.company(companyID).map { JointVenture.payoutRoom(state, $0, context) } ?? 0 }
    func publicQuote(companyID: Int, percent: Int) -> CompanySale.PublicQuote? {
        guard var q = CompanySale.publicQuote(state, companyID: companyID, pct: percent, data: data, context: context) else { return nil }
        if q.problem == nil, isListedInMarketplace(companyID: companyID) { q.problem = "It is for sale in Marketplace: withdraw that first." }
        return q
    }
    func isListedInMarketplace(companyID: Int) -> Bool { state.businessListingsLive.contains { $0.companyID == companyID } || state.liveShareListing(companyID: companyID) != nil }
    @discardableResult
    mutating func goPublic(companyID: Int, percent: Int) -> CompanySale.StartResult {
        var r = CompanySale.StartResult.refused("Not possible.")
        if isListedInMarketplace(companyID: companyID) { return .refused("It is for sale in Marketplace: withdraw that first.") }
        update { s, d, c in r = CompanySale.goPublic(&s, companyID: companyID, pct: percent, data: d, context: c) }
        return r
    }
}
