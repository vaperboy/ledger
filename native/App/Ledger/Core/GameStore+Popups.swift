import SwiftUI
import GameCore
import Simulation

/// The Home popup queue: one open decision at a time on Home.
extension GameStore {
    /// Popups wait while the tutorial runs, a day is being played, or the daily brief or weekly report is still open.
    var homePopupsOn: Bool { !tutorialActive && !isAdvancing && !isDayTurning && morning == nil && recap == nil && awayReport == nil }

    /// The Home tab at its root, where decisions pop up.
    var onHomeRoot: Bool { tab == .company && depth(.company) == 0 }

    /// The decision to show now, oldest first; nil while another decision popup is open.
    var homeDecision: Message? {
        guard homePopupsOn, onHomeRoot, let e = engine else { return nil }
        return e.popupDecisions.first
    }

    /// "Later": the decision leaves Home and waits in the inbox.
    func laterDecision(_ m: Message) {
        MBHaptics.play(.tick)
        act { (e: inout GameEngine) -> Void in e.deferDecision(messageID: m.id) }
    }

    /// The inbox lists a decision only while it is not showing somewhere else.
    func showsInInbox(_ m: Message) -> Bool {
        guard m.status == "open", m.isOwnerAddressed, !m.options.isEmpty, let e = engine else { return true }
        switch e.decisionChannel(m) {
        case .inbox: return true
        case .desk: return false
        case .home: return tutorialActive
        }
    }
}

extension View {
    /// Presents the Home decision popup.
    func homePopups(_ store: GameStore) -> some View {
        let decision: Message? = store.homeDecision
        return self
            .hostedPopup(key: "home-decision-\(decision?.id ?? 0)", priority: .decision, active: decision != nil, onClose: {
                if let m = decision { store.laterDecision(m) }
            }) {
                if let m = decision { HomeDecisionPopup(messageID: m.id).environment(store) }
            }
    }
}
