import SwiftUI
import GameCore

struct InboxMessageView: View {
    let row: InboxRowSummary
    let onOpen: () -> Void
    let onAnswer: (InboxAnswer) -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        if row.isDecisionCard, let e = store.engine, let m = e.state.messages.first(where: { $0.id == row.id }) {
            DecisionPanel(summary: DecisionCardSummary.make(m, in: e), currencyCode: e.homeCurrency.country.currencyCode, linksToInbox: false, answersFirst: true)
                .environment(\.mbPalette, MBPalette.inside(.inboxAsk))
                .id(row.id)
        } else {
            InboxMailRow(row: row, onOpen: onOpen, onAnswer: onAnswer)
                .id(row.id)
        }
    }
}

extension InboxRowSummary {
    var isDecisionCard: Bool { isDecision && !isDue && isOpen }
}
