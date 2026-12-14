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

    func playerSaleUntil(companyID: Int) -> Int? { PlayerDeals.playerListingUntil(state, companyID: companyID) }

    func companyListing(companyID: Int, ownerID: String, ownerName: String, profileCode: String, linkKey: String, askPrice: Double) -> PlayerDeals.CompanyListing? {
        PlayerDeals.listing(state, companyID: companyID, ownerID: ownerID, ownerName: ownerName, profileCode: profileCode, linkKey: linkKey, askPrice: askPrice, data: data)
    }

    func companyAskingValue(companyID: Int) -> Double {
        guard let l = unlistedSnapshot(companyID: companyID) else { return 0 }
        return PlayerDeals.value(l)
    }

    private func unlistedSnapshot(companyID: Int) -> PlayerDeals.CompanyListing? {
        guard let co = state.company(companyID) else { return nil }
        let rev: Double = (co.activity.year["rev"] ?? 0) > 0 ? co.activity.year["rev"]! : co.lastWeekRevenue * 52
        let l = PlayerDeals.CompanyListing(id: "C\(co.id)", ownerID: "me", ownerName: "", profileCode: "", linkKey: "", companyName: co.name, tradeID: co.type, cityID: co.cityID,
                                           countryCode: co.countryCode, size: co.size, yearlyRevenue: rev, yearlyProfit: Valuation.tradingProfit(co, week: state.week), staff: state.staff(of: co).count,
                                           reputation: co.reputation, weeksTrading: 0, askPrice: 0, expiresDay: 0)
        return PlayerDeals.withBalanceSheet(l, co, state: state, trades: data.catalog)
    }

    @discardableResult
    mutating func addPlayerSaleOffer(companyID: Int, buyer: CompanySale.PlayerBuyer, price: Double) -> Bool {
        guard price.isFinite, price > 0, let ceiling = playerOfferCeiling(companyID: companyID), price <= ceiling else { return false }
        var ok = false
        update { s, _, ctx in ok = CompanySale.addPlayerOffer(&s, companyID: companyID, buyer: buyer, price: price, context: ctx) }
        return ok
    }

    private func playerOfferCeiling(companyID: Int) -> Double? {
        guard let company = state.company(companyID) else { return nil }
        let catalog = MarketCatalog(state: state, data: data)
        let base = state.marketBusinessValue(state.businessBundle(companyID), catalog: catalog, countryCode: company.countryCode)
        let reference = state.referenceBand(.kind(.wholeBusiness), countryCode: company.countryCode, base: base, ageYears: 0).referencePrice
        let wholeCeiling = PriceBand.upperFactor * max(reference, CompanySale.estimatedValue(state, companyID: companyID, data: data))
        guard let listing = CompanySale.listing(state, companyID: companyID), listing.pct < 100 else { return wholeCeiling }
        return wholeCeiling * Double(listing.pct) / 100 * company.ownership / 100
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

    func playerCompanyBuyPlan(_ l: PlayerDeals.CompanyListing, price: Double) -> PlayerDeals.BuyPlan? { PlayerDeals.buyPlan(state, listing: l, price: price, data: data) }

    @discardableResult
    mutating func buyPlayerCompany(_ l: PlayerDeals.CompanyListing, price: Double, buyerLinkKeys: Set<String>) -> PlayerDeals.BuyResult {
        holdingBigPurchaseDuringGrace(refused: .notAllowed(GraceRules.bigPurchaseRefusal)) { engine in
            var r = PlayerDeals.BuyResult.notAllowed("")
            engine.update { s, d, ctx in r = PlayerDeals.buy(&s, listing: l, price: price, buyerLinkKeys: buyerLinkKeys, data: d, context: ctx) }
            return r
        }
    }
}
