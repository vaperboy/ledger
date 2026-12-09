import Foundation
import GameCore
import Countries
import Finance
import Businesses

public extension GameEngine {

    func isHomeTrade(companyID: Int) -> Bool { state.company(companyID).flatMap { data.catalog[$0.type] }.map { PremisesExtras.isHomeTrade($0) } ?? false }
    func isWorkingFromHome(companyID: Int) -> Bool {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return false }
        return PremisesExtras.isAtHome(state, co, bd)
    }
    func hasOutgrownHome(companyID: Int) -> Bool {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return false }
        return PremisesExtras.hasOutgrownHome(state, co, bd)
    }

    func freeSpaceInYourBuildings(cityID: String, squareMetres: Double) -> [PremisesExtras.FreeSpace] {
        PremisesExtras.freeSpace(state, cityID: cityID, squareMetres: squareMetres)
    }

    func offersOwnCar(companyID: Int) -> Bool {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return false }
        return PersonalEquipment.offersOwnCar(co, bd, tables: data.catalog.tables)
    }
    func offersOwnCar(companyID: Int, role: String) -> Bool {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return false }
        return PersonalEquipment.canUseOwnCar(role: role, bd, tables: data.catalog.tables)
    }
    func ownCarMileagePerMonth(companyID: Int) -> Double {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return 0 }
        let w = World(state: state, data: data)
        return PersonalEquipment.mileagePerMonth(w.currency(co), country: w.country(co), bd, tables: data.catalog.tables)
    }
}
