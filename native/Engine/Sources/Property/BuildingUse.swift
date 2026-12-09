public struct TownTenancy: Codable, Equatable, Sendable {
    public var rentPerUnitMonthly: Double
    public var occupancy: Double

    public init(rentPerUnitMonthly: Double, occupancy: Double = 0) {
        self.rentPerUnitMonthly = rentPerUnitMonthly
        self.occupancy = occupancy
    }
}

public enum BuildingUse: Codable, Equatable, Sendable {
    case usedByBusiness(Int)
    case rentedToTown(TownTenancy)
    case rentedToPlayer(tenant: String)
    case ownerLivesIn
    case empty

    public static let homeKinds: Set<BuildingKind> = [.house, .apartments, .mansion]

    public static func isAllowed(_ use: BuildingUse, for kind: BuildingKind, tuning: PropertyTuning = .bundled) -> Bool {
        switch use {
        case .rentedToTown: return tuning.spec(for: kind).rentable
        case .ownerLivesIn: return homeKinds.contains(kind)
        case .usedByBusiness, .rentedToPlayer, .empty: return true
        }
    }
}
