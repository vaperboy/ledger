import SwiftUI
import GameCore
import Simulation

extension View {
    func decisionPopup(_ store: GameStore) -> some View {
        let item: DecisionPopupItem? = store.shownDecision
        return mbPopup(key: item?.key ?? "decision", priority: .decision, active: item != nil, onClose: { if let item { store.postponeDecision(item) } }) {
            if let item { DecisionPopupCard(item: item).id(item).environment(store) }
        }
    }
}

struct DecisionPopupCard: View {
    let item: DecisionPopupItem

    @Environment(GameStore.self) private var store
    private let board = DecisionBoard.shared

    var body: some View {
        VStack(spacing: MB.Space.s) {
            content
            if board.lingering != item.messageID {
                Button("Later") { store.postponeDecision(item) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("popup-close")
            }
        }
        .padding(.horizontal, MB.Space.l)
        .frame(maxWidth: 480)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("popup-card")
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .offer:
            if let offer = store.engine?.dayOffer { offerCard(offer) }
        case .message(let id):
            if let e = store.engine, let m = e.state.inbox.first(where: { (x: Message) -> Bool in x.id == id }) {
                let summary: DecisionCardSummary = DecisionCardSummary.make(m, in: e)
                DecisionPanel(summary: summary, currencyCode: e.homeCurrency.country.currencyCode, onResolved: { settle(item) })
            }
        }
    }

    private func offerCard(_ offer: DayOffer) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(offer.title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(offer.detail).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.m) {
                Button("Take") { store.settleDayOffer(take: true) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("day-event-take")
                Button("Skip") { store.settleDayOffer(take: false) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("day-event-skip")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func settle(_ item: DecisionPopupItem) {
        board.lingering = item.messageID
        Task { @MainActor in
            await MBMotion.sleep(1.4)
            board.lingering = nil
            store.postponeDecision(item)
        }
    }
}
