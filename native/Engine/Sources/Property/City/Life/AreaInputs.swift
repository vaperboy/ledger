import GameCore

public struct AreaNeighbour: Equatable, Sendable {
    public var key: Int
    public var category: String
    public var trade: String?
    public var distance: Int
    public var m2: Int
    public var filtered: Bool
    public var solar: Bool

    public init(key: Int, category: String, trade: String? = nil, distance: Int, m2: Int = 0, filtered: Bool = false, solar: Bool = false) {
        self.key = key
        self.category = category
        self.trade = trade
        self.distance = distance
        self.m2 = m2
        self.filtered = filtered
        self.solar = solar
    }
}

public struct AreaSite: Equatable, Sendable {
    public var key: Int
    public var blockKey: Int
    public var area: Int
    public var category: String?
    public var landM2: Int
    public var waterDistance: Int?
    public var forestDistance: Int?
    public var hillDistance: Int?

    public init(key: Int, blockKey: Int = 0, area: Int, category: String? = nil, landM2: Int = 0, waterDistance: Int? = nil, forestDistance: Int? = nil, hillDistance: Int? = nil) {
        self.key = key
        self.blockKey = blockKey
        self.area = area
        self.category = category
        self.landM2 = landM2
        self.waterDistance = waterDistance
        self.forestDistance = forestDistance
        self.hillDistance = hillDistance
    }
}

public enum AreaDraw {
    public static func mille(seed: Int, key: Int, salt: Int) -> Int {
        var random = DeterministicRandom(seed: seed &* 1_000_003 &+ key &* 7_919 &+ salt &* 104_729)
        _ = random.next()
        return min(999, Int(random.range(0, 1000)))
    }

    static func falloff(_ distance: Int, reach: Int, nextDoor: Int) -> Int {
        guard distance <= reach, reach > nextDoor else { return distance <= nextDoor ? 1000 : 0 }
        return 1000 - max(0, distance - nextDoor) * 750 / (reach - nextDoor)
    }
}
