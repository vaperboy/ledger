import Foundation
import GameCore

public struct PeriodProfit: Equatable, Sendable {
    public var beforeTax: Double
    public var taxSetAside: Double
    public var afterTax: Double { beforeTax - taxSetAside }
}

public extension GameEngine {
    func profitNow(_ kind: ReportKind) -> PeriodProfit {
        switch kind {
        case .week:
            return PeriodProfit(beforeTax: playerLastSevenDays.estimatedProfit,
                                taxSetAside: state.liveCompanies.reduce(0) { $0 + ($1.activity.week["tax"] ?? 0) })
        case .month:
            return PeriodProfit(beforeTax: state.books.profit(.month), taxSetAside: state.books.totals[.month]["tax"] ?? 0)
        case .year:
            return PeriodProfit(beforeTax: state.books.profit(.year), taxSetAside: state.books.totals[.year]["tax"] ?? 0)
        }
    }

    func profitHistory(_ kind: ReportKind, count: Int) -> [Double] {
        reports(kind).suffix(max(0, count - 1)).map { $0.group.pnl.netProfit } + [profitNow(kind).afterTax]
    }
}
