import SwiftUI

extension TabHomeState {
    @MainActor static func make(store: GameStore, summary: NextDayBarSummary, dialProgress: Double) -> TabHomeState {
        let day: Int = max(1, min(7, summary.day))
        let running: Bool = store.isDayTurning || store.isAdvancing
        let title: String = running ? "Day running" : summary.title
        let rootHome: Bool = store.depth(.company) == 0
        return TabHomeState(atHome: store.tab == .company && rootHome,
                            rootHome: rootHome,
                            running: running,
                            over: summary.gameOver,
                            held: summary.hold != nil,
                            title: title,
                            short: running ? title : (summary.hold?.tabTitle ?? title),
                            detail: running ? "Day \(day) of 7 in progress" : summary.subtitle,
                            day: day,
                            dial: (Double(day - 1) + dialProgress) / 7,
                            badge: store.events.homeBadge)
    }
}

extension GameStore {
    func tapNextDay() {
        if nextDayShut { return }
        if let e = engine, NextDayBarSummary.make(e, hold: dayHold).gameOver { return }
        MBHaptics.play(.tick)
        if let hold = dayHold {
            pointAt(hold)
            return
        }
        nextDay()
    }
}
