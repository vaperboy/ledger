import Foundation
import GameCore
import Finance
import Businesses

extension CompanySale {
    @discardableResult
    public static func completeServerSale(_ s: inout GameState, companyID: Int, price: Double, buyer: String, data: GameData, context fc: FinanceContext) -> Bool {
        guard price.isFinite, price >= 0, let i = s.companyIndex(companyID), s.companies[i].status.isLive else { return false }
        return complete(&s, companyIndex: i, buyer: buyer, price: price, data: data, context: fc) != nil
    }

    @discardableResult
    public static func completeServerStakeSale(_ s: inout GameState, companyID: Int, price: Double, share: Double, buyer: String, data: GameData, context fc: FinanceContext) -> Bool {
        guard price.isFinite, price > 0, share.isFinite, share > 0, let i = s.companyIndex(companyID), s.companies[i].status.isLive, s.companies[i].ownership > 0 else { return false }
        let percent = min(99, max(1, (share * 10000 / s.companies[i].ownership).rounded()))
        sellPart(&s, companyIndex: i, pct: percent, amount: price, buyer: buyer, data: data, context: fc)
        return true
    }
}
