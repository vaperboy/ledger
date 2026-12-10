import Foundation
import GameCore
import Simulation

struct HomeDebtSummary: Equatable, Sendable {
    var title: String
    var pill: String
    var warning: String
    var isSellingDown: Bool

    static func make(_ e: GameEngine) -> HomeDebtSummary? {
        let standing: PlayerDebtStanding = e.debtStanding
        guard let warning = standing.warning else { return nil }
        switch standing.phase {
        case .fine:
            return nil
        case .grace(let weeksLeft, _):
            return HomeDebtSummary(title: "Your account is overdrawn", pill: weeksLeft == 1 ? "1 week left" : "\(weeksLeft) weeks left",
                                   warning: warning, isSellingDown: false)
        case .sellingDown:
            return HomeDebtSummary(title: "The bank is selling your things", pill: "Selling down", warning: warning, isSellingDown: true)
        }
    }
}
