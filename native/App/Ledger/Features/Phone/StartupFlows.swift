import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

private struct StartupPopup {
    static func ask(title: String, lines: [String], button: String, risk: String, run: @escaping () -> Void) -> PendingAction {
        PendingAction(title: title, message: (["If you do this, this will happen:"] + lines.map { "\u{2022} " + $0 }).joined(separator: "\n"), button: button,
                      alwaysAsk: true, risk: risk, tone: .investment, icon: "chart.pie", waitsForAnswer: true, run: run)
    }
}

struct InvestStartupSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var startupID: String
    @State private var amount = 0.0
    @State private var pending: PendingAction?

    var body: some View {
        Group {
            if let e = store.engine, let st = market.service.startup(startupID) { content(e, st) } else { Text("This startup is gone.").popupText(.body) }
        }
        .mbConfirm($pending)
        .mbSheetTitle("Invest")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ st: CrowdStartup) -> some View {
        let cur: Currency = e.homeCurrency
        let today: Int = StartupMarketStore.today(e)
        let weeks: Int = market.accountWeeks(e)
        let keys: Set<String> = market.service.myLinkKeys
        let stage: Int = st.openStage ?? 0
        let room: Double = CrowdStartupRules.stageTarget(st.plan, stage: stage) - st.raised(stage: stage)
        let mineRoom: Double = CrowdStartupRules.perInvestorCap(st.plan) - st.invested(by: CrowdStartups.me)
        let cash: Double = Payments.liquid(e.state)
        let hi: Double = max(0, min(room, mineRoom, cash)).rounded(.down)
        let lo: Double = min(hi, CrowdStartupRules.minTicket(st.plan, stage: stage).rounded(.up))
        let shown = Binding<Double>(get: { min(max(amount, lo), max(lo, hi)) }, set: { (v: Double) in amount = v })
        let amt: Double = hi > lo ? shown.wrappedValue : lo
        let check: CrowdStartupRules.InvestResult = CrowdStartupRules.investCheck(st, investorID: CrowdStartups.me, linkKeys: keys, accountWeeks: weeks, amount: max(amt, 1), today: today)
        VStack(alignment: .leading, spacing: PopupSpace.card) {
            Text(st.name).popupText(.figure)
            PlanRows(startup: st, cur: cur)
            switch check {
            case .refused(let r):
                Text(r.message).popupText(.risk)
            case .ok(let q):
                if hi > lo { LedgerSlider(value: shown, in: lo...hi, step: max(100, ((hi - lo) / 100).rounded()), valueText: "Put in " + cur.tidyShort(amt)) }
                CardSection("What you get") {
                    VStack(alignment: .leading, spacing: PopupSpace.row) {
                        PopupRow(label: "You pay", value: cur.tidyShort(amt))
                        PopupRow(label: "You own", value: String(format: "%.2f%% of the startup", q.percent))
                        PopupRow(label: "Held in escrow until", value: q.releasedAtMilestone.lowercased())
                        PopupRow(label: "You cannot resell for", value: StartupText.lockWords(CrowdStartupRules.lockWeeks))
                        PopupRow(label: "Your cash after", value: cur.tidyShort(cash - amt))
                    }
                }
                Button("Invest \(cur.tidyShort(amt))") { ask(e, st, q, cur) }.buttonStyle(PrimaryButtonStyle(fullWidth: true)).disabled(market.busy).accessibilityIdentifier("startup-invest-go")
            }
        }
    }

    private func ask(_ e: GameEngine, _ st: CrowdStartup, _ q: CrowdStartupRules.Quote, _ cur: Currency) {
        let amt: Double = q.amount
        let total: Double = st.invested(by: CrowdStartups.me) + amt
        pending = StartupPopup.ask(title: "Invest in \(st.name)?", lines: [
            "\(cur.tidyDisplay(amt)) leaves your cash now and waits in escrow until \(q.releasedAtMilestone.lowercased()).",
            String(format: "You own %.2f%% of the startup afterwards, bought at the fixed price of %@ for each 1%%.", q.percent, cur.tidyShort(q.pricePerPercent)),
            "You cannot resell for \(CrowdStartupRules.lockWeeks) game weeks. A sale must be near real value, with a \(Int(saturating: CrowdStartupRules.transferTax * 100))% transfer tax paid by the buyer and tax on any gain.",
            "If the startup fails before the milestone, the escrow comes back to you. If it fails after, that money is lost.",
        ], button: "Invest \(cur.tidyShort(amt))", risk: "In total you would have \(cur.tidyShort(total)) in this startup, the most one investor may put in is \(cur.tidyShort(CrowdStartupRules.perInvestorCap(st.plan))).") {
            Task { @MainActor in
                switch await market.invest(store, online: online, startupID: st.id, amount: amt) {
                case .done(let words): MBHaptics.play(.sealThud); MBSound.play(.stamp); store.tell("You invested in \(st.name)", words, tone: "good"); dismiss()
                case .refused(let why): MBHaptics.play(.refuse); MBSound.play(.refuse); store.tell("Not invested", why, tone: "warn")
                }
            }
        }
    }
}

struct BuySharesSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var offerID: String
    @State private var pending: PendingAction?

    private var offer: StartupShareOffer? {
        for s in market.service.startups() { if let o = market.service.offers(startupID: s.id).first(where: { $0.id == offerID }) { return o } }
        return nil
    }

    var body: some View {
        Group {
            if let e = store.engine, let o = offer, let st = market.service.startup(o.startupID) { content(e, o, st) } else { Text("These shares are no longer for sale.").popupText(.body) }
        }
        .mbConfirm($pending)
        .mbSheetTitle("Buy shares")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ o: StartupShareOffer, _ st: CrowdStartup) -> some View {
        let cur: Currency = e.homeCurrency
        let rate: Double = market.gainsRate(e)
        let res = CrowdStartupRules.saleCheck(st, holding: o.holding, percent: o.percent, price: o.price, buyerID: CrowdStartups.me, buyerLinkKeys: market.service.myLinkKeys,
                                              buyerAccountWeeks: market.accountWeeks(e), gainsRate: rate, today: StartupMarketStore.today(e), rules: e.state.worldRules)
        VStack(alignment: .leading, spacing: PopupSpace.card) {
            Text(st.name).popupText(.figure)
            PopupRow(label: "Shares", value: String(format: "%.1f%% from %@", o.percent, o.sellerName))
            PopupRow(label: "Real value of these shares", value: cur.tidyShort(CrowdStartupRules.fairPrice(st, percent: o.percent)))
            switch res {
            case .refused(let r): Text(r.message).popupText(.risk)
            case .ok(let q):
                PopupRow(label: "Price", value: cur.tidyShort(q.price))
                PopupRow(label: "Transfer tax, on top", value: cur.tidyShort(q.transferTax))
                PopupRow(label: "You pay", value: cur.tidyShort(q.buyerPays))
                PopupRow(label: "Your cash after", value: cur.tidyShort(Payments.liquid(e.state) - q.buyerPays))
                Button("Buy for \(cur.tidyShort(q.buyerPays))") { ask(o, st, q, cur) }.buttonStyle(PrimaryButtonStyle(fullWidth: true)).disabled(market.busy)
            }
        }
    }

    private func ask(_ o: StartupShareOffer, _ st: CrowdStartup, _ q: CrowdStartupRules.SaleQuote, _ cur: Currency) {
        pending = StartupPopup.ask(title: "Buy \(String(format: "%.1f%%", o.percent)) of \(st.name)?", lines: [
            "\(cur.tidyDisplay(q.buyerPays)) leaves your cash now: \(cur.tidyShort(q.price)) to the seller and \(cur.tidyShort(q.transferTax)) transfer tax.",
            String(format: "You own %.1f%% of the startup afterwards.", o.percent),
            "You cannot resell for \(CrowdStartupRules.lockWeeks) game weeks, and a later sale must be near the real value, with tax on any gain.",
            "If the startup fails, these shares are worth nothing.",
        ], button: "Buy for \(cur.tidyShort(q.buyerPays))", risk: "Buying and selling back loses the taxes each time.") {
            Task { @MainActor in
                switch await market.buy(store, online: online, offer: o) {
                case .done(let words): MBHaptics.play(.sealThud); MBSound.play(.stamp); store.tell("You bought shares in \(st.name)", words, tone: "good"); dismiss()
                case .refused(let why): MBHaptics.play(.refuse); MBSound.play(.refuse); store.tell("Not bought", why, tone: "warn")
                }
            }
        }
    }
}

struct SellSharesSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var startupID: String
    @State private var share = 1.0
    @State private var position = 1.0
    @State private var pending: PendingAction?

    var body: some View {
        Group {
            if let e = store.engine, let st = market.service.startup(startupID), let h = market.service.myHoldings().first(where: { $0.startupID == startupID }) { content(e, st, h) }
            else { Text("You hold no shares here.").popupText(.body) }
        }
        .mbConfirm($pending)
        .mbSheetTitle("Sell shares")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ st: CrowdStartup, _ h: CrowdHolding) -> some View {
        let cur: Currency = e.homeCurrency
        let today: Int = StartupMarketStore.today(e)
        let pct: Double = h.percent * share
        let fair: Double = CrowdStartupRules.fairPrice(st, percent: pct)
        let band = CrowdStartupRules.band(st, percent: pct, rules: e.state.worldRules)
        let price: Double = (fair * position).rounded()
        let rate: Double = market.gainsRate(e)
        let basis: Double = h.paid * share
        let gainsTax: Double = max(0, price - basis) * rate
        VStack(alignment: .leading, spacing: PopupSpace.card) {
            Text(st.name).popupText(.figure)
            SegmentedPill(items: [0.25, 0.5, 1.0], title: { (v: Double) -> String in v == 1.0 ? "All" : "\(Int(saturating: v * 100))%" }, selection: $share)
            SegmentedPill(items: [CrowdStartupRules.bandLow, 1.0, CrowdStartupRules.bandHigh], title: { (v: Double) -> String in v < 1 ? "Low" : v == 1 ? "Fair" : "High" }, selection: $position)
            PopupRow(label: "Real value of these shares", value: cur.tidyShort(fair))
            PopupRow(label: "A sale must be between", value: cur.tidyShort(band.low) + " and " + cur.tidyShort(band.high))
            if today < h.lockedUntil() {
                Text(CrowdStartupRules.SaleRefusal.locked(untilDay: h.lockedUntil()).message).popupText(.risk)
            } else if fair <= 0 {
                Text("These shares are worth nothing now, so they cannot be priced.").popupText(.risk)
            } else if market.server == nil && market.deviceBuyer(startupID: st.id) == nil {
                Text("Nobody is buying shares in this startup now.").popupText(.risk)
            } else {
                PopupRow(label: "Price", value: cur.tidyShort(price))
                PopupRow(label: "Tax on your gain", value: cur.tidyShort(gainsTax))
                PopupRow(label: "You receive", value: cur.tidyShort(price - gainsTax))
                Text(market.server == nil ? "The buyer pays a transfer tax on top." : "Your shares go on offer at this price; you are paid when a buyer takes them. The buyer pays a transfer tax on top.")
                    .popupText(.caption)
                Button((market.server == nil ? "Sell for " : "Offer for ") + cur.tidyShort(price)) { ask(st, h, pct, price, gainsTax, cur) }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true)).disabled(market.busy)
                    .accessibilityIdentifier("startup-sell-go")
            }
        }
    }

    private func ask(_ st: CrowdStartup, _ h: CrowdHolding, _ pct: Double, _ price: Double, _ gainsTax: Double, _ cur: Currency) {
        let after: Double = h.percent - pct
        let offering: Bool = market.server != nil
        pending = StartupPopup.ask(title: (offering ? "Offer " : "Sell ") + "\(String(format: "%.1f%%", pct)) of \(st.name)?", lines: [
            offering ? "Your shares go on offer for \(cur.tidyDisplay(price)). When a buyer takes them, about \(cur.tidyShort(price - gainsTax)) comes into your cash after tax on the gain."
                     : "\(cur.tidyDisplay(price)) comes into your cash, less \(cur.tidyShort(gainsTax)) tax on the gain.",
            after > 0.0001 ? String(format: "You keep %.1f%% of the startup.", after) : "You own nothing in this startup afterwards.",
            "A sale cannot be undone. If the startup does well later, you do not share in it.",
        ], button: (offering ? "Offer for " : "Sell for ") + cur.tidyShort(price), risk: "A loss gets no tax back.") {
            Task { @MainActor in
                switch await market.sell(store, online: online, startupID: st.id, percent: pct, price: price) {
                case .done(let words): MBHaptics.play(.sealThud); MBSound.play(.stamp); store.tell(offering ? "Shares on offer" : "Shares sold", words, tone: "good"); dismiss()
                case .refused(let why): MBHaptics.play(.refuse); MBSound.play(.refuse); store.tell("Not sold", why, tone: "warn")
                }
            }
        }
    }
}
