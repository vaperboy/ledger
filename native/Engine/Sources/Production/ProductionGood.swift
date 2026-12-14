import GameCore

public enum GoodKind: String, Codable, Sendable, CaseIterable {
    case raw, intermediate, finished, service
}

public enum GoodUnit: String, Codable, Sendable, CaseIterable {
    case kilogram, tonne, litre, cubicMetre, metre, piece, buildUnit, hour, megawattHour
}

public struct ProductionGood: Codable, Sendable, Equatable {
    public var id: GoodID
    public var name: String
    public var kind: GoodKind
    public var unit: GoodUnit
    public var basePrice: Double
    public var volume: Double
    public var construction: Bool
    public var shelfLifeWeeks: Int?
    public var weeklySpoilage: Double?

    public var isPerishable: Bool { shelfLifeWeeks != nil }
}
