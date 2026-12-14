import GameCore
import Finance

public extension GameEngine {
    mutating func adoptServerCash(_ difference: Double) {
        guard difference.isFinite, difference != 0 else { return }
        update { s, _, _ in Ledger.move(&s, difference, why: "Online account") }
    }
}
