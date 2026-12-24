public struct CityVentureSplit: Equatable, Sendable {
    public var owner: Int
    public var builder: Int
    public var lender: Int

    public var total: Int { owner + builder + lender }

    public static func of(net: Int, loan: Int, landValue: Int, work: Int) -> CityVentureSplit {
        let repaid = min(max(0, net), loan)
        let land = min(max(0, net) - repaid, landValue)
        let profit = max(0, net) - repaid - land
        let put = landValue + work + loan
        let builder = part(profit, work, of: put)
        let cut = part(profit, loan, of: put)
        return CityVentureSplit(owner: land + profit - builder - cut, builder: builder, lender: repaid + cut)
    }

    private static func part(_ amount: Int, _ weight: Int, of total: Int) -> Int {
        guard amount > 0, weight > 0, total >= weight else { return 0 }
        return total.dividingFullWidth(amount.multipliedFullWidth(by: weight)).quotient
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
    public var owner: String?
    public var builder: String?
    public var lender: String?
    public var role: Role
    public var builderSigned: Bool
    public var lenderSigned: Bool
    public var fundingID: String?
    public var buyOut: Int?
    public var readyAt: Double?
    public var sellToCityAt: Double?
    public var saleNet: Int?
    public var ownerGot: Int?
    public var builderGot: Int?
    public var lenderGot: Int?

    public var needsMySignature: Bool {
        guard status == .open else { return false }
        switch role {
        case .builder: return !builderSigned
        case .lender: return !lenderSigned
        case .owner: return false
        }
    }

    public func split(net: Int) -> CityVentureSplit {
        CityVentureSplit.of(net: net, loan: loan, landValue: landValue, work: builderFee > 0 ? cost : 0)
    }

    public var canBuyOut: Bool { status == .built && role == .owner && buyOut != nil }

    public func canSellToCity(now: Double) -> Bool {
        status == .built && sellToCityAt.map { now >= $0 } == true
    }
}
