import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func worldScene(companyID: Int) -> WorldScene? { LivingWorld.scene(state, data, companyID: companyID) }
    func customerHours(companyID: Int) -> CustomerHours? { LivingWorld.customerHours(state, data, companyID: companyID) }
    func crewShifts(companyID: Int) -> [CrewShift] { LivingWorld.crewShifts(state, data, companyID: companyID) }
    func customersADay(companyID: Int) -> Int? { LivingWorld.customersADay(state, data, companyID: companyID) }
    func customersADay(companyID: Int, adding role: String) -> Int? { LivingWorld.customersADay(state, data, companyID: companyID, adding: role) }
    func hireEffect(companyID: Int, before: GameState) -> HireEffect { LivingWorld.hireEffect(state, data, companyID: companyID, before: before) }
}
