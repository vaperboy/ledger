import Foundation
import GameCore
import Finance
import Businesses
import Property

public struct StoreGrowth: Equatable, Sendable {
    public var turnedAwayPerDay: Int
    public var cost: Double
}

public extension GameEngine {
    func locationLines(companyID: Int) -> [BusinessLocations.Line] {
        BusinessLocations.lines(state, businessID: companyID, data: data)
    }

    func locationListings(companyID: Int, cityID: String) -> [CompanySetup.Listing] {
        BusinessLocations.listings(state, businessID: companyID, cityID: cityID, data: data)
    }

    func locationTerms(companyID: Int, cityID: String, listing: CompanySetup.Listing) -> CompanySetup.PremisesTerms? {
        BusinessLocations.terms(state, businessID: companyID, cityID: cityID, listing: listing, data: data)
    }

    var canOpenLocations: Bool { levelOpen(.chain) }

    func placeFigures(companyID: Int) -> [Int: PlaceFigures] { PlaceFigures.all(state, companyID: companyID, data: data) }

    func settlingLocations(companyID: Int) -> [(building: AssetRef, known: Double)] { Stores.settling(state, businessID: companyID) }

    @discardableResult
    mutating func openLocation(companyID: Int, cityID: String, listing: CompanySetup.Listing, buy: Bool = false) -> CompanySetup.PremisesResult {
        guard canOpenLocations else { return .bad }
        var r = CompanySetup.PremisesResult.bad
        update { s, d, _ in
            let had = s.cash
            r = BusinessLocations.open(&s, businessID: companyID, cityID: cityID, listing: listing, buy: buy, data: d)
            if r == .ok { StorePayback.open(&s, companyID: companyID, building: listing.building.id, cost: had - s.cash) }
        }
        return r
    }

    func placeSteps(companyID: Int, building: AssetRef) -> Stores.Steps? {
        Stores.steps(state, businessID: companyID, building: building, data: data)
    }

    func placeReasons(building: AssetRef) -> [AreaReason] {
        guard let id = state.cityPlaceID(of: building) else { return [] }
        let parts = id.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return [] }
        return state.areaView(countryCode: parts[0], cityID: parts[1], engine: self)?.reasons(id) ?? []
    }

    func landlordName(building: AssetRef) -> String? {
        guard let lease = PremisesLease.lease(state, building: building), case .player(let id) = lease.landlord, id.hasPrefix("cp-") else { return nil }
        let name = ComputerLandlords.displayName(lease.landlord, countries: data.countries)
        return name.isEmpty ? nil : name
    }

    func smallestRentToRent(companyID: Int) -> Double? {
        guard let co = state.company(companyID) else { return nil }
        return locationListings(companyID: companyID, cityID: co.cityID)
            .compactMap { locationTerms(companyID: companyID, cityID: co.cityID, listing: $0)?.monthlyRent }
            .filter { $0 > 0 }.min()
    }

    func locationClosurePlan(companyID: Int, building: AssetRef) -> Result<BusinessLocations.ClosurePlan, BusinessLocations.CloseRefusal> {
        BusinessLocations.closurePlan(state, businessID: companyID, building: building)
    }

    @discardableResult
    mutating func closeLocation(companyID: Int, building: AssetRef) -> Result<BusinessLocations.ClosurePlan, BusinessLocations.CloseRefusal> {
        var r: Result<BusinessLocations.ClosurePlan, BusinessLocations.CloseRefusal> = .failure(.notALocation)
        update { s, _, _ in r = BusinessLocations.close(&s, businessID: companyID, building: building) }
        return r
    }
}

public extension GameEngine {
    func storeNeed(companyID: Int) -> StorePlans.Need? { StorePlans.need(state, companyID: companyID, data: data) }

    func storeSigningCost(companyID: Int, site: StorePlans.Site, choices: StorePlans.Choices) -> Double? {
        StorePlans.signingCost(state, companyID: companyID, site: site, choices: choices, data: data)
    }

    func readyToGrow(companyID: Int) -> StoreGrowth? {
        guard canOpenLocations, let co = state.company(companyID), co.status == .open, let bd = data.catalog[co.type],
              !SpecialFamilies.handles(bd), let kind = bd.premisesKind, kind != "home", kind != "none",
              !Stores.isMoving(state, businessID: companyID),
              locationLines(companyID: companyID).allSatisfy({ $0.status == .trading }) else { return nil }
        let week = co.lastWeek
        let turned = max(0, week.demand - week.units) / 7
        guard turned >= 1, SalesLimit.reading(units: week.units, demand: week.demand, capacity: week.capacity) == .capacity,
              let cost = StorePlans.openingCost(state, companyID: companyID, data: data), state.cash >= cost else { return nil }
        return StoreGrowth(turnedAwayPerDay: Int(saturating: turned.rounded()), cost: cost)
    }

    func storeSites(companyID: Int) -> [StorePlans.Site] { StorePlans.sites(state, companyID: companyID, data: data) }

    func storePreparation(companyID: Int, site: StorePlans.Site, pace: Stores.FitOutPace) -> StorePlans.Preparation? {
        StorePlans.preparation(state, companyID: companyID, site: site, pace: pace, data: data)
    }

    func storeForecast(companyID: Int, site: StorePlans.Site, choices: StorePlans.Choices, purchase: StoreForecast.Purchase? = nil) -> StoreForecast? {
        StoreForecast.make(state, companyID: companyID, site: site, choices: choices, purchase: purchase, data: data, tables: marketing)
    }

    @discardableResult
    mutating func openStore(companyID: Int, site: StorePlans.Site, choices: StorePlans.Choices) -> CompanySetup.PremisesResult {
        guard canOpenLocations else { return .bad }
        var r = CompanySetup.PremisesResult.bad
        update { s, d, _ in
            let had = s.cash
            r = StorePlans.open(&s, companyID: companyID, site: site, choices: choices, data: d)
            if r == .ok { StorePayback.open(&s, companyID: companyID, building: site.listing.building.id, cost: had - s.cash) }
        }
        return r
    }
}
