import Foundation
import GameCore

public struct BusinessResultFigures: Equatable, Sendable {
    public var sales: Double
    public var estimatedProfit: Double
}

public struct BusinessResults: Equatable, Sendable {
    public var lastSevenDays: BusinessResultFigures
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
            lastSevenDays: lastSevenDays(co),
            month: BusinessResultFigures(sales: co.activity.sales(.month) + unbooked, estimatedProfit: co.activity.estimatedProfit(.month) + unbooked),
            year: BusinessResultFigures(sales: co.activity.sales(.year) + unbooked, estimatedProfit: co.activity.estimatedProfit(.year) + unbooked),
            staffCount: state.staff(ofBusiness: companyID).count,
            isOpen: co.status == .open)
    }

    func lastSevenDays(_ co: Company) -> BusinessResultFigures {
        BusinessResultFigures(sales: max(0, co.activity.sales(.week) + unbookedTakings(co) - bookedSalesBeforeWindow(co)), estimatedProfit: DayAccrual.lastSevenDays(co))
    }

    var playerLastSevenDays: BusinessResultFigures {
        state.liveCompanies.reduce(into: BusinessResultFigures(sales: 0, estimatedProfit: 0)) { (sum: inout BusinessResultFigures, co: Company) in
            let figures: BusinessResultFigures = lastSevenDays(co)
            sum.sales += figures.sales
            sum.estimatedProfit += figures.estimatedProfit
        }
    }

    var playerMonthProfit: Double { state.books.profit(.month) }
}
