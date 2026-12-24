import SwiftUI
import GameCore
import Countries
import Simulation

struct BigMeetingOfferBlock: View {
    @Environment(GameStore.self) var store
    var offer: StakeOffer
    @State private var pending: PendingAction?

    var body: some View {
        let o: StakeOffer = offer
        let cur: Currency? = store.engine?.homeCurrency
        let tidy: (Double) -> String = { (v: Double) -> String in cur?.compact(v) ?? "" }
        let holds: Bool = cur.map { o.own > ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: $0) } ?? false
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                ZStack {
                    Circle().trim(from: 0, to: min(1, Double(o.weeksLeft) / 3))
                        .stroke(MBInk(MB.brass), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 48, height: 48)
                    MBIconView(.group, size: MB.Icon.l, color: MB.inkSoft)
                        .frame(width: 44, height: 44)
                        .mbFixedWell(radius: 22)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(o.seller).mbText(.name, color: MB.ink)
                    Text("\(o.sellerCompany) \u{00B7} \(o.weeksLeft.weeksText) left").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
            }
            Text("\(Figures.percentPoints(Double(o.pct), decimals: 0)) of \(o.target) for \(tidy(o.price)): \(tidy(o.own)) from your cash, the bank lends \(tidy(o.borrow)) over 10 years.")
                .mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("Pays about \(tidy(o.yearlyProfitShare)) a year in profit share; its value moves with the market.").mbText(.caption, color: MB.inkSoft)
            if o.ratesWarning {
                Text("If rates rise two points the loan interest would cost more than the profit share.").mbText(.caption, color: MB.caution)
            }
            HStack(spacing: MB.Space.s) {
                Button("Walk away") { askWalk(o) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("invest-group-walk")
                Button("Ask for 10% off") { counter() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(o.countered)
                    .accessibilityIdentifier("invest-group-counter")
                if holds {
                    MBConfirmButton(title: "Buy for \(tidy(o.own))", doneTitle: "Bought", identifier: "invest-group-buy") { buy(o) }
                } else {
                    Button("Buy for \(tidy(o.own))") { buy(o) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("invest-group-buy")
                }
            }
        }
        .mbCard()
        .accessibilityIdentifier("invest-group-offer")
        .mbConfirm($pending)
    }

    private func buy(_ o: StakeOffer) {
        let cur: Currency? = store.engine?.homeCurrency
        switch store.act({ $0.acceptBigMeetingOffer() }) {
        case .ok?:
            MBHaptics.play(.outcomeGood)
            store.show("You bought \(Figures.percentPoints(Double(o.pct), decimals: 0)) of \(o.target).", tone: "good")
        case .needsOwnMoney(let need)?:
            MBHaptics.play(.refuse)
            store.show("You need \(cur?.compact(need) ?? "") in cash.", tone: "warn")
        default:
            store.show("The offer has gone.", tone: "warn")
        }
    }

    private func counter() {
        switch store.act({ $0.counterBigMeetingOffer() }) {
        case .some(.some(true)):
            MBHaptics.play(.outcomeGood)
            store.show("They agreed to 10% off.", tone: "good")
        case .some(.some(false)):
            MBHaptics.play(.outcomeBad)
            store.show("They walked away from the deal.", tone: "warn")
        default:
            store.show("You already asked, or the offer has gone.", tone: "n")
        }
    }

    private func askWalk(_ o: StakeOffer) {
        pending = PendingAction(title: "Walk away from \(o.target)?", message: "The offer is withdrawn and will not come back.", button: "Walk away", destructive: true, tone: .danger, icon: "xmark") {
            withAnimation(MBMotion.exit) {
                _ = store.settle(store.act { $0.walkAwayFromBigMeeting() }, "You walked away.", same: "The offer had already gone.")
            }
        }
    }
}
