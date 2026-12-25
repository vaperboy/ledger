import Foundation
import GameCore
import Countries
import Property

public enum BuildIncome: Sendable, Equatable {
    case townTenants
    case wholeBuilding
}

public struct BuildWorthRead: Equatable, Sendable {
    public var kind: BuildingKind
    public var floors: Int
    public var luxury: Int
    public var district: String
    public var landPrice: Double
    public var buildPrice: Double
    public var income: BuildIncome
    public var monthlyRent: Double
    public var monthlyUpkeep: Double
    public var monthlyInsurance: Double

    public var totalPrice: Double { landPrice + buildPrice }
    public var monthlyCosts: Double { monthlyUpkeep + monthlyInsurance }
    public var monthlyLeft: Double { monthlyRent - monthlyCosts }
    public var paybackYears: Double? { monthlyLeft > 0 ? totalPrice / (monthlyLeft * 12) : nil }
}

extension BuildRules {
    static let weeksPerMonth = 52.0 / 12

    func worth(plot: Plot, landPrice: Double, kind: BuildingKind, floors: Int, luxury: Int, districtIndex: Double, cityRentLevel: Double, owner: OwnerRef) -> BuildWorthRead {
        let spec = property.spec(for: kind)
        let range = spec.floorRange(caps: CityTuning.bundled.roads[plot.country]?.towerFloorsMax)
        let count = min(max(floors, range.lowerBound), range.upperBound)
        let finish = min(max(luxury, 1), 3)
        let project = ConstructionProject(id: 0, owner: owner, plot: plot, kind: kind, scope: .newBuilding(floors: count), luxury: finish, mode: .projectManager, tuning: property)
        let cost = project.plan.buildCost + project.projectManagerFee
        let building = Building(id: 0, owner: owner, kind: kind, plot: plot, floors: count, luxury: finish, buildCost: cost, condition: property.condition.newBuildingCondition)
        let value = BuildingValuation.value(building, districtIndex: districtIndex, tuning: property).total
        let rent: Double
        if spec.rentable {
            let fair = TownTenants.fairRentPerUnit(building, districtIndex: districtIndex, cityRentLevel: cityRentLevel, tuning: property)
            let filled = TownTenants.targetOccupancy(building, rentPerUnit: fair, districtIndex: districtIndex, cityRentLevel: cityRentLevel, tuning: property)
            rent = fair * Double(TownTenants.units(building, tuning: property)) * filled
        } else {
            rent = value * MarketCatalog.fairRentShare
        }
        return BuildWorthRead(
            kind: kind, floors: count, luxury: finish, district: plot.district, landPrice: landPrice,
            buildPrice: cost + (project.plan.permit?.fee ?? 0), income: spec.rentable ? .townTenants : .wholeBuilding,
            monthlyRent: rent, monthlyUpkeep: BuildingCondition.fullUpkeepWeekly(kind: kind, floors: count, luxury: finish, share: plot.share(kind, tuning: property), tuning: property) * Self.weeksPerMonth,
            monthlyInsurance: value * property.insurance.monthlyPremiumShare
        )
    }
}

public extension GameEngine {
    func buildWorth(cityID: String, district: String, kind: BuildingKind, floors: Int, luxury: Int = 1, countryCode: String? = nil) -> BuildWorthRead? {
        let code = countryCode ?? state.homeCountryCode
        let rules = BuildRules(state: state, data: data)
        guard let city = data.countries[code]?.cities.first(where: { $0.id == cityID }),
              let template = BuildDistrictTemplates.all.first(where: { $0.name == district }) else { return nil }
        let index = state.district(country: code, city: cityID, name: district)?.valueIndex ?? template.baseline
        let spec = rules.property.spec(for: kind)
        let area = District(id: BuildDistrictTemplates.id(country: code, city: cityID, name: district), country: code, city: cityID, name: district, valueIndex: index, baseline: template.baseline)
        let plot = PlotPricing.plot(id: 0, country: code, city: cityID, district: area, sizeM2: spec.plotSizeM2, cityPriceLevel: city.rent, landPriceFactor: spec.landPriceFactor, tuning: rules.property)
        return rules.worth(plot: plot, landPrice: plot.price, kind: kind, floors: floors, luxury: luxury, districtIndex: index, cityRentLevel: rules.property.townRentLevel(cityRent: city.rent), owner: state.playerOwner)
    }

    func buildWorth(plot ref: AssetRef, kind: BuildingKind, floors: Int, luxury: Int = 1) -> BuildWorthRead? {
        let rules = BuildRules(state: state, data: data)
        guard let plot = state.plot(ref) else { return nil }
        let index = state.districtIndex(country: plot.country, city: plot.city, name: plot.district)
        let level = rules.cityRentLevel(country: plot.country, city: plot.city, data: data)
        return rules.worth(plot: plot, landPrice: plot.currentValue(districtIndex: index), kind: kind, floors: floors, luxury: luxury, districtIndex: index, cityRentLevel: level, owner: state.playerOwner)
    }
}
