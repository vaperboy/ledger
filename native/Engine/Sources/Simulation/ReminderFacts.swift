import Foundation
import GameCore
import Countries

public extension GameEngine {
    static let daysBeforeReminderAsk = 3

    var readyToAskForReminders: Bool {
        dayHistory.netWorth.count >= Self.daysBeforeReminderAsk && state.companies.contains { $0.status == .open }
    }

    func reminderFacts() -> [String] {
        var out: [String] = []
        if let sold = DayLoop.result(state)?.customers, sold > 0 {
            out.append("You made \(sold) \(sold == 1 ? "sale" : "sales") on your last day.")
        }
        if let goal = PlayerGoals.currentLadderGoal(state) {
            out.append("Your next goal: \(goal.title).")
        }
        let level = playerLevel
        if level.xpForNext > level.xpIntoLevel {
            out.append("\(level.xpForNext - level.xpIntoLevel) XP left to level \(level.level + 1).")
        }
        if state.cash > 0 {
            out.append("You have \(homeCurrency.amount(state.cash)) in your account.")
        }
        return out
    }
}
