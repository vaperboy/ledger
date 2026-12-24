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
    public var title: String
    public var tier: Int
    public var livingArea: Double
    public var plotArea: Double
    public var floorEquivalents: Double
    public var floors: Int
    public var buildingKindMansion: Bool
    public var garageSpaces: Int
    public var rooms: [HomeRoomID]
}

public struct HomeDesign: Equatable, Sendable, Identifiable {
    public var region: String
    public var number: Int
    public var classID: HomeClassID
    public var baseCost: Double
    public var area: Double
    public var minPlot: Double
    public var garageSpaces: Int
    public var rooms: [HomeRoomID]

    public var id: String { "\(region).\(number)" }
    public var picture: String { "home." + id }
    public var photo: String { picture + ".photo" }
    public var driveSpaces: Int { HomeArt.data.homes[picture]?.spots.count ?? 1 }
    public var parking: Int { driveSpaces + garageSpaces }
    public var buildingKind: BuildingKind { minPlot >= HomeCatalog.mansionPlot ? .mansion : .house }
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

    static let designCosts: [String: [Double]] = [
        "nordic": [480_000, 900_000, 1_700_000, 2_900_000, 7_600_000, 4_300_000],
        "europe": [520_000, 950_000, 1_800_000, 3_100_000, 8_200_000, 4_100_000],
        "usa": [460_000, 880_000, 1_650_000, 2_800_000, 7_000_000, 4_200_000],
        "warm": [420_000, 820_000, 1_550_000, 2_700_000, 6_600_000, 3_900_000],
    ]

    public static var designs: [HomeDesign] { HomeArt.regions.flatMap { region in classes.map { design(region: region, $0.id) } } }

    public static func design(region: String, _ id: HomeClassID) -> HomeDesign {
        let c = homeClass(id)
        let costs = designCosts[region] ?? designCosts["europe"] ?? []
        return HomeDesign(region: region, number: c.tier, classID: c.id, baseCost: costs.indices.contains(c.tier - 1) ? costs[c.tier - 1] : 0, area: c.livingArea,
                          minPlot: c.tier >= 5 ? mansionPlot : 250, garageSpaces: c.garageSpaces, rooms: c.rooms)
    }

    public static func design(countryCode: String, _ id: HomeClassID) -> HomeDesign { design(region: HomeArt.region(countryCode: countryCode), id) }
    public static let classes: [HomeClass] = [
        HomeClass(id: .studio, title: "Studio", tier: 1, livingArea: 34, plotArea: 60, floorEquivalents: 0.35, floors: 1, buildingKindMansion: false, garageSpaces: 0,
                  rooms: [.living, .kitchen]),
        HomeClass(id: .flat, title: "Flat", tier: 2, livingArea: 68, plotArea: 90, floorEquivalents: 0.65, floors: 1, buildingKindMansion: false, garageSpaces: 0,
                  rooms: [.living, .kitchen, .bedroom]),
        HomeClass(id: .terraced, title: "Terraced house", tier: 3, livingArea: 110, plotArea: 180, floorEquivalents: 1.2, floors: 2, buildingKindMansion: false, garageSpaces: 1,
                  rooms: [.living, .kitchen, .bedroom, .office, .terrace, .cellar, .garden]),
        HomeClass(id: .house, title: "Family house", tier: 4, livingArea: 180, plotArea: 450, floorEquivalents: 2, floors: 2, buildingKindMansion: false, garageSpaces: 2,
                  rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden, .pool]),
        HomeClass(id: .manor, title: "Large house", tier: 6, livingArea: 250, plotArea: 700, floorEquivalents: 2, floors: 2, buildingKindMansion: false, garageSpaces: 3,
                  rooms: [.living, .kitchen, .bedroom, .office, .terrace, .gallery, .cellar, .garden, .pool]),
        HomeClass(id: .villa, title: "Villa", tier: 5, livingArea: 320, plotArea: 900, floorEquivalents: 2, floors: 2, buildingKindMansion: true, garageSpaces: 4,
                  rooms: HomeRoomID.allCases),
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
