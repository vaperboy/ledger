import GameCore
import Finance

public extension GameEngine {
    @discardableResult
    mutating func moveCashToWallet(_ amount: Double) -> Bool {
        guard amount.isFinite, amount > 0, state.cash >= amount else { return false }
        update { s, _, _ in Ledger.move(&s, -amount, why: "Moved to your online account") }
        return true
    }

    mutating func returnCashFromWallet(_ amount: Double) {
        guard amount.isFinite, amount > 0 else { return }
        update { s, _, _ in Ledger.move(&s, amount, why: "Move to your online account cancelled") }
    }
}
