import Foundation

public struct CityTuning: Codable, Equatable, Sendable {
    public struct Rules: Codable, Equatable, Sendable {
        public var layoutVersion: Int
        public var lotsPerBlock: Int
        public var growthFullPercent: Int
        public var hoardFreeShare: Double
        public var hoardSteep: Double
        public var shareMinimumPlaces: Int
        public var landTaxBasePpm: Int
        public var landTaxSharePpm: Int
        public var emptyPlotStepPercent: Int
        public var emptyPlotCapPercent: Int
        public var emptyLeaseDays: Int
        public var sellBackPercent: Int
        public var depositMonths: Int
        public var placesPerCompany: Int
        public var missedPeriodsLimit: Int
        public var cityBusyPercent: Int
        public var botFillPercent: Int
        public var walkDistance: Int
        public var residentM2: Int
        public var workerM2: Int
        public var customerM2: Int
    }

    public struct Rate: Codable, Equatable, Sendable {
        public var price: Int
        public var rent: Int
    }

    public struct Entry: Codable, Equatable, Sendable {
        public var kind: CityPlaceKind
        public var use: String
        public var m2: Int
        public var uses: [String]
        public var land: Bool
    }

    public struct Area: Codable, Equatable, Sendable {
        public var name: String
        public var district: String
        public var pricePercent: Int
        public var footfall: Int
        public var floorsMin: Int
        public var floorsMax: Int
        public var step: Int
        public var hours: [Int]
        public var mix: [Entry]
    }

    public struct Need: Codable, Equatable, Sendable {
        public var trade: String
        public var name: String
        public var use: String
        public var m2: Int
        public var minSize: Double
        public var maxSize: Double
    }

    public struct Style: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
    }

    public var rules: Rules
    public var percentTiers: [Int]
    public var cityTierLimits: [Int]
    public var cityTierCycles: [Int]
    public var rates: [String: Rate]
    public var areas: [Area]
    public var needs: [Need]
    public var streets: [String: [String]]
    public var styles: [String: [Style]]

    public func styles(country: String) -> [Style] { styles[country] ?? [] }

    public func allows(style: String, country: String) -> Bool { styles(country: country).contains { $0.id == style } }

    public func area(_ area: CityArea) -> Area { areas[area.rawValue] }

    public func need(trade: String) -> Need? { needs.first { $0.trade == trade } }

    public static let bundled: CityTuning = {
        guard let url = Bundle.module.url(forResource: "city", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url),
              let tuning = try? JSONDecoder().decode(CityTuning.self, from: data) else {
            fatalError("city.json missing or invalid")
        }
        return tuning
    }()
}
