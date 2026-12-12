import Simulation

extension GameEngine {
    mutating func switchEveryProductOn(companyID: Int) {
        for choice in salesItemChoices(companyID: companyID) where !choice.isOffered {
            _ = setItemOffered(companyID: companyID, itemID: choice.id, on: true)
        }
    }
}
