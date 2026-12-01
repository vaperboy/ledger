import SwiftUI
import GameCore
import Businesses

// Opens a shop on the exact thing a company screen is asking for.
extension GameStore {
    func openTechPro(companyID: Int, equipmentID: String) {
        openApp(.techPro, request: .techPro(companyID: companyID, equipmentID: equipmentID))
    }

    func openAirStay(companyID: Int) {
        openApp(.airStay, request: .airStay(companyID: companyID))
    }

    func openAtlas(companyID: Int) {
        openApp(.atlas, request: .atlas(companyID: companyID))
    }
}
