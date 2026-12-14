import GameCore
@testable import Businesses
import Simulation

extension GameEngine {
    mutating func switchEveryProductOn(companyID: Int) {
        for choice in salesItemChoices(companyID: companyID) where !choice.isOffered {
            _ = setItemOffered(companyID: companyID, itemID: choice.id, on: true)
        }
    }
}

func offerEveryProduct(_ s: inout GameState, companyID: Int, data: GameData) {
    if let i = s.companyIndex(companyID) { s.companies[i].set(SalesItems.pickKey, .object(["only": .bool(false), "keep": .array([]), "hide": .array([])])) }
}
