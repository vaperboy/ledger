import Foundation
import GameCore
import Finance
import Businesses
import Events

public extension GameEngine {

    func fundCommitCheck(offerID: String, amount: Double) -> PrivateEquity.CommitCheck {
        PrivateEquity.commitCheck(state, offerID: offerID, amount: amount, data: data)
    }
    func fundSecondaryQuote(fundID: Int) -> VentureSale.Quote { PrivateEquity.sellQuote(state, fundID: fundID) }
    @discardableResult
    mutating func sellFundStake(fundID: Int, askingMultiplier: Double?) -> VentureSale.Outcome? {
        var r: VentureSale.Outcome?
        update { s, _, _ in r = PrivateEquity.sellStakeAsking(&s, fundID: fundID, askMultiplier: askingMultiplier) }
        return r
    }
}
