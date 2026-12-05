import SwiftUI
import GameCore
import Businesses
import Simulation

struct WorkerPopupRef: Identifiable, Equatable {
    var id: Int
    var companyID: Int
    var name: String
}

extension GameStore {
    nonisolated static func bigPayment(_ e: GameEngine) -> (amount: Double, from: String, company: Company)? {
        guard let p = e.largestPaymentToday(companyID: nil), let co = e.state.company(p.companyID) else { return nil }
        let nw: Double = max(1, e.dayHistory.netWorth.last ?? 0)
        let weekly: Double = co.lastWeekRevenue
        let bigVsWorth: Bool = p.amount >= nw * 0.015
        let bigVsWeek: Bool = weekly > 0 && p.amount >= weekly * 0.05
        guard bigVsWorth || bigVsWeek else { return nil }
        return (p.amount, p.from, co)
    }
}
