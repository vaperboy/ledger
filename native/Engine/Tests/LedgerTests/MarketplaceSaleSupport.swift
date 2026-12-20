import XCTest
import GameCore
@testable import Simulation

extension GameEngine {
    func businessMarketPrice(companyID: Int) -> Double? {
        var probe = self
        guard case .refused(let text) = probe.listBusinessForSale(companyID: companyID, price: 1), let open = text.lastIndex(of: "("), let close = text.lastIndex(of: ")") else { return nil }
        return Double(text[text.index(after: open)..<close])
    }

    @discardableResult
    mutating func listBusinessAtMarketPrice(companyID: Int, markup: Double = 1) -> MarketActionResult {
        guard let reference = businessMarketPrice(companyID: companyID) else { return .refused("no reference price") }
        return listBusinessForSale(companyID: companyID, price: reference * markup)
    }
}
