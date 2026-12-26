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
    public var perDelivery: Double
}

public struct LocalImportRead: Equatable, Sendable {
    public var localPrice: Double?
    public var localSeller: String?
    public var localDays: Int
    public var importPrice: Double?
    public var importDays: Int
    public var packUnits: Int
    public var packName: String
    public var localSellerID: String? = nil
    public var importSellerID: String? = nil
    public var goods: Double = 0
    public var freight: Double = 0
    public var customs: Double = 0
    public var qualityLoss: Double = 0
    public var localExtraSales: Double = 0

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
    public var savers: [WarehouseSaverRead] = []
    public var weeklyUpkeep: Double = 0
    public var floorM2: Double = 0
    public var rentedOutM2: Double = 0
    public var goodsM2: Double = 0

    public var freeM2: Double { max(0, floorM2 - rentedOutM2 - goodsM2) }

    public var active: Bool { rented || !ownBuildingIDs.isEmpty }
}

public struct WarehouseSaverRead: Equatable, Sendable, Identifiable {
    public var id: Int { companyID }
    public var companyID: Int
    public var name: String
    public var weeklySaving: Double
    public var goods: [String]
}

public struct HarbourSiteRead: Equatable, Sendable {
    public var placeID: String
    public var cityID: String
    public var countryCode: String
    public var address: String
    public var price: Int
    public var buildPrice: Double = 0
    public var monthlyUpkeep: Double = 0
}

public struct DeliveryCardRead: Equatable, Sendable, Identifiable {
    public var id: String { tripID }
    public var tripID: String
    public var companyID: Int
    public var good: GoodID
    public var goodName: String
    public var units: Int
    public var unitName: String
    public var fromName: String
    public var toName: String
    public var bothYours: Bool
    public var sellerID: String
    public var speed: DeliverySpeed
    public var arrivesMinute: Int
    public var tripCost: Double
    public var senderCompanyID: Int?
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

    func supplierDays(_ co: Company, sellerID: String, good: GoodID) -> Int {
        SupplyOrders.byHand(co) ? SupplyOrders.leadDays(self, sellerID: sellerID, good: good) : supplierShownDays(sellerID: sellerID, good: good)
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
            cost += units * (TradeRoutes.table.freight(volume: volume, price: entry.lot.unitCost, distance: distance)
                             + TradeRoutes.table.customs(priceClass: priceClass, price: entry.lot.unitCost, distance: distance))
        }
        return CentRounding.cents(cost)
    }
}

public extension GameEngine {
    func deliveryOptions(companyID: Int, good: GoodID, sellerID: String) -> [DeliveryOptionRead] {
        guard !state.supplierIsExternal(sellerID), !ServiceHelp.isService(good), let offer = supplierOffers(companyID: companyID, good: good).first(where: { $0.sellerID == sellerID }) else { return [] }
        let imported = state.supplierIsFiller(sellerID) && GoodsMarket.priceClass(of: good) != nil
        let contract = SupplierBook.contracts(state, companyID: companyID, good: good).first
        let units = Double(contract?.sellerID == sellerID ? contract?.unitsPerWeek ?? offer.weeklyOrder : offer.weeklyOrder)
        let chosen = DeliveryRules.speed(state, sellerID: sellerID)
        let byHand = state.company(companyID).map(SupplyOrders.byHand) ?? false
        return DeliveryRules.choices(imported: imported).map { speed in
            let change = DeliveryRules.feePerUnit(good, price: offer.listedPrice, speed: speed, imported: imported)
            let days = byHand ? SupplyOrders.leadDays(speed: speed, imported: imported) : speed == .normal && !imported ? DeliveryPlanner.domesticDays : max(DeliveryPlanner.domesticDays, DeliveryRules.days(speed, imported: imported))
            let carriage = DeliveryRules.carriagePerUnit(good, price: offer.listedPrice, speed: speed, imported: imported)
            return DeliveryOptionRead(speed: speed, days: days, unitChange: change, weeklyChange: CentRounding.cents(change * units), chosen: speed == chosen,
                                      perDelivery: CentRounding.cents(carriage * units))
        }
    }

    mutating func setDeliverySpeed(sellerID: String, _ speed: DeliverySpeed) {
        update { s, _, _ in DeliveryRules.setSpeed(&s, sellerID: sellerID, speed) }
    }

    static func localImport(_ offers: [SupplierOffer]) -> LocalImportRead? {
        let local = offers.filter { $0.sellerID != DeliveryRules.importSeller && $0.listedPrice > 0 }.min { $0.listedPrice < $1.listedPrice }
        let imported = offers.first { $0.sellerID == DeliveryRules.importSeller && $0.listedPrice > 0 }
        guard let pack = local ?? imported, !pack.isService else { return nil }
        return LocalImportRead(localPrice: local?.listedPrice, localSeller: local?.sellerName, localDays: local?.deliveryDays ?? 0,
                               importPrice: imported?.listedPrice, importDays: imported?.deliveryDays ?? 0, packUnits: max(1, pack.packUnits), packName: pack.packName)
    }

    func localImport(companyID: Int, good: GoodID) -> LocalImportRead? {
        let offers = supplierOffers(companyID: companyID, good: good)
        guard var read = Self.localImport(offers) else { return nil }
        read.localSellerID = offers.filter { $0.sellerID != DeliveryRules.importSeller && $0.listedPrice > 0 }.min { $0.listedPrice < $1.listedPrice }?.sellerID
        read.importSellerID = offers.first { $0.sellerID == DeliveryRules.importSeller && $0.listedPrice > 0 }?.sellerID
        if let price = read.importPrice {
            let parts = DeliveryRules.importParts(good, price: price)
            read.goods = parts.goods
            read.freight = parts.freight
            read.customs = parts.customs
        }
        if LocalGoods.pleasing.contains(good.rawValue) {
            var fresh = Set(SupplierBook.contracts(state, companyID: companyID).filter { LocalGoods.pleasing.contains($0.good.rawValue) }.map(\.good))
            fresh.insert(good)
            read.qualityLoss = LocalGoods.importedMost / Double(fresh.count)
            read.localExtraSales = localExtraSales(companyID: companyID, good: good, quality: read.qualityLoss)
        }
        return read
    }

    private func localExtraSales(companyID: Int, good: GoodID, quality: Double) -> Double {
        guard let at = state.companyIndex(companyID), let bd = data.catalog[state.companies[at].type], CompanyWeek.sellsByDemand(bd) else { return 0 }
        let importedNow = SupplierBook.contracts(state, companyID: companyID, good: good).first?.sellerID == DeliveryRules.importSeller
        func sales(_ points: Double) -> Double {
            var s = state
            s.companies[at].quality = clamp(s.companies[at].quality + points, 5, 99)
            s.companies[at].reputation = clamp(s.companies[at].reputation + points, 0, 100)
            let w = World(state: s, data: data)
            let co = s.companies[at]
            return WeekEstimate.sold(co, bd, w) * Pricing.ticket(co, bd, w)
        }
        let local = importedNow ? quality : 0
        return max(0, CentRounding.cents(sales(local) - sales(local - quality)))
    }

    func goodTitle(_ good: GoodID) -> String {
        MarketCatalog(state: state, data: data).production.good(good)?.name ?? good.rawValue
    }

    func goodUnit(_ good: GoodID) -> String {
        MarketCatalog(state: state, data: data).production.good(good)?.unit.marketName ?? ""
    }

    var warehouseSavingShare: Double { GoodsMarket.rules.trade.warehouseSaving }

    var hasWarehouse: Bool {
        !state.harbourWarehouses(data: data).isEmpty || !DeliveryRules.rentedCountries(state).isEmpty || DeliveryRules.rentsOut(state)
    }

    func warehouseReads() -> [WarehouseCountryRead] {
        let own = state.harbourWarehouses(data: data)
        let rented = DeliveryRules.rentedCountries(state)
        let saving = warehouseSavingShare
        let companies = state.companies.filter { $0.status.isLive }
        let codes = Set(companies.map(\.countryCode) + own.map(\.plot.country) + [state.homeCountryCode]).union(rented).filter { !$0.isEmpty }
        return codes.sorted().map { code in
            let here = companies.filter { $0.countryCode == code }
            let buildings = own.filter { $0.plot.country == code }
            let active = rented.contains(code) || !buildings.isEmpty
            let share = active ? saving / (1 - saving) : saving
            let names = MarketCatalog(state: state, data: data).production
            var imports = 0.0
            let savers = here.compactMap { company -> WarehouseSaverRead? in
                let lines = SupplierBook.contracts(state, companyID: company.id).filter { $0.sellerID == DeliveryRules.importSeller && GoodsMarket.priceClass(of: $0.good) != nil }
                let spend = lines.reduce(0) { $0 + $1.unitPrice * Double($1.unitsPerWeek) }
                guard spend > 0 else { return nil }
                imports += spend
                return WarehouseSaverRead(companyID: company.id, name: company.name, weeklySaving: CentRounding.cents(spend * share),
                                          goods: lines.map { names.good($0.good)?.name.lowercased() ?? $0.good.rawValue })
            }.sorted { ($1.weeklySaving, $0.companyID) < ($0.weeklySaving, $1.companyID) }
            let upkeep = buildings.reduce(0) { $0 + BuildingCondition.fullUpkeepWeekly(kind: .warehouse, floors: $1.floors, luxury: $1.luxury) }
            var floor = 0.0, out = 0.0, held = 0.0
            for building in buildings {
                let area = state.floorArea(of: building, tuning: .bundled)
                floor += area.total
                out += area.rentedOut
                held += state.warehouse(of: building, tuning: .bundled).usedSpace(names) / GameState.storageVolumePerSquareMetre
            }
            return WarehouseCountryRead(countryCode: code, countryName: data.countries[code]?.name ?? code, ownBuildingIDs: buildings.map(\.id), rented: rented.contains(code),
                                        weeklyImports: CentRounding.cents(imports), weeklySaving: CentRounding.cents(imports * share),
                                        companies: here.count, savers: savers, weeklyUpkeep: CentRounding.cents(upkeep), floorM2: floor, rentedOutM2: out, goodsM2: held.rounded(.up))
        }
    }

    func freeHarbourSite() -> HarbourSiteRead? {
        guard let read = cityMap(), let profile = cityProfile(cityID: read.cityID, countryCode: read.countryCode) else { return nil }
        let open = read.places.filter {
            $0.status == .free && $0.place.area == .harbour && $0.place.isLandOnly && $0.place.kind != .forest
                && $0.refusal(building: .warehouse) == nil && starterRefusal($0.place, profile: profile) == nil
                && BuildRules.zoneRefusal(.warehouse, area: .harbour, sizeM2: Double($0.place.landM2), country: read.countryCode, city: read.cityID) == nil
        }
        let worth = buildWorth(cityID: read.cityID, district: "Riverside", kind: .warehouse, floors: 1, countryCode: read.countryCode)
        return open.min { ($0.price, $0.id) < ($1.price, $1.id) }.map {
            HarbourSiteRead(placeID: $0.id, cityID: read.cityID, countryCode: read.countryCode, address: $0.place.address, price: $0.price,
                            buildPrice: worth?.buildPrice ?? 0, monthlyUpkeep: worth?.monthlyUpkeep ?? 0)
        }
    }

    mutating func applyRentedWarehouseSpace(countryCodes: Set<String>, rentedOutM2: [String: Double] = [:]) {
        update { s, data, _ in
            DeliveryRules.setRentedOut(&s, rentedOutM2)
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
        let bridge = state.cityBridgePaid(countryCode + "." + cityID) == nil ? nil : cityMapPlan(countryCode: countryCode, cityID: cityID)
        return SupplierBook.contracts(state).compactMap { contract -> CityTrip? in
            guard !ServiceHelp.isService(contract.good), contract.delivered > 0, contract.lastDeliveryWeek >= state.week - 1, let to = home(contract.companyID) else { return nil }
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
                            minutes: bridged(countryCode + "." + cityID, from: from, to: to, minutes: TrafficRules.minutes(30 + contract.id % 30, level: TrafficRules.deliveryLevel(state, companyID: contract.companyID, sellerID: contract.sellerID ?? "")), map: bridge))
        }.sorted { $0.id < $1.id }
    }

    private func cityMapPlan(countryCode: String, cityID: String) -> CityNeighbourhood? {
        state.cityTown(countryCode + "." + cityID, engine: self)?.map
    }

    private func bridged(_ key: String, from: String, to: String, minutes: Int, map: CityNeighbourhood?) -> Int {
        map.map { state.cityTripMinutes(key, from: from, to: to, minutes: minutes, map: $0) } ?? minutes
    }

    func deliveryCard(tripID: String, countryCode: String, cityID: String) -> DeliveryCardRead? {
        guard let trip = deliveryTrips(countryCode: countryCode, cityID: cityID).first(where: { $0.id == tripID }),
              let contract = SupplierBook.contracts(state).first(where: { "supply-\($0.id)" == tripID }),
              let buyer = state.company(contract.companyID) else { return nil }
        let good = MarketCatalog(state: state, data: data).production.good(contract.good)
        let external = contract.sellerID.map { state.supplierIsExternal($0) } ?? false
        let sender = contract.isOwn || external ? state.company(trip.companyID) : nil
        let seller = contract.sellerID ?? ""
        let imported = seller == DeliveryRules.importSeller
        let speed = DeliveryRules.speed(state, sellerID: seller)
        let carriage = contract.isOwn || external ? 0 : DeliveryRules.carriagePerUnit(contract.good, price: contract.unitPrice, speed: speed, imported: imported)
        let fromName = sender?.name ?? (imported ? "Your harbour warehouse" : "")
        return DeliveryCardRead(tripID: tripID, companyID: buyer.id, good: contract.good, goodName: good?.name ?? contract.good.rawValue,
                                units: contract.unitsPerWeek, unitName: good?.unit.marketName ?? "", fromName: fromName, toName: buyer.name,
                                bothYours: sender != nil, sellerID: seller, speed: speed, arrivesMinute: trip.startMinute + trip.minutes,
                                tripCost: CentRounding.cents(carriage * Double(contract.unitsPerWeek)), senderCompanyID: sender?.id)
    }

    func deliveryVans(countryCode: String, cityID: String, minute: Int) -> [CityVan] {
        let trips = deliveryTrips(countryCode: countryCode, cityID: cityID)
        return CityStreetLife.vans(trips, owned: Dictionary(trips.map { ($0.companyID, 1) }, uniquingKeysWith: +), minute: minute)
    }
}
