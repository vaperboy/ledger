import Foundation
import GameCore

public enum CityLifeStage: String, Codable, CaseIterable, Sendable {
    case family, student, worker, older
}

public enum CityPersonReason: String, Codable, CaseIterable, Sendable {
    case closed, queue, price, quality, cheapest, busyStreet, nearShops, transport, closest, onlyOne, handy, commute, rent
}

public struct PeopleTuning: Codable, Equatable, Sendable {
    public struct Residents: Codable, Equatable, Sendable {
        public var household: Int
        public var baseShares: [[String: Double]]
        public var schoolReach: Int
        public var schoolFamily: Double
        public var cheapBelow: Double
        public var cheapStudent: Double
        public var dearAbove: Double
        public var dearStudent: Double
        public var noisyFamily: Double
        public var noisyOlder: Double
        public var noisyStudent: Double
        public var quietBelow: Double
        public var quietOlder: Double
    }

    public struct Stage: Codable, Equatable, Sendable {
        public var ages: [Int]
        public var home: String
        public var job: String
    }

    public struct Shopping: Codable, Equatable, Sendable {
        public var errands: Int
        public var standoutLead: Double
        public var visits: [String: [Int]]

        public func visits(_ trade: String) -> [Int] { visits[trade] ?? visits["default"] ?? [1, 3] }
    }

    public struct Regulars: Codable, Equatable, Sendable {
        public var share: Double
        public var shown: Int
        public var queueTolerance: [Double]
        public var priceTolerance: [Double]
        public var qualityFloor: [Double]
        public var happyQueueShare: Double
        public var happyPriceMargin: Double
        public var happyQualityMargin: Double
    }

    public struct Staff: Codable, Equatable, Sendable {
        public var walkLimit: Int
        public var walkPerMinute: Int
        public var transitPerMinute: Int
        public var transitWait: Int
        public var distanceScale: Double
        public var freeMinutes: Int
        public var percentPerMinute: Double
        public var fairRentShare: Double
        public var percentPerRentPoint: Double
        public var mostPercent: Int
        public var lookElsewherePercent: Int
        public var lookElsewhereChance: Double
        public var flatPerkPercent: Int
    }

    public struct TenantKind: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var stage: CityLifeStage
        public var rentPercent: Int
        public var wearPerWeek: Double
        public var complaintsPerYear: Double
        public var latePerYear: Double
        public var complaintWords: String
        public var stayMonths: [Int]
        public var weight: Double
    }

    public struct Tenants: Codable, Equatable, Sendable {
        public var offers: Int
        public var kinds: [TenantKind]
    }

    public var residents: Residents
    public var stages: [String: Stage]
    public var jobTitles: [String: [String]]
    public var awayJob: String
    public var shopping: Shopping
    public var regulars: Regulars
    public var reasons: [String: String]
    public var staff: Staff
    public var tenants: Tenants

    public func stage(_ stage: CityLifeStage) -> Stage { stages[stage.rawValue]! }

    public func text(_ reason: CityPersonReason) -> String { reasons[reason.rawValue] ?? reason.rawValue }

    public func tenantKind(_ id: String) -> TenantKind? { tenants.kinds.first { $0.id == id } }

    public static let bundled: PeopleTuning = {
        guard let url = Bundle.module.url(forResource: "people", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url),
              let tuning = try? JSONDecoder().decode(PeopleTuning.self, from: data) else {
            fatalError("people.json missing or invalid")
        }
        return tuning
    }()
}

enum PeopleDraw {
    static func unit(_ key: String) -> Double { HashedRandom.first(key) }

    static func index(_ key: String, count: Int) -> Int { min(count - 1, Int(unit(key) * Double(count))) }

    static func between(_ key: String, _ range: [Double]) -> Double { range[0] + (range[1] - range[0]) * unit(key) }

    static func between(_ key: String, _ range: [Int]) -> Int { range[0] + index(key, count: range[1] - range[0] + 1) }

    static func pick<T>(_ key: String, _ options: [T], id: (T) -> String, weight: (T) -> Double) -> T? {
        var found: (option: T, score: Double)?
        for option in options {
            let heavy = weight(option)
            guard heavy > 0 else { continue }
            let score = -log(max(unit("\(key)|\(id(option))"), 1e-12)) / heavy
            if found.map({ score < $0.score }) ?? true { found = (option, score) }
        }
        return found?.option
    }
}
