import Foundation
import GameCore

public struct BusinessResultFigures: Equatable, Sendable {
    public var sales: Double
    public var estimatedProfit: Double
}

public struct BusinessResults: Equatable, Sendable {
    public var week: BusinessResultFigures
    public var month: BusinessResultFigures
    public var year: BusinessResultFigures
    public var staffCount: Int
    public var isOpen: Bool
}

public extension GameEngine {
    func businessResults(companyID: Int) -> BusinessResults? {
        guard let co = state.company(companyID) else { return nil }
        let unbooked = unbookedTakings(co)
        return BusinessResults(
            week: BusinessResultFigures(sales: co.activity.sales(.week) + unbooked, estimatedProfit: co.activity.estimatedProfit(.week) + unbooked),
            month: BusinessResultFigures(sales: co.activity.sales(.month) + unbooked, estimatedProfit: co.activity.estimatedProfit(.month) + unbooked),
            year: BusinessResultFigures(sales: co.activity.sales(.year) + unbooked, estimatedProfit: co.activity.estimatedProfit(.year) + unbooked),
            staffCount: state.staff(ofBusiness: companyID).count,
            isOpen: co.status == .open)
    }

    var playerMonthProfit: Double { state.books.profit(.month) }
}
