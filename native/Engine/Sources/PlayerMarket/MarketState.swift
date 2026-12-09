import GameCore

public struct MarketState: Equatable, Codable, Sendable {
    public static let tradesKeptPerSubject = 50

    public var listings: [Listing] = []
    public var trades: [TradeRecord] = []
    public var leases: [Lease] = []
    public var nextListingID = 1
    public var nextLeaseID = 1

    public init() {}

    public func listing(_ id: Int) -> Listing? { listings.first { $0.id == id } }

    public func lease(_ id: Int) -> Lease? { leases.first { $0.id == id } }

    public func activeLease(on building: AssetRef) -> Lease? { leases.first { $0.building == building } }

    public func isListed(_ asset: AssetRef) -> Bool { listings.contains { $0.allAssets.contains(asset) } }

    public func referencePrice(countryCode: String, subject: ReferenceSubject, basePrice: Double, ageYears: Int = 0) -> Double {
        ReferencePrice.resolve(trades: trades, countryCode: countryCode, subject: subject, basePrice: basePrice, ageYears: ageYears)
    }

    public func bandReference(for listing: Listing, basePrice: Double) -> Double {
        referencePrice(countryCode: listing.countryCode, subject: listing.subject, basePrice: basePrice, ageYears: listing.ageYears) * Double(listing.bandAssetCount)
    }

    func recording(_ trade: TradeRecord) -> MarketState {
        var next = self
        next.trades.append(trade)
        let sameSubject = next.trades.indices.filter { next.trades[$0].countryCode == trade.countryCode && next.trades[$0].subject == trade.subject }
        let surplus = sameSubject.count - Self.tradesKeptPerSubject
        if surplus > 0 {
            let dropped = Set(sameSubject.prefix(surplus))
            next.trades = next.trades.enumerated().filter { !dropped.contains($0.offset) }.map(\.element)
        }
        return next
    }

    func replacing(_ listing: Listing) -> MarketState {
        var next = self
        if let index = next.listings.firstIndex(where: { $0.id == listing.id }) {
            next.listings[index] = listing
        }
        return next
    }

    func removingListing(_ id: Int) -> MarketState {
        var next = self
        next.listings.removeAll { $0.id == id }
        return next
    }

    func replacing(_ lease: Lease) -> MarketState {
        var next = self
        if let index = next.leases.firstIndex(where: { $0.id == lease.id }) {
            next.leases[index] = lease
        }
        return next
    }

    func removingLease(_ id: Int) -> MarketState {
        var next = self
        next.leases.removeAll { $0.id == id }
        return next
    }
}
