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

    /// What a franchisor sees when this player applies. Money is in base units, as listings are, so any currency reads it the same way;
    /// skill follows the standing of the player's open companies and experience the years played. Age is not tracked for players.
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

    func playerSaleUntil(companyID: Int) -> Int? { PlayerDeals.playerListingUntil(state, companyID: companyID) }

    @discardableResult
    mutating func startSaleToPlayers(companyID: Int, days: Int) -> Bool {
        var ok = false
        update { s, _, _ in ok = CompanySale.startPlayerListing(&s, companyID: companyID, days: days) }
        return ok
    }

    mutating func stopSaleToPlayers(companyID: Int) { update { s, _, _ in PlayerDeals.hideFromPlayers(&s, companyID: companyID) } }

    func companyListing(companyID: Int, ownerID: String, ownerName: String, profileCode: String, linkKey: String, askPrice: Double) -> PlayerDeals.CompanyListing? {
        PlayerDeals.listing(state, companyID: companyID, ownerID: ownerID, ownerName: ownerName, profileCode: profileCode, linkKey: linkKey, askPrice: askPrice, data: data)
    }

    func companyAskingValue(companyID: Int) -> Double {
        guard let l = unlistedSnapshot(companyID: companyID) else { return 0 }
        return PlayerDeals.value(l)
    }

    private func unlistedSnapshot(companyID: Int) -> PlayerDeals.CompanyListing? {
        guard let co = state.company(companyID) else { return nil }
        let rev: Double = (co.books.year["rev"] ?? 0) > 0 ? co.books.year["rev"]! : co.lastWeekRevenue * 52
        let l = PlayerDeals.CompanyListing(id: "C\(co.id)", ownerID: "me", ownerName: "", profileCode: "", linkKey: "", companyName: co.name, tradeID: co.type, cityID: co.cityID,
                                           countryCode: co.countryCode, size: co.size, yearlyRevenue: rev, yearlyProfit: CompanyFigures.yearlyProfitEstimate(co, currentWeek: state.week), staff: co.staff.count,
                                           reputation: co.reputation, weeksTrading: 0, askPrice: 0, expiresDay: 0)
        return PlayerDeals.withBalanceSheet(l, co, state: state)
    }

    @discardableResult
    mutating func addPlayerSaleOffer(companyID: Int, buyer: CompanySale.PlayerBuyer, price: Double) -> Bool {
        var ok = false
        update { s, _, ctx in ok = CompanySale.addPlayerOffer(&s, companyID: companyID, buyer: buyer, price: price, context: ctx) }
        return ok
    }

    /// Cash the player can spend, which the server compares with the price of a company offer.
    var liquidCash: Double { Payments.liquid(state) }

    /// Purchases the game could not book, by the server's offer id, waiting for the server to undo them.
    var failedCompanyPurchases: [String] { (state.rest["online"] ?? .null)["failedBuys"].array.map { (v: JSONValue) -> String in v.string }.filter { !$0.isEmpty } }

    mutating func clearFailedCompanyPurchase(_ offerID: String) {
        update { s, _, _ in
            var online: JSONValue = s.rest["online"] ?? .null
            online["failedBuys"] = .array(online["failedBuys"].array.filter { $0.string != offerID })
            s.rest["online"] = online
        }
    }

    /// What one unit of a currency is worth in game money, for prices the server holds in a currency.
    func settlementRate(_ currency: String) -> Double { OnlineSettlements.rate(currency, state, data) }

    /// The server sold this company and its game has not let it go yet; the price comes separately as a settlement.
    @discardableResult
    mutating func releaseSoldCompany(companyID: Int) -> Bool {
        var ok = false
        update { s, d, ctx in ok = CompanySale.completeServerSale(&s, companyID: companyID, price: 0, buyer: "another player", data: d, context: ctx) }
        return ok
    }

    func playerCompanyBuyPlan(_ l: PlayerDeals.CompanyListing, price: Double) -> PlayerDeals.BuyPlan? { PlayerDeals.buyPlan(state, listing: l, price: price, data: data) }

    @discardableResult
    mutating func buyPlayerCompany(_ l: PlayerDeals.CompanyListing, price: Double, buyerLinkKeys: Set<String>) -> PlayerDeals.BuyResult {
        var r = PlayerDeals.BuyResult.notAllowed("")
        update { s, d, ctx in r = PlayerDeals.buy(&s, listing: l, price: price, buyerLinkKeys: buyerLinkKeys, data: d, context: ctx) }
        return r
    }
}
