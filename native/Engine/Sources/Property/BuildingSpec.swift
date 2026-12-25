import GameCore

public enum PermitKind: String, Codable, Sendable { case building, licence }

public struct PermitRule: Codable, Equatable, Sendable {
    public var kind: PermitKind
    public var baseWeeks: Int
    public var fee: Double
}

public enum CapacityUnit: String, Codable, Sendable {
    case homes, rooms, squareMetres, parkingSpaces, racks
}

public struct CapacityRule: Codable, Equatable, Sendable {
    public var unit: CapacityUnit
    public var base: Int
    public var perFloor: Int

    public func capacity(floors: Int, extraRooms: Int = 0) -> Int {
        base + perFloor * floors + extraRooms
    }
}

public struct BuildingSpec: Codable, Equatable, Sendable {
    public var plotSizeM2: Double
    public var footprintM2: Double
    public var floorsMin: Int
    public var floorsMax: Int
    public var fixedWeeks: Double
    public var weeksPerFloor: Double
    public var crewSize: Int
    public var permit: PermitRule
    public var upkeepPerFloorWeekly: Double
    public var capacity: CapacityRule
    public var materialsPerFloor: [String: Double]
    public var fairRentPerUnitMonthly: Double
    public var landPriceFactor: Double
    public var rentable: Bool

    public func materialsPerFloor(of good: GoodID) -> Double { materialsPerFloor[good.rawValue] ?? 0 }

    public func floorRange(caps: Int?...) -> ClosedRange<Int> {
        floorsMin...max(floorsMin, caps.compactMap { $0 }.reduce(floorsMax, min))
    }

    public func allows(floors: Int) -> Bool { (floorsMin...floorsMax).contains(floors) }
}
