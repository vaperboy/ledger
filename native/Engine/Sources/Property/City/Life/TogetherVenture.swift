public struct CityVentureSplit: Equatable, Sendable {
    public var owner: Int
    public var builder: Int
    public var lender: Int

    public var total: Int { owner + builder + lender }

    public static func of(net: Int, loan: Int, landValue: Int, builderShare: Int, lenderShare: Int) -> CityVentureSplit {
        let repaid = min(max(0, net), loan)
        let land = min(max(0, net) - repaid, landValue)
        let profit = max(0, net) - repaid - land
        let builder = profit * builderShare / 100
        let cut = profit * lenderShare / 100
        return CityVentureSplit(owner: land + profit - builder - cut, builder: builder, lender: repaid + cut)
    }
}

public struct CityVenture: Codable, Equatable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable {
        case open, building, built, sold, cancelled
    }

    public enum Role: String, Codable, Sendable {
        case owner, builder, lender
    }

    public var id: String
    public var placeID: String
    public var address: String
    public var kind: BuildingKind
    public var floors: Int
    public var status: Status
    public var cost: Int
    public var builderFee: Int
    public var loan: Int
    public var landValue: Int
    public var landShare: Int
    public var builderShare: Int
    public var lenderShare: Int
    public var owner: String?
    public var builder: String?
    public var lender: String?
    public var role: Role
    public var builderSigned: Bool
    public var lenderSigned: Bool
    public var readyAt: Double?
    public var sellToCityAt: Double?
    public var saleNet: Int?
    public var ownerGot: Int?
    public var builderGot: Int?
    public var lenderGot: Int?

    public static let minimumShare = 5

    public static func validShares(land: Int, builder: Int) -> Bool {
        land >= minimumShare && builder >= minimumShare && 100 - land - builder >= minimumShare
    }

    public var needsMySignature: Bool {
        guard status == .open else { return false }
        switch role {
        case .builder: return !builderSigned
        case .lender: return !lenderSigned
        case .owner: return false
        }
    }

    public func split(net: Int) -> CityVentureSplit {
        CityVentureSplit.of(net: net, loan: loan, landValue: landValue, builderShare: builderShare, lenderShare: lenderShare)
    }

    public func canSellToCity(now: Double) -> Bool {
        status == .built && sellToCityAt.map { now >= $0 } == true
    }
}
