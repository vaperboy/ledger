import Foundation
import GameCore
import Businesses
import Events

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

public struct CoOwnerView: Equatable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var percent: Double
    public var direction: String
    public var line: String

    public static func make(name: String, percent: Double, profile: String, quarter q: QuarterReview) -> CoOwnerView {
        let losing = q.profit < 0
        let slipping = q.salesChange.map { $0 < 0 } ?? false
        let direction: String
        let words: String
        switch profile {
        case "div":
            direction = losing ? "lean" : "cash"
            words = losing ? "We lost money. Cut costs until it pays again." : "Keep the cash. It is what pays us."
        case "growth":
            direction = losing ? "lean" : "growth"
            words = losing ? "Stop the losses first, then grow." : slipping ? "Sales slipped. Push them back up." : "Now is the time to grow."
        case "exit":
            direction = losing || !slipping ? "lean" : "growth"
            words = direction == "lean" ? "Keep costs down. A clean result fetches a better price." : "Lift sales. Falling sales lower the price."
        default:
            direction = losing ? "lean" : "quality"
            words = losing ? "Go carefully and spend less." : "Do it well and the rest follows."
        }
        let weight: String = percent >= 33.4 ? "With my share I will not let this slide. " : ""
        return CoOwnerView(name: name, percent: percent, direction: direction, line: weight + words)
    }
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

    func coOwnerViews(companyID: Int) -> [CoOwnerView] {
        guard let quarter = quarterReview(companyID: companyID) else { return [] }
        return Shareholders.holders(state, companyID: companyID)
            .sorted { $0.pct != $1.pct ? $0.pct > $1.pct : $0.name < $1.name }
            .map { CoOwnerView.make(name: $0.name, percent: $0.pct, profile: $0.profile, quarter: quarter) }
    }

    func boardOutlook(_ d: ManagerModel.BoardDecision) -> ManagerModel.BoardOutlook { ManagerModel.outlook(state, d, data: data) }

    func boardDecided(key: String) -> [ManagerModel.Decided] { ManagerModel.decided(state, key: key) }
}
