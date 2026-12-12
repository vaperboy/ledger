import Foundation
import GameCore
import Businesses

public extension GameEngine {
    @discardableResult
    mutating func setUsedCarMarkup(companyID: Int, percent: Double) -> SettingResult {
        var ok = false
        let before = state.company(companyID).map { UsedCarDealer.markup($0) }
        update { s, _, _ in ok = UsedCarDealer.setMarkup(&s, companyID: companyID, percent: percent) }
        if !ok { return .refused("Only a used car dealer sets a markup, between -50 and 300 percent.") }
        return before == percent ? .unchanged : .applied
    }

    func usedCarMarkup(companyID: Int) -> Double? {
        state.company(companyID).flatMap { $0.type == UsedCarDealer.tradeID ? UsedCarDealer.markup($0) : nil }
    }

    func usedCarStock(companyID: Int) -> [UsedCarStockItem] {
        state.company(companyID).map { UsedCarDealer.stockItems(state, $0, week: state.week) } ?? []
    }
}
