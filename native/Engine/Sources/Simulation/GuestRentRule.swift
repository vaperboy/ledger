import Foundation
import GameCore
import PlayerMarket
import Property

public enum GuestOutlook: Equatable, Sendable {
    case soon, fewWeeks, slow, never

    public var words: String {
        switch self {
        case .soon: return "Likely let within a week"
        case .fewWeeks: return "Likely let within a few weeks"
        case .slow: return "May take a while"
        case .never: return "Nobody will pay this"
        }
    }
}

public struct GuestRentRule: Equatable, Sendable {
    static let weeklyLook = 0.6
    static let lowestEagerness = 0.9
    static let eagernessSpread = 0.3
    static let highestDraw = 0.999

    public var fairRent: Double

    public init(fairRent: Double) { self.fairRent = fairRent }

    func takes(_ rent: Double, draw: Double) -> Bool {
        rent.isFinite && rent > 0 && rent <= fairRent * (Self.lowestEagerness + Self.eagernessSpread * min(1, max(0, draw)))
    }

    public var highestRent: Double {
        (fairRent * (Self.lowestEagerness + Self.eagernessSpread * Self.highestDraw) * 100).rounded(.down) / 100
    }

    public func accepts(_ rent: Double) -> Bool { takes(rent, draw: Self.highestDraw) }

    public func weeklyChance(_ rent: Double) -> Double {
        guard accepts(rent), fairRent > 0 else { return 0 }
        let share = (Self.lowestEagerness + Self.eagernessSpread - rent / fairRent) / Self.eagernessSpread
        return Self.weeklyLook * min(1, max(0, share))
    }

    public func chanceOfTen(_ rent: Double, weeks: Int) -> Int {
        Int(((1 - pow(1 - weeklyChance(rent), Double(max(0, weeks)))) * 10).rounded())
    }

    public func outlook(_ rent: Double) -> GuestOutlook {
        guard accepts(rent) else { return .never }
        let chance = weeklyChance(rent)
        if chance >= 0.5 { return .soon }
        return chance >= 0.2 ? .fewWeeks : .slow
    }
}

public struct PlaceOfferRead: Equatable, Sendable {
    public var listingID: Int
    public var monthlyRent: Double
    public var lowestRent: Double
}

public struct PlaceLeaseRead: Equatable, Sendable {
    public var leaseID: Int
    public var monthlyRent: Double
    public var tenantName: String
    public var endsInWeeks: Int?
}

extension GameState {
    func guestRule(building: AssetRef) -> GuestRentRule? {
        let fair = fairRent(building: building)
        return fair > 0 ? GuestRentRule(fairRent: fair) : nil
    }
}

public extension GameEngine {
    func guestRent(building: AssetRef) -> GuestRentRule? { state.guestRule(building: building) }

    func guestRent(plot: AssetRef, use: PlotUse) -> GuestRentRule? {
        guard state.plot(plot) != nil else { return nil }
        let fair = state.plotFairRent(plot, use: use)
        return fair > 0 ? GuestRentRule(fairRent: fair) : nil
    }

    func guestRent(listingID: Int) -> GuestRentRule? {
        guard let listing = state.marketWorld.market.listing(listingID), listing.kind.isRent,
              let fair = state.marketBasePrice(of: listing, catalog: MarketCatalog(state: state, data: data)), fair > 0 else { return nil }
        return GuestRentRule(fairRent: fair)
    }

    func placeLease(_ ref: AssetRef) -> PlaceLeaseRead? {
        guard let lease = state.lease(on: ref), lease.landlord == state.playerOwner else { return nil }
        return PlaceLeaseRead(leaseID: lease.id, monthlyRent: lease.monthlyRent,
                              tenantName: state.marketSellerName(lease.tenant, role: .land, catalog: MarketCatalog(state: state, data: data)),
                              endsInWeeks: lease.endsOnDay.map { max(0, ($0 - state.marketToday + 6) / 7) })
    }

    func rentOffer(_ ref: AssetRef) -> PlaceOfferRead? {
        let today = state.marketToday
        let world = state.marketWorld
        guard let listing = world.market.listings.first(where: { $0.kind.isRent && $0.seller == state.playerOwner && $0.assets.first == ref && $0.isLive(on: today) }),
              let base = state.marketBasePrice(of: listing, catalog: MarketCatalog(state: state, data: data)) else { return nil }
        let reference = world.market.bandReference(for: listing, basePrice: base)
        return PlaceOfferRead(listingID: listing.id, monthlyRent: listing.unitPrice, lowestRent: PriceBand.range(reference: reference).lowerBound)
    }
}
