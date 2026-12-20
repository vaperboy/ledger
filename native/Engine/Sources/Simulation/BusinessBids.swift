import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Events
import PlayerMarket

enum BusinessBids {
    static let buyerID = "cp-buyer"
    static let buyer = OwnerRef.player(buyerID)
    static let quietDays = 7
    static let lowestEagerness = 0.85
    static let eagernessSpread = 0.35
    static let weeklyChance = 0.5

    static func roll(listingID: Int, week: Int) -> Double {
        let mixed = (listingID &* 2_654_435_761) ^ (week &* 40_503) ^ 0x5bd1e995
        return Double(abs(mixed) % 1000) / 1000
    }

    static func takes(price: Double, worth: Double, draw: Double) -> Bool {
        price.isFinite && price > 0 && price <= worth * (lowestEagerness + eagernessSpread * min(1, max(0, draw)))
    }

    static func willing(price: Double, transferTaxRate: Double, worth: Double, draw: Double) -> Bool {
        takes(price: price * (1 + max(0, transferTaxRate)), worth: worth, draw: draw)
    }

    static func weekly(_ s: inout GameState, data: GameData) {
        guard !SaleListings.requested(s).isEmpty || s.marketWorld.market.listings.contains(where: { ($0.kind == .wholeBusiness || $0.kind == .businessShare) && $0.seller == s.playerOwner }) else { return }
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        listRequested(&s, world: &world, catalog: catalog)
        run(&s, world: &world, catalog: catalog)
        s.marketWorld = world
    }

    static func run(_ s: inout GameState, world: inout MarketWorld, catalog: MarketCatalog) {
        let today = s.marketToday
        let taxRate = BusinessHolds.transferTaxRate(s)
        let open = world.market.listings.filter { $0.kind == .wholeBusiness && $0.seller == s.playerOwner && $0.isLive(on: today) && today - $0.listedOnDay >= quietDays }
        for listing in open.sorted(by: { $0.id < $1.id }) {
            guard let companyID = world.businessListings[listing.id], let company = s.company(companyID), company.status.isLive || company.isHeldForSale else { continue }
            guard roll(listingID: listing.id, week: s.week) < weeklyChance else { continue }
            var basis = s
            if let record = BusinessHolds.record(s, listingID: listing.id) { basis.restoreHold(record) }
            let worth = CompanySale.estimatedValue(basis, companyID: companyID, data: catalog.data)
            guard willing(price: listing.unitPrice, transferTaxRate: taxRate, worth: worth, draw: roll(listingID: listing.id &+ 7, week: s.week)) else { continue }
            if BusinessHolds.record(s, listingID: listing.id) != nil { ComputerTakes.queue(&s, listingID: listing.id); continue }
            _ = sell(&s, listing: listing, world: &world, catalog: catalog)
        }
        runShares(&s, world: &world, catalog: catalog)
    }

    static func runShares(_ s: inout GameState, world: inout MarketWorld, catalog: MarketCatalog) {
        let today = s.marketToday
        let taxRate = BusinessHolds.transferTaxRate(s)
        let open = world.market.listings.filter { $0.kind == .businessShare && $0.seller == s.playerOwner && $0.isLive(on: today) && today - $0.listedOnDay >= quietDays }
        for listing in open.sorted(by: { $0.id < $1.id }) {
            guard let share = listing.bundle?.share, s.company(share.companyID)?.status.isLive == true else { continue }
            guard roll(listingID: listing.id, week: s.week) < weeklyChance else { continue }
            let worth = s.businessShareWorth(companyID: share.companyID, percent: share.percent, data: catalog.data)
            guard willing(price: listing.unitPrice, transferTaxRate: taxRate, worth: worth, draw: roll(listingID: listing.id &+ 7, week: s.week)) else { continue }
            if BusinessHolds.record(s, listingID: listing.id) != nil { ComputerTakes.queue(&s, listingID: listing.id); continue }
            _ = sell(&s, listing: listing, world: &world, catalog: catalog)
        }
    }

    @discardableResult
    static func sell(_ s: inout GameState, listing: Listing, world: inout MarketWorld, catalog: MarketCatalog) -> Bool {
        let fc = FinanceContext(countries: catalog.data.countries, trades: catalog.data.catalog)
        let price = listing.totalPrice
        let fee = SaleFee.onSale(of: price)
        let received = CentRounding.cents(price - fee)
        let companyID = listing.kind == .businessShare ? listing.bundle?.share?.companyID : world.businessListings[listing.id]
        let percent = listing.bundle?.share.map { Double($0.percent) }
        var gain = 0.0
        var name = "a business"
        if let companyID, let co = s.company(companyID) {
            name = co.name
            gain = BusinessSaleNotice.sellerGain(s, co, received: received, percent: percent, data: catalog.data)
        }
        world.computerCash[buyerID, default: 0] = price
        let result = s.marketBuy(listingID: listing.id, buyer: buyer, quantity: nil, buyerCountryCode: listing.countryCode, world: &world, catalog: catalog)
        world.computerCash[buyerID] = nil
        guard case .success = result, let companyID else { return false }
        BusinessSaleNotice.postSale(&s, companyID: companyID, name: name, buyer: BusinessShareBuyer.investorName, percent: percent, price: price, fee: fee, gain: gain, received: received,
                                    buyerTransferTax: 0, context: fc)
        return true
    }

    static func listRequested(_ s: inout GameState, world: inout MarketWorld, catalog: MarketCatalog) {
        let requested = SaleListings.requested(s)
        guard !requested.isEmpty else { return }
        SaleListings.clearRequests(&s)
        for id in requested {
            guard let company = s.company(id), company.status.isLive, !world.businessListings.values.contains(id) else { continue }
            let bundle = s.businessBundle(id)
            let base = s.marketBusinessValue(bundle, catalog: catalog, countryCode: company.countryCode)
            let reference = world.market.referencePrice(countryCode: company.countryCode, subject: .kind(.wholeBusiness), basePrice: base)
            let band = PriceBand.range(reference: reference)
            let price = CentRounding.cents(min(max(CompanySale.estimatedValue(s, companyID: id, data: catalog.data), band.lowerBound), band.upperBound))
            let request = ListingRequest(seller: s.playerOwner, kind: .wholeBusiness, countryCode: company.countryCode, unitPrice: price, bundle: bundle)
            switch s.marketList(request, world: &world, catalog: catalog, soldCompanyID: id) {
            case .success: s.note("The manager put \(company.name) up for sale in Marketplace for \(Int(price)).", tone: "n", companyID: id)
            case .failure: s.note("The manager could not put \(company.name) up for sale in Marketplace.", tone: "warn", companyID: id)
            }
        }
    }
}

extension GameState {
    var businessListingsLive: [(listingID: Int, companyID: Int)] {
        let today = marketToday
        let world = marketWorld
        return world.market.listings.filter { $0.kind == .wholeBusiness && $0.seller == playerOwner && $0.isLive(on: today) }.compactMap { listing in
            world.businessListings[listing.id].map { (listing.id, $0) }
        }
    }
}
