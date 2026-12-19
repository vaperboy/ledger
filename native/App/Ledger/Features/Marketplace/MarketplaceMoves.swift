import Foundation

extension MarketSection {
    static func shown(auctionsOpen: Bool) -> [MarketSection] {
        allCases.filter { (m: MarketSection) -> Bool in m != .auctions || auctionsOpen }
    }

    static func step(from current: MarketSection, forward: Bool, shown: [MarketSection]) -> MarketSection? {
        guard let index = shown.firstIndex(of: current) else { return nil }
        let next: Int = forward ? index + 1 : index - 1
        return shown.indices.contains(next) ? shown[next] : nil
    }
}

struct MarketEquipmentFocus: Equatable {
    var equipmentID: String
    var tradeID: String
    var vehicleModels: [String]
    var name: String

    func matches(family: String, listingTradeID: String) -> Bool {
        if listingTradeID.isEmpty { return vehicleModels.contains(family) }
        return listingTradeID == tradeID && family == equipmentID
    }
}

enum MarketLanding: Equatable {
    case listing(String)
    case filtered

    static func decide(matchingListingIDs: [String]) -> MarketLanding {
        matchingListingIDs.count == 1 ? .listing(matchingListingIDs[0]) : .filtered
    }
}
