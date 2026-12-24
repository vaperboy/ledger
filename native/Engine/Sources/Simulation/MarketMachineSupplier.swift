import Foundation
import GameCore
import Businesses
import PlayerMarket

struct MarketMachineSupplier: MarketPurchasing {
    func buyMachines(_ s: inout GameState, businessID: Int, equipmentID: String, quantity: Int, data: GameData) -> Int {
        s.buyMachinesOnMarket(businessID: businessID, equipmentID: equipmentID, quantity: quantity, data: data)
    }

    func buyOpeningGoods(_ s: inout GameState, businessID: Int, data: GameData) -> Double {
        SupplierRestock.buyOpeningStock(&s, businessID: businessID, data: data)
    }
}

extension GameState {
    mutating func buyMachinesOnMarket(businessID: Int, equipmentID: String, quantity: Int, data: GameData) -> Int {
        guard quantity > 0, let company = company(businessID), let trade = data.catalog[company.type],
              let spec = trade.allEquipment.first(where: { $0.id == equipmentID }) else { return 0 }
        let key = spec.vehicleModels?.first.map { ModelKey.vehicle(modelID: $0) } ?? ModelKey.equipment(trade: trade.id, equipmentID: spec.id)
        let catalog = MarketCatalog(state: self, data: data)
        guard let base = catalog.modelBase(key, countryCode: company.countryCode) else { return 0 }
        var world = marketWorld
        ensureComputerPlayers(world: &world, catalog: catalog)
        let unit = ItemMarket.newPrice(self, model: key, countryCode: company.countryCode, catalogue: UsedPrice.fromBase(base, ageYears: 0),
                                       otherwise: world.market.referencePrice(countryCode: company.countryCode, subject: .model(key), basePrice: base, ageYears: 0))
        let fleetGood = FleetGoods.good(tradeID: trade.id, equipmentID: spec.id)
        guard cash >= unit * Double(quantity) * (fleetGood == nil ? 1 : GoodsMarket.rules.importMarkupHigh) else { return 0 }
        var bought = 0
        for _ in 0..<quantity {
            guard let ref = buyOneMachine(spec: spec, key: key, unitPrice: unit, company: company, world: &world, catalog: catalog, data: data) else { break }
            if attachMarketAsset(ref, toBusiness: businessID, data: data) == nil {
                bought += 1
                GoodsMarket.bought(&self, GoodID(rawValue: ItemMarket.modelKey(key)), company.countryCode, units: 1)
                if let good = fleetGood { FleetGoods.settle(&self, businessID: businessID, good: good, unitPrice: unit, data: data) }
            }
        }
        marketWorld = world
        if bought > 0 && spec.vehicleModels == nil { CompanySetup.afterMachinesBought(&self, businessID: businessID, equipmentID: equipmentID, quantity: bought, data: data) }
        return bought
    }

    private mutating func buyOneMachine(spec: EquipmentSpec, key: String, unitPrice: Double, company: Company, world: inout MarketWorld, catalog: MarketCatalog, data: GameData) -> AssetRef? {
        let ref = addMakerMachine(spec: spec, key: key, unitPrice: unitPrice, company: company, data: data)
        let request = ListingRequest(seller: MarketFiller.owner, kind: .equipmentOrVehicle, countryCode: company.countryCode, assets: [ref], unitPrice: unitPrice, bandChecked: false)
        guard case .success(let listingID) = marketList(request, world: &world, catalog: catalog) else { removeMakerMachine(ref); return nil }
        let outcome = marketBuy(listingID: listingID, buyer: playerOwner, quantity: nil, buyerCountryCode: company.countryCode, world: &world, catalog: catalog); guard case .success = outcome else { 
            world.market.listings.removeAll { $0.id == listingID }
            removeMakerMachine(ref)
            return nil
        }
        world.deliveries.removeAll { $0.assets.contains(ref) }
        setBuildingDetail(ref, MarketHoldingDetail.arrival, nil)
        return ref
    }

    private mutating func removeMakerMachine(_ ref: AssetRef) {
        if holdings.record(ref)?.owner == MarketFiller.owner { try? holdings.remove(ref) }
    }

    mutating func addMakerMachine(spec: EquipmentSpec, key: String, unitPrice: Double, company: Company, data: GameData) -> AssetRef {
        let year = GameCalendar.year(week: week)
        if spec.vehicleModels != nil, let model = key.split(separator: ".", maxSplits: 1).last.map(String.init), let vehicle = data.catalog.tables.vehicles[model] {
            let currency = World(state: self, data: data).currency(company)
            var record = CompanySetup.vehicleRecord(&self, spec, model: model, modelName: vehicle.name, price: unitPrice, data: data, currency: currency).object
            record[MarketHoldingDetail.model] = .string(key)
            let ref = addHolding(.vehicle, owner: MarketFiller.owner, detail: record)
            setBuildingDetail(ref, "id", .number(Double(ref.id)))
            return ref
        }
        let kind = EquipmentUnits.kind(tradeID: company.type, equipmentID: spec.id, tables: data.catalog.tables)
        let warranty = EquipmentUnits.warrantyYears(kind: kind, vehicleModel: nil, class: 1, price: unitPrice, tables: data.catalog.tables, currency: World(state: self, data: data).currency(company))
        let detail: [String: JSONValue] = [MarketHoldingDetail.model: .string(key), MachineDetail.line: .string(spec.id), MarketHoldingDetail.age: .number(Double(year)),
                                           MachineDetail.bookValue: .number(unitPrice), MachineDetail.machineCost: .number(unitPrice), "tc": 1, "vis": 1, "c0": 1, "rel": 1, "cls": 1, "down": 0,
                                           "src": "new", "nm": .string(spec.name), "price": .number(unitPrice), "warr": .number(Double(week) + warranty * 52)]
        let ref = addHolding(.equipment, owner: MarketFiller.owner, detail: detail)
        setBuildingDetail(ref, MachineDetail.unit, .number(Double(ref.id)))
        return ref
    }
}
