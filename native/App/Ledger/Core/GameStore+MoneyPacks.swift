import Foundation
import Simulation

extension GameStore {
    func claimMoneyPack(_ packID: String, claimID: String) -> Double? {
        guard let paid = act({ $0.claimMoneyPack(packID, claimID: claimID) }) ?? nil, paid > 0 else { return nil }
        if let code = engine?.homeCurrencyCode {
            var e = MBEvent(level: .toast, family: .reward, title: "Money pack", text: "Paid into your personal account.", amount: paid, currencyCode: code)
            e.feel = .rewardRise
            e.sound = .reward
            post(e)
        }
        return paid
    }
}
