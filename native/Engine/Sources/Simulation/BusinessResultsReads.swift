import Foundation
import GameCore

public struct BusinessResultFigures: Equatable, Sendable {
    public var sales: Double
    public var estimatedProfit: Double
}

public struct BusinessResults: Equatable, Sendable {
    public var lastSevenDays: BusinessResultFigures
    public var lastThirtyDays: BusinessResultFigures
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
            lastThirtyDays: lastThirtyDays(co),
            month: BusinessResultFigures(sales: co.activity.sales(.month) + unbooked, estimatedProfit: PeriodTotals.profitAfterTax(co.activity.month) + unbooked),
            year: BusinessResultFigures(sales: co.activity.sales(.year) + unbooked, estimatedProfit: PeriodTotals.profitAfterTax(co.activity.year) + unbooked),
            staffCount: state.staff(ofBusiness: companyID).count,
            isOpen: co.status == .open)
    }

    func lastSevenDays(_ co: Company) -> BusinessResultFigures {
        BusinessResultFigures(sales: max(0, co.activity.sales(.week) + takingsSinceWeeklyRun(co) - bookedSalesBeforeWindow(co)), estimatedProfit: DayAccrual.lastSevenDays(co))
    }

    func lastThirtyDays(_ co: Company) -> BusinessResultFigures {
        guard let start = DayAccrual.store(co).monthEnds.first else {
            let takings: Double = unbookedTakings(co)
            return BusinessResultFigures(sales: co.activity.sales(.month) + takings, estimatedProfit: PeriodTotals.profitAfterTax(co.activity.month) + takings)
        }
        let now: [String: Double] = DayAccrual.point(co, week: state.week, day: state.day)
        return BusinessResultFigures(sales: max(0, (now[DayAccrual.pointSales] ?? 0) - (start[DayAccrual.pointSales] ?? 0)),
                                     estimatedProfit: (now[DayAccrual.pointProfit] ?? 0) - (start[DayAccrual.pointProfit] ?? 0))
    }

    func lastThirtyDaysBooked(_ co: Company) -> [String: Double] {
        guard let start = DayAccrual.store(co).monthEnds.first else { return co.activity.month }
        let now: [String: Double] = DayAccrual.point(co, week: state.week, day: state.day)
        var out: [String: Double] = [:]
        for key in PeriodTotals.expenseCategories + ["tax"] { out[key] = (now[key] ?? 0) - (start[key] ?? 0) }
        out["rev"] = lastThirtyDays(co).sales - unbookedTakings(co)
        return out
    }

    func companyThirtyDayProfits(companyID: Int) -> [Double] {
        guard let co = state.company(companyID) else { return [] }
        let ends: [Double] = DayAccrual.monthPoints(co, week: state.week, day: state.day).suffix(DayAccrual.monthDays + 1).map { $0[DayAccrual.pointProfit] ?? 0 }
        return zip(ends, ends.dropFirst()).map { $1 - $0 }
    }

    var playerLastSevenDays: BusinessResultFigures {
        state.liveCompanies.reduce(into: BusinessResultFigures(sales: 0, estimatedProfit: 0)) { (sum: inout BusinessResultFigures, co: Company) in
            let figures: BusinessResultFigures = lastSevenDays(co)
            sum.sales += figures.sales
            sum.estimatedProfit += figures.estimatedProfit
        }
    }

    var playerMonthProfit: Double { PeriodTotals.profitAfterTax(state.books.month) }

    var playerYearProfit: Double { PeriodTotals.profitAfterTax(state.books.year) }

    func closedProfits(_ kind: ReportKind, count: Int) -> [Double] { reports(kind).suffix(count).map(\.group.pnl.netProfit) }
}
