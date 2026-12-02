import SwiftUI
import GameCore
import Businesses

extension GameStore {
    func openTechPro(companyID: Int, equipmentID: String) {
        openApp(.techPro, request: .techPro(companyID: companyID, equipmentID: equipmentID))
    }

    func openAirStay(companyID: Int) {
        openApp(.airStay, request: .airStay(companyID: companyID))
    }
}
