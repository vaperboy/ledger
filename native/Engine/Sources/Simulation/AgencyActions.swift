import Foundation
import GameCore
import Countries
import Businesses

public extension GameEngine {
    func agencyBudgets(companyID: Int) -> [Double] { Agencies.budgets(state, companyID: companyID, data: data) }

    func agencyOffers(companyID: Int, brief: Agencies.Brief) -> [Agencies.Offer] {
        Agencies.offers(state, companyID: companyID, brief: brief, data: data, tables: marketing)
    }

    func agencyCampaign(companyID: Int) -> Agencies.Campaign? { state.company(companyID).flatMap { Agencies.campaign($0) } }

    func runningMarketing(companyID: Int) -> [(channel: MarketingChannel, weekly: Double)] {
        guard let co = state.company(companyID) else { return [] }
        let country = World(state: state, data: data).country(co)
        return Agencies.running(co).compactMap { row in
            marketing.channels[row.channel].map { (channel: $0.offered(in: country) ?? $0, weekly: row.weekly) }
        }
    }

    @discardableResult
    mutating func launchCampaign(companyID: Int, brief: Agencies.Brief, offer: Agencies.Offer) -> ActionResult {
        var result = ActionResult.done
        update { s, _, _ in
            if let why = Agencies.launch(&s, companyID: companyID, brief: brief, offer: offer) { result = .refused(why) }
        }
        markOwnerAction(companyID)
        return result
    }

    mutating func stopCampaign(companyID: Int) {
        update { s, _, _ in Agencies.stop(&s, companyID: companyID) }
        markOwnerAction(companyID)
    }

    @discardableResult
    mutating func extendCampaign(companyID: Int) -> Bool {
        var ok = false
        update { s, _, _ in ok = Agencies.extend(&s, companyID: companyID) }
        markOwnerAction(companyID)
        return ok
    }
}
