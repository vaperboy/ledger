import SwiftUI
import GameCore
import Simulation

struct DecisionPanel: View {
    let summary: DecisionCardSummary
    let currencyCode: String
    var linksToInbox: Bool = true
    var animatesIn: Bool = true
    var answersFirst: Bool = false
    var flat: Bool = false
    var onResolved: () -> Void = {}
    var inboxDays: Int? = nil
    var onDetails: (() -> Void)? = nil

    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var pending: PendingAction?

    private var shownSummary: DecisionCardSummary {
        var s: DecisionCardSummary = summary
        if !linksToInbox { s.waiting = 0 }
        return s
    }

    var body: some View {
        Group {
            if let onDetails {
                InboxQuestionCard(summary: shownSummary, daysLeft: inboxDays, onAnswer: answer, onDetails: onDetails)
            } else {
                MBDecisionCard(summary: shownSummary, state: .asked, currencyCode: currencyCode,
                           onAnswer: answer,
                           onOpenInbox: openInbox,
                           onOpenLink: { (r: NavRoute) in
                               popupClose?()
                               store.push(r)
                           },
                           answersFirst: answersFirst,
                           flat: flat)
            }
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
        guard let a = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: option.id), a.applied else { return }
        onResolved()
    }

    private func openInbox() {
        popupClose?()
        store.decisionQueue = []
        store.openApp(.inbox)
    }
}

struct DecisionAnswerDock: View {
    let summary: DecisionCardSummary
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var pending: PendingAction?

    var body: some View {
        InboxAnswerBoxes(options: summary.options, stacked: type.isAccessibilitySize || summary.options.count > 2, onAnswer: answer)
            .mbConfirm($pending)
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
        _ = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: option.id)
    }
}
