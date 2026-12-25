import Foundation

public struct AreaTuning: Codable, Equatable, Sendable {
    public struct Venue: Codable, Equatable, Sendable {
        public var chance: Int
        public var weekendChance: Int
        public var percent: Int
        public var m2: Int
    }

    public struct Crowd: Codable, Equatable, Sendable {
        public var reach: Int
        public var hours: [Int]
        public var maxPercent: Int
        public var venues: [String: Venue]
        public var weekend: [Int]
        public var earnShare: [String: Int]
    }

    public struct Environment: Codable, Equatable, Sendable {
        public var reach: Int
        public var filterPercent: Int
        public var solarPercent: Int
        public var noise: [String: Int]
        public var smoke: [String: Int]
        public var park: [String: Int]
        public var maxLevel: Int
        public var noiseValuePermille: Int
        public var smokeValuePermille: Int
        public var parkValuePermille: Int
        public var maxDropPercent: Int
        public var maxGainPercent: Int
        public var power: [String: Int]
        public var solarPowerSavedPercent: Int
        public var filterPowerSavedPercent: Int
        public var parkPowerSavedPercent: Int
    }

    public struct Resources: Codable, Equatable, Sendable {
        public var goods: [String: [String]]
        public var areas: [String: [Int]]
        public var naturalChance: [String: Int]
        public var surveyChance: [String: Int]
        public var reach: Int
        public var yieldLow: Int
        public var yieldHigh: Int
        public var yieldWithout: Int
        public var surveyCostPerM2: Int
        public var surveyMinimumCost: Int
        public var surveyWeeks: Int
        public var trades: [String: [String]]
    }

    public struct Measure: Codable, Equatable, Sendable {
        public var breakInPercent: Int
        public var floodPercent: Int
        public var costPermille: Int
    }

    public struct Risk: Codable, Equatable, Sendable {
        public var floodReach: Int
        public var breakInByArea: [Int]
        public var breakInSpread: Int
        public var breakInNightclub: Int
        public var typicalBreakIn: Int
        public var premiumFloodPermille: Int
        public var premiumBreakInPermille: Int
        public var premiumLow: Int
        public var premiumHigh: Int
        public var stormFloodPermille: Int
        public var loanFloodPermille: Int
        public var loanBreakInPermille: Int
        public var loanBusyPermille: Int
        public var loanLow: Int
        public var loanHigh: Int
        public var high: Int
        public var measures: [String: Measure]
    }

    public struct Rise: Codable, Equatable, Sendable {
        public var cheapBelowPercent: Int
        public var takeOffSharePercent: Int
        public var stuckCeiling: Int
        public var minOpenDays: Int
        public var minWeeklyCustomers: Int
        public var cafePoints: Int
        public var cafeMost: Int
        public var parkPoints: Int
        public var parkMost: Int
        public var renovatedPoints: Int
        public var renovatedMost: Int
        public var kindsNeeded: Int
        public var riseWeekly: Int
        public var fallWeekly: Int
        public var knownAt: Int
        public var footfallGainPercent: Int
        public var valueGainPercent: Int
    }

    public struct Theme: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var trades: [String]
    }

    public struct Streets: Codable, Equatable, Sendable {
        public var nameShops: Int
        public var nameTrades: Int
        public var liftPerTrade: Int
        public var liftMost: Int
        public var themes: [Theme]
        public var monthVotes: Int
    }

    public struct Map: Codable, Equatable, Sendable {
        public var goodPercent: Int
        public var badPercent: Int
        public var quietBelow: Int
        public var loudAbove: Int
    }

    public struct Why: Codable, Equatable, Sendable {
        public var lines: Int
        public var offices: Int
        public var homes: Int
        public var busyPercent: Int
        public var quietPercent: Int
        public var cheapPercent: Int
        public var dearPercent: Int
    }

    public struct Traffic: Codable, Equatable, Sendable {
        public var bridgeReach: Int
        public var bridgePercent: Int
        public var railReach: Int
        public var railPercent: Int
        public var roadworksPermille: Int
        public var roadworksWeeks: Int
        public var roadworksPercent: Int
    }

    public struct Reputation: Codable, Equatable, Sendable {
        public var start: Int
        public var good: Int
        public var jobPoints: Int
        public var jobMost: Int
        public var rentAllowedPercent: Int
        public var rentPoints: Int
        public var rentUnitsForFull: Int
        public var staffPull: Double
        public var permitWeeksSaved: Int
    }

    public var traffic: Traffic
    public var reputation: Reputation
    public var nextDoor: Int
    public var walk: Int
    public var crowd: Crowd
    public var environment: Environment
    public var resources: Resources
    public var risk: Risk
    public var rise: Rise
    public var streets: Streets
    public var map: Map
    public var why: Why

    public static let bundled: AreaTuning = {
        guard let url = Bundle.module.url(forResource: "area", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url),
              let tuning = try? JSONDecoder().decode(AreaTuning.self, from: data) else {
            fatalError("area.json missing or invalid")
        }
        return tuning
    }()
}
