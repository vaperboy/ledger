import Foundation
import GameCore
import Finance
import Simulation

struct HomeDebtSummary: Equatable, Sendable {
    var title: String
    var pill: String
    var warning: String
    var isSellingDown: Bool
    var weeksUsed: Int = 0
    var weeks: Int = Banking.graceWeeks
    var until: String = ""

    var because: String { isSellingDown ? "It sells until you owe nothing." : "You spent more than you had." }

    var timeTitle: String { isSellingDown ? "The \(weeks) weeks are over" : pill + " to pay" }

    var rules: [String] {
        isSellingDown ? ["Things you do not use go first.", "Running businesses go last."]
            : ["Then the bank starts selling your things.", "Until you pay: no new loans or big purchases."]
    }

    static func make(_ e: GameEngine) -> HomeDebtSummary? {
        let standing: PlayerDebtStanding = e.debtStanding
        guard let warning = standing.warning else { return nil }
        switch standing.phase {
        case .fine:
            return nil
        case .grace(let weeksLeft, let until):
            return HomeDebtSummary(title: "Your account is overdrawn", pill: weeksLeft == 1 ? "1 week left" : "\(weeksLeft) weeks left",
                                   warning: warning, isSellingDown: false, weeksUsed: max(0, Banking.graceWeeks - weeksLeft),
                                   until: HomeDateSight.dayMonth(GameCalendar.dateString(week: until)))
        case .sellingDown:
            return HomeDebtSummary(title: "The bank is selling your things", pill: "Selling down", warning: warning, isSellingDown: true,
                                   weeksUsed: Banking.graceWeeks)
        }
    }
}
