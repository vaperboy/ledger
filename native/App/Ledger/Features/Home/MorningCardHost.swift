import SwiftUI
import Observation

@MainActor @Observable
final class HomeScrollTarget {
    enum Kind: String { case decision }

    static let shared = HomeScrollTarget()
    var request: String?

    func first(_ kind: Kind) { request = "first.\(kind.rawValue)" }
}

struct MorningCardHost: ViewModifier {
    var summary: MorningSummary? = nil
    var dismiss: (() -> Void)? = nil

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    private var current: MorningSummary? { store.events.alarmPending ? nil : (summary ?? store.morning) }

    func body(content: Content) -> some View {
        let shown: Binding<MorningSummary?> = Binding(
            get: { current },
            set: { (next: MorningSummary?) in if next == nil { finish(feedback: false) } })
        return content
            .mbSheet(item: shown, title: { (s: MorningSummary) -> String in s.dateTitle }, detent: .fit) { (s: MorningSummary) in
                MBMorningCard(summary: s, onNeeds: needs, onContinue: { finish(feedback: true) })
                    .accessibilityIdentifier("daily-report")
                    .task(id: s.id) { await land(s) }
            }
    }

    private func land(_ s: MorningSummary) async {
        await MBMotion.sleep(reduceMotion ? 0.15 : 0.45)
        guard !Task.isCancelled else { return }
        if s.cashLow {
            MBHaptics.play(.cashLow)
            MBSound.play(.cashLow)
        } else {
            MBHaptics.play(.cardLand)
        }
    }

    private func needs() {
        HomeScrollTarget.shared.first(.decision)
        finish(feedback: false)
    }

    private func finish(feedback: Bool) {
        if feedback { MBHaptics.play(.close) }
        if let dismiss { dismiss() } else { store.dismissMorning() }
    }
}
