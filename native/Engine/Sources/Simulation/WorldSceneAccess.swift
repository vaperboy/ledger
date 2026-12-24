import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func worldScene(companyID: Int) -> WorldScene? { LivingWorld.scene(state, data, companyID: companyID) }
    func customerHours(companyID: Int) -> CustomerHours? { LivingWorld.customerHours(state, data, companyID: companyID) }
}
