import Foundation
import GameCore
import Businesses

public struct QuarterReview: Equatable, Sendable {
    public var months: Int
    public var profit: Double
    public var profitBefore: Double?
    public var sales: Double
    public var salesChange: Double?
    public var rating: Double?

    public init(months: Int, profit: Double, profitBefore: Double?, sales: Double, salesChange: Double?, rating: Double?) {
        self.months = months; self.profit = profit; self.profitBefore = profitBefore
        self.sales = sales; self.salesChange = salesChange; self.rating = rating
    }
}

public struct BoardPointFigures: Equatable, Sendable {
    public var quarterPayout: Double?
    public var yourPayout: Double?
    public var monthlyProfitChange: Double?
}

public extension GameEngine {
    func quarterReview(companyID: Int) -> QuarterReview? {
        guard let co = state.company(companyID) else { return nil }
        let history = co.activityHistory
        let last = history.suffix(3)
        let before = history.count >= 6 ? Array(history.dropLast(3).suffix(3)) : []
        let sales: Double = last.reduce(0) { $0 + $1.revenue }
        let salesBefore: Double = before.reduce(0) { $0 + $1.revenue }
        return QuarterReview(months: last.count,
                             profit: last.reduce(0) { $0 + $1.profit },
                             profitBefore: before.isEmpty ? nil : before.reduce(0) { $0 + $1.profit },
                             sales: sales,
                             salesChange: salesBefore > 0 ? (sales - salesBefore) / salesBefore : nil,
                             rating: Reviews.count(co) > 0 ? Reviews.rating(co) : nil)
    }

    func boardPointFigures(_ d: ManagerModel.BoardDecision) -> BoardPointFigures {
        var out = BoardPointFigures()
        guard let co = state.company(d.companyID) else { return out }
        let last = co.activityHistory.suffix(3)
        let profit: Double = last.reduce(0) { $0 + $1.profit }
        switch d.kind {
        case "dividend":
            let payout: Double = max(0, profit) * 0.25
            out.quarterPayout = payout
            out.yourPayout = payout * co.ownership / 100
        case "close":
            if !last.isEmpty { out.monthlyProfitChange = -profit / Double(last.count) }
        default:
            break
        }
        return out
    }

    func boardDecided(key: String) -> [ManagerModel.Decided] { ManagerModel.decided(state, key: key) }
}
