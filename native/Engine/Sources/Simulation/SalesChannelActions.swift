import Foundation
import GameCore
import Businesses

public extension GameEngine {
    @discardableResult
    mutating func chooseSalesChannel(companyID: Int, channel: SalesChannel) -> ActionResult {
        var why: String?
        update { s, _, _ in why = SalesChannel.choose(&s, companyID: companyID, channel: channel) }
        return why.map { ActionResult.refused($0) } ?? .done
    }
}
