import SwiftUI

struct NextDayOrb: View {
    @Environment(GameStore.self) private var store
    @State private var player = HomeTurnPlayer()
    @State private var model = HomeBarModel()

    private var summary: NextDayBarSummary { model.summary }
    private var current: Int { max(1, min(7, summary.day)) }
    private var running: Bool { store.isDayTurning || store.isAdvancing }
    private var title: String { running ? "Day running" : summary.title }

    var body: some View {
        MBOrb(icon: summary.hold == nil ? .play : .warning, title: running ? title : (summary.hold?.tabTitle ?? title),
              ring: (Double(current - 1) + player.dialProgress) / 7, busy: running, action: tap)
            .disabled(running || summary.gameOver)
            .opacity(summary.gameOver ? 0.4 : 1)
            .coachAnchor(.nextDay)
            .accessibilityLabel(title)
            .accessibilityValue(running ? "Day \(current) of 7 in progress" : summary.subtitle)
            .accessibilityIdentifier("next-day")
            .dayTurnTracking(player: player, model: model)
    }

    private func tap() {
        if summary.gameOver { return }
        MBHaptics.play(.tick)
        if let hold = store.dayHold {
            store.pointAt(hold)
            return
        }
        store.nextDay()
    }
}

struct HomeOrb: View {
    let badge: Int
    let onHome: () -> Void

    var body: some View {
        MBOrb(icon: .home, title: AppTab.company.title, badge: badge) {
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { onHome() }
        }
        .coachAnchor(CoachStop.tabItem(AppTab.company.rawValue))
        .accessibilityLabel(AppTab.company.title)
        .accessibilityValue(badge > 0 ? "\(badge) new" : "")
        .accessibilityIdentifier("tab-\(AppTab.company.title)")
    }
}
