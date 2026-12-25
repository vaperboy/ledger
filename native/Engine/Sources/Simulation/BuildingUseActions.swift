import Foundation
import GameCore
import Businesses
import Finance
import Property

extension BuildRules {
    func districtIndex(of building: Building, state s: GameState) -> Double {
        s.districtIndex(country: building.plot.country, city: building.plot.city, name: building.plot.district)
    }

    func setTownRent(_ s: inout GameState, data: GameData, buildingRef: AssetRef, rentPerUnit: Double?) -> Result<Double, BuildRefusal> {
        guard var building = s.building(buildingRef) else { return .failure(.buildingNotOwned) }
        guard property.spec(for: building.kind).rentable else { return .failure(.notRentable) }
        guard !s.isFrozen(buildingRef) else { return .failure(.assetFrozen) }
        if case .usedByBusiness = building.use { return .failure(.inUseByBusiness) }
        guard !s.floorsHeld(buildingRef) else { return .failure(.notAllowedHere) }
        let index = districtIndex(of: building, state: s)
        let level = cityRentLevel(country: building.plot.country, city: building.plot.city, data: data)
        if case .rentedToTown(var tenancy) = building.use {
            tenancy.rentPerUnitMonthly = rentPerUnit ?? TownTenants.fairRentPerUnit(building, districtIndex: index, cityRentLevel: level, tuning: property)
            tenancy.marketTerms = TownTenancy.currentTerms
            building.use = .rentedToTown(tenancy)
        } else {
            guard let renting = TownTenants.startRenting(building, rentPerUnit: rentPerUnit, districtIndex: index, cityRentLevel: level, tuning: property) else { return .failure(.notRentable) }
            building = renting
        }
        s.writeBuilding(building, value: s.buildingValue(buildingRef))
        if case .rentedToTown(let tenancy) = building.use { return .success(tenancy.rentPerUnitMonthly) }
        return .success(0)
    }

    func stopTownRent(_ s: inout GameState, buildingRef: AssetRef) -> Result<Void, BuildRefusal> {
        guard var building = s.building(buildingRef) else { return .failure(.buildingNotOwned) }
        guard case .rentedToTown = building.use else { return .failure(.notAllowedHere) }
        building.use = .empty
        s.writeBuilding(building, value: s.buildingValue(buildingRef))
        return .success(())
    }

    func setInsured(_ s: inout GameState, buildingRef: AssetRef, insured: Bool) -> Result<Void, BuildRefusal> {
        guard s.building(buildingRef) != nil else { return .failure(.buildingNotOwned) }
        guard s.setInsurance(on: buildingRef, insured: insured) else { return .failure(.securesALoan) }
        return .success(())
    }

    static let storeBuildings: [String: Set<BuildingKind>] = [
        "kitchen": [.restaurant, .shop, .hotel], "shop": [.shop], "office": [.office], "hotel": [.hotel, .casino], "clinic": [.office, .shop],
        "gym": [.shop, .office], "industrial": [.factory, .warehouse], "warehouse": [.warehouse], "yard": [.parking],
    ]

    func assignBusiness(_ s: inout GameState, data: GameData, buildingRef: AssetRef, businessID: Int?) -> Result<Void, BuildRefusal> {
        guard var building = s.building(buildingRef) else { return .failure(.buildingNotOwned) }
        var fit: (kind: String, amount: Double, added: Bool)?
        if let businessID {
            guard let co = s.company(businessID), co.status.isLive else { return .failure(.businessNotFound) }
            if case .rentedToTown = building.use { return .failure(.notAllowedHere) }
            let alreadyThere = s.holdings.record(buildingRef)?.usedBy == businessID
            if !alreadyThere, let kind = data.catalog[co.type]?.premisesKind, Self.storeBuildings[kind]?.contains(building.kind) == true {
                let amount = (data.catalog.tables.fitOut[kind] ?? 0) * building.plot.sizeM2
                guard s.cash >= amount else { return .failure(.notEnoughCash) }
                fit = (kind, amount, s.premises(ofBusiness: businessID).hasPlace)
            }
            building.use = .usedByBusiness(businessID)
        } else {
            building.use = .empty
        }
        s.writeBuilding(building, value: s.buildingValue(buildingRef))
        if let businessID {
            if let fit {
                if fit.added { CompanySetup.startFitOut(&s, building: buildingRef, kind: fit.kind, squareMetres: building.plot.sizeM2) }
                CompanySetup.payFitOut(&s, companyID: businessID, amount: fit.amount, added: fit.added)
            }
            s.ensureMainLocation(ofBusiness: businessID)
        }
        return .success(())
    }

    func installColdStorage(_ s: inout GameState, buildingRef: AssetRef) -> Result<Double, BuildRefusal> {
        guard let building = s.storageBuilding(buildingRef) else { return .failure(.notAStorageBuilding) }
        guard !s.isCold(buildingRef) else { return .failure(.alreadyCold) }
        guard !s.isFrozen(buildingRef) else { return .failure(.assetFrozen) }
        let fee = building.buildCost * Self.coldStorageShareOfBuildCost
        guard s.cash >= fee else { return .failure(.notEnoughCash) }
        Payments.playerPays(&s, fee, label: "Cold storage")
        s.setCold(buildingRef, true)
        return .success(fee)
    }

    static let coldStorageShareOfBuildCost = 0.2
}

public extension GameEngine {
    @discardableResult
    mutating func setTownRent(building: AssetRef, rentPerUnit: Double? = nil) -> Result<Double, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Double, BuildRefusal> = .failure(.buildingNotOwned)
        update { s, d, _ in result = rules.setTownRent(&s, data: d, buildingRef: building, rentPerUnit: rentPerUnit) }
        return result
    }

    @discardableResult
    mutating func stopTownRent(building: AssetRef) -> Result<Void, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Void, BuildRefusal> = .failure(.buildingNotOwned)
        update { s, _, _ in result = rules.stopTownRent(&s, buildingRef: building) }
        return result
    }

    @discardableResult
    mutating func setInsured(building: AssetRef, insured: Bool) -> Result<Void, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Void, BuildRefusal> = .failure(.buildingNotOwned)
        update { s, _, _ in result = rules.setInsured(&s, buildingRef: building, insured: insured) }
        return result
    }

    @discardableResult
    mutating func assignBusiness(building: AssetRef, businessID: Int?) -> Result<Void, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Void, BuildRefusal> = .failure(.buildingNotOwned)
        update { s, d, _ in result = rules.assignBusiness(&s, data: d, buildingRef: building, businessID: businessID) }
        return result
    }

    @discardableResult
    mutating func installColdStorage(building: AssetRef) -> Result<Double, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Double, BuildRefusal> = .failure(.notAStorageBuilding)
        update { s, _, _ in result = rules.installColdStorage(&s, buildingRef: building) }
        return result
    }
}

public struct OwnStoreBuilding: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var kind: BuildingKind
    public var squareMetres: Double
    public var fitOut: Double
    public var weeks: Int
    public var id: Int { ref.id }
}

public extension GameEngine {
    func ownStoreBuildings(companyID: Int) -> [OwnStoreBuilding] {
        guard let co = state.company(companyID), let kind = data.catalog[co.type]?.premisesKind, let fits = BuildRules.storeBuildings[kind] else { return [] }
        return propertyMap().items.compactMap { item in
            guard item.ref.kind == .building, item.status == .empty, let building = state.building(item.ref), fits.contains(building.kind) else { return nil }
            let m2 = building.plot.sizeM2
            return OwnStoreBuilding(ref: item.ref, kind: building.kind, squareMetres: m2, fitOut: (data.catalog.tables.fitOut[kind] ?? 0) * m2,
                                    weeks: Stores.fitOutWeeks(kind: kind, squareMetres: m2))
        }
    }
}
