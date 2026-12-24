import Foundation
import GameCore
import Businesses

public struct DailyDigest: Equatable, Sendable {
    public var dateLabel: String
    public var sales: Int
    public var revenue: Double
    public var bestCompany: String?
    public var bestSales: Int
    public var wentWell: [String]
    public var staffMessages: [String]
    public var decisionsOpen: Int
    public var cashChange: Double? = nil
    public var netWorthChange: Double? = nil
    public var moneyIn: Double = 0
    public var moneyOut: Double = 0
    public var handled: [String] = []
    public var newInboxTitle: String? = nil
    public var bestDayOfWeek: Bool = false
    public var isEmpty: Bool { sales == 0 && wentWell.isEmpty && staffMessages.isEmpty }
}

public extension GameEngine {
    func dailyDigest(fresh: [Message]) -> DailyDigest {
        var sales = 0
        var revenue = 0.0
        var best: (name: String, units: Int)?
        var earlierBest = 0.0
        let live = state.companies.filter { $0.status.isLive }
        for d in 0..<max(state.day, 0) {
            let total: Double = live.reduce(0.0) { acc, co in acc + DailyTrade.soldOn(co, week: state.week, day: d)["r"].double }
            earlierBest = max(earlierBest, total)
        }
        for co in live {
            let today = DailyTrade.soldOn(co, week: state.week, day: state.day)
            guard !today.isNull else { continue }
            let units = Int(saturating: today["u"].double.rounded())
            guard units > 0 else { continue }
            sales += units
            revenue += today["r"].double
            if best == nil || units > best!.units { best = (co.name, units) }
        }
        let feed: [Message] = state.feedToday()
        let good: [String] = feed.filter { $0.tone == "good" }.map { $0.title }
        let bad: [String] = feed.filter { $0.tone == "bad" }.map { $0.title }
        var digest = DailyDigest(dateLabel: GameCalendar.dateString(week: state.week, dayOffset: state.day), sales: sales, revenue: revenue,
                                 bestCompany: live.count > 1 ? best?.name : nil, bestSales: best?.units ?? 0,
                                 wentWell: Array(good.prefix(2)), staffMessages: Array(bad.prefix(3)), decisionsOpen: openDecisions.count)
        let newMessages: Int = fresh.filter { $0.list == .inbox && $0.route != .decision && $0.isOwnerAddressed }.count
        digest.newInboxTitle = newMessages == 0 ? nil : newMessages == 1 ? "1 message" : "\(newMessages) messages"
        digest.bestDayOfWeek = state.day > 1 && revenue > 0 && revenue > earlierBest
        digest.handled = fresh.filter { !$0.handledBy.isEmpty }.map { "\($0.handledBy): \($0.title)" }
        return digest
    }
}
