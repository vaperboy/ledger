import Foundation
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket
import Events

public struct BusinessListingOffer: Equatable, Sendable {
    public var localListingID: Int
    public var companyID: Int
    public var companyKey: String
    public var name: String
    public var tradeID: String
    public var countryCode: String
    public var currency: String
    public var value: Double
    public var ask: Double
    public var share: Double
    public var ownership: Double
    public var days: Int
    public var snapshot: JSONValue
}

public struct ServerBusinessListing: Equatable, Sendable, Identifiable {
    public var id: String
    public var sellerName: String
    public var name: String
    public var tradeID: String
    public var countryCode: String
    public var currency: String
    public var value: Double
    public var ask: Double
    public var share: Double
    public var daysLeft: Int
    public var snapshot: JSONValue
    public var transferTaxRate: Double
    public var feeRate: Double

    public init(id: String, sellerName: String, name: String, tradeID: String, countryCode: String, currency: String, value: Double, ask: Double, share: Double,
                daysLeft: Int, snapshot: JSONValue, transferTaxRate: Double = 0.02, feeRate: Double = SaleFee.rate) {
        self.id = id
        self.sellerName = sellerName
        self.name = name
        self.tradeID = tradeID
        self.countryCode = countryCode
        self.currency = currency
        self.value = value
        self.ask = ask
        self.share = share
        self.daysLeft = daysLeft
        self.snapshot = snapshot
        self.transferTaxRate = transferTaxRate
        self.feeRate = feeRate
    }

    public var isWhole: Bool { share >= 0.9999 }
    public var sharePercent: Int { Int((share * 100).rounded()) }
}

struct ServerBusinessBook: Equatable, Sendable {
    static let firstLocalID = 900_000_000
    var listings: [ServerBusinessListing] = []
    var localIDs: [String: Int] = [:]
    var nextLocalID = ServerBusinessBook.firstLocalID

    mutating func localID(for serverID: String) -> Int {
        if let known = localIDs[serverID] { return known }
        let made = nextLocalID
        nextLocalID += 1
        localIDs[serverID] = made
        return made
    }
}

public struct BusinessSaleQuote: Equatable, Sendable {
    public var price: Double
    public var fee: Double
    public var feeRate: Double
    public var profit: Double
    public var capitalGainsTax: Double
    public var capitalGainsRate: Double
    public var youReceive: Double
    public var youKeepAfterTax: Double
    public var buyerTransferTax: Double
    public var buyerTransferTaxRate: Double
}

public extension GameEngine {
    static func companyKey(seed: Int, companyID: Int) -> String { "seed" + String(seed) + ".C" + String(companyID) }

    func businessListingsToPublish() -> [BusinessListingOffer] {
        let today = state.marketToday
        let currency = PlayerInventory.homeCurrency(state, data)
        let rows = Dictionary(uniqueKeysWithValues: myMarketListings().map { ($0.id, $0) })
        let world = state.marketWorld
        return world.market.listings.compactMap { listing -> BusinessListingOffer? in
            guard listing.seller == state.playerOwner, listing.isLive(on: today), listing.kind == .wholeBusiness || listing.kind == .businessShare,
                  BusinessHolds.record(state, listingID: listing.id) == nil,
                  let row = rows[listing.id], let companyID = listing.kind == .businessShare ? listing.bundle?.share?.companyID : world.businessListings[listing.id],
                  let company = state.company(companyID), company.status.isLive else { return nil }
            let whole = listing.kind == .wholeBusiness
            let share = whole ? 1 : Double(listing.bundle?.share?.percent ?? 0) / 100
            guard share > 0 else { return nil }
            return BusinessListingOffer(localListingID: listing.id, companyID: companyID, companyKey: Self.companyKey(seed: state.seed, companyID: companyID), name: company.name,
                                        tradeID: company.type, countryCode: company.countryCode, currency: currency, value: row.referencePrice, ask: listing.totalPrice,
                                        share: share, ownership: min(1, max(0, company.ownership / 100)), days: max(1, min(30, listing.expiresOnDay - today)),
                                        snapshot: businessSnapshot(companyID: companyID, share: share))
        }.sorted { $0.localListingID < $1.localListingID }
    }

    func directSaleProblem(companyID: Int) -> String? {
        guard let company = state.company(companyID), company.status.isLive else { return "That business is gone." }
        if let why = SaleListings.boardBlock(state, companyID: companyID) ?? SaleListings.contractBlock(state, companyID: companyID) { return why }
        if Shareholders.isBlocked(state, companyID: companyID) { return "The other owners block big moves for now." }
        if state.liveShareListing(companyID: companyID) != nil { return "A share of \(company.name) is for sale in Marketplace: withdraw that first." }
        if company.ownership < 99.99 { return "Other owners hold part of \(company.name). It cannot be sold whole." }
        return nil
    }

    func directSaleDraft(companyID: Int) -> BusinessListingOffer? {
        guard directSaleProblem(companyID: companyID) == nil, let company = state.company(companyID) else { return nil }
        let catalog = MarketCatalog(state: state, data: data)
        let currency = PlayerInventory.homeCurrency(state, data)
        let worth = state.marketBusinessValue(state.businessBundle(companyID), catalog: catalog, countryCode: company.countryCode)
        let value = CentRounding.cents(worth)
        return BusinessListingOffer(localListingID: 0, companyID: companyID, companyKey: Self.companyKey(seed: state.seed, companyID: companyID), name: company.name,
                                    tradeID: company.type, countryCode: company.countryCode, currency: currency, value: value, ask: value,
                                    share: 1, ownership: min(1, max(0, company.ownership / 100)), days: 1, snapshot: businessSnapshot(companyID: companyID, share: 1))
    }

    private func businessSnapshot(companyID: Int, share: Double) -> JSONValue {
        guard let co = state.company(companyID) else { return .null }
        let rev: Double = (co.activity.year["rev"] ?? 0) > 0 ? co.activity.year["rev"]! : co.lastWeekRevenue * 52
        var l = PlayerDeals.CompanyListing(id: "C\(co.id)", ownerID: "me", ownerName: "", profileCode: "", linkKey: "", companyName: co.name, tradeID: co.type, cityID: co.cityID,
                                           countryCode: co.countryCode, size: co.size, yearlyRevenue: rev, yearlyProfit: Valuation.tradingProfit(co, week: state.week),
                                           staff: state.staff(of: co).count, reputation: co.reputation, weeksTrading: max(0, state.week - (co.openedWeek ?? state.week)), askPrice: 0, expiresDay: 0)
        l = PlayerDeals.withBalanceSheet(l, co, state: state, trades: data.catalog)
        l.share = share
        return PlayerDeals.snapshot(l)
    }

    mutating func mirrorServerBusinesses(_ listings: [ServerBusinessListing]) {
        var book = businessBook
        let live = Set(listings.map(\.id))
        book.localIDs = book.localIDs.filter { live.contains($0.key) }
        for item in listings { _ = book.localID(for: item.id) }
        book.listings = listings.sorted { ($0.ask, $0.id) < ($1.ask, $1.id) }
        guard book != businessBook else { return }
        businessBook = book
        stateStamp = ReadMemo.nextStamp()
    }

    func serverBusinessListing(localID: Int) -> ServerBusinessListing? {
        guard let serverID = businessBook.localIDs.first(where: { $0.value == localID })?.key else { return nil }
        return businessBook.listings.first { $0.id == serverID }
    }

    func transferTax(of item: ServerBusinessListing) -> Double { CentRounding.cents(homePrice(of: item) * item.transferTaxRate) }

    func businessBuyProblem(_ item: ServerBusinessListing) -> String? {
        let price = homePrice(of: item)
        let total = price + transferTax(of: item)
        if total > state.cash + 0.005 { return MarketError.insufficientFunds(needed: total).refusalText }
        var grace = self
        let allowed: Bool = grace.holdingBigPurchaseDuringGrace(refused: false) { engine in
            engine.update { s, _, _ in Ledger.move(&s, -total, why: "Marketplace") }
            return true
        }
        if !allowed { return GraceRules.bigPurchaseRefusal }
        guard item.isWhole else { return nil }
        var trial = self
        var result: PlayerDeals.BuyResult = .notAllowed("This business cannot be taken over here.")
        let listing = remoteCompanyListing(item)
        trial.update { s, d, ctx in result = PlayerDeals.bookPurchase(&s, listing: listing, paid: price, data: d, context: ctx) }
        switch result {
        case .ok: return nil
        case .notEnoughCash: return MarketError.insufficientFunds(needed: total).refusalText
        case .notAllowed(let why): return why
        }
    }

    func homePrice(of item: ServerBusinessListing) -> Double {
        CentRounding.cents(item.ask * OnlineSettlements.rate(item.currency, state, data))
    }

    private func remoteCompanyListing(_ item: ServerBusinessListing) -> PlayerDeals.CompanyListing {
        PlayerDeals.listing(fromSnapshot: item.snapshot, id: item.id, ownerID: "", ownerName: item.sellerName, profileCode: "", linkKey: "", isFriend: false,
                            askPrice: homePrice(of: item), expiresDay: 0, currencyCode: item.currency)
    }

    internal func remoteBusinessRows(kind: ListingKind, countryCode: String?) -> [MarketListingRow] {
        businessBook.listings.filter { ($0.isWhole ? ListingKind.wholeBusiness : .businessShare) == kind && (countryCode == nil || $0.countryCode == countryCode) }
            .compactMap { remoteBusinessRow($0) }
    }

    internal func remoteBusinessRow(_ item: ServerBusinessListing) -> MarketListingRow? {
        guard let local = businessBook.localIDs[item.id] else { return nil }
        let fx = OnlineSettlements.rate(item.currency, state, data)
        let value = CentRounding.cents(item.value * fx)
        let price = homePrice(of: item)
        let title = item.isWhole ? item.name : "\(item.sharePercent)% of \(item.name)"
        return MarketListingRow(id: local, kind: item.isWhole ? .wholeBusiness : .businessShare, countryCode: item.countryCode, title: title, isMine: false, sellerName: item.sellerName,
                                sellerKind: .player, quantity: 1, unitPrice: price, totalPrice: price, referencePrice: value, lowestPrice: value * PriceBand.lowerFactor,
                                highestPrice: value * PriceBand.upperFactor, daysLeft: item.daysLeft, leaseTermMonths: nil, ageYears: 0, good: nil, unitName: "", assets: [],
                                deliveryDays: 0, shippingPerUnit: 0, businessCompanyID: nil, sharePercent: item.isWhole ? nil : item.sharePercent)
    }

    internal func remoteBusinessQuote(_ item: ServerBusinessListing, listingID: Int) -> MarketBuyQuote {
        let price = homePrice(of: item)
        let tax = transferTax(of: item)
        return MarketBuyQuote(listingID: listingID, quantity: 1, goodsPrice: price, shipping: 0, total: price + tax, deliveryDays: 0, isRent: false, refusal: businessBuyProblem(item),
                              transferTax: tax, transferTaxRate: item.transferTaxRate)
    }

    func businessSaleQuote(companyID: Int, percent: Int?, price: Double) -> BusinessSaleQuote? {
        guard let co = state.company(companyID) else { return nil }
        let fee = SaleFee.onSale(of: price)
        let received = CentRounding.cents(price - fee)
        let profit = BusinessSaleNotice.sellerGain(state, co, received: received, percent: percent.map(Double.init), data: data)
        let country = context.homeCountry(state)
        let gainsTax = CentRounding.cents(Taxes.capitalGainsTax(profit, in: country))
        let rate = BusinessHolds.transferTaxRate(state)
        return BusinessSaleQuote(price: price, fee: fee, feeRate: SaleFee.rate, profit: profit, capitalGainsTax: gainsTax, capitalGainsRate: country.capitalGainsTax, youReceive: received,
                                 youKeepAfterTax: received - gainsTax, buyerTransferTax: CentRounding.cents(price * rate), buyerTransferTaxRate: rate)
    }
}
