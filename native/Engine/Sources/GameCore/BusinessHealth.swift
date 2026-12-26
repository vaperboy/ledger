import Foundation

public enum BusinessHealth: String, CaseIterable, Equatable, Sendable {
    case fresh, setup, struggling, tight, healthy, thriving

    public enum Tone: Equatable, Sendable { case good, neutral, caution, bad }

    public var title: String {
        switch self {
        case .fresh: return "New"
        case .setup: return "Setting up"
        case .struggling: return "Struggling"
        case .tight: return "Tight"
        case .healthy: return "Healthy"
        case .thriving: return "Thriving"
        }
    }

    public var tone: Tone {
        switch self {
        case .thriving, .healthy, .fresh: return .good
        case .setup: return .neutral
        case .tight: return .caution
        case .struggling: return .bad
        }
    }

    public struct Period: Equatable, Sendable {
        public var sales: Double
        public var result: Double

        public init(sales: Double, result: Double) {
            self.sales = sales
            self.result = result
        }
    }

    public struct Reading: Equatable, Sendable {
        public var health: BusinessHealth
        public var reason: String
    }

    public static let newUntilMonths = 3
    public static let thinMargin = 0.05
    public static let deepLossMargin = -0.10
    public static let thrivingMargin = 0.10
    public static let trendStep = 0.05
    public static let longViewMonths = 6
    public static let lumpMonthShare = 0.25
    public static let lumpSalesShare = 0.5

    public static func reading(isOpen: Bool, months: Int, periods: [Period], year: [Period]) -> Reading {
        let sales = periods.reduce(0) { $0 + $1.sales }, result = periods.reduce(0) { $0 + $1.result }
        if months < newUntilMonths {
            if result < 0 { return Reading(health: .tight, reason: "It is losing money while it gets started.") }
            return isOpen ? Reading(health: .fresh, reason: "Too new to judge.") : Reading(health: .setup, reason: "Not open yet.")
        }
        let earlier = Array(periods.prefix(periods.count / 2)), later = Array(periods.dropFirst(periods.count / 2))
        func margin(_ list: [Period]) -> Double {
            let sold = list.reduce(0) { $0 + $1.sales }, kept = list.reduce(0) { $0 + $1.result }
            return sold > 0 ? kept / sold : (kept < 0 ? -1 : 0)
        }
        func weeklySales(_ list: [Period]) -> Double { list.isEmpty ? 0 : list.reduce(0) { $0 + $1.sales } / Double(list.count) }
        let kept = margin(periods)
        let change = earlier.isEmpty ? 0 : margin(later) - margin(earlier)
        let before = weeklySales(earlier)
        let growth = before > 0 ? weeklySales(later) / before - 1 : 0
        if result < 0 {
            if change > trendStep { return Reading(health: .tight, reason: "It still loses money, but less than before.") }
            if kept < deepLossMargin {
                if sellsInLumps(year), year.reduce(0, { $0 + $1.result }) > 0 {
                    return Reading(health: .tight, reason: sales > 0 ? "Recent sales are slow, but its year is profitable." : "No recent sales, but its year is profitable.")
                }
                return Reading(health: .struggling, reason: "It is losing money.")
            }
            return Reading(health: .tight, reason: "It is losing a little money.")
        }
        if sales <= 0 || kept < thinMargin { return Reading(health: .tight, reason: "It keeps almost nothing from its sales.") }
        if kept >= thrivingMargin {
            if change > trendStep { return Reading(health: .thriving, reason: "Its profit margin is rising.") }
            if growth > trendStep, change > -trendStep { return Reading(health: .thriving, reason: "Its sales are growing at a good profit.") }
        }
        return Reading(health: .healthy, reason: "It makes a steady profit.")
    }

    static func sellsInLumps(_ year: [Period]) -> Bool {
        guard year.count >= longViewMonths else { return false }
        let best = Int(saturating: (Double(year.count) * lumpMonthShare).rounded(.up))
        let inBest = year.map(\.sales).sorted(by: >).prefix(best).reduce(0, +)
        return inBest > year.reduce(0) { $0 + $1.sales } * lumpSalesShare
    }

    public static func competitor(fortune: Double, trouble: Double) -> BusinessHealth {
        fortune > 1.5 ? .thriving : fortune > 0.8 ? .healthy : fortune > trouble ? .tight : .struggling
    }
}
