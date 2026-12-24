import Foundation
import GameCore
import Finance
import Businesses

enum PlayerGameOver {
    static func check(_ s: inout GameState, data: GameData, context: FinanceContext) {
        let netWorth = Valuation.netWorth(s, trades: data.catalog).total
        guard let reason = verdict(s, netWorth: netWorth, context: context) else {
            if !Banking.graceStarted(s) { MoneyWarning.clear(&s) }
            return
        }
        if let raised = MoneyWarning.raisedWeek(s), raised < s.week || Banking.graceEnded(s) {
            end(&s, reason: reason, netWorth: netWorth)
        } else if MoneyWarning.raisedWeek(s) == nil {
            MoneyWarning.raise(&s)
            s.addMessage(from: "Bank", title: lastWeekTitle,
                         body: "You cannot carry on like this. You have one week to turn it around: sell something, pay in money or cut costs.", tone: "bad")
        }
    }

    static let lastWeekTitle = "One week left to turn it around"

    private static func verdict(_ s: GameState, netWorth: Double, context: FinanceContext) -> String? {
        if PlayerDebt.cannotPay(s) && Banking.graceEnded(s) && ForcedSale.nothingLeftToSell(s) { return "insolvent" }
        let floor = context.homeCurrency(s).scaledPrice(10000)
        let noBusinesses = !s.companies.contains { $0.status.isLive }
        if noBusinesses && netWorth < 0 && s.week > 2 { return "insolvent" }
        if noBusinesses && netWorth < floor && Payments.liquid(s) < floor && s.week > 2 { return "broke" }
        return nil
    }

    private static func end(_ s: inout GameState, reason: String, netWorth: Double) {
        s.gameOver = .object(["reason": .string(reason), "week": .number(Double(s.week)), "nw": .number(netWorth)])
    }
}
