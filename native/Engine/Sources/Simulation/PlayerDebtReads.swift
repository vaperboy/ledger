import Foundation
import GameCore
import Finance

public struct PlayerDebtStanding: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case fine
        case grace(weeksLeft: Int, until: Int)
        case sellingDown
    }

    public var phase: Phase
    public var owed: Double
    public var warning: String?
    public var holdsLoansAndBigPurchases: Bool
}

public extension GameEngine {
    var debtStanding: PlayerDebtStanding {
        let owed = max(0, -state.cash)
        if let until = Banking.graceUntil(state) {
            let date = GameCalendar.dateString(week: until)
            return PlayerDebtStanding(phase: .grace(weeksLeft: until - state.week, until: until), owed: owed,
                                      warning: "Your account is below its limit. The bank starts selling your things on \(date). Until then there are no new loans and no big purchases.",
                                      holdsLoansAndBigPurchases: true)
        }
        if PlayerDebt.cannotPay(state) && Banking.graceEnded(state) {
            return PlayerDebtStanding(phase: .sellingDown, owed: owed,
                                      warning: "The bank is selling your things to cover what you owe, unused things first and running businesses last.",
                                      holdsLoansAndBigPurchases: true)
        }
        return PlayerDebtStanding(phase: .fine, owed: owed, warning: nil, holdsLoansAndBigPurchases: false)
    }
}
