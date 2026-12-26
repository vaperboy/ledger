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
    public var ask: Double
    public var share: Double
    public var ownership: Double
    public var days: Int
    public var snapshot: JSONValue
    public var package: JSONValue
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
    public var worth: CompanyWorthParts
    public var bidCount: Int
    public var myBid: ServerBid?

    public init(id: String, sellerName: String, name: String, tradeID: String, countryCode: String, currency: String, value: Double, ask: Double, share: Double,
                daysLeft: Int, snapshot: JSONValue, transferTaxRate: Double = 0.02, feeRate: Double = SaleFee.rate,
                worth: CompanyWorthParts = CompanyWorthParts(earnings: 0, assets: 0, debts: 0), bidCount: Int = 0, myBid: ServerBid? = nil) {
        self.worth = worth
        self.bidCount = bidCount
        self.myBid = myBid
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

    public static let lowestShare = 0.5
    public static let highestShare = 1.5
    public var isWhole: Bool { share >= 0.9999 }
    public var sharePercent: Int { Int(saturating: (share * 100).rounded()) }
}

public struct ServerBid: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var level: Int
    public var price: Double
    public var daysLeft: Int
    public var keepsTeam: Bool
    public var counter: Double
    public var counterKeepsTeam: Bool
    public var roundsLeft: Int

    public init(id: String, name: String = "", level: Int = 0, price: Double, daysLeft: Int = 0, keepsTeam: Bool = false, counter: Double = 0,
                counterKeepsTeam: Bool = false, roundsLeft: Int = 0) {
        self.keepsTeam = keepsTeam
        self.counter = counter
        self.counterKeepsTeam = counterKeepsTeam
        self.roundsLeft = roundsLeft
        self.id = id
        self.name = name
        self.level = level
        self.price = price
        self.daysLeft = daysLeft
    }
}

public struct ServerMyListing: Equatable, Sendable, Identifiable {
    public var id: String
    public var key: String
    public var status: String
    public var share: Double
    public var name: String
    public var tradeID: String
    public var ask: Double
    public var soldFor: Double
    public var worth: CompanyWorthParts
    public var value: Double
    public var transferTaxRate: Double
    public var feeRate: Double
    public var bids: [ServerBid]

    public init(id: String = "", key: String, status: String, share: Double = 1, name: String = "", tradeID: String = "", ask: Double = 0, soldFor: Double = 0,
                worth: CompanyWorthParts = CompanyWorthParts(earnings: 0, assets: 0, debts: 0), value: Double = 0, transferTaxRate: Double = 0.02,
                feeRate: Double = SaleFee.rate, bids: [ServerBid] = []) {
        self.id = id
        self.key = key
        self.status = status
        self.share = share
        self.name = name
        self.tradeID = tradeID
        self.ask = ask
        self.soldFor = soldFor
        self.worth = worth
        self.value = value
        self.transferTaxRate = transferTaxRate
        self.feeRate = feeRate
        self.bids = bids
    }
}

struct ServerBusinessBook: Equatable, Sendable {
    static let firstLocalID = 900_000_000
    var listings: [ServerBusinessListing] = []
    var mine: [ServerMyListing] = []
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
        let world = state.marketWorld
        return world.market.listings.compactMap { listing -> BusinessListingOffer? in
            guard listing.seller == state.playerOwner, listing.isLive(on: today), listing.kind == .wholeBusiness || listing.kind == .businessShare,
                  BusinessHolds.record(state, listingID: listing.id) == nil,
                  let companyID = listing.kind == .businessShare ? listing.bundle?.share?.companyID : world.businessListings[listing.id],
                  let company = state.company(companyID), company.status.isLive else { return nil }
            let whole = listing.kind == .wholeBusiness
            let share = whole ? 1 : Double(listing.bundle?.share?.percent ?? 0) / 100
            guard share > 0, let package = CompanyPackage.export(state, companyID: companyID, data: data) else { return nil }
            return BusinessListingOffer(localListingID: listing.id, companyID: companyID, companyKey: Self.companyKey(seed: state.seed, companyID: companyID), name: company.name,
                                        tradeID: company.type, countryCode: company.countryCode, currency: currency, ask: listing.totalPrice,
                                        share: share, ownership: min(1, max(0, company.ownership / 100)), days: max(1, min(30, listing.expiresOnDay - today)),
                                        snapshot: businessSnapshot(companyID: companyID, share: share),
                                        package: whole ? package : .null)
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
        guard directSaleProblem(companyID: companyID) == nil, let company = state.company(companyID),
              let package = CompanyPackage.export(state, companyID: companyID, data: data), let worth = companyWorth(companyID: companyID), worth.value > 0 else { return nil }
        return BusinessListingOffer(localListingID: 0, companyID: companyID, companyKey: Self.companyKey(seed: state.seed, companyID: companyID), name: company.name,
                                    tradeID: company.type, countryCode: company.countryCode, currency: PlayerInventory.homeCurrency(state, data), ask: worth.value,
                                    share: 1, ownership: min(1, max(0, company.ownership / 100)), days: 1, snapshot: businessSnapshot(companyID: companyID, share: 1), package: package)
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

    func businessBidProblem(_ item: ServerBusinessListing, price: Double) -> String? {
        let low = CentRounding.cents(item.value * ServerBusinessListing.lowestShare)
        let high = CentRounding.cents(item.value * ServerBusinessListing.highestShare)
        if price < low - 0.005 || price > high + 0.005 { return "Offer between \(homeCurrency.amount(low)) and \(homeCurrency.amount(high))." }
        let total = price + CentRounding.cents(price * item.transferTaxRate)
        let held = item.myBid.map { $0.price + CentRounding.cents($0.price * item.transferTaxRate) } ?? 0
        if total > state.cash + held + 0.005 { return MarketError.insufficientFunds(needed: total).refusalText }
        var grace = self
        let allowed: Bool = grace.holdingBigPurchaseDuringGrace(refused: false) { engine in
            engine.update { s, _, _ in Ledger.move(&s, -max(0, total - held), why: "Marketplace") }
            return true
        }
        return allowed ? nil : GraceRules.bigPurchaseRefusal
    }

    func teamPromiseDays(personID: Int) -> Int { Dismissal.promisedDays(state, personID: personID) }

    func windUpRefusal(companyID: Int) -> String? { Dismissal.closingRefusal(state, companyID: companyID) }

    func teamPromiseRefusal(personID: Int) -> String? { Dismissal.promiseRefusal(state, personID: personID) }

    func companyWorth(companyID: Int) -> CompanyWorthParts? {
        CompanyPackage.worth(state, companyID: companyID, data: data)
    }

    func companyID(forListingKey key: String) -> Int? {
        BusinessHolds.companyID(anyStatusKey: key, state)
    }

    func serverListing(_ id: String) -> ServerBusinessListing? { businessBook.listings.first { $0.id == id } }

    func serverListing(forLocal listingID: Int) -> ServerBusinessListing? { serverBusinessListing(localID: listingID) }

    var myServerListings: [ServerMyListing] { businessBook.mine }

    mutating func mirrorMyBusinesses(_ mine: [ServerMyListing]) {
        guard businessBook.mine != mine else { return }
        businessBook.mine = mine
        stateStamp = ReadMemo.nextStamp()
    }

    func homePrice(of item: ServerBusinessListing) -> Double { CentRounding.cents(item.ask) }

    internal func remoteBusinessRows(kind: ListingKind, countryCode: String?) -> [MarketListingRow] {
        businessBook.listings.filter { ($0.isWhole ? ListingKind.wholeBusiness : .businessShare) == kind && (countryCode == nil || $0.countryCode == countryCode) }
            .compactMap { remoteBusinessRow($0) }
    }

    internal func remoteBusinessRow(_ item: ServerBusinessListing) -> MarketListingRow? {
        guard let local = businessBook.localIDs[item.id] else { return nil }
        let value = CentRounding.cents(item.value)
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
        return MarketBuyQuote(listingID: listingID, quantity: 1, goodsPrice: price, shipping: 0, total: price + tax, deliveryDays: 0, isRent: false, refusal: nil,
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
