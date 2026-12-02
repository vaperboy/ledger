import SwiftUI
import Simulation

struct FirstWeekGoal: ScreenSummary {
    var done: Int
    var line: String
    var finished: Bool

    static func make(_ e: GameEngine) -> FirstWeekGoal? {
        guard !UserDefaults.standard.bool(forKey: "firstWeek.stamped." + GameStore.saveID(e.state)) else { return nil }
        let steps: Int = Tutorial.position(e.state).map { $0 - 1 } ?? 6
        let done: Int = steps + (e.state.week >= 1 ? 1 : 0)
        let line: String
        if let step = e.tutorialStep, let first = CoachTours.tutorial(step).first {
            line = first.text
        } else {
            line = "Play to Sunday: day \(e.state.day + 1) of 7"
        }
        return FirstWeekGoal(done: done, line: line, finished: done == 7)
    }
}

struct FirstWeekGoalCard: View, Equatable {
    var goal: FirstWeekGoal

    @Environment(GameStore.self) private var store
    @State private var stamped = false

    var body: some View {
        HStack(spacing: MB.Space.l) {
            ZStack {
                MBRingGauge(value: Double(goal.done) / 7, label: "First week", tone: .brass, size: .s44, style: .segments(7))
                if stamped {
                    MBIconView(.check, size: 16, color: MB.gain)
                        .transition(.scale(scale: 1.3).combined(with: .opacity))
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Your first week").mbText(.name, color: MB.ink)
                Text(goal.line).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            Spacer(minLength: MB.Space.s)
            Text("\(goal.done) of 7").mbText(.micro, color: MB.inkSoft)
        }
        .padding(.horizontal, MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your first week, \(goal.done) of 7 done. \(goal.line).")
        .task(id: goal.finished) {
            guard goal.finished, !stamped, let e = store.engine else { return }
            await MBMotion.sleep(0.6)
            guard !Task.isCancelled else { return }
            withAnimation(MBMotion.reward) { stamped = true }
            MBHaptics.play(.stamp)
            MBSound.play(.outcomeGood)
            UserDefaults.standard.set(true, forKey: "firstWeek.stamped." + GameStore.saveID(e.state))
        }
    }

    static func == (a: FirstWeekGoalCard, b: FirstWeekGoalCard) -> Bool { a.goal == b.goal }
}
