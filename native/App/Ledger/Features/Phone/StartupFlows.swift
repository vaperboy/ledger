import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

struct InvestStartupSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var startupID: String
    @State private var amount = 0.0
    @State private var phase: MBOrderPhase = .idle

    var body: some View {
        Group {
            if let e = store.engine, let st = market.service.startup(startupID) {
                content(e, st)
            } else {
                MBEmptyState(drawing: .nothingYet, title: "This startup is gone.")
            }
        }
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
        switch check {
        case .refused(let r):
            MBEmptyState(drawing: .error, title: r.message, kind: .error)
        case .ok(let q):
            let total: Double = st.invested(by: CrowdStartups.me) + amt
            let cap: Double = CrowdStartupRules.perInvestorCap(st.plan)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBOrderTicket(
                    subject: st.name,
                    crest: .file("trade." + StartupText.tradeKey(st.trade, e)),
                    caption: "\(StartupText.stageName(st)) \u{00B7} \(StartupText.raiseWords(st))",
                    amount: shown,
                    range: hi > lo ? lo...hi : nil,
                    step: max(100, ((hi - lo) / 100).rounded()),
                    marks: [],
                    currencyCode: e.homeCurrencyCode,
                    lines: [
                        .init(id: "own", label: "You own", amount: nil, text: String(format: "%.2f%%", q.percent)),
                        .init(id: "escrow", label: "Held in escrow until", amount: nil, text: q.releasedAtMilestone),
                        .init(id: "lock", label: "You cannot resell for", amount: nil, text: StartupText.lockWords(CrowdStartupRules.lockWeeks)),
                        .init(id: "cash", label: "Your cash after", amount: cash - amt, text: nil),
                    ],
                    holdTitle: "Hold to invest",
                    doneTitle: "Invested",
                    tone: .gold,
                    phase: $phase,
                    onFilled: { (words: String) in
                        store.show(words, tone: "good")
                        dismiss()
                    }
                ) {
                    switch await market.invest(store, online: online, startupID: st.id, amount: q.amount) {
                    case .done(let w): return .filled(w)
                    case .refused(let why): return .refused(why)
                    }
                }
                Text("\(cur.tidyDisplay(q.amount)) leaves your cash now and waits in escrow until \(q.releasedAtMilestone.lowercased()). "
                     + String(format: "You own %.2f%% of the startup afterwards, bought at the fixed price of %@ for each 1%%. ", q.percent, cur.tidyShort(q.pricePerPercent))
                     + "A later sale must be near real value, with a \(Int(saturating: CrowdStartupRules.transferTax * 100))% transfer tax paid by the buyer and tax on any gain. "
                     + "If the startup fails before the milestone, the escrow comes back to you. If it fails after, that money is lost.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Text("In total you would have \(cur.tidyShort(total)) in this startup; the most one investor may put in is \(cur.tidyShort(cap)).")
                    .mbText(.caption, color: MB.caution)
                    .fixedSize(horizontal: false, vertical: true)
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
    @State private var offer: StartupShareOffer?
    @State private var resolved = false
    @State private var amount = 0.0
    @State private var phase: MBOrderPhase = .idle

    var body: some View {
        Group {
            if let e = store.engine, let o = offer, let st = market.service.startup(o.startupID) {
                content(e, o, st)
            } else if resolved {
                MBEmptyState(drawing: .nothingYet, title: "These shares are no longer for sale.")
            } else {
                MBSkeletonCard(kind: .wide)
            }
        }
        .task {
            for s in market.service.startups() {
                if let o = market.service.offers(startupID: s.id).first(where: { $0.id == offerID }) {
                    offer = o
                    break
                }
            }
            resolved = true
        }
        .mbSheetTitle("Buy shares")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ o: StartupShareOffer, _ st: CrowdStartup) -> some View {
        let rate: Double = market.gainsRate(e)
        let res = CrowdStartupRules.saleCheck(st, holding: o.holding, percent: o.percent, price: o.price, buyerID: CrowdStartups.me, buyerLinkKeys: market.service.myLinkKeys,
                                              buyerAccountWeeks: market.accountWeeks(e), gainsRate: rate, today: StartupMarketStore.today(e), rules: e.state.worldRules)
        switch res {
        case .refused(let r):
            MBEmptyState(drawing: .error, title: r.message, kind: .error)
        case .ok(let q):
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBOrderTicket(
                    subject: st.name,
                    crest: .file("trade." + StartupText.tradeKey(st.trade, e)),
                    caption: StartupText.stageName(st),
                    amount: .constant(q.buyerPays),
                    range: nil,
                    step: 1,
                    marks: [],
                    currencyCode: e.homeCurrencyCode,
                    lines: [
                        .init(id: "shares", label: "Shares", amount: nil, text: String(format: "%.1f%% from %@", o.percent, o.sellerName)),
                        .init(id: "real", label: "Real value", amount: CrowdStartupRules.fairPrice(st, percent: o.percent), text: nil),
                        .init(id: "price", label: "Price", amount: q.price, text: nil),
                        .init(id: "tax", label: "Transfer tax, on top", amount: q.transferTax, text: nil),
                        .init(id: "cash", label: "Your cash after", amount: Payments.liquid(e.state) - q.buyerPays, text: nil),
                    ],
                    holdTitle: "Hold to buy",
                    doneTitle: "Bought",
                    tone: .gold,
                    phase: $phase,
                    onFilled: { (words: String) in
                        store.show(words, tone: "good")
                        dismiss()
                    }
                ) {
                    switch await market.buy(store, online: online, offer: o) {
                    case .done(let w): return .filled(w)
                    case .refused(let why): return .refused(why)
                    }
                }
                Text(String(format: "You own %.1f%% of the startup afterwards. ", o.percent)
                     + "You cannot resell for \(CrowdStartupRules.lockWeeks) game weeks, and a later sale must be near the real value, with tax on any gain. "
                     + "If the startup fails, these shares are worth nothing. Buying and selling back loses the taxes each time.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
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
    @State private var chosen: Double?
    @State private var phase: MBOrderPhase = .idle

    var body: some View {
        Group {
            if let e = store.engine, let st = market.service.startup(startupID), let h = market.service.myHoldings().first(where: { $0.startupID == startupID }) {
                content(e, st, h)
            } else {
                MBEmptyState(drawing: .nothingYet, title: "You hold no shares here.")
            }
        }
        .mbSheetTitle("Sell shares")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ st: CrowdStartup, _ h: CrowdHolding) -> some View {
        let cur: Currency = e.homeCurrency
        let today: Int = StartupMarketStore.today(e)
        let pct: Double = h.percent * share
        let fair: Double = CrowdStartupRules.fairPrice(st, percent: pct)
        let band = CrowdStartupRules.band(st, percent: pct, rules: e.state.worldRules)
        let hasRange: Bool = band.high > band.low
        let priceBinding = Binding<Double>(
            get: { hasRange ? min(max(chosen ?? fair, band.low), band.high) : fair },
            set: { (v: Double) in chosen = v }
        )
        let price: Double = priceBinding.wrappedValue.rounded()
        let rate: Double = market.gainsRate(e)
        let basis: Double = h.paid * share
        let gainsTax: Double = max(0, price - basis) * rate
        let offering: Bool = market.server != nil
        if today < h.lockedUntil() {
            MBEmptyState(drawing: .nothingYet, title: CrowdStartupRules.SaleRefusal.locked(untilDay: h.lockedUntil()).message)
        } else if fair <= 0 {
            MBEmptyState(drawing: .nothingYet, title: "These shares are worth nothing now, so they cannot be priced.")
        } else if market.server == nil && market.deviceBuyer(startupID: st.id) == nil {
            MBEmptyState(drawing: .nothingYet, title: "Nobody is buying shares in this startup now.")
        } else {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBOrderTicket(
                    subject: st.name,
                    crest: .file("trade." + StartupText.tradeKey(st.trade, e)),
                    caption: "Real value \(cur.tidyShort(fair)) \u{00B7} a sale must be between \(cur.tidyShort(band.low)) and \(cur.tidyShort(band.high))",
                    amount: priceBinding,
                    range: hasRange ? band.low...band.high : nil,
                    step: max(1, (fair * 0.01).rounded()),
                    marks: [(fair, "Fair")],
                    currencyCode: e.homeCurrencyCode,
                    lines: [
                        .init(id: "tax", label: "Tax on your gain", amount: gainsTax, text: nil),
                        .init(id: "receive", label: "You receive", amount: price - gainsTax, text: nil),
                    ],
                    holdTitle: offering ? "Hold to offer" : "Hold to sell",
                    doneTitle: offering ? "Offered" : "Sold",
                    tone: .danger,
                    phase: $phase,
                    onHold: {
                        switch await market.sell(store, online: online, startupID: st.id, percent: pct, price: price) {
                        case .done(let w): return .filled(w)
                        case .refused(let why): return .refused(why)
                        }
                    },
                    onFilled: { (words: String) in
                        store.show(words, tone: "good")
                        dismiss()
                    }
                ) {
                    MBSegmented(selection: $share, items: [0.25, 0.5, 1.0], title: { (v: Double) -> String in v == 1.0 ? "All" : "\(Int(saturating: v * 100))%" }, style: .range, label: "How much")
                }
                Text(offering ? "Your shares go on offer at this price; you are paid when a buyer takes them. The buyer pays a transfer tax on top. A loss gets no tax back."
                               : "The buyer pays a transfer tax on top. A sale cannot be undone, and a loss gets no tax back.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .onChange(of: share) { _, _ in chosen = nil }
        }
    }
}
