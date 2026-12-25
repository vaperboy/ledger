import Foundation
import GameCore
import Countries
import Businesses
import Property

public struct HomeRoomSetup: Codable, Equatable, Sendable {
    public var styles: [String: String] = [:]
    public var owned: [String] = []
    public var items: [String] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        styles = try c.decodeIfPresent([String: String].self, forKey: .styles) ?? [:]
        owned = try c.decodeIfPresent([String].self, forKey: .owned) ?? []
        items = try c.decodeIfPresent([String].self, forKey: .items) ?? []
    }
}

public struct HomeSetup: Codable, Equatable, Sendable {
    public var drive: [String] = []
    public var garage: [String] = []
    public var rooms: [String: HomeRoomSetup] = [:]
    public var garageLook: String?
    public var ownedLooks: [String]?
    public var garageExtended: Bool?
    public var garageReadyWeek: Int?

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        drive = try c.decodeIfPresent([String].self, forKey: .drive) ?? []
        garage = try c.decodeIfPresent([String].self, forKey: .garage) ?? []
        rooms = try c.decodeIfPresent([String: HomeRoomSetup].self, forKey: .rooms) ?? [:]
        garageLook = try c.decodeIfPresent(String.self, forKey: .garageLook)
        ownedLooks = try c.decodeIfPresent([String].self, forKey: .ownedLooks)
        garageExtended = try c.decodeIfPresent(Bool.self, forKey: .garageExtended)
        garageReadyWeek = try c.decodeIfPresent(Int.self, forKey: .garageReadyWeek)
    }
}

public struct HomeShown: Codable, Equatable, Sendable {
    public var signature: String
    public var day: Int

    public init(signature: String, day: Int) {
        self.signature = signature
        self.day = day
    }
}

public struct HomesRecord: Codable, Equatable, Sendable {
    public var main: String?
    public var homes: [String: HomeSetup] = [:]
    public var taken: [String] = []
    public var plaques: [String] = []
    public var museum: String?
    public var online: [String] = []
    public var shown: [String: HomeShown] = [:]
    public var expect: [Int]?
    public var wanted: String?
    public var landSize: Double?
    public var tenancies: [HomeTenancy] = []
    public var auctionsOpen: Bool?
    public var repossessions: [HomeRepossession] = []
    public var museumHome: String?
    public var museumTrophies: [String] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        main = try c.decodeIfPresent(String.self, forKey: .main)
        homes = try c.decodeIfPresent([String: HomeSetup].self, forKey: .homes) ?? [:]
        taken = try c.decodeIfPresent([String].self, forKey: .taken) ?? []
        plaques = try c.decodeIfPresent([String].self, forKey: .plaques) ?? []
        museum = try c.decodeIfPresent(String.self, forKey: .museum)
        online = try c.decodeIfPresent([String].self, forKey: .online) ?? []
        shown = try c.decodeIfPresent([String: HomeShown].self, forKey: .shown) ?? [:]
        expect = try c.decodeIfPresent([Int].self, forKey: .expect)
        wanted = try c.decodeIfPresent(String.self, forKey: .wanted)
        landSize = try c.decodeIfPresent(Double.self, forKey: .landSize)
        tenancies = try c.decodeIfPresent([HomeTenancy].self, forKey: .tenancies) ?? []
        auctionsOpen = try c.decodeIfPresent(Bool.self, forKey: .auctionsOpen)
        repossessions = try c.decodeIfPresent([HomeRepossession].self, forKey: .repossessions) ?? []
        museumHome = try c.decodeIfPresent(String.self, forKey: .museumHome)
        museumTrophies = try c.decodeIfPresent([String].self, forKey: .museumTrophies) ?? []
    }
}

enum HomeDetail {
    static let sale = "hs"
    static let homeClass = "hc"
    static let paid = "hp"
    static let title = "ht"
}

public enum HomeKey {
    public static func building(_ id: Int) -> String { "b\(id)" }
    public static func luxury(_ id: Int) -> String { "l\(id)" }
    public static func rented(_ id: Int) -> String { "r\(id)" }
    public static func buildingID(_ key: String) -> Int? { key.first == "b" ? Int(key.dropFirst()) : nil }
    public static func luxuryID(_ key: String) -> Int? { key.first == "l" ? Int(key.dropFirst()) : nil }
}

public enum HomeLetting: Equatable, Sendable {
    case none
    case offered(monthlyRent: Double, listingID: Int)
    case let_(monthlyRent: Double, tenant: String)
    case luxuryRented(weekly: Double)
}

public struct Home: Identifiable, Equatable, Sendable {
    public var id: String
    public var classID: HomeClassID
    public var className: String
    public var tier: Int
    public var title: String
    public var countryCode: String
    public var cityID: String
    public var cityName: String
    public var district: String
    public var area: Double
    public var value: Double
    public var paid: Double
    public var designID: String
    public var isLuxury: Bool
    public var luxuryItemID: String
    public var isMain: Bool
    public var driveSpaces: Int
    public var garageSpaces: Int
    public var rooms: [HomeRoomID]
    public var letting: HomeLetting
    public var tenancy: HomeTenancy?
    public var garageExtended = false

    public var garageBay: ParkingBay { HomeParking.garageBay(design: designID, luxury: isLuxury, extended: garageExtended) }
    public var driveBay: ParkingBay { HomeParking.driveBay(design: designID, luxury: isLuxury) }
    public var buildingRef: AssetRef? { HomeKey.buildingID(id).map { AssetRef(kind: .building, id: $0) } }
    public var isRented: Bool { tenancy?.lease.tenant == true }
    public var carSpaces: Int { driveSpaces + garageSpaces }
    public var isLet: Bool {
        if case .none = letting { return false }
        return true
    }
}

extension GameState {
    static let homesKey = "homes"

    public var homesRecord: HomesRecord {
        get { (rest[Self.homesKey] ?? .null).decoded(as: HomesRecord.self) ?? HomesRecord() }
        set { rest[Self.homesKey] = newValue == HomesRecord() ? nil : JSONValue(encoding: newValue) }
    }

    var luxuryRecords: [JSONValue] {
        get { rest[StateKey.luxury]?.array ?? [] }
        set { rest[StateKey.luxury] = .array(newValue) }
    }

    func homeClassID(of building: Building) -> HomeClassID {
        if let raw = holdings.record(building.assetRef)?.detail[HomeDetail.homeClass]?.string, let id = HomeClassID(rawValue: raw) { return id }
        return building.kind == .mansion ? .villa : .house
    }

    func wantedPlotSize(_ kind: BuildingKind) -> Double? {
        guard let size = homesRecord.landSize, (size >= HomeCatalog.mansionPlot ? BuildingKind.mansion : .house) == kind else { return nil }
        return size
    }

    public func homeBuildings() -> [Building] {
        buildingsOwned().filter { b in
            guard b.kind == .house || b.kind == .mansion else { return false }
            if case .usedByBusiness = b.use { return false }
            return true
        }
    }
}

public extension GameEngine {
    func homes() -> [Home] {
        let record = state.homesRecord
        var out: [Home] = state.homeBuildings().map { home(building: $0, record: record) }
        for piece in luxuryPieces where piece.item.category == "homes" && piece.companyID == 0 {
            out.append(home(luxury: piece, record: record))
        }
        out += record.tenancies.filter(\.lease.tenant).map { home(rented: $0, record: record) }
        return out.sorted { ($0.isMain ? 0 : 1, $0.id) < ($1.isMain ? 0 : 1, $1.id) }
    }

    func home(_ key: String) -> Home? { homes().first { $0.id == key } }

    func home(buildingID: Int) -> Home? { home(HomeKey.building(buildingID)) }

    func homeKey(cityPlaceID: String) -> String? {
        guard let ref = state.cityRecord(placeID: cityPlaceID)?.ref, ref.kind == .building else { return nil }
        return home(buildingID: ref.id)?.id
    }

    func home(listed assets: [AssetRef]) -> Home? { assets.first { $0.kind == .building }.flatMap { home(buildingID: $0.id) } }

    private func cityName(_ country: String, _ city: String) -> String {
        data.countries[country]?.city(city)?.name ?? city.capitalized
    }

    private func home(building b: Building, record: HomesRecord) -> Home {
        let key = HomeKey.building(b.id)
        let c = HomeCatalog.homeClass(state.homeClassID(of: b))
        let design = HomeCatalog.design(countryCode: b.plot.country, c.id)
        let mansion = b.kind == .mansion && state.holdings.record(b.assetRef)?.detail[HomeDetail.homeClass] == nil
        let title = state.holdings.record(b.assetRef)?.detail[HomeDetail.title]?.string ?? "\(mansion ? "Mansion" : "House") in \(b.plot.district)"
        let paid = state.holdings.record(b.assetRef)?.detail[HomeDetail.paid]?.double ?? b.plot.price + b.buildCost
        let tenancy = record.tenancies.first { !$0.lease.tenant && $0.lease.buildingID == b.id }
        var letting = HomeLetting.none
        if let lease = placeLease(b.assetRef) {
            letting = .let_(monthlyRent: lease.monthlyRent, tenant: tenancy?.lease.otherName ?? lease.tenantName)
        } else if let offer = rentOffer(b.assetRef) {
            letting = .offered(monthlyRent: offer.monthlyRent, listingID: offer.listingID)
        }
        return Home(id: key, classID: c.id, className: mansion ? "Mansion" : design.title, tier: c.tier, title: title, countryCode: b.plot.country, cityID: b.plot.city,
                    cityName: cityName(b.plot.country, b.plot.city), district: b.plot.district, area: mansion ? 500 : design.area, value: state.buildingValue(b.assetRef), paid: paid,
                    designID: design.id, isLuxury: false, luxuryItemID: "", isMain: record.main == key, driveSpaces: HomeArt.driveSpaces(countryCode: b.plot.country, tier: c.tier), garageSpaces: mansion ? 6 : design.garageSpaces,
                    rooms: mansion ? HomeRoomID.allCases : design.rooms, letting: letting, tenancy: tenancy, garageExtended: record.homes[key]?.garageExtended ?? false)
    }

    private func home(rented t: HomeTenancy, record: HomesRecord) -> Home {
        let row = t.lease
        let design = HomeCatalog.designs.first { $0.id == row.design } ?? HomeCatalog.design(countryCode: row.countryCode, .house)
        let c = HomeCatalog.homeClass(design.classID)
        return Home(id: t.key, classID: c.id, className: design.title, tier: c.tier, title: row.title, countryCode: row.countryCode, cityID: row.city,
                    cityName: cityName(row.countryCode, row.city), district: row.district, area: design.area, value: 0, paid: 0, designID: design.id, isLuxury: false, luxuryItemID: "",
                    isMain: record.main == t.key, driveSpaces: design.driveSpaces, garageSpaces: design.garageSpaces, rooms: design.rooms, letting: .none, tenancy: t)
    }

    private func home(luxury piece: Luxury.Piece, record: HomesRecord) -> Home {
        let key = HomeKey.luxury(piece.id)
        return Home(id: key, classID: .villa, className: "Luxury home", tier: 5, title: piece.item.name, countryCode: state.homeCountryCode, cityID: "", cityName: piece.item.detail,
                    district: "", area: 600, value: piece.value, paid: piece.paid, designID: "", isLuxury: true, luxuryItemID: piece.item.id, isMain: record.main == key,
                    driveSpaces: HomeArt.driveSpaces(countryCode: state.homeCountryCode, tier: 5), garageSpaces: HomeCatalog.luxuryGarage[piece.item.id] ?? 6, rooms: HomeRoomID.allCases,
                    letting: piece.use == "rent" ? .luxuryRented(weekly: piece.weeklyIncome) : .none, tenancy: nil)
    }
}
