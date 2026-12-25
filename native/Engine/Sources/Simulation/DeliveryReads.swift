import Foundation
import GameCore
import Businesses
import PlayerMarket
import Production
import Property

public struct DeliveryOptionRead: Equatable, Sendable, Identifiable {
    public var id: String { speed.rawValue }
    public var speed: DeliverySpeed
    public var days: Int
    public var unitChange: Double
    public var weeklyChange: Double
    public var chosen: Bool
}

public struct LocalImportRead: Equatable, Sendable {
    public var localPrice: Double?
    public var localSeller: String?
    public var localDays: Int
    public var importPrice: Double?
    public var importDays: Int
    public var packUnits: Int
    public var packName: String

    public var importExtra: Double? {
        guard let localPrice, let importPrice else { return nil }
        return importPrice - localPrice
    }
}

public struct WarehouseCountryRead: Equatable, Sendable, Identifiable {
    public var id: String { countryCode }
    public var countryCode: String
    public var countryName: String
    public var ownBuildingIDs: [Int]
    public var rented: Bool
    public var weeklyImports: Double
    public var weeklySaving: Double
    public var companies: Int

    public var active: Bool { rented || !ownBuildingIDs.isEmpty }
}

extension GameState {
    func harbourWarehouses(data: GameData) -> [Building] {
        buildingsOwned().filter { building in
            guard building.kind == .warehouse, let record = holdings.record(building.assetRef), let id = cityPlaceID(of: building.assetRef),
                  let profile = cityProfile(of: record, data: data) else { return false }
            return CityLayout.place(id: id, city: profile)?.area == .harbour
        }
    }

    mutating func refreshImportWarehouses(data: GameData) {
        DeliveryRules.setOwnWarehouses(&self, Set(harbourWarehouses(data: data).map(\.plot.country)))
    }

    func supplierShownDays(sellerID: String, good: GoodID) -> Int {
        if supplierIsExternal(sellerID) { return DeliveryPlanner.domesticDays }
        let imported = supplierIsFiller(sellerID) && GoodsMarket.priceClass(of: good) != nil
        let speed = DeliveryRules.speed(self, sellerID: sellerID)
        if speed == .normal { return imported ? GoodsMarket.rules.deliveryDays : DeliveryPlanner.domesticDays }
        return max(DeliveryPlanner.domesticDays, DeliveryRules.days(speed, imported: imported))
    }

    func ownCarriage(good: GoodID, quantity: Double, to countryCode: String, regions: RegionTable) -> Double {
        var left = quantity
        var cost = 0.0
        let volume = GoodsMarket.good(good)?.volume ?? 0
        let priceClass = GoodsMarket.good(good).flatMap { GoodsMarket.rules.kinds[$0.kind.rawValue] } ?? ""
        for entry in playerLots(of: good) where left > 0.000001 {
            let units = min(entry.lot.quantity, left)
            left -= units
            guard let from = entry.lot.countryCode, from != countryCode else { continue }
            let distance = regions.distance(from: from, to: countryCode).rawValue
            cost += units * (TradeRoutes.freight(volume: volume, price: entry.lot.unitCost, distance: distance)
                             + TradeRoutes.duty(priceClass: priceClass, price: entry.lot.unitCost, distance: distance))
        }
        return CentRounding.cents(cost)
    }
}

public extension GameEngine {
    func deliveryOptions(companyID: Int, good: GoodID, sellerID: String) -> [DeliveryOptionRead] {
        guard !state.supplierIsExternal(sellerID), let offer = supplierOffers(companyID: companyID, good: good).first(where: { $0.sellerID == sellerID }) else { return [] }
        let imported = state.supplierIsFiller(sellerID) && GoodsMarket.priceClass(of: good) != nil
        let contract = SupplierBook.contracts(state, companyID: companyID, good: good).first
        let units = Double(contract?.sellerID == sellerID ? contract?.unitsPerWeek ?? offer.weeklyOrder : offer.weeklyOrder)
        let chosen = DeliveryRules.speed(state, sellerID: sellerID)
        return DeliveryRules.choices(imported: imported).map { speed in
            let change = DeliveryRules.feePerUnit(good, price: offer.priceAfterGroup, speed: speed, imported: imported)
            let days = speed == .normal && !imported ? DeliveryPlanner.domesticDays : max(DeliveryPlanner.domesticDays, DeliveryRules.days(speed, imported: imported))
            return DeliveryOptionRead(speed: speed, days: days, unitChange: change, weeklyChange: CentRounding.cents(change * units), chosen: speed == chosen)
        }
    }

    mutating func setDeliverySpeed(sellerID: String, _ speed: DeliverySpeed) {
        update { s, _, _ in DeliveryRules.setSpeed(&s, sellerID: sellerID, speed) }
    }

    static func localImport(_ offers: [SupplierOffer]) -> LocalImportRead? {
        let local = offers.filter { $0.source != .government && $0.listedPrice > 0 }.min { $0.priceAfterGroup < $1.priceAfterGroup }
        let imported = offers.first { $0.source == .government && $0.listedPrice > 0 }
        guard let pack = local ?? imported, !pack.isService else { return nil }
        return LocalImportRead(localPrice: local?.priceAfterGroup, localSeller: local?.sellerName, localDays: local?.deliveryDays ?? 0,
                               importPrice: imported?.priceAfterGroup, importDays: imported?.deliveryDays ?? 0, packUnits: max(1, pack.packUnits), packName: pack.packName)
    }

    func localImport(companyID: Int, good: GoodID) -> LocalImportRead? {
        Self.localImport(supplierOffers(companyID: companyID, good: good))
    }

    var warehouseSavingShare: Double { GoodsMarket.rules.trade.warehouseSaving }

    func warehouseReads() -> [WarehouseCountryRead] {
        let own = state.harbourWarehouses(data: data)
        let rented = DeliveryRules.rentedCountries(state)
        let saving = warehouseSavingShare
        let companies = state.companies.filter { $0.status.isLive }
        let codes = Set(companies.map(\.countryCode) + own.map(\.plot.country) + [state.homeCountryCode]).union(rented).filter { !$0.isEmpty }
        return codes.sorted().map { code in
            let here = companies.filter { $0.countryCode == code }
            let ids = Set(here.map(\.id))
            let imports = SupplierBook.contracts(state)
                .filter { ids.contains($0.companyID) && $0.sellerID == DeliveryRules.importSeller }
                .reduce(0) { $0 + $1.unitPrice * Double($1.unitsPerWeek) }
            let buildings = own.filter { $0.plot.country == code }.map(\.id)
            let active = rented.contains(code) || !buildings.isEmpty
            return WarehouseCountryRead(countryCode: code, countryName: data.countries[code]?.name ?? code, ownBuildingIDs: buildings, rented: rented.contains(code),
                                        weeklyImports: CentRounding.cents(imports), weeklySaving: CentRounding.cents(imports * (active ? saving / (1 - saving) : saving)),
                                        companies: here.count)
        }
    }

    mutating func applyRentedWarehouseSpace(countryCodes: Set<String>) {
        update { s, data, _ in
            DeliveryRules.setRentedSpace(&s, countryCodes)
            s.refreshImportWarehouses(data: data)
        }
    }

    mutating func refreshImportWarehouses() {
        update { s, data, _ in s.refreshImportWarehouses(data: data) }
    }

    func deliveryTrips(countryCode: String, cityID: String) -> [CityTrip] {
        let prefix = countryCode + "." + cityID + "."
        let production = MarketCatalog(state: state, data: data).production
        let lines = state.productionLines
        let warehouse = state.harbourWarehouses(data: data).compactMap { state.cityPlaceID(of: $0.assetRef) }.first { $0.hasPrefix(prefix) }
        func home(_ companyID: Int) -> String? {
            state.premisesRecord(ofBusiness: companyID).flatMap { state.cityPlaceID(of: $0.ref) }.flatMap { $0.hasPrefix(prefix) ? $0 : nil }
        }
        return SupplierBook.contracts(state).compactMap { contract -> CityTrip? in
            guard contract.delivered > 0, contract.lastDeliveryWeek >= state.week - 1, let to = home(contract.companyID) else { return nil }
            var sender = contract.companyID
            var from: String?
            if contract.isOwn {
                let line = lines.first { production.recipe($0.recipeID)?.outputs.contains { $0.good == contract.good } == true }
                from = line.flatMap { state.cityPlaceID(of: $0.buildingRef) }
                sender = line.flatMap { state.businessUsing($0.buildingRef) } ?? sender
            } else if let seller = contract.sellerID, state.supplierIsExternal(seller), let id = Int(seller.dropFirst(GameState.externalPrefix.count)) {
                from = home(id)
                sender = id
            } else if contract.sellerID == DeliveryRules.importSeller {
                from = warehouse
            }
            guard let from, from.hasPrefix(prefix), from != to else { return nil }
            return CityTrip(id: "supply-\(contract.id)", companyID: sender, purpose: .delivery, fromPlaceID: from, toPlaceID: to,
                            startMinute: 360 + (contract.id * 97) % 720,
                            minutes: TrafficRules.minutes(30 + contract.id % 30, level: TrafficRules.deliveryLevel(state, companyID: contract.companyID, sellerID: contract.sellerID ?? "")))
        }.sorted { $0.id < $1.id }
    }

    func deliveryVans(countryCode: String, cityID: String, minute: Int) -> [CityVan] {
        let trips = deliveryTrips(countryCode: countryCode, cityID: cityID)
        return CityStreetLife.vans(trips, owned: Dictionary(trips.map { ($0.companyID, 1) }, uniquingKeysWith: +), minute: minute)
    }
}
