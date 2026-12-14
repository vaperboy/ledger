import SwiftUI
import GameCore
import Simulation

struct DecisionPanel: View {
    let summary: DecisionCardSummary
    let currencyCode: String
    var linksToInbox: Bool = true
    var animatesIn: Bool = true
    var onResolved: () -> Void = {}

    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?

    private let board = DecisionBoard.shared

    private var state: DecisionCardState {
        if let line = board.resolved[summary.id] { return .resolved(line) }
        return .asked
    }

    private var shownSummary: DecisionCardSummary {
        var s: DecisionCardSummary = summary
        if !linksToInbox { s.waiting = 0 }
        return s
    }

    var body: some View {
        Group {
            MBDecisionCard(summary: shownSummary, state: state, currencyCode: currencyCode,
                           onAnswer: answer,
                           onOpenInbox: openInbox,
                           onOpenLink: { (r: NavRoute) in store.push(r) })
        }
        .mbConfirm($pending)
        .transition(animatesIn ? .opacity.combined(with: .scale(scale: 0.97)) : .identity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-panel")
    }

    private func answer(_ option: DecisionOptionSummary) {
        guard option.holds else {
            commit(option)
            return
        }
        pending = PendingAction(title: option.title, message: option.effect.isEmpty ? summary.question : option.effect, button: option.title,
                                tone: .info) { commit(option) }
    }

    private func commit(_ option: DecisionOptionSummary) {
        TapTrace.reset()
        TapTrace.mark("tap")
        let applied = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: option.id)
        TapTrace.mark("applied")
        DispatchQueue.main.async { TapTrace.mark("nextTurn") }
        guard let a = applied, a.applied else { return }
        board.resolved[summary.id] = ResolvedLine(good: a.good, text: a.lines.first ?? option.title, amount: a.cashChange != 0 ? a.cashChange : nil,
                                                  currencyCode: currencyCode, link: a.link?.route, mood: MBManagerMood.forAnswer(good: a.good, cash: a.cashChange))
        TapTrace.mark("resolvedSet")
        onResolved()
        TapTrace.mark("onResolved")
    }

    private func openInbox() {
        store.decisionQueue = []
        store.openApp(.inbox)
    }
}
