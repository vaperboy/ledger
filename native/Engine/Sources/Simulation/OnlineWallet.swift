import GameCore
import Finance
import Businesses

public extension GameEngine {
    mutating func adoptServerCash(_ difference: Double, settling booked: Double = 0, sync: Int? = nil) {
        guard difference.isFinite, booked.isFinite, difference != 0 || booked != 0 || sync != nil else { return }
        update { s, _, _ in
            if let sync { OnlineSettlements.setAcknowledgedSync(&s, sync) }
            if booked != 0 { OnlineSettlements.setWalletBooked(&s, OnlineSettlements.walletBooked(s) - booked) }
            if difference != 0 { Ledger.move(&s, difference, why: "Online account") }
        }
    }
}
