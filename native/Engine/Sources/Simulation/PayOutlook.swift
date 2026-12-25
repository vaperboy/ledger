import GameCore

public struct PayOutlook: Equatable, Sendable {
    public var daily: Double
    public var daysLasting: Int?
}

public extension GameEngine {
    func payOutlook(dueNow: Double, newDaily: Double, newOwed: Double, days: Int) -> PayOutlook {
        var running: [(daily: Double, owed: Double)] = state.paymentContracts.filter(\.isOpen).map { ($0.dailyPayment, $0.remaining) }
        if newDaily > 0 { running.append((newDaily, newOwed)) }
        var money = state.cash - dueNow
        var lasting: Int?
        for day in 0..<max(days, 0) {
            var due = 0.0
            for i in running.indices {
                let part = min(running[i].daily, running[i].owed)
                running[i].owed -= part
                due += part
            }
            money -= due
            if money < 0 {
                lasting = day
                break
            }
        }
        let all = state.paymentContracts.filter(\.isOpen).reduce(newDaily) { $0 + $1.dailyPayment }
        return PayOutlook(daily: all, daysLasting: lasting)
    }
}
