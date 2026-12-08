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
    @State private var holding: DecisionOptionSummary?

    var body: some View {
        VStack(spacing: MB.Space.s) {
            content
            Button("Later") { store.postponeDecision(item) }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("popup-close")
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
                if let o = holding {
                    holdCard(summary, o)
                } else {
                    MBDecisionCard(summary: summary, state: .asked, currencyCode: e.homeCurrency.country.currencyCode,
                                   onOpen: {}, onAnswer: { (o: DecisionOptionSummary) in answer(o, messageID: m.id) }, onOpenInbox: openInbox, onOpenLink: { (_: NavRoute) in })
                }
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

    private func holdCard(_ s: DecisionCardSummary, _ o: DecisionOptionSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(s.question).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(o.title).mbText(.name, color: MB.ink)
                if !o.effect.isEmpty { Text(o.effect).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            MBHoldButton(title: "Hold to confirm", doneTitle: "Done", tone: .gold, identifier: "decision-hold-\(o.id)") {
                holding = nil
                store.perform(.answer(messageID: s.id, option: o.id))
            }
            Button("Back") { withAnimation(MBMotion.exit) { holding = nil } }
                .buttonStyle(MBQuietButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func answer(_ o: DecisionOptionSummary, messageID: Int) {
        if o.holds {
            withAnimation(MBMotion.enter) { holding = o }
            return
        }
        store.perform(.answer(messageID: messageID, option: o.id))
    }

    private func openInbox() {
        store.decisionQueue = []
        store.openApp(.inbox)
    }
}
