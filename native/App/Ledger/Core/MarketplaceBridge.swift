import Foundation
import GameCore
import Businesses
import PlayerMarket
import Simulation

struct MarketListing: Equatable, Sendable, Identifiable {
    var id: String
    var rowID: Int
    var kind: ListingKind
    var family: String
    var tradeID: String
    var title: String
    var sellerName: String
    var sellerKind: SellerKind
    var quantity: Int
    var unitPrice: Double
    var askingPrice: Double
    var referencePrice: Double
    var lowestPrice: Double
    var highestPrice: Double
    var daysListed: Int
    var daysLeft: Int
    var ageYears: Int
    var countryCode: String
    var isMine: Bool

    init(_ row: MarketListingRow) {
        id = String(row.id)
        rowID = row.id
        kind = row.kind
        let parts: [String] = (row.good?.rawValue ?? "").split(separator: ".", maxSplits: 2).map(String.init)
        switch (row.kind, parts.count) {
        case (.equipmentOrVehicle, 3): family = parts[2]; tradeID = parts[1]
        case (.equipmentOrVehicle, 2): family = parts[1]; tradeID = ""
        default: family = row.good?.rawValue ?? row.title; tradeID = ""
        }
        title = row.title
        sellerName = row.sellerName
        sellerKind = row.sellerKind
        quantity = row.quantity
        unitPrice = row.unitPrice
        askingPrice = row.totalPrice
        referencePrice = row.referencePrice
        lowestPrice = row.lowestPrice
        highestPrice = row.highestPrice
        daysLeft = row.daysLeft
        daysListed = max(0, MarketCalendar.listingDurationDays - row.daysLeft)
        ageYears = row.ageYears
        countryCode = row.countryCode
        isMine = row.isMine
    }
}

enum MarketplaceBridge {
    static func isListedInMarketplace(_ kind: ListingKind) -> Bool {
        switch kind {
        case .goods: return false
        case .equipmentOrVehicle, .buildingForSale, .buildingForRent, .plot, .plotForRent, .wholeBusiness, .businessShare: return true
        }
    }

    static let shownKinds: [ListingKind] = [.equipmentOrVehicle]

    static func listings(_ e: GameEngine, companyID: Int) -> [MarketListing] {
        guard let co = e.state.company(companyID) else { return [] }
        return listings(e, countryCode: co.countryCode)
    }

    private static func listings(_ e: GameEngine, countryCode: String) -> [MarketListing] {
        shownKinds.flatMap { (kind: ListingKind) -> [MarketListing] in
            e.marketListings(kind: kind, countryCode: countryCode).map { (r: MarketListingRow) -> MarketListing in MarketListing(r) }
        }
    }

    private static func liveCountries(_ e: GameEngine) -> Set<String> {
        Set(e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }.map { (c: Company) -> String in c.countryCode })
    }

    static func newest(_ e: GameEngine, after newestSeen: Int) -> Set<String> {
        var out: Set<String> = []
        for code in liveCountries(e) {
            for l in listings(e, countryCode: code) where l.rowID > newestSeen && !l.isMine { out.insert(l.id) }
        }
        return out
    }

    static func newestID(_ e: GameEngine) -> Int {
        var best: Int = 0
        for code in liveCountries(e) {
            for l in listings(e, countryCode: code) where l.rowID > best && !l.isMine { best = l.rowID }
        }
        return best
    }
}

extension GameStore {
    func marketBuy(listing: MarketListing) async -> MarketActionResult {
        await PlayerMarketGateway.shared.buy(store: self, listingID: listing.rowID, quantity: nil)
    }

    func machineQuote(listing: MarketListing) -> MachineQuote? {
        guard listing.kind == .equipmentOrVehicle else { return nil }
        return engine?.machineQuote(listingID: listing.rowID)
    }

    func marketBuyMachine(listing: MarketListing, payment: MachinePayment) -> MarketActionResult {
        act { (e: inout GameEngine) -> MarketActionResult in e.buyMachineFromMarket(listingID: listing.rowID, payment: payment) } ?? .refused("Not possible.")
    }
}
