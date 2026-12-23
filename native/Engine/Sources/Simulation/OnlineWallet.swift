import GameCore
import Finance
import Businesses

public extension GameEngine {
    mutating func adoptServerCash(_ difference: Double, settling booked: Double = 0) {
        guard difference.isFinite, booked.isFinite, difference != 0 || booked != 0 else { return }
        update { s, _, _ in
            if booked != 0 { OnlineSettlements.setWalletBooked(&s, OnlineSettlements.walletBooked(s) - booked) }
            if difference != 0 { Ledger.move(&s, difference, why: "Online account") }
        }
    }
}
