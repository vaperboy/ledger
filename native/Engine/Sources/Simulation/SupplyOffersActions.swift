import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func supplyOffers(companyID: Int) -> [SupplyOffers.Offer] { SupplyOffers.offers(state, buyer: companyID) }

    func openSupplyOffer(companyID: Int, lineID: String, listingID: String) -> SupplyOffers.Offer? {
        SupplyOffers.offers(state, buyer: companyID).first { $0.isOpen && $0.lineID == lineID && $0.listingID == listingID }
    }

    func supplyOrderUnits(companyID: Int, lineID: String, generosity: SupplyGenerosity) -> Int {
        generosity.units(need: playerSupplyNeed(companyID: companyID, lineID: lineID))
    }

    @discardableResult
    mutating func sendSupplyOffer(id: String, companyID: Int, listing l: SupplyListing, generosity: SupplyGenerosity) -> SettingResult {
        let units = max(l.minOrder, supplyOrderUnits(companyID: companyID, lineID: l.lineID, generosity: generosity))
        guard !l.stopped, !l.paused, l.stopsDay == nil, playerSupplyAllowed(companyID: companyID, listing: l) else {
            return .refused("They cannot supply that to this company.")
        }
        let offer = SupplyOffers.Offer(id: id, buyerID: companyID, lineID: l.lineID, listingID: l.id, supplierOwnerID: l.ownerID,
                                       supplierName: l.companyName.isEmpty ? l.ownerName : l.companyName, generosity: generosity, units: units)
        var why: String?
        update { s, _, _ in why = SupplyOffers.send(&s, offer: offer) }
        return why.map { SettingResult.refused($0) } ?? .applied
    }

    @discardableResult
    mutating func recordSupplyAnswer(id: String, status: SupplyOffers.Status) -> SettingResult {
        var done = false
        update { s, _, _ in done = SupplyOffers.answer(&s, id: id, status: status) }
        return done ? .applied : .unchanged
    }

    @discardableResult
    mutating func signAcceptedSupplyOffer(offerID: String, contractID: String, listing l: SupplyListing, startDay: Int, weeklyMarketSpend: Double) -> Bool {
        guard let o = SupplyOffers.offers(state).first(where: { $0.id == offerID }), o.status == .accepted, o.listingID == l.id else { return false }
        let contract = SupplyContract(id: contractID, buyerCompanyID: o.buyerID, lineID: o.lineID, listingID: l.id, supplierOwnerID: o.supplierOwnerID, supplierName: o.supplierName,
                                      unitsPerWeek: max(l.minOrder, supplyOrderUnits(companyID: o.buyerID, lineID: o.lineID, generosity: o.generosity)), startDay: startDay,
                                      unitFactor: l.unitFactor, generosity: o.generosity)
        return signPlayerSupplier(contract: contract, listing: l, weeklyMarketSpend: weeklyMarketSpend)
    }

    @discardableResult
    mutating func followSupplierPrices(_ listings: [SupplyListing]) -> Int {
        var n = 0
        update { s, _, _ in n = PlayerSupply.reprice(&s, listings: listings) }
        return n
    }

    @discardableResult
    mutating func setSupplyGenerosity(companyID: Int, lineID: String, generosity: SupplyGenerosity) -> SettingResult {
        var done = false
        update { s, _, _ in done = PlayerSupply.setGenerosity(&s, buyer: companyID, line: lineID, generosity) }
        return done ? .applied : .unchanged
    }
}
