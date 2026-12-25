import SwiftUI
import GameCore
import Simulation

extension View {
    func decisionPopup(_ store: GameStore) -> some View {
        modifier(DecisionPopupModifier(store: store))
    }
}

private struct DecisionPopupModifier: ViewModifier {
    let store: GameStore
    @State private var last: DecisionPopupItem?

    func body(content: Content) -> some View {
        let item: DecisionPopupItem? = store.shownDecision
        return content
            .onChange(of: item, initial: true) { _, new in if let new { last = new } }
            .mbPopup(key: "decision", priority: .decision, active: item != nil, onClose: { if let item { store.postponeDecision(item) } }) {
                if let shown = item ?? last { DecisionPopupCard(item: shown).id(shown).environment(store) }
            }
    }
}

struct DecisionPopupCard: View {
    let item: DecisionPopupItem

    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(spacing: MB.Space.s) {
            content
        }
        .padding(.horizontal, MB.Space.l)
        .frame(maxWidth: 480)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("popup-card")
    }

    private var laterButton: some View {
        Button("Decide later") { store.postponeDecision(item) }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("popup-close")
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .offer:
            if let offer = store.engine?.dayOffer {
                offerCard(offer)
                laterButton
            }
        case .message(let id):
            if let e = store.engine, let m = e.state.messages.first(where: { (x: Message) -> Bool in x.id == id }) {
                let summary: DecisionCardSummary = DecisionCardSummary.make(m, in: e)
                DecisionPanel(summary: summary, currencyCode: e.homeCurrency.country.currencyCode, animatesIn: false, onResolved: { store.postponeDecision(item) })
                laterButton
            }
        }
    }

    private func offerCard(_ offer: DayOffer) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(offer.title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(offer.detail).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let days = store.engine?.dayOfferDaysLeft {
                Text(DayOffer.endWords(daysLeft: days)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("day-event-ends")
            }
            HStack(spacing: MB.Space.m) {
                Button(store.engine.map { offer.acceptWords($0.offerCurrency(offer)) } ?? "") { store.settleDayOffer(take: true) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("day-event-take")
                Button("No thanks") { store.settleDayOffer(take: false) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("day-event-skip")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
