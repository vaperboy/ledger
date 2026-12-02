import SwiftUI
import GameCore
import Simulation

extension GameStore {

    func laterDecision(_ m: Message) {
        act { (e: inout GameEngine) -> Void in e.deferDecision(messageID: m.id) }
    }

    func showsInInbox(_ m: Message) -> Bool {
        guard m.status == "open", m.isOwnerAddressed, !m.options.isEmpty, let e = engine else { return true }
        switch e.decisionChannel(m) {
        case .inbox: return true
        case .desk: return false
        case .home: return tutorialActive
        }
    }
}

extension GameStore {
    var popupOpen: Bool {
        reportSheet != nil || dailySheet != nil || errorText != nil || events.stage != nil
    }
}
