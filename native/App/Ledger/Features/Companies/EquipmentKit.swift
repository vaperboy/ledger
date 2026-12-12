import SwiftUI
import GameCore
import Businesses

extension GameStore {
    func openMachineMarket(companyID: Int, equipmentID: String) {
        openApp(.marketplace)
    }

    func openAirStay(companyID: Int) {
        openApp(.airStay, request: .airStay(companyID: companyID))
    }
}
