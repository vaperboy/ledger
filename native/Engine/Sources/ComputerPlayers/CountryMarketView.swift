import GameCore
import PlayerMarket

public struct GoodMarketInfo: Equatable, Sendable {
    public var good: GoodID
    public var referencePrice: Double
    public var isEssential: Bool
    public var weeklyDemand: Int

    public init(good: GoodID, referencePrice: Double, isEssential: Bool, weeklyDemand: Int) {
        self.good = good
        self.referencePrice = referencePrice
        self.isEssential = isEssential
        self.weeklyDemand = weeklyDemand
    }
}

public struct CountryMarketView: Equatable, Sendable {
    public var countryCode: String
    public var today: Int
    public var listings: [Listing]
    public var goods: [GoodID: GoodMarketInfo]
    public var kindReferencePrices: [ListingKind: Double]
    public var listingReferences: [Int: Double]
    public var assetReferences: [AssetRef: Double]

    public init(countryCode: String, today: Int, listings: [Listing], goods: [GoodMarketInfo], kindReferencePrices: [ListingKind: Double] = [:], listingReferences: [Int: Double] = [:], assetReferences: [AssetRef: Double] = [:]) {
        self.countryCode = countryCode
        self.today = today
        self.listings = listings
        self.goods = Dictionary(goods.map { ($0.good, $0) }, uniquingKeysWith: { first, _ in first })
        self.kindReferencePrices = kindReferencePrices
        self.listingReferences = listingReferences
        self.assetReferences = assetReferences
    }

    public var liveListings: [Listing] {
        listings.filter { $0.countryCode == countryCode && $0.isLive(on: today) }
    }

    public var sortedGoods: [GoodMarketInfo] {
        goods.values.sorted { $0.good.rawValue < $1.good.rawValue }
    }

    public var missingEssentialGoods: [GoodID] {
        let offered = Set(liveListings.filter { $0.kind == .goods }.compactMap(\.good))
        return sortedGoods.filter { $0.isEssential && !offered.contains($0.good) }.map(\.good)
    }

    public func reference(forAsset asset: AssetRef, kind: ListingKind) -> Double? {
        assetReferences[asset] ?? kindReferencePrices[kind]
    }

    public func reference(for listing: Listing) -> Double? {
        if let own = listingReferences[listing.id] { return own }
        if listing.kind == .goods, let good = listing.good { return goods[good]?.referencePrice }
        return kindReferencePrices[listing.kind]
    }

    public func lowestRivalPrice(for good: GoodID, excluding owner: OwnerRef) -> Double? {
        liveListings
            .filter { $0.kind == .goods && $0.good == good && $0.seller != owner }
            .map(\.unitPrice)
            .min()
    }
}

extension CountryMarketView {
    func listing(_ id: Int) -> Listing? { listings.first { $0.id == id } }
}
