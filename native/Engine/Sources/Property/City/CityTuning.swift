import Foundation

public struct CityTuning: Codable, Equatable, Sendable {
    public struct LocalRules: Codable, Equatable, Sendable {
        public var quietHour: Int
        public var quietReach: Int
        public var quietCategories: [String]
        public var woodenStyles: [String]
        public var calmColours: [String]
        public var boldStyles: [String]
        public var nightBlocks: Int
    }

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
        public var borderPercent: Int
        public var townBelow: Int
        public var growthNoticeDays: Int
        public var townNoticeDays: Int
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
        public var minLandM2: Int?
        public var role: CityRole
        public var civic: String?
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
        public var landKind: BuildingKind
        public var landMille: Int
        public var mix: [Entry]
    }

    public struct Need: Codable, Equatable, Sendable {
        public var trade: String
        public var name: String
        public var use: String
        public var m2: Int
        public var minSize: Double
        public var maxSize: Double
        public var category: String
    }

    public struct Style: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var floorsMax: Int?
        public var modern: Bool?
    }

    public struct Zone: Codable, Equatable, Sendable {
        public var name: String
        public var inland: String
        public var maxSide: Int
        public var maxFloors: Int
        public var flatsFrom: Int
        public var rules: [String: Int]
        public var near: [Int]
    }

    public struct ExtraRule: Codable, Equatable, Sendable {
        public var id: String
        public var text: String
        public var area: Int
        public var categories: [String]
        public var maxFloors: Int
    }

    public struct Geography: Codable, Equatable, Sendable {
        public var shore: String
        public var hills: Int
        public var forest: Int

        public init(shore: String, hills: Int, forest: Int) {
            self.shore = shore
            self.hills = hills
            self.forest = forest
        }
    }

    public struct Road: Codable, Equatable, Sendable {
        public struct Patterns: Codable, Equatable, Sendable {
            public var centre: CityStreetPattern
            public var inner: CityStreetPattern
            public var suburb: CityStreetPattern
            public var industry: CityStreetPattern
        }

        public struct Floors: Codable, Equatable, Sendable {
            public var centre: Int
            public var inner: Int
            public var suburb: Int
            public var industry: Int
        }

        public var pattern: Patterns
        public var curviness: Int
        public var roundabouts: Int
        public var lights: Int
        public var driveSide: String
        public var centreLine: String
        public var edgeLine: String
        public var trams: Bool
        public var cycleTracks: Bool
        public var trees: Int
        public var floorsMax: Floors
        public var towerFloorsMax: Int

        public func pattern(_ area: CityArea) -> CityStreetPattern {
            switch area {
            case .centre, .oldTown: return pattern.centre
            case .riverside, .harbour: return pattern.inner
            case .suburbs: return pattern.suburb
            case .countryside: return pattern.industry
            }
        }

        public func floorCap(_ area: CityArea) -> Int {
            switch area {
            case .centre, .oldTown: return floorsMax.centre
            case .riverside: return floorsMax.inner
            case .harbour: return towerFloorsMax
            case .suburbs: return floorsMax.suburb
            case .countryside: return floorsMax.industry
            }
        }
    }

    public var rules: Rules
    public var roads: [String: Road]
    public var percentTiers: [Int]
    public var sizes: [String: [Int]]
    public var capitals: [String: String]
    public var rates: [String: Rate]
    public var areas: [Area]
    public var needs: [Need]
    public var streets: [String: [String]]
    public var styles: [String: [Style]]
    public var zones: [Zone]
    public var categories: [String: String]
    public var buildingCategories: [String: String]
    public var noisy: [String]
    public var extraRules: [ExtraRule]
    public var noiseReach: [String: Int]
    public var localRules: LocalRules
    public var inland: [String: [String]]
    public var geography: [String: Geography]
    public var plans: [String: String]
    public var floorMix: [String: [[Int]]]
    public var hoodNames: [String: [String]]

    public func style(_ id: String, country: String) -> Style? { styles(country: country).first { $0.id == id } }

    public func road(country: String) -> Road? { roads[country] }

    public func floorCap(country: String, area: CityArea) -> Int? { roads[country]?.floorCap(area) }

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
