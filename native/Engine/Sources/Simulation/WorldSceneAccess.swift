import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func worldScene(companyID: Int) -> WorldScene? { LivingWorld.scene(state, data, companyID: companyID) }
}
