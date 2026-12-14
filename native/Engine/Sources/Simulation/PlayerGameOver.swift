import Foundation
import GameCore
import Finance
import Businesses

enum PlayerGameOver {
    static func check(_ s: inout GameState, data: GameData, context: FinanceContext) {
        let netWorth = Valuation.netWorth(s, trades: data.catalog).total
        if PlayerDebt.cannotPay(s) && Banking.graceEnded(s) && ForcedSale.nothingLeftToSell(s) {
            end(&s, reason: "insolvent", netWorth: netWorth)
            return
        }
        let floor = context.homeCurrency(s).scaledPrice(10000)
        let noBusinesses = !s.companies.contains { $0.status.isLive }
        if noBusinesses && netWorth < 0 && s.week > 2 {
            end(&s, reason: "insolvent", netWorth: netWorth)
            return
        }
        if noBusinesses && netWorth < floor && Payments.liquid(s) < floor && s.week > 2 {
            end(&s, reason: "broke", netWorth: netWorth)
        }
    }

    private static func end(_ s: inout GameState, reason: String, netWorth: Double) {
        s.gameOver = .object(["reason": .string(reason), "week": .number(Double(s.week)), "nw": .number(netWorth)])
    }
}
