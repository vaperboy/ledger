import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func supplyOffers(companyID: Int) -> [SupplyOffers.Offer] { SupplyOffers.offers(state, buyer: companyID) }
    func supplyWants(companyID: Int) -> [SupplyOffers.Want] { SupplyOffers.wants(state, buyer: companyID) }

    func openSupplyOffer(companyID: Int, lineID: String, listingID: String) -> SupplyOffers.Offer? {
        SupplyOffers.offers(state, buyer: companyID).first { $0.isOpen && $0.lineID == lineID && $0.listingID == listingID }
    }

    @discardableResult
    mutating func sendSupplyOffer(id: String, companyID: Int, listing l: SupplyListing, units: Int, unitFactor: Double, weeks: Int) -> SettingResult {
        guard !l.stopped, !l.paused, l.stopsDay == nil, units >= l.minOrder, playerSupplyAllowed(companyID: companyID, listing: l) else {
            return .refused("They cannot supply that to this company.")
        }
        let offer = SupplyOffers.Offer(id: id, buyerID: companyID, lineID: l.lineID, listingID: l.id, supplierOwnerID: l.ownerID,
                                       supplierName: l.companyName.isEmpty ? l.ownerName : l.companyName, unitFactor: unitFactor, units: units, weeks: weeks)
        var why: String?
        update { s, _, _ in why = SupplyOffers.send(&s, offer: offer) }
        return why.map { SettingResult.refused($0) } ?? .applied
    }

    @discardableResult
    mutating func recordSupplyAnswer(id: String, status: SupplyOffers.Status, counter: SupplyOffers.Counter? = nil) -> SettingResult {
        var done = false
        update { s, _, _ in done = SupplyOffers.answer(&s, id: id, status: status, counter: counter) }
        return done ? .applied : .unchanged
    }

    @discardableResult
    mutating func acceptSupplyCounter(id: String) -> SupplyOffers.Offer? {
        var offer: SupplyOffers.Offer?
        update { s, _, _ in offer = SupplyOffers.acceptCounter(&s, id: id) }
        return offer
    }

    @discardableResult
    mutating func declineSupplyCounter(id: String) -> SettingResult {
        var done = false
        update { s, _, _ in done = SupplyOffers.declineCounter(&s, id: id) }
        return done ? .applied : .unchanged
    }

    @discardableResult
    mutating func signAcceptedSupplyOffer(offerID: String, contractID: String, listing l: SupplyListing, startDay: Int, weeklyMarketSpend: Double) -> Bool {
        guard let o = SupplyOffers.offers(state).first(where: { $0.id == offerID }), o.status == .accepted, o.listingID == l.id else { return false }
        let contract = SupplyContract(id: contractID, buyerCompanyID: o.buyerID, lineID: o.lineID, listingID: l.id, supplierOwnerID: o.supplierOwnerID, supplierName: o.supplierName,
                                      unitsPerWeek: o.units, startDay: startDay, unitFactor: o.unitFactor, endDay: startDay + o.weeks * 7)
        return signPlayerSupplier(contract: contract, listing: l, weeklyMarketSpend: weeklyMarketSpend)
    }

    @discardableResult
    mutating func postSupplyWant(id: String, companyID: Int, lineID: String, units: Int, weeks: Int) -> SettingResult {
        guard let co = state.company(companyID), let bd = data.catalog[co.type], SupplyCatalogue.lines(co, bd).contains(where: { $0.id == lineID && !$0.automatic }) else {
            return .refused("That company does not buy this.")
        }
        var why: String?
        update { s, _, _ in why = SupplyOffers.postWant(&s, want: SupplyOffers.Want(id: id, buyerID: companyID, lineID: lineID, units: units, weeks: weeks)) }
        return why.map { SettingResult.refused($0) } ?? .applied
    }

    @discardableResult
    mutating func withdrawSupplyWant(id: String) -> SettingResult {
        var done = false
        update { s, _, _ in done = SupplyOffers.withdrawWant(&s, id: id) }
        return done ? .applied : .unchanged
    }
}
