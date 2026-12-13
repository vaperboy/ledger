import SwiftUI
import GameCore
import Simulation

struct DecisionPanel: View {
    let summary: DecisionCardSummary
    let currencyCode: String
    var linksToInbox: Bool = true
    var onResolved: () -> Void = {}

    @Environment(GameStore.self) private var store
    @State private var holding: DecisionOptionSummary?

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
            if let o = holding {
                holdStep(o)
            } else {
                MBDecisionCard(summary: shownSummary, state: state, currencyCode: currencyCode,
                               onAnswer: answer,
                               onOpenInbox: openInbox,
                               onOpenLink: { (r: NavRoute) in store.push(r) })
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-panel")
    }

    private func holdStep(_ o: DecisionOptionSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(summary.question).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(o.title).mbText(.name, color: MB.ink)
                if !o.effect.isEmpty { Text(o.effect).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            MBHoldButton(title: "Hold to confirm", doneTitle: "Done", tone: .gold, identifier: "decision-hold-\(o.id)") {
                holding = nil
                commit(o)
            }
            Button("Back") { withAnimation(MBMotion.exit) { holding = nil } }
                .buttonStyle(MBQuietButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func answer(_ option: DecisionOptionSummary) {
        if option.holds {
            withAnimation(MBMotion.enter) { holding = option }
            return
        }
        commit(option)
    }

    private func commit(_ option: DecisionOptionSummary) {
        guard let a = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: option.id), a.applied else { return }
        board.resolved[summary.id] = ResolvedLine(good: a.good, text: a.lines.first ?? option.title, amount: a.cashChange != 0 ? a.cashChange : nil,
                                                  currencyCode: currencyCode, link: a.link?.route, mood: MBManagerMood.forAnswer(good: a.good, cash: a.cashChange))
        onResolved()
    }

    private func openInbox() {
        store.decisionQueue = []
        store.openApp(.inbox)
    }
}
