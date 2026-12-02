import SwiftUI
import GameCore
import Simulation

/// The Home popup queue: one open decision at a time on Home.
extension GameStore {
    /// Popups wait while the tutorial runs, a day is being played, or the daily brief or weekly report is still open.
    var homePopupsOn: Bool { !tutorialActive && !isAdvancing && !isDayTurning && morning == nil && recap == nil && awayReport == nil }

    /// The Home tab at its root, where decisions pop up.
    var onHomeRoot: Bool { tab == .company && depth(.company) == 0 }

    /// "Later": the decision leaves Home and waits in the inbox.
    func laterDecision(_ m: Message) {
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
