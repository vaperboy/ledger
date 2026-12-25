import Foundation
import GameCore
import Countries
import Businesses
import Production
import PlayerMarket

public enum ServerFeatureProblem: Equatable, Sendable {
    case signIn, missing, failed

    public var line: String {
        switch self {
        case .signIn: return "Sign in to use this."
        case .missing: return "This switches on with the next server update."
        case .failed: return "Could not load this. Check your connection."
        }
    }
}

public enum SalesWords {
    public static func pace(weeklyUnits: Double, numbers: NumberStyle) -> String? {
        guard weeklyUnits > 0 else { return nil }
        let daily = weeklyUnits / 7
        if daily >= 1 {
            let text = numbers.trimmed(daily, daily >= 10 ? 0 : 1)
            return text + " a day"
        }
        let weekly = Int(weeklyUnits.rounded())
        return weekly >= 1 ? "about \(weekly) a week" : "less than 1 a week"
    }

    public static func status(_ word: String, isService: Bool) -> String? {
        isService && word == "Service" ? nil : word
    }
}

public struct SalesHistoryRead: Equatable, Sendable {
    public var points: [Double]
    public var note: String?

    public static let weeksShown = 12

    public init(series: [Double]) {
        let kept = Array(series.suffix(Self.weeksShown))
        points = kept.count >= 2 ? kept : []
        note = points.isEmpty ? nil : "Line: the last \(points.count) weeks, week by week"
    }
}

public struct BoughtInHelpRead: Equatable, Sendable {
    public var monthly: Double
    public var providers: [String]
    public var goods: [GoodID]
}

public extension GameEngine {
    func salesHistory(companyID: Int) -> SalesHistoryRead {
        SalesHistoryRead(series: state.company(companyID).map { companyHealth($0).revenueSeries } ?? [])
    }

    func boughtInHelp(companyID: Int) -> BoughtInHelpRead? {
        guard let co = state.company(companyID) else { return nil }
        let needs = state.supplierNeeds(of: co, data: data).filter { ServiceHelp.isService($0.good) && $0.weekly > 0 }
        guard !needs.isEmpty else { return nil }
        let w = World(state: state, data: data)
        var weekly = 0.0
        var providers: [String] = []
        for need in needs {
            var rest = need.weekly
            if let contract = SupplierBook.contracts(state, companyID: companyID, good: need.good).first, !contract.isOwn {
                let row = contractRow(contract)
                let covered = min(rest, Double(row.unitsPerWeek))
                weekly += covered * row.priceAfterGroup
                rest -= covered
                if !providers.contains(row.sellerName) { providers.append(row.sellerName) }
            }
            weekly += rest * GoodsFlow.tradePrice(need.good, co, w) * GoodsFlow.serviceMarkup
        }
        return BoughtInHelpRead(monthly: CentRounding.cents(weekly * 52 / 12), providers: providers.sorted(), goods: needs.map(\.good))
    }

    func buysOutsideHelp(companyID: Int) -> Bool {
        supplierGoods(companyID: companyID).contains { $0.isService && $0.weeklyUnits > 0 }
    }
}
