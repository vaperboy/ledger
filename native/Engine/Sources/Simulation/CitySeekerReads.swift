import Foundation
import GameCore
import Businesses
import Property

public struct CityHomeSeeker: Equatable, Sendable, Identifiable {
    public var stage: CityLifeStage
    public var share: Double
    public var note: String

    public var id: String { stage.rawValue }
}

public struct CityTenantStatus: Equatable, Sendable {
    public var lodger: CityLodger
    public var monthlyRent: Double
    public var condition: Double
    public var complaints: Int
    public var monthsStayed: Int
    public var monthsLeft: Int
    public var repairPrice: Double
}

public extension GameEngine {
    static let tenantNoticeMonths = 6

    func cityWantsHome(placeID: String) -> [CityHomeSeeker] {
        guard let key = GameState.cityKey(ofPlace: placeID), let view = state.cityTownView(key, data: data, engine: self),
              let place = view.place(placeID), let home = view.homes([(place: place, distance: 0)]).first else { return [] }
        let around = home.surroundings
        let rules = PeopleTuning.bundled.residents
        func nearest(_ wanted: (CityPlace) -> Bool) -> Int? {
            view.read.places.map(\.place).filter(wanted).compactMap { view.map.metres(placeID, $0.id) }.min()
        }
        func note(_ stage: CityLifeStage) -> String {
            switch stage {
            case .family:
                if let school = around.schoolDistance, school <= rules.schoolReach { return "Nursery or school \(CityStaffHomes.minutes(distance: school)) min away" }
                return "No school close by"
            case .worker:
                if let office = nearest({ $0.kind == .office }) { return "\(CityStaffHomes.minutes(distance: office)) minutes to the offices" }
                return "No offices close by"
            case .older:
                if around.noisy { return "Noisy neighbours put them off" }
                return around.busyness < rules.quietBelow ? "A quiet street" : "A busy street"
            case .student:
                if around.rentLevel < rules.cheapBelow { return "Rent here is cheap" }
                return around.rentLevel > rules.dearAbove ? "Rent here is too high for most" : "Rent here is about average"
            }
        }
        return CityResidents.shares(around).map { CityHomeSeeker(stage: $0.key, share: $0.value, note: note($0.key)) }
            .sorted { ($0.share, $1.id) > ($1.share, $0.id) }
    }

    func cityTenantStatus(building ref: AssetRef) -> CityTenantStatus? {
        guard let building = state.building(ref), case .rentedToTown(let tenancy) = building.use, let lodger = tenancy.lodger,
              let kind = PeopleTuning.bundled.tenantKind(lodger.kind) else { return nil }
        let rules = BuildRules(state: state, data: data)
        let months = max(0, state.week - lodger.sinceWeek) * 12 / 52
        let rent = TownTenants.monthlyRent(building, tuning: rules.property).reduce(0.0) { total, effect in
            if case .receive(let amount, _) = effect { return total + amount }
            return total
        }
        let complaints = months == 0 ? 0 : (1...months).filter {
            CityTenants.complains(kind, key: "\(building.id)|\(lodger.name)|\(lodger.sinceWeek)", monthsStayed: $0, talkedMonth: lodger.talkedMonth)
        }.count
        let full = BuildingCondition.fullUpkeepWeekly(kind: building.kind, floors: building.floors, luxury: building.luxury, tuning: rules.property)
        let restore = rules.property.condition.restorePerFullUpkeep
        let price = restore > 0 ? (full * max(0, 100 - building.condition) / restore).rounded() : 0
        return CityTenantStatus(lodger: lodger, monthlyRent: rent, condition: building.condition, complaints: complaints,
                                monthsStayed: months, monthsLeft: max(0, lodger.stayMonths - months), repairPrice: price)
    }

    @discardableResult
    mutating func giveCityTenantNotice(building ref: AssetRef) -> Bool {
        guard let status = cityTenantStatus(building: ref), status.monthsLeft > Self.tenantNoticeMonths,
              var building = state.building(ref), case .rentedToTown(var tenancy) = building.use else { return false }
        tenancy.lodger?.stayMonths = status.monthsStayed + Self.tenantNoticeMonths
        building.use = .rentedToTown(tenancy)
        update { s, _, _ in s.writeBuilding(building, value: s.buildingValue(ref)) }
        return true
    }

    @discardableResult
    mutating func talkToCityTenant(building ref: AssetRef) -> Bool {
        guard let status = cityTenantStatus(building: ref), var building = state.building(ref), case .rentedToTown(var tenancy) = building.use,
              tenancy.lodger?.talkedMonth.map({ status.monthsStayed > $0 + CityTenants.calmMonths }) ?? true else { return false }
        tenancy.lodger?.talkedMonth = status.monthsStayed
        building.use = .rentedToTown(tenancy)
        update { s, _, _ in s.writeBuilding(building, value: s.buildingValue(ref)) }
        return true
    }

    @discardableResult
    mutating func repairCityTenantHome(building ref: AssetRef) -> Bool {
        guard let status = cityTenantStatus(building: ref), status.repairPrice >= 1, state.cash >= status.repairPrice,
              var building = state.building(ref), !state.isFrozen(ref) else { return false }
        building.condition = 100
        update { s, _, _ in
            let value = s.buildingValue(ref)
            BuildEffects.apply([.pay(status.repairPrice, .upkeep)], to: &s, name: "the \(building.kind.rawValue) in \(building.plot.district)", building: building, value: value)
            s.writeBuilding(building, value: value)
        }
        return true
    }
}
