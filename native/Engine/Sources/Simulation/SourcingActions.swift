import Foundation
import GameCore
import Countries
import Finance
import Businesses

public extension GameEngine {
    func isSuppliedFromInside(companyID: Int) -> Bool { Sourcing.suppliedFromInside(state, companyID: companyID) }
}
