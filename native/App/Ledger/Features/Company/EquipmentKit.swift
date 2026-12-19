import SwiftUI
import GameCore
import Businesses

extension GameStore {
    func openMachineMarket(companyID: Int, equipmentID: String) {
        openApp(.marketplace, request: .marketEquipment(companyID: companyID, equipmentID: equipmentID))
    }

    func openAirStay(companyID: Int) {
        openApp(.airStay, request: .airStay(companyID: companyID))
    }
}
