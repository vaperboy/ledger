import SwiftUI
import GameCore
import Countries
import Simulation

struct MakeOfferSheet: View {
    var seller: String
    var targets: OfferTargets
    var preselected: String?
    var onSent: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var picked: String?
    @State private var typed = ""
    @State private var refusal: String?
    @State private var sending = false

    private var target: OfferTarget? {
        let wanted: String? = picked ?? preselected ?? targets.targets.first?.id
        return targets.targets.first { (t: OfferTarget) -> Bool in t.id == wanted }
    }

    private var amount: Double { Double(typed.filter(\.isNumber)) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            list
            MBField(text: $typed, placeholder: "Your offer", prefix: store.engine?.homeCurrency.country.currencySymbol ?? "", isAmount: true)
                .accessibilityIdentifier("offer-amount")
            Text("The money is held until they answer, for up to 7 days.").mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if let refusal { Text(refusal).mbText(.caption, color: MB.caution).accessibilityIdentifier("offer-refusal") }
            Button("Send offer") { send() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(amount <= 0 || target == nil || sending)
                .accessibilityIdentifier("offer-send")
        }
    }

    private var list: some View {
        MBRowStack(inset: 0) {
            ForEach(targets.targets) { (t: OfferTarget) in row(t) }
        }
    }

    private func row(_ t: OfferTarget) -> some View {
        let on: Bool = t.id == target?.id
        return Button {
            MBHaptics.play(.tick)
            picked = t.id
        } label: {
            MBRow(title: title(t), subtitle: subtitle(t), leading: { EmptyView() }) {
                MBIconView(.check, size: 20, color: MB.brass).opacity(on ? 1 : 0)
            }
            .frame(minHeight: MB.Space.touch)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("offer-target-\(t.id)")
    }

    private func title(_ t: OfferTarget) -> String {
        t.share < 0.9999 ? Figures.percent(t.share, decimals: 0) + " of " + t.name : t.name
    }

    private func subtitle(_ t: OfferTarget) -> String {
        guard let ask = t.ask, let e = store.engine else { return "Not listed for sale" }
        return "Listed for " + OfferMoney.text(ask, t.currency, e)
    }

    private func send() {
        guard let t = target, let e = store.engine else { return }
        let value: Double = OfferMoney.server(typed: amount, t.currency, e)
        sending = true
        refusal = nil
        Task {
            let why: String? = await PrivateOffersModel.shared.make(kind: t.kind, seller: seller, target: t.id, amount: value, online: online, store: store)
            sending = false
            if let why {
                refusal = why
                MBHaptics.play(.refuse)
            } else {
                MBHaptics.play(.sealThud)
                store.show("Offer sent.", tone: "good")
                onSent()
            }
        }
    }
}

struct PrivateOffersList: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var pending: PendingAction?

    private var model: PrivateOffersModel { PrivateOffersModel.shared }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            ForEach(model.offers) { (o: PrivateOffer) in
                PrivateOfferCard(offer: o, busy: model.busy.contains(o.id), ask: { (p: PendingAction) in pending = p })
            }
        }
        .task { await model.refresh(online, store: store) }
        .mbConfirm($pending)
    }
}

private struct PrivateOfferCard: View {
    var offer: PrivateOffer
    var busy: Bool
    var ask: (PendingAction) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var countering = false
    @State private var typed = ""
    @State private var refusal: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(offer.title).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
            Text(line).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(state).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if offer.isLive { buttons }
            if countering { counterEntry }
            if let refusal { Text(refusal).mbText(.caption, color: MB.caution) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .disabled(busy)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("offer-\(offer.id)")
    }

    private func money(_ v: Double) -> String {
        store.engine.map { (e: GameEngine) -> String in OfferMoney.text(v, offer.currency, e) } ?? ""
    }

    private var line: String {
        let base: String = offer.selling ? "\(offer.otherName) offers \(money(offer.amount))" : "You offered \(money(offer.amount)) to \(offer.otherName)"
        guard let counter = offer.counter else { return base }
        return base + ". " + (offer.selling ? "You asked " : "They ask ") + money(counter)
    }

    private var state: String {
        switch offer.status {
        case "open", "countered": return offer.daysLeft == 1 ? "1 day left" : "\(offer.daysLeft) days left"
        case "agreed": return offer.selling ? "Price agreed. Accept to finish the sale." : "Price agreed. Waiting for the seller."
        case "accepted": return "Sold"
        case "declined": return "Declined"
        case "withdrawn": return "Taken back"
        default: return "Ended"
        }
    }

    @ViewBuilder private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { choices }
            VStack(alignment: .leading, spacing: MB.Space.s) { choices }
        }
    }

    @ViewBuilder private var choices: some View {
        if offer.selling {
            if offer.status == "open" || offer.status == "agreed" {
                Button("Accept") { confirm("Sell \(offer.title) for \(money(offer.amount))?", "Sell", .accept) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("offer-accept")
                if offer.status == "open" && offer.counter == nil {
                    Button("Counter") { countering.toggle() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("offer-counter")
                }
                Button("Decline") { run(.decline) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("offer-decline")
            }
        } else if offer.status == "countered" {
            Button("Accept price") { confirm("Buy \(offer.title) for \(money(offer.counter ?? offer.amount))?", "Buy", .acceptCounter) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("offer-accept-counter")
            Button("Decline") { run(.declineCounter) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("offer-decline-counter")
        } else {
            Button("Take back") { run(.withdraw) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("offer-withdraw")
        }
    }

    private var counterEntry: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBField(text: $typed, placeholder: "Your price", prefix: store.engine?.homeCurrency.country.currencySymbol ?? "", isAmount: true)
                .accessibilityIdentifier("offer-counter-amount")
            Button("Send price") {
                guard let e = store.engine, let v = Double(typed.filter(\.isNumber)), v > 0 else { return }
                countering = false
                run(.counter, counter: OfferMoney.server(typed: v, offer.currency, e))
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("offer-counter-send")
        }
    }

    private func confirm(_ title: String, _ button: String, _ action: OfferAction) {
        ask(PendingAction(title: title, message: "This cannot be undone.", button: button, alwaysAsk: true) { run(action) })
    }

    private func run(_ action: OfferAction, counter: Double? = nil) {
        refusal = nil
        Task {
            let why: String? = await PrivateOffersModel.shared.answer(offer, action, counter: counter, online: online, store: store)
            if let why {
                refusal = why
                MBHaptics.play(.refuse)
            }
        }
    }
}
