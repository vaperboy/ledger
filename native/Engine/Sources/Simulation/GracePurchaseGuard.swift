import Foundation
import GameCore
import Finance
import Events

public enum GraceRules {
    public static let bigPurchaseRefusal = "The bank has put your account on hold until you are back above your limit. Big purchases wait."

    public static func spent(from before: GameState, to after: GameState) -> Double {
        let cashDrop = before.cash - after.cash
        let borrowed = after.loans.reduce(0) { $0 + $1.balance } - before.loans.reduce(0) { $0 + $1.balance }
        return cashDrop + max(0, borrowed)
    }

    public static func isBig(_ amount: Double, state s: GameState, context: FinanceContext) -> Bool {
        amount >= ConfirmRule.largeLimit(currency: context.homeCurrency(s))
    }
}

extension GameEngine {
    mutating func holdingBigPurchaseDuringGrace<T>(refused: T, _ run: (inout GameEngine) -> T) -> T {
        guard Banking.graceUntil(state) != nil else { return run(&self) }
        let before = state
        let result = run(&self)
        if GraceRules.isBig(GraceRules.spent(from: before, to: state), state: before, context: context) {
            update { s, _, _ in s = before }
            return refused
        }
        return result
    }
}
