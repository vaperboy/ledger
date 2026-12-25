public struct AreaTrafficReading: Equatable, Sendable {
    public var bridge: Bool
    public var rail: Bool
    public var roadworks: Bool

    public init(bridge: Bool = false, rail: Bool = false, roadworks: Bool = false) {
        self.bridge = bridge
        self.rail = rail
        self.roadworks = roadworks
    }
}

public enum AreaTraffic {
    public static func reading(blockKey: Int, bridgeDistance: Int?, railDistance: Int?, week: Int, seed: Int, tuning: AreaTuning = .bundled) -> AreaTrafficReading {
        let rules = tuning.traffic
        let works = AreaDraw.mille(seed: seed, key: blockKey, salt: 60 + week / max(1, rules.roadworksWeeks)) < rules.roadworksPermille
        return AreaTrafficReading(bridge: bridgeDistance.map { $0 <= rules.bridgeReach } == true,
                                  rail: railDistance.map { $0 <= rules.railReach } == true,
                                  roadworks: works)
    }

    public static func footfallPercent(_ reading: AreaTrafficReading, tuning: AreaTuning = .bundled) -> Int {
        let rules = tuning.traffic
        return 100 + (reading.bridge ? rules.bridgePercent : 0) + (reading.rail ? rules.railPercent : 0) - (reading.roadworks ? rules.roadworksPercent : 0)
    }
}
