import Foundation
import GameCore
import Businesses
import PlayerMarket

extension GameState {
    static let usedVehicleListingsPerCountry = 10
    static let usedVehicleMaxAgeYears = 6

    mutating func supplyUsedVehicles(world: inout MarketWorld, catalog: MarketCatalog, countryCode: String) {
        let today = marketToday
        let live = world.market.listings.filter { $0.kind == .equipmentOrVehicle && $0.countryCode == countryCode && $0.seller == MarketFiller.owner && $0.isLive(on: today) && ($0.good?.rawValue.hasPrefix("veh.") ?? false) && $0.ageYears > 0 }.count
        guard live < Self.usedVehicleListingsPerCountry else { return }
        let models = catalog.data.catalog.tables.vehicles.filter { $0.value.kind == "car" }.keys.sorted()
        guard !models.isEmpty else { return }
        let year = GameCalendar.year(week: week)
        for n in live..<Self.usedVehicleListingsPerCountry {
            let draw = abs((seed &* 31 &+ week &* 17 &+ n &* 101 &+ countryCode.hashValueStable) % 1000)
            let modelID = models[draw % models.count]
            let age = 1 + (draw / 7) % Self.usedVehicleMaxAgeYears
            let key = ModelKey.vehicle(modelID: modelID)
            guard let base = catalog.modelBase(key, countryCode: countryCode), let model = catalog.data.catalog.tables.vehicles[modelID] else { continue }
            let fair = world.market.referencePrice(countryCode: countryCode, subject: .model(key), basePrice: base, ageYears: age)
            let price = CentRounding.cents(fair * (0.9 + Double(draw % 14) / 100))
            let detail: [String: JSONValue] = [MarketHoldingDetail.model: .string(key), "model": .string(modelID), MarketHoldingDetail.age: .number(Double(year - age)),
                                               "name": .string(model.name), "km": .number(Double(age * 14_000 + draw % 9_000)), "cond": .number(max(0.35, 1 - Double(age) * 0.07)),
                                               "cost": .number(price), "bv": .number(price), "mode": "own", "src": "used"]
            let ref = addHolding(.vehicle, owner: MarketFiller.owner, detail: detail)
            let request = ListingRequest(seller: MarketFiller.owner, kind: .equipmentOrVehicle, countryCode: countryCode, assets: [ref], unitPrice: price)
            if case .failure = marketList(request, world: &world, catalog: catalog) { try? holdings.remove(ref) }
        }
    }
}

private extension String {
    var hashValueStable: Int { unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff } }
}
