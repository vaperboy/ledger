import SwiftUI
import GameCore

struct InboxMessageView: View {
    let row: InboxRowSummary
    var asCard = true
    let onOpen: () -> Void
    let onAnswer: (InboxAnswer) -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        if asCard, row.isDecisionCard, let e = store.engine, let m = e.state.messages.first(where: { $0.id == row.id }) {
            InboxQuestionCard(summary: DecisionCardSummary.make(m, in: e), daysLeft: row.daysLeft, onAnswer: onOpen)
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
