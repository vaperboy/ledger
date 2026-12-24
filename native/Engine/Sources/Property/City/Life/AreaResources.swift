import GameCore

public enum AreaResource: String, Codable, CaseIterable, Sendable {
    case soil, forest, stone, oil, fishing
}

public struct AreaDeposit: Equatable, Sendable {
    public var resource: AreaResource
    public var richness: Int
    public var found: Bool

    public init(resource: AreaResource, richness: Int, found: Bool) {
        self.resource = resource
        self.richness = richness
        self.found = found
    }
}

public enum AreaResources {
    private static func fits(_ resource: AreaResource, _ site: AreaSite, tuning: AreaTuning) -> Bool {
        let rules = tuning.resources
        guard rules.areas[resource.rawValue]?.contains(site.area) == true else { return false }
        func close(_ distance: Int?) -> Bool { distance.map { $0 <= rules.reach } == true }
        switch resource {
        case .soil, .oil: return true
        case .forest: return close(site.forestDistance)
        case .stone: return close(site.hillDistance)
        case .fishing: return close(site.waterDistance)
        }
    }

    public static func deposits(_ site: AreaSite, surveyed: Bool, seed: Int, tuning: AreaTuning = .bundled) -> [AreaDeposit] {
        let rules = tuning.resources
        return AreaResource.allCases.enumerated().compactMap { (number: Int, resource: AreaResource) -> AreaDeposit? in
            guard fits(resource, site, tuning: tuning) else { return nil }
            let natural = AreaDraw.mille(seed: seed, key: site.key, salt: 10 + number) < rules.naturalChance[resource.rawValue] ?? 0
            let hidden = !natural && surveyed && AreaDraw.mille(seed: seed, key: site.key, salt: 20 + number) < rules.surveyChance[resource.rawValue] ?? 0
            guard natural || hidden else { return nil }
            return AreaDeposit(resource: resource, richness: AreaDraw.mille(seed: seed, key: site.key, salt: 30 + number) / 10 + 1, found: hidden)
        }
    }

    public static func surveyCost(landM2: Int, tuning: AreaTuning = .bundled) -> Int {
        max(tuning.resources.surveyMinimumCost, landM2 * tuning.resources.surveyCostPerM2)
    }

    public static func resource(for good: GoodID, tuning: AreaTuning = .bundled) -> AreaResource? {
        AreaResource.allCases.first { tuning.resources.goods[$0.rawValue]?.contains(good.rawValue) == true }
    }

    public static func yieldPercent(_ good: GoodID, deposits: [AreaDeposit], tuning: AreaTuning = .bundled) -> Int {
        guard let needed = resource(for: good, tuning: tuning) else { return 100 }
        let rules = tuning.resources
        guard let deposit = deposits.first(where: { $0.resource == needed }) else { return rules.yieldWithout }
        return rules.yieldLow + (rules.yieldHigh - rules.yieldLow) * deposit.richness / 100
    }
}
