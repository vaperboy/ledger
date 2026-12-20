import PlayerMarket
import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public extension GameEngine {

    func franchiseApplicationsOpen(companyID: Int) -> Bool { PlayerDeals.isOpenToPlayers(state, companyID: companyID) }

    @discardableResult
    mutating func setFranchiseApplications(companyID: Int, open: Bool) -> Bool {
        var ok = false
        update { s, _, _ in ok = PlayerDeals.setFranchiseApplications(&s, companyID: companyID, open: open) }
        return ok
    }

    @discardableResult
    mutating func setFranchiseTerms(companyID: Int, royalty: Double, support: Int) -> Bool {
        var ok = false
        update { s, _, _ in ok = PlayerDeals.setFranchiseTerms(&s, companyID: companyID, royalty: royalty, support: support) }
        return ok
    }

    @discardableResult
    mutating func addFranchiseApplicant(companyID: Int, applicant: PlayerDeals.PlayerApplicant) -> Bool {
        var ok = false
        update { s, _, _ in ok = PlayerDeals.addPlayerApplicant(&s, companyID: companyID, applicant: applicant) }
        return ok
    }

    func franchiseApplicantFigures() -> PlayerDeals.PlayerApplicant {
        let ref: Double = max(0.0001, homeCurrency.scaledPrice(100_000) / 100_000)
        let open = state.companies.filter { $0.status.isLive }
        let standing: Double = open.isEmpty ? 40 : open.reduce(0.0) { $0 + $1.reputation } / Double(open.count)
        return PlayerDeals.PlayerApplicant(name: state.player.name, profileCode: "", cityID: "", capital: max(1, (Payments.liquid(state) / ref).rounded()),
                                           skill: min(95, max(20, 35 + standing * 0.5)), experience: min(60, max(0, state.week / 52)), age: 30)
    }

    @discardableResult
    mutating func answerPlayerFranchiseApplication(brandID: String, answer: PlayerDeals.FranchiseAnswer) -> Bool {
        var ok = false
        update { s, _, _ in ok = PlayerDeals.answerApplication(&s, brandID: brandID, answer: answer) }
        return ok
    }

    func franchiseListing(companyID: Int, ownerID: String, ownerName: String, profileCode: String, linkKey: String) -> PlayerDeals.FranchiseListing? {
        PlayerDeals.franchiseListing(state, companyID: companyID, ownerID: ownerID, ownerName: ownerName, profileCode: profileCode, linkKey: linkKey, data: data)
    }

    @discardableResult
    mutating func importPlayerFranchise(_ l: PlayerDeals.FranchiseListing) -> String? {
        guard FranchiseBrands.isFranchisable(l.tradeID), l.applicationsOpen else { return nil }
        update { s, _, _ in FranchiseBrands.importPlayerBrand(&s, listing: l) }
        return "P:" + l.id
    }

    var liquidCash: Double { Payments.liquid(state) }

    var failedCompanyPurchases: [String] { (state.rest[StateKey.onlineSettlements] ?? .null)["failedBuys"].array.map { (v: JSONValue) -> String in v.string }.filter { !$0.isEmpty } }

    mutating func clearFailedCompanyPurchase(_ offerID: String) {
        update { s, _, _ in
            var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
            online["failedBuys"] = .array(online["failedBuys"].array.filter { $0.string != offerID })
            s.rest[StateKey.onlineSettlements] = online
        }
    }

    func settlementRate(_ currency: String) -> Double { OnlineSettlements.rate(currency, state, data) }

    @discardableResult
    mutating func releaseSoldCompany(companyID: Int) -> Bool {
        var ok = false
        update { s, d, ctx in ok = CompanySale.completeServerSale(&s, companyID: companyID, price: 0, buyer: "another player", data: d, context: ctx) }
        return ok
    }
}
