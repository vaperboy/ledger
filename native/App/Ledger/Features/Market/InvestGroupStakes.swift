import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

/// A stake in a big company offered at a meeting: buy it partly on a bank loan, ask for a discount, or walk away.
struct BigMeetingOfferBlock: View {
    @EnvironmentObject var store: GameStore
    var engine: GameEngine
    var offer: BigMeeting.Offer
    @State private var open = false
    @State private var pending: PendingAction?

    var body: some View {
        let o: BigMeeting.Offer = offer
        let cur: Currency = engine.homeCurrency
        let fin = engine.bigMeetingFinancing(price: o.price)
        let weeksLeft: Int = max(0, o.expiresWeek - engine.state.week)
        return VStack(alignment: .leading, spacing: 0) {
            LedgerRow(title: "\(o.pct)% of \(o.target)",
                      subtitle: "From \(o.seller), \(o.sellerCompany) \u{00B7} \(weeksLeft.weeksText) left",
                      value: cur.tidyShort(o.price),
                      pill: "Offer", pillTone: .good,
                      chevron: false, identifier: "invest-group-offer") { open.toggle() }
            if open {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    FigureCard(items: [
                        .init(label: "Price", value: cur.tidyShort(o.price)),
                        .init(label: "You pay", value: cur.tidyShort(fin.own), sub: "from your cash"),
                        .init(label: "Bank lends", value: cur.tidyShort(fin.borrow), sub: "over 10 years"),
                    ])
                    Text("Pays about \(cur.tidyShort(o.yearlyProfitShare)) a year in profit share; its value moves with the market.").textStyle(.caption, tint: Theme.inkFaint)
                    if engine.bigMeetingRatesWarning() {
                        Text("If rates rise two points the loan interest would cost more than the profit share.").textStyle(.caption, tint: Theme.warn)
                    }
                    WrapRow {
                        Group {
                            Button("Buy for \(cur.tidyShort(fin.own)) of your cash") { askBuy(o, fin.own, cur) }.buttonStyle(PrimaryButtonStyle(size: .compact))
                            Button("Ask for 10% off") { counter() }.buttonStyle(SecondaryButtonStyle(size: .compact)).disabled(o.countered)
                            Button("Walk away") { askWalk(o) }.buttonStyle(TertiaryButtonStyle(size: .compact))
                        }
                    }
                }
                .padding(.bottom, Theme.Space.m)
            }
        }
        .confirmAction($pending)
    }

    private func askBuy(_ o: BigMeeting.Offer, _ own: Double, _ cur: Currency) {
        pending = PendingAction(title: "Buy \(o.pct)% of \(o.target)?",
                                message: "The price is \(cur.tidyShort(o.price)): \(cur.tidyShort(own)) from your cash and the rest borrowed from the bank over ten years.",
                                button: "Buy", amount: own, currency: cur, risk: "The loan stays even if the stake loses value.", tone: .investment, icon: "chart.pie") {
            switch store.act({ $0.acceptBigMeetingOffer() }) {
            case .ok?: Haptics.success(); store.show("You bought \(o.pct)% of \(o.target).", tone: "good")
            case .needsOwnMoney(let need)?: Haptics.warning(); store.show("You need \(cur.tidyShort(need)) in cash.", tone: "warn")
            default: store.show("The offer has gone.", tone: "warn")
            }
        }
    }

    private func counter() {
        switch store.act({ $0.counterBigMeetingOffer() }) {
        case .some(.some(true)): store.show("They agreed to 10% off.", tone: "good")
        case .some(.some(false)): store.show("They walked away from the deal.", tone: "warn")
        default: store.show("You already asked, or the offer has gone.", tone: "n")
        }
    }

    private func askWalk(_ o: BigMeeting.Offer) {
        pending = PendingAction(title: "Walk away from \(o.target)?", message: "The offer is withdrawn and will not come back.", button: "Walk away", destructive: true, tone: .danger, icon: "xmark") {
            store.settle(store.act { $0.walkAwayFromBigMeeting() }, "You walked away.", same: "The offer had already gone.")
        }
    }
}
