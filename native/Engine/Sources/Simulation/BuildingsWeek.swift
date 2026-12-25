import Foundation
import GameCore
import Businesses
import Finance
import Property

extension BuildRules {
    func runBuildings(_ s: inout GameState, data: GameData) {
        for building in s.buildingsOwned() {
            var b = building
            if case .usedByBusiness(let id) = b.use, s.company(id)?.status.isLive != true { b.use = .empty }
            let index = districtIndex(of: b, state: s)
            let level = tenancyRentLevel(of: b, data: data)
            let name = "the \(b.kind.rawValue) in \(b.plot.district)"
            let full = BuildingCondition.fullUpkeepWeekly(kind: b.kind, floors: b.floors, luxury: b.luxury, tuning: property)
            let (maintained, upkeep) = BuildingCondition.weekly(b, upkeepSpend: s.cash >= full ? full : 0, tuning: property)
            let value = BuildingValuation.value(maintained, districtIndex: index, tuning: property).total * s.areaValueShare(b.assetRef)
            let (damaged, risk) = PropertyInsurance.weekly(maintained, week: s.week, seed: s.seed, stormSeverity: s.areaStormSeverity(b.assetRef), value: value, tuning: property)
            BuildEffects.apply(upkeep + risk, to: &s, name: name, building: maintained, value: value)
            let tenanted = TownTenants.weekly(damaged, districtIndex: index, cityRentLevel: level, tuning: property)
            s.writeBuilding(tenanted, value: BuildingValuation.value(tenanted, districtIndex: index, tuning: property).total * s.areaValueShare(b.assetRef))
        }
    }

    func runBuildingsMonthly(_ s: inout GameState) {
        for building in s.buildingsOwned() {
            let name = "the \(building.kind.rawValue) in \(building.plot.district)"
            let value = s.buildingValue(building.assetRef)
            BuildEffects.apply(PropertyInsurance.monthly(building, value: value, area: s.areaPremiumShare(building.assetRef), tuning: property) + TownTenants.monthlyRent(building, tuning: property), to: &s, name: name)
            runLodger(&s, building: building, name: name)
        }
    }

    func runDistricts(_ s: inout GameState) {
        let all = s.districts
        guard !all.isEmpty else { return }
        let buildings = s.buildingsOwned()
        s.districts = DistrictValue.weekly(districts: all, housingFactor: s.economy.housing, buildings: buildings, completedIDs: Set(buildings.map(\.id)), tuning: property)
    }

    func refreshBuildingValues(_ s: inout GameState) {
        for building in s.buildingsOwned() {
            s.setBuildingDetail(building.assetRef, BuiltDetail.value, .number(BuildingValuation.value(building, districtIndex: districtIndex(of: building, state: s), tuning: property).total * s.areaValueShare(building.assetRef)))
        }
    }

    func refreshPlotValues(_ s: inout GameState) {
        for plot in s.plotsOwned() {
            s.setPlotValue(plot.assetRef, plot.currentValue(districtIndex: s.districtIndex(country: plot.country, city: plot.city, name: plot.district)))
        }
    }
}
