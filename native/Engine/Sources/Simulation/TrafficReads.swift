import Foundation
import GameCore
import Businesses
import Countries
import PlayerMarket
import Property

public struct JamCostRead: Equatable, Sendable {
    public var deliveries: Double
    public var customers: Double

    public var total: Double { deliveries + customers }
}

public struct RoadTaxRead: Equatable, Sendable {
    public var vehicles: Int
    public var fourWeeks: Double
}

extension GameState {
    func trafficPlace(companyID: Int, data: GameData) -> CityPlace? {
        guard let record = premisesRecord(ofBusiness: companyID), let id = cityPlaceID(of: record.ref),
              let profile = cityProfile(of: record, data: data) else { return nil }
        return CityLayout.place(id: id, city: profile)
    }
}

public extension GameEngine {
    func trafficStreet(companyID: Int) -> String? {
        state.trafficPlace(companyID: companyID, data: data).map { CityServiceAreas.street(address: $0.address, area: $0.area) }
    }

    func companyTraffic(companyID: Int) -> CompanyTraffic {
        TrafficRules.traffic(state, companyID: companyID)
    }

    mutating func applyTraffic(countryCode: String, cityID: String, streets: [String: Int]) {
        let prefix = countryCode + "." + cityID + "."
        var companies: [Int: (level: TrafficLevel, driveShare: Double)] = [:]
        var sellers: [String: TrafficLevel] = [:]
        for company in state.companies {
            let held = TrafficRules.traffic(state, companyID: company.id)
            let seller = GameState.externalPrefix + String(company.id)
            let place = company.status.isLive ? state.trafficPlace(companyID: company.id, data: data) : nil
            if let place, place.id.hasPrefix(prefix) {
                let level = TrafficLevel(rawValue: min(2, max(0, streets[CityServiceAreas.street(address: place.address, area: place.area)] ?? 0))) ?? .free
                companies[company.id] = (level, TrafficRules.driveShare(area: place.area.rawValue))
                sellers[seller] = level
            } else if company.status.isLive {
                companies[company.id] = (held.level, held.driveShare)
                sellers[seller] = TrafficRules.sellerLevel(state, sellerID: seller)
            }
        }
        var next = state
        TrafficRules.store(&next, companies: companies, sellers: sellers)
        guard next.rest != state.rest else { return }
        update { s, _, _ in TrafficRules.store(&s, companies: companies, sellers: sellers) }
    }

    mutating func setNightDelivery(companyID: Int, _ on: Bool) {
        update { s, _, _ in TrafficRules.setNightDelivery(&s, companyID: companyID, on) }
    }

    func jamCost(companyID: Int) -> JamCostRead {
        guard let company = state.company(companyID) else { return JamCostRead(deliveries: 0, customers: 0) }
        let own = TrafficRules.traffic(state, companyID: companyID)
        let deliveries = SupplierBook.contracts(state, companyID: companyID).reduce(0.0) { sum, contract in
            let level = TrafficRules.deliveryLevel(state, companyID: companyID, sellerID: contract.sellerID ?? "")
            let extra = TrafficRules.costFactor(level: level, night: own.night) - 1
            return sum + contract.unitPrice * Double(contract.unitsPerWeek) * extra
        }
        let drive = 1 - TrafficRules.customerFactor(level: own.level, driveShare: own.driveShare)
        let walkIn = Competition.isFootTraffic(state.premises(of: company).kind ?? "")
        return JamCostRead(deliveries: CentRounding.cents(deliveries), customers: CentRounding.cents(walkIn ? company.lastWeekRevenue * drive : 0))
    }

    func roadTax(countryCode: String, cityID: String) -> RoadTaxRead {
        let prefix = countryCode + "." + cityID + "."
        var vehicles = 0
        var weekly = 0.0
        for company in state.companies where company.status.isLive {
            guard let place = state.trafficPlace(companyID: company.id, data: data), place.id.hasPrefix(prefix) else { continue }
            vehicles += state.vehicles(of: company.id).count
            weekly += VehicleRunning.weeklyCharges(state, company, data: data).vehicleTax
        }
        return RoadTaxRead(vehicles: vehicles, fourWeeks: CentRounding.cents(weekly * 4))
    }
}

public extension GameEngine {
    func roadCityName(countryCode: String, cityID: String) -> String {
        data.countries[countryCode]?.city(cityID)?.name ?? ""
    }

    func cityRoadTaxPerYear(countryCode: String) -> Double {
        guard let country = data.countries[countryCode] else { return 0 }
        let currency = Currency(country: country, rates: ExchangeRates(drift: state.exchangeRates.values))
        return country.vehicleRules.roadTaxPerYear["van"] ?? currency.scaledPrice(data.catalog.tables.raw["RUNNING"]["cityRoadTaxPerYear"].double)
    }
}
