import Foundation
import GameCore

public enum FloorUse: String, Codable, CaseIterable, Sendable {
    case shop, office, flat

    public static func standard(level: Int, floors: Int) -> FloorUse {
        if level == 0 { return .shop }
        return floors > 2 && level == floors - 1 || floors == 2 ? .flat : .office
    }

    public static func allowed(level: Int) -> [FloorUse] { level == 0 ? [.shop, .office] : [.office, .flat] }
}

public enum FloorHolder: Codable, Equatable, Sendable {
    case town(rent: Double)
    case company(id: Int, rent: Double)
    case player(rent: Double)

    public var rent: Double {
        switch self {
        case .town(let rent), .player(let rent): return rent
        case .company(_, let rent): return rent
        }
    }
}

public struct StoredFloor: Codable, Equatable, Sendable {
    public var level: Int
    public var part: Int
    public var use: FloorUse
    public var holder: FloorHolder?
    public var occupancy: Double
    public var emptyWeek: Int?
    public var noticeWeek: Int?
    public var movedWeek: Int?

    public init(level: Int, part: Int, use: FloorUse, holder: FloorHolder? = nil, occupancy: Double = 0) {
        self.level = level
        self.part = part
        self.use = use
        self.holder = holder
        self.occupancy = occupancy
    }
}

public struct FloorWorks: Codable, Equatable, Sendable {
    public var floors: Int
    public var readyWeek: Int
    public var cost: Double

    public init(floors: Int, readyWeek: Int, cost: Double) {
        self.floors = floors
        self.readyWeek = readyWeek
        self.cost = cost
    }
}

public struct FloorPlan: Codable, Equatable, Sendable {
    public var units: [StoredFloor] = []
    public var divided: [Int] = []
    public var joined: String?
    public var floors: Int?
    public var works: FloorWorks?
    public var closedUntil: Int?

    public init() {}

    public var isEmpty: Bool { units.isEmpty && divided.isEmpty && joined == nil && floors == nil && works == nil && closedUntil == nil }
    public var held: Bool { units.contains { $0.holder != nil } }
}

public enum FloorRules {
    public static let shopPercent = 120
    public static let flatPercent = 90
    public static let rentLowPercent = 50
    public static let rentHighPercent = 150
    public static let dividePercent = 1
    public static let joinPercent = 3
    public static let rebuildPercent = 50
    public static let demolishPercent = 5
    public static let tallPercent = 3
    public static let tallFrom = 4
    public static let companyPercent = 95
    public static let smallUnitPercent = 120
    public static let noticeWeeks = 8
    public static let emptyUpkeepPercent = 8
    public static let moveWeeks = 1
    public static let dividingWeeks = 3

    public static func emptyUpkeep(fair: Int) -> Int { fair * emptyUpkeepPercent / 100 }

    public static func buildWeeks(floors: Int) -> Int { 20 + 5 * floors }

    public static func share(floorM2: Int, floors: Int, level: Int) -> Int {
        guard floors > 0, level >= 0, level < floors else { return 0 }
        return level == 0 ? floorM2 - floorM2 / floors * (floors - 1) : floorM2 / floors
    }

    public static func fairRent(baseRent: Int, m2: Int, totalM2: Int, level: Int, floors: Int, divided: Bool = false) -> Int {
        let percent = level == 0 ? shopPercent : level == floors - 1 ? flatPercent : 100
        return max(1, baseRent * m2 / max(1, totalM2) * percent / 100 * (divided ? smallUnitPercent : 100) / 100)
    }

    public static func rentRange(fair: Int) -> ClosedRange<Int> {
        let low = max(1, fair * rentLowPercent / 100)
        return low...max(low, fair * rentHighPercent / 100)
    }

    public static func occupancyTarget(rent: Double, fair: Double) -> Double {
        guard fair > 0 else { return 0 }
        return rent <= fair ? 0.95 : max(0, 0.95 - (rent / fair - 1) * 1.9)
    }

    public static func rebuildCost(basePrice: Int, floors: Int, to newFloors: Int) -> Int {
        guard floors > 0, newFloors > floors else { return 0 }
        let tall = 100 + tallPercent * max(0, newFloors - tallFrom)
        return basePrice * demolishPercent / 100 + basePrice * rebuildPercent * newFloors / (floors * 100) * tall / 100
    }
}
