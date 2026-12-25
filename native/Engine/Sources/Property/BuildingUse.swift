public struct CityLodger: Codable, Equatable, Sendable {
    public var kind: String
    public var name: String
    public var sinceWeek: Int
    public var stayMonths: Int
    public var talkedMonth: Int? = nil
    public var recordedMonth: Int? = nil
    public var lateMonths: Int? = nil
    public var lastLate: Bool? = nil

    public init(kind: String, name: String, sinceWeek: Int, stayMonths: Int) {
        self.kind = kind
        self.name = name
        self.sinceWeek = sinceWeek
        self.stayMonths = stayMonths
    }
}

public struct TownTenancy: Codable, Equatable, Sendable {
    public var rentPerUnitMonthly: Double
    public var occupancy: Double
    public var marketTerms: Int?
    public var lodger: CityLodger?

    public static let currentTerms = 2

    public init(rentPerUnitMonthly: Double, occupancy: Double = 0, marketTerms: Int? = TownTenancy.currentTerms) {
        self.rentPerUnitMonthly = rentPerUnitMonthly
        self.occupancy = occupancy
        self.marketTerms = marketTerms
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
