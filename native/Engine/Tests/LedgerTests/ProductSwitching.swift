import GameCore
@testable import Businesses
import Simulation

func offerEveryProduct(_ s: inout GameState, companyID: Int, data: GameData) {
    if let i = s.companyIndex(companyID) { s.companies[i].set(SalesItems.pickKey, .object(["only": .bool(false), "keep": .array([]), "hide": .array([])])) }
}
