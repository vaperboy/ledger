import Foundation
import QuartzCore
import GameCore
import Simulation
import Businesses

struct DayClock: Equatable, Sendable {
    var started: Double
    var bankruptcies: Int
    var computed: Double?
}

enum WeekSnapshot {
    static func props(_ e: GameEngine) -> [String: AnalyticsValue] {
        let report: PeriodReport? = e.latestReport(.week)
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        let trades: String = Set(live.map { (c: Company) -> String in c.type }).sorted().joined(separator: ",")
        return [
            "week": .int(e.state.week),
            "profit": whole(report?.group.pnl.netProfit ?? 0),
            "cash": whole(e.state.cash),
            "level": .int(e.playerLevel.level),
            "net_worth": whole(e.dayHistory.netWorth.last ?? 0),
            "companies": .int(live.count),
            "trades": .text(trades),
            "homes": .int(e.homes().count),
            "homes_let": .int(e.homes().filter { (h: Home) -> Bool in h.isLet }.count),
            "agencies": .int(live.filter { (c: Company) -> Bool in Agencies.campaign(c) != nil }.count),
            "places": .int(e.state.buildingsOwned().count),
        ]
    }

    private static func whole(_ v: Double) -> AnalyticsValue { .int(Int(saturating: v.rounded())) }
}

extension GameStore {
    func startDayClock(_ e: GameEngine) {
        Analytics.shared.funnel(.funnelNextDay)
        dayClock = DayClock(started: CACurrentMediaTime(), bankruptcies: e.state.stats.bankruptcies)
    }

    func dayClockComputed() {
        guard let started = dayClock?.started else { return }
        dayClock?.computed = CACurrentMediaTime() - started
    }

    func trackDayEnd(_ result: DayResult) {
        let after: GameEngine = result.engine
        let stillOpen: Set<Int> = Set(after.openDecisions.map(\.id))
        let expired: Int = decisionsBefore.subtracting(stillOpen).count
        if expired > 0 { Analytics.shared.track(.decisionExpired, ["count": .int(expired)]) }
        if let clock = dayClock {
            Analytics.shared.track(.dayTiming, [
                "compute_ms": .int(Int(saturating: ((clock.computed ?? 0) * 1000).rounded())),
                "total_ms": .int(Int(saturating: ((CACurrentMediaTime() - clock.started) * 1000).rounded())),
            ])
            if result.outcome.gameOver || after.state.stats.bankruptcies > clock.bankruptcies { Analytics.shared.track(.bankruptcy) }
        }
        dayClock = nil
        if result.outcome.completedWeek { Analytics.shared.track(.weekSnapshot, WeekSnapshot.props(after)) }
        if result.firstSale != nil { Analytics.shared.funnel(.funnelFirstSale) }
    }
}
