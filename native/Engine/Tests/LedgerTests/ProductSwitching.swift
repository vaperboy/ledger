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
    if let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type] { SalesItems.offerEverything(&s, companyIndex: i, bd) }
}
