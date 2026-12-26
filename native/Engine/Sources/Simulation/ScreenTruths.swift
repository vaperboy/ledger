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
    public static func withArticle(_ word: String) -> String {
        (word.first.map { "aeiou".contains($0.lowercased()) } == true ? "an " : "a ") + word
    }

    public static func pace(weeklyUnits: Double, numbers: NumberStyle) -> String? {
        guard weeklyUnits > 0 else { return nil }
        let daily = weeklyUnits / 7
        if daily >= 1 {
            let text = numbers.trimmed(daily, daily >= 10 ? 0 : 1)
            return text + " a day"
        }
        let weekly = Int(saturating: weeklyUnits.rounded())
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

public extension GameEngine {
    func salesHistory(companyID: Int) -> SalesHistoryRead {
        SalesHistoryRead(series: state.company(companyID).map { companyHealth($0).revenueSeries } ?? [])
    }

    func buysOutsideHelp(companyID: Int) -> Bool {
        supplierGoods(companyID: companyID).contains { $0.isService && $0.weeklyUnits > 0 }
    }
}
