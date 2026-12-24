import Foundation
import Property
import GameCore

public enum HomeClassID: String, Codable, CaseIterable, Sendable {
    case studio, flat, terraced, house, manor, villa
}

public enum HomeRoomID: String, Codable, CaseIterable, Sendable {
    case living, kitchen, bedroom, office, terrace, gallery, cellar, garden, pool, dock

    public var title: String {
        switch self {
        case .living: return "Living room"
        case .kitchen: return "Kitchen"
        case .bedroom: return "Bedroom"
        case .office: return "Study"
        case .terrace: return "Terrace"
        case .gallery: return "Gallery"
        case .cellar: return "Wine cellar"
        case .garden: return "Garden"
        case .pool: return "Pool"
        case .dock: return "Dock"
        }
    }

    public var isOutdoor: Bool { [.terrace, .garden, .pool, .dock].contains(self) }
}

public enum HomeItemKind: String, Codable, Sendable { case art, watches, wine, yacht, object }

public struct HomeClass: Equatable, Sendable {
    public var id: HomeClassID
    public var tier: Int
}

public struct HomeDesign: Equatable, Sendable, Identifiable {
    public var region: String
    public var number: Int
    public var classID: HomeClassID
    public var title: String
    public var baseCost: Double
    public var area: Double
    public var floors: Int
    public var plot: Double
    public var garageSpaces: Int
    public var rooms: [HomeRoomID]

    public var id: String { "\(region).\(number)" }
    public var picture: String { "home." + id }
    public var photo: String { picture + ".photo" }
    public var driveSpaces: Int { HomeArt.data.homes[picture]?.spots.count ?? 1 }
    public var parking: Int { driveSpaces + garageSpaces }
    public var hasPool: Bool { rooms.contains(.pool) }
    public var minPlot: Double { plot >= HomeCatalog.mansionPlot ? HomeCatalog.mansionPlot : 250 }
    public var buildingKind: BuildingKind { plot >= HomeCatalog.mansionPlot ? .mansion : .house }
}

public enum HomeStyleSlot: String, Codable, CaseIterable, Sendable {
    case floor, walls, furniture, light

    public var title: String {
        switch self {
        case .floor: return "Floor"
        case .walls: return "Walls"
        case .furniture: return "Furniture"
        case .light: return "Light"
        }
    }
}

public struct HomeStyle: Equatable, Sendable, Identifiable {
    public var id: String
    public var slot: HomeStyleSlot
    public var title: String
    public var basePrice: Double
}

public struct WineKind: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var basePrice: Double
    public var yearlyGain: Double
    public var peakYears: Double

    public static let declinePerYear = 0.05
    public static let floorShare = 0.5

    public func ageFactor(years: Double) -> Double {
        let age = max(0, years)
        let rise = 1 + yearlyGain * min(age, peakYears)
        guard age > peakYears else { return rise }
        return rise * max(Self.floorShare, 1 - Self.declinePerYear * (age - peakYears))
    }
}

public enum HomeCollectionID: String, Codable, CaseIterable, Sendable {
    case cellar, gallery, watches, garage, abroad

    public var title: String {
        switch self {
        case .cellar: return "The full cellar"
        case .gallery: return "A gallery of your own"
        case .watches: return "The watch case"
        case .garage: return "A garage of five"
        case .abroad: return "Homes in three countries"
        }
    }

    public var target: Int {
        switch self {
        case .cellar: return 6
        case .gallery: return 4
        case .watches: return 3
        case .garage: return 5
        case .abroad: return 3
        }
    }
}

public struct HomeCollectionRead: Equatable, Sendable, Identifiable {
    public var id: HomeCollectionID
    public var have: Int
    public var target: Int
    public var earned: Bool
}

public enum HomeCatalog {
    public static let mansionPlot = 1_200.0

    public static let designs: [HomeDesign] = [
        HomeDesign(region: "nordic", number: 1, classID: .studio, title: "Fishing cottage", baseCost: 480_000, area: 60, floors: 2, plot: 300, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom]),
        HomeDesign(region: "nordic", number: 2, classID: .flat, title: "Red wooden house", baseCost: 900_000, area: 95, floors: 2, plot: 450, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .terrace, .garden]),
        HomeDesign(region: "nordic", number: 3, classID: .terraced, title: "Hillside house", baseCost: 1_700_000, area: 150, floors: 1, plot: 700, garageSpaces: 1,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .garden]),
        HomeDesign(region: "nordic", number: 4, classID: .house, title: "Dark timber villa", baseCost: 2_900_000, area: 200, floors: 2, plot: 800, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden]),
        HomeDesign(region: "nordic", number: 5, classID: .villa, title: "Fjord villa", baseCost: 7_600_000, area: 360, floors: 2, plot: 1_500, garageSpaces: 2,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden, .pool]),
        HomeDesign(region: "nordic", number: 6, classID: .manor, title: "Tower villa", baseCost: 4_300_000, area: 260, floors: 2, plot: 900, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden]),
        HomeDesign(region: "europe", number: 1, classID: .studio, title: "Brick townhouse", baseCost: 520_000, area: 80, floors: 2, plot: 250, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .garden]),
        HomeDesign(region: "europe", number: 2, classID: .flat, title: "Bay window house", baseCost: 950_000, area: 130, floors: 2, plot: 300, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .cellar, .garden]),
        HomeDesign(region: "europe", number: 3, classID: .terraced, title: "Round tower house", baseCost: 1_800_000, area: 170, floors: 2, plot: 450, garageSpaces: 1,
                   rooms: [.living, .kitchen, .bedroom, .office, .cellar, .garden]),
        HomeDesign(region: "europe", number: 4, classID: .house, title: "Georgian house", baseCost: 3_100_000, area: 280, floors: 2, plot: 1_000, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden]),
        HomeDesign(region: "europe", number: 5, classID: .villa, title: "French manor", baseCost: 8_200_000, area: 650, floors: 3, plot: 3_000, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden, .pool]),
        HomeDesign(region: "europe", number: 6, classID: .manor, title: "Stone farmhouse", baseCost: 4_100_000, area: 300, floors: 2, plot: 1_100, garageSpaces: 1,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .cellar, .garden]),
        HomeDesign(region: "usa", number: 1, classID: .studio, title: "Old porch house", baseCost: 460_000, area: 75, floors: 2, plot: 400, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .terrace, .garden]),
        HomeDesign(region: "usa", number: 2, classID: .flat, title: "Brick ranch house", baseCost: 880_000, area: 130, floors: 1, plot: 700, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .garden]),
        HomeDesign(region: "usa", number: 3, classID: .terraced, title: "Victorian house", baseCost: 1_650_000, area: 210, floors: 2, plot: 650, garageSpaces: 1,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .cellar, .garden]),
        HomeDesign(region: "usa", number: 4, classID: .house, title: "Craftsman house", baseCost: 2_800_000, area: 220, floors: 2, plot: 750, garageSpaces: 2,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .cellar, .garden]),
        HomeDesign(region: "usa", number: 5, classID: .villa, title: "Stone mansion", baseCost: 7_000_000, area: 520, floors: 2, plot: 2_500, garageSpaces: 3,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden, .pool]),
        HomeDesign(region: "usa", number: 6, classID: .manor, title: "Desert villa", baseCost: 4_200_000, area: 310, floors: 2, plot: 1_500, garageSpaces: 2,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .garden, .pool]),
        HomeDesign(region: "warm", number: 1, classID: .studio, title: "Whitewashed cottage", baseCost: 420_000, area: 45, floors: 1, plot: 250, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .garden]),
        HomeDesign(region: "warm", number: 2, classID: .flat, title: "Arcade bungalow", baseCost: 820_000, area: 140, floors: 1, plot: 600, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .garden]),
        HomeDesign(region: "warm", number: 3, classID: .terraced, title: "Roof terrace house", baseCost: 1_550_000, area: 160, floors: 2, plot: 400, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .garden]),
        HomeDesign(region: "warm", number: 4, classID: .house, title: "Garden pavilions", baseCost: 2_700_000, area: 220, floors: 2, plot: 800, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .garden]),
        HomeDesign(region: "warm", number: 5, classID: .villa, title: "Cove villa", baseCost: 6_600_000, area: 450, floors: 2, plot: 2_000, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden, .pool]),
        HomeDesign(region: "warm", number: 6, classID: .manor, title: "Courtyard riad", baseCost: 3_900_000, area: 330, floors: 2, plot: 1_100, garageSpaces: 0,
                   rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .garden, .pool]),
    ]

    public static func design(region: String, _ id: HomeClassID) -> HomeDesign {
        designs.first { $0.region == region && $0.classID == id } ?? designs.first { $0.region == "europe" && $0.classID == id } ?? designs[0]
    }

    public static func design(countryCode: String, _ id: HomeClassID) -> HomeDesign { design(region: HomeArt.region(countryCode: countryCode), id) }

    public static let classes: [HomeClass] = [
        HomeClass(id: .studio, tier: 1), HomeClass(id: .flat, tier: 2), HomeClass(id: .terraced, tier: 3), HomeClass(id: .house, tier: 4),
        HomeClass(id: .manor, tier: 6), HomeClass(id: .villa, tier: 5),
    ]

    public static func homeClass(_ id: HomeClassID) -> HomeClass { classes.first { $0.id == id } ?? classes[0] }

    public static let luxuryGarage: [String: Int] = ["h3": 5, "h4": 6, "h1": 10, "h2": 12]

    public static let styles: [HomeStyle] = [
        HomeStyle(id: "oak", slot: .floor, title: "Oak", basePrice: 0),
        HomeStyle(id: "tile", slot: .floor, title: "Tile", basePrice: 18_000),
        HomeStyle(id: "stone", slot: .floor, title: "Stone", basePrice: 42_000),
        HomeStyle(id: "marble", slot: .floor, title: "Marble", basePrice: 150_000),
        HomeStyle(id: "white", slot: .walls, title: "White", basePrice: 0),
        HomeStyle(id: "warm", slot: .walls, title: "Warm", basePrice: 8_000),
        HomeStyle(id: "deep", slot: .walls, title: "Deep blue", basePrice: 12_000),
        HomeStyle(id: "panel", slot: .walls, title: "Wood panel", basePrice: 35_000),
        HomeStyle(id: "simple", slot: .furniture, title: "Simple", basePrice: 0),
        HomeStyle(id: "modern", slot: .furniture, title: "Modern", basePrice: 90_000),
        HomeStyle(id: "classic", slot: .furniture, title: "Classic", basePrice: 140_000),
        HomeStyle(id: "designer", slot: .furniture, title: "Designer", basePrice: 450_000),
        HomeStyle(id: "daylight", slot: .light, title: "Daylight", basePrice: 0),
        HomeStyle(id: "soft", slot: .light, title: "Soft", basePrice: 6_000),
        HomeStyle(id: "evening", slot: .light, title: "Evening", basePrice: 15_000),
    ]

    public static func slots(for room: HomeRoomID) -> [HomeStyleSlot] { room.isOutdoor ? [.furniture, .light] : HomeStyleSlot.allCases }

    public static func styles(_ slot: HomeStyleSlot) -> [HomeStyle] { styles.filter { $0.slot == slot } }

    public static func style(_ slot: HomeStyleSlot, _ id: String) -> HomeStyle? { styles.first { $0.slot == slot && $0.id == id } }

    public static func capacity(_ room: HomeRoomID, kind: HomeItemKind) -> Int {
        switch (room, kind) {
        case (.living, .art), (.office, .art), (.bedroom, .art): return 2
        case (.bedroom, .watches), (.office, .watches): return 2
        case (.living, .object), (.office, .object), (.bedroom, .object): return 2
        case (.kitchen, .wine): return 2
        case (.gallery, .art), (.gallery, .watches), (.gallery, .object): return 10
        case (.cellar, .wine): return 24
        case (.dock, .yacht): return 1
        default: return 0
        }
    }

    public static let wines: [WineKind] = [
        WineKind(id: "v1", name: "Harbour red", basePrice: 2_500, yearlyGain: 0.04, peakYears: 5),
        WineKind(id: "v2", name: "Old vine white", basePrice: 8_000, yearlyGain: 0.05, peakYears: 6),
        WineKind(id: "v3", name: "Hillside reserve", basePrice: 22_000, yearlyGain: 0.06, peakYears: 8),
        WineKind(id: "v4", name: "Cellar vintage champagne", basePrice: 60_000, yearlyGain: 0.06, peakYears: 12),
        WineKind(id: "v5", name: "Grand estate claret", basePrice: 180_000, yearlyGain: 0.07, peakYears: 18),
        WineKind(id: "v6", name: "Century port", basePrice: 500_000, yearlyGain: 0.08, peakYears: 25),
    ]

    public static func wine(_ id: String) -> WineKind? { wines.first { $0.id == id } }

    public static let streets = ["Hill View", "Station Road", "Harbour Lane", "Birch Street", "Mill Court", "Orchard Way", "Park Terrace", "Garden Row", "Lake Drive", "Church Walk"]

    public static let buyingYield = 0.04
    public static let sellFee = 0.04
    public static let yearlyPropertyTax = 0.003
    public static let weeklyPowerPerSquareMetre = 6.0
}
