import Foundation
import GameCore
import Businesses
import Finance
import Property

public struct HomePackage: Codable, Equatable, Sendable {
    public var buildingID: Int
    public var classID: HomeClassID
    public var design: String
    public var mansion: Bool
    public var title: String
    public var countryCode: String
    public var cityID: String
    public var district: String
    public var plotArea: Double
    public var landPrice: Double
    public var floors: Int
    public var finish: Int
    public var buildCost: Double
    public var condition: Double
    public var value: Double
    public var rooms: [String: HomeRoomSetup]
    public var garageLook: String? = nil
    public var garageExtended: Bool? = nil
}

public struct HomeVisit: Codable, Equatable, Sendable {
    public struct Car: Codable, Equatable, Sendable {
        public var title: String
        public var style: String
        public var artItemID: String
        public var onDrive: Bool
    }

    public struct Thing: Codable, Equatable, Sendable {
        public var title: String
        public var kind: String
        public var artItemID: String
        public var room: String
        public var note: String? = nil
        public var year: Int? = nil
    }

    public var homeKey: String
    public var title: String
    public var className: String
    public var tier: Int
    public var countryCode: String
    public var cityName: String
    public var rooms: [String: [String: String]]
    public var cars: [Car]
    public var things: [Thing]
    public var plaques: [String]
    public var garageLook: String? = nil
    public var museum: Bool? = nil
    public var placeID: String? = nil
}

public extension HomeVisit {
    var signature: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in (try? encoder.encode(self)) ?? Data() {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}

public struct HomePriceRange: Equatable, Sendable {
    public var low: Double
    public var high: Double

    public init?(low: Double, high: Double) {
        let from = low.rounded(.up)
        let to = high.rounded(.down)
        guard from > 0, to >= from else { return nil }
        self.low = from
        self.high = to
    }

    public var step: Double { max(1, ((high - low) / 100).rounded()) }

    public func allows(_ price: Double) -> Bool { price >= low && price <= high }

    public func clamp(_ price: Double) -> Double { min(high, max(low, price.rounded())) }
}

public struct HomeShare: Equatable, Sendable {
    public var key: String
    public var visit: HomeVisit
    public var signature: String
}

public enum HomeShowRules {
    public static func due(shown: HomeShown, signature: String, today: Int, leaving: Bool) -> Bool {
        shown.signature != signature && (leaving || shown.day != today)
    }
}

public extension GameEngine {
    func isHomeShown(_ key: String) -> Bool { state.homesRecord.shown[key] != nil }

    func homeShare(_ key: String) -> HomeShare? {
        homeVisit(key).map { HomeShare(key: key, visit: $0, signature: $0.signature) }
    }

    func homeSharesDue(today: Int, leaving: Bool) -> [HomeShare] {
        state.homesRecord.shown.sorted { $0.key < $1.key }.compactMap { key, shown in
            guard let share = homeShare(key), HomeShowRules.due(shown: shown, signature: share.signature, today: today, leaving: leaving) else { return nil }
            return share
        }
    }

    mutating func noteHomeShown(_ key: String, signature: String, today: Int) {
        update { s, _, _ in
            var record = s.homesRecord
            record.shown[key] = HomeShown(signature: signature, day: today)
            s.homesRecord = record
        }
    }

    mutating func noteHomeHidden(_ key: String) {
        update { s, _, _ in
            var record = s.homesRecord
            record.shown[key] = nil
            s.homesRecord = record
        }
    }

    func wantedHomeDesign(plotID: Int) -> HomeDesign? {
        guard let id = state.homesRecord.wanted.flatMap(HomeClassID.init(rawValue:)), let land = state.plot(AssetRef(kind: .plot, id: plotID)) else { return nil }
        return HomeCatalog.design(countryCode: land.country, id)
    }

    mutating func expectBuiltHome(_ classID: HomeClassID? = nil) {
        update { s, _, _ in
            var record = s.homesRecord
            record.wanted = classID?.rawValue
            record.landSize = classID.map { HomeCatalog.design(countryCode: s.homeCountryCode, $0).plot }
            record.expect = s.homeBuildings().map(\.id).sorted()
            s.homesRecord = record
        }
    }

    func builtHome() -> String? {
        guard let before = state.homesRecord.expect else { return nil }
        let known = Set(before)
        let new = state.homeBuildings().filter { !known.contains($0.id) && state.holdings.record($0.assetRef)?.detail[HomeDetail.title] == nil }
        return new.map(\.id).max().map(HomeKey.building)
    }

    mutating func forgetHomePlotSize() {
        guard state.homesRecord.landSize != nil else { return }
        update { s, _, _ in
            var record = s.homesRecord
            record.landSize = nil
            s.homesRecord = record
        }
    }

    mutating func clearBuiltHome() {
        update { s, _, _ in
            var record = s.homesRecord
            record.expect = nil
            record.wanted = nil
            record.landSize = nil
            s.homesRecord = record
        }
    }

    func homePackage(_ key: String) -> HomePackage? {
        guard let home = home(key), let ref = home.buildingRef, let b = state.building(ref), homeSaleQuote(key)?.refusal == nil else { return nil }
        var rooms = state.homesRecord.homes[key]?.rooms ?? [:]
        for (name, var room) in rooms {
            room.items = []
            rooms[name] = room
        }
        return HomePackage(buildingID: b.id, classID: home.classID, design: home.designID, mansion: b.kind == .mansion, title: home.title, countryCode: b.plot.country, cityID: b.plot.city, district: b.plot.district,
                           plotArea: b.plot.sizeM2, landPrice: b.plot.price, floors: b.floors, finish: b.luxury, buildCost: b.buildCost, condition: b.condition, value: home.value, rooms: rooms,
                           garageLook: state.homesRecord.homes[key]?.garageLook, garageExtended: state.homesRecord.homes[key]?.garageExtended)
    }

    func homeVisit(_ key: String) -> HomeVisit? {
        guard let home = home(key) else { return nil }
        var rooms: [String: [String: String]] = [:]
        for room in home.rooms {
            guard let read = homeRoom(key, room) else { continue }
            rooms[room.rawValue] = Dictionary(uniqueKeysWithValues: read.chosen.map { ($0.key.rawValue, $0.value) })
        }
        let cars = parkedCars(in: key).map { HomeVisit.Car(title: $0.title, style: $0.style.rawValue, artItemID: $0.artItemID, onDrive: $0.onDrive) }
        let things = homeThings().filter { $0.homeID == key }.map { HomeVisit.Thing(title: $0.title, kind: $0.kind.rawValue, artItemID: $0.artItemID, room: $0.room?.rawValue ?? "",
                                                                                                  note: Luxury.item($0.artItemID)?.detail, year: purchaseYear($0.id)) }
        let exhibited = museumHome == key && museumIsOpen
        return HomeVisit(homeKey: key, title: home.title, className: home.className, tier: home.tier, countryCode: home.countryCode, cityName: home.cityName, rooms: rooms,
                         cars: cars, things: exhibited ? things + museumTrophyThings() : things, plaques: state.homesRecord.plaques, garageLook: state.homesRecord.homes[key]?.garageLook,
                         museum: exhibited ? true : nil, placeID: home.buildingRef.flatMap { state.cityPlaceID(of: $0) })
    }

    @discardableResult
    mutating func receiveBoughtHome(_ package: HomePackage, saleID: String, price: Double) -> String? {
        if let made = state.homeBuildings().first(where: { state.holdings.record($0.assetRef)?.detail[HomeDetail.sale]?.string == saleID }) { return HomeKey.building(made.id) }
        guard !state.homesRecord.online.contains(saleID) else { return nil }
        var key = ""
        update { s, _, _ in
            s.ensureDistricts(country: package.countryCode, city: package.cityID)
            let index = s.districtIndex(country: package.countryCode, city: package.cityID, name: package.district)
            let plot = Plot(id: s.makeID(), country: package.countryCode, city: package.cityID, district: package.district, sizeM2: package.plotArea, price: package.landPrice,
                            districtIndexAtPricing: index)
            let building = Building(id: s.makeID(), owner: s.playerOwner, kind: package.mansion ? .mansion : .house, plot: plot, floors: package.floors, luxury: package.finish,
                                    buildCost: package.buildCost, condition: package.condition)
            s.addLandUsed(country: package.countryCode, m2: package.plotArea)
            s.writeBuilding(building, value: package.value)
            s.setBuildingDetail(building.assetRef, HomeDetail.homeClass, .string(package.classID.rawValue))
            s.setBuildingDetail(building.assetRef, HomeDetail.paid, .number(price))
            s.setBuildingDetail(building.assetRef, HomeDetail.title, .string(package.title))
            s.setBuildingDetail(building.assetRef, HomeDetail.sale, .string(saleID))
            key = HomeKey.building(building.id)
            var record = s.homesRecord
            var setup = HomeSetup()
            setup.rooms = package.rooms
            setup.garageLook = package.garageLook
            setup.ownedLooks = package.garageLook.map { [$0] }
            setup.garageExtended = package.garageExtended
            record.homes[key] = setup
            record.online = Array((record.online + [saleID]).suffix(200))
            s.homesRecord = record
        }
        refreshHomeCollections()
        return key
    }

    static func releaseHome(_ s: inout GameState, building: Building, saleID: String) {
        let key = HomeKey.building(building.id)
        _ = try? s.holdings.remove(building.assetRef)
        s.addLandUsed(country: building.plot.country, m2: -building.plot.sizeM2)
        var record = s.homesRecord
        record.homes[key] = nil
        record.shown[key] = nil
        if record.main == key { record.main = nil }
        if record.museumHome == key { record.museumHome = nil }
        record.online = Array((record.online + [saleID]).suffix(200))
        s.homesRecord = record
    }
}

public struct HomeRentOffer: Equatable, Sendable {
    public var buildingID: Int
    public var design: String
    public var countryCode: String
    public var cityID: String
    public var district: String
    public var title: String
    public var monthlyRent: Double
}

public extension GameEngine {
    func homeRentOffers() -> [HomeRentOffer] {
        homes().compactMap { home in
            guard !home.designID.isEmpty, let id = home.buildingRef?.id, case .offered(let rent, _) = home.letting else { return nil }
            return HomeRentOffer(buildingID: id, design: home.designID, countryCode: home.countryCode, cityID: home.cityID, district: home.district, title: home.title, monthlyRent: rent)
        }
    }
}

enum HomeSettlements {
    static func book(_ s: inout GameState, _ item: OnlineSettlement, data: GameData) -> Bool {
        let price: Double = max(0, item.meta["price"].double)
        let saleID: String = item.meta["homeListingID"].string
        switch item.kind {
        case "home_buy":
            guard price > 0 else { return true }
            Payments.playerPays(&s, price, label: item.label.isEmpty ? "Home" : item.label)
        case "home_sale":
            let got: Double = max(0, price - item.meta["fee"].double)
            guard got > 0 else { return true }
            let ref = AssetRef(kind: .building, id: item.meta["buildingID"].int)
            if let building = s.building(ref) {
                let paid: Double = s.holdings.record(ref)?.detail[HomeDetail.paid]?.double ?? price
                if got > paid { s.tax.gains += got - paid }
                GameEngine.releaseHome(&s, building: building, saleID: saleID)
            }
            Payments.playerReceives(&s, got, label: item.label.isEmpty ? "Home sold" : item.label)
        case "home_flip_pay":
            guard price > 0 else { return true }
            Payments.playerPays(&s, price, label: item.label.isEmpty ? "Home renovation" : item.label)
        case "home_flip_labour":
            guard price > 0 else { return true }
            Payments.playerReceives(&s, price, label: item.label.isEmpty ? "Renovation work" : item.label)
        case "property_hold", "property_release":
            let held: Double = max(0, item.meta["amount"].double)
            guard held > 0 else { return true }
            if item.kind == "property_hold" {
                Payments.playerPays(&s, held, label: item.label.isEmpty ? "Money held for a home" : item.label)
            } else {
                Payments.playerReceives(&s, held, label: item.label.isEmpty ? "Held money back" : item.label)
            }
        case "auction_win":
            let paid: Double = max(0, -item.meta["gameMoney"].double)
            guard paid > 0, item.accountAmount != 0 else { return true }
            Payments.playerPays(&s, paid, label: item.label.isEmpty ? "Auction purchase" : item.label)
        case "repossession":
            let ref = AssetRef(kind: AssetKind(rawValue: item.meta["itemKind"].string == "plot" ? "plot" : "building") ?? .building, id: item.meta["itemID"].int)
            guard s.homesRecord.repossessions.contains(where: { $0.buildingID == ref.id }), ref.kind == .building else { return true }
            if item.meta["outcome"].string == "sold" {
                ForcedSale.settleSecured(&s, ref: ref, from: max(0, item.meta["net"].double))
                s.endRepossession(ref.id)
            } else {
                ForcedSale.sellWaiting(&s, buildingID: ref.id)
            }
        case "home_flip_goods":
            takeWarehouseGoods(&s, item)
            return true
        case "home_flip_sale":
            let got: Double = max(0, price - item.meta["fee"].double)
            guard got > 0 else { return true }
            let spent: Double = max(0, item.meta["spent"].double)
            if got > spent { s.tax.gains += got - spent }
            Payments.playerReceives(&s, got, label: item.label.isEmpty ? "Home sold" : item.label)
        default:
            return false
        }
        OnlineSettlements.noteWalletMovement(&s, item, data: data)
        return true
    }

    private static func takeWarehouseGoods(_ s: inout GameState, _ item: OnlineSettlement) {
        let owner = s.playerOwner
        let first: String = item.meta["countryCode"].string.isEmpty ? s.homeCountryCode : item.meta["countryCode"].string
        let elsewhere = Set(s.holdings.held(by: owner, kind: .stockLot).map { $0.detail[MarketStockDetail.country]?.string ?? s.homeCountryCode })
        for row in item.meta["goods"].array {
            var left = row["quantity"].double
            let good = GoodID(rawValue: row["good"].string)
            for code in [first] + elsewhere.subtracting([first]).sorted() where left > 0 {
                left -= s.takeMarketGoods(owner: owner, good: good, quantity: left, countryCode: code).quantity
            }
        }
    }
}
