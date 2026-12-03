import SwiftUI
import GameCore
import Simulation

extension GameStore {

    func laterDecision(_ m: Message) {
        act { (e: inout GameEngine) -> Void in e.deferDecision(messageID: m.id) }
    }
}

extension GameStore {
    var popupOpen: Bool {
        reportSheet != nil || dailySheet != nil || errorText != nil || events.stage != nil
    }
}
