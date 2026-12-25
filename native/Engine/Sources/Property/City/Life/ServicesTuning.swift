import Foundation

public struct CityServicesTuning: Codable, Equatable, Sendable {
    public struct TradeItem: Codable, Equatable, Sendable {
        public var trade: String
        public var item: String
    }

    public struct Kind: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var minFloors: Int
        public var workHours: Double
        public var deadlineHours: Int
        public var conditionLoss: Double
        public var trades: [TradeItem]
    }

    public struct Jobs: Codable, Equatable, Sendable {
        public var periodHours: Int
        public var offerWaitHours: Int
        public var advertPercent: Int
        public var baseChanceMille: Int
        public var wornChanceMille: Int
        public var floorChanceMille: Int
        public var chanceCapMille: Int
        public var cooldownPeriods: Int
        public var priceMinPercent: Int
        public var priceMaxPercent: Int
        public var travelBaseMinutes: Int
        public var travelMinutesPerStep: Int
        public var pairPaidPerWeek: Int
        public var demandSharePercent: Int
        public var kinds: [Kind]
    }

    public struct Areas: Codable, Equatable, Sendable {
        public var trades: [String]
        public var minCustomers: Int
        public var winSharePercent: Int
        public var densityStepPercent: Int
        public var densityFloorPercent: Int
    }

    public struct Agents: Codable, Equatable, Sendable {
        public var saleFeeMille: Int
        public var letFeeMonthPercent: Int
        public var feeMinPercent: Int
        public var feeMaxPercent: Int
        public var baseWeight: Int
        public var dealWeight: Int
        public var reputationCap: Int
        public var memoryWeeks: Int
        public var repeatWeeks: Int
    }

    public struct Streets: Codable, Equatable, Sendable {
        public var walkPercentByHour: [Int]
        public var walkersPerStreet: Int
        public var vansPerCompany: Int
        public var vansInCity: Int
    }

    public var jobs: Jobs
    public var areas: Areas
    public var agents: Agents
    public var streets: Streets

    public static let bundled: CityServicesTuning = {
        guard let url = Bundle.module.url(forResource: "city_services", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url),
              let tuning = try? JSONDecoder().decode(CityServicesTuning.self, from: data) else {
            fatalError("city_services.json missing or invalid")
        }
        return tuning
    }()

    public func kind(_ id: String) -> Kind? { jobs.kinds.first { $0.id == id } }
}

public struct CityOwnerLinks: Equatable, Sendable {
    public var groups: [Set<String>]

    public init(groups: [Set<String>] = []) {
        self.groups = groups
    }

    public func together(_ a: String, _ b: String) -> Bool { groups.contains { $0.contains(a) && $0.contains(b) } }
}
