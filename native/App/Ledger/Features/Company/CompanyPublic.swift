import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct PublicPageSummary: ScreenSummary {
    var row: ExchangeRow?
    var history: [Double]
    var days: [Int]
    var dividendPerShare: Double
    var policy: String
    var holders: [OwnershipSummary.HolderLine]

    var publicHolder: OwnershipSummary.HolderLine? {
        holders.first { (h: OwnershipSummary.HolderLine) -> Bool in h.buyBackPrice != nil && (h.name == PublicCompany.investors || h.name == "Exchange investors") }
    }

    static func make(_ e: GameEngine, companyID: Int) -> PublicPageSummary {
        let id: String = PublicExchange.id(of: companyID)
        return PublicPageSummary(row: e.exchangeMarket.first { (r: ExchangeRow) -> Bool in r.id == id },
                                 history: e.exchangePriceHistory(companyID: companyID),
                                 days: e.exchangePriceDays(companyID: companyID),
                                 dividendPerShare: e.exchangeDividendPerShare(companyID: companyID),
                                 policy: e.dividendPolicy(companyID: companyID),
                                 holders: OwnershipSummary.make(e, companyID: companyID).holders)
    }
}

struct PublicCompanyPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var policyOpen = false
    @State private var ticket: MarketOrderKind?
    @State private var pending: PendingAction?

    var body: some View {
        let co: Company? = store.engine?.state.company(companyID)
        LookPage(title: "", sky: 150) {
            if let e = store.engine, let co {
                content(e, co)
            } else {
                MBEmptyState.nothingYet(title: "This company is no longer yours.", action: nil)
            }
        }
        .mbConfirm($pending)
        .navigationDestination(isPresented: $policyOpen) { DividendPage(companyID: companyID).environment(store) }
        .navigationDestination(item: $ticket) { (k: MarketOrderKind) in
            MBTaskPage(title: k.title, subtitle: co?.name ?? "") {
                MarketOrderTicket(kind: k).environment(store)
            }
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let id: Int = companyID
        let cur: Currency = e.currency(for: co)
        let s: PublicPageSummary = store.summary("public.\(id)") { PublicPageSummary.make($0, companyID: id) } ?? PublicPageSummary.make(e, companyID: id)
        let outside: Double = Shareholders.outside(co)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            CompanyRow(identity: CompanyIdentity.mine(e, co), detail: "\(e.tradeName(co)) in \(e.cityName(co))") { EmptyView() }
            if let row = s.row {
                price(row, history: s.history, days: s.days, cur)
            }
            OwnershipBar(segments: [
                OwnershipBar.Segment(id: "you", label: "You", percent: co.ownership, isYou: true, text: "You \(Figures.percentPoints(co.ownership, decimals: 0))"),
                OwnershipBar.Segment(id: "public", label: "Public", percent: outside, isYou: false, text: "Public \(Figures.percentPoints(outside, decimals: 0))"),
            ], labelled: true)
            Text(co.ownership > PublicRules.controlAbove ? "You keep control." : "Control is shared.").mbText(.caption, color: MB.inkSoft)
            MBRowStack {
                Button { MBHaptics.play(.tick); policyOpen = true } label: {
                    OwnerActionRow(icon: .gift, title: "Dividend", detail: "Every quarter \u{00B7} \(DividendWords.headline(s.policy))") {
                        if s.dividendPerShare > 0 {
                            VStack(alignment: .trailing, spacing: 0) {
                                Text(cur.amount(s.dividendPerShare)).mbText(.rowFigure, color: MB.ink)
                                Text("a share").mbText(.caption, color: MB.inkSoft)
                            }
                        }
                    }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("public-dividend")
                OwnerActionRow(icon: .document, title: "Everybody sees your results", detail: s.row?.note ?? "", chevron: false)
            }
            MBInfoLine("Dividends are decided once a quarter, after the results.", title: "Dividends",
                       full: "The board decides on the dividend once a quarter, right after the results, and pays every shareholder by the share they own. You cannot take money out at other times. A good quarter lifts the price, a bad one pushes it down.")
            MBInfoLine("While public, big moves need a vote of all shareholders.", title: "Public company limits",
                       full: "While the shares are public, closing the company, selling its equipment or property, and taking a very large loan need a vote of all shareholders, so they are not possible.")
            actions(s, cur)
        }
    }

    private func price(_ row: ExchangeRow, history: [Double], days: [Int], _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("a share, \(change(row.change))").mbText(.body, color: MB.change(row.change))
            Text(cur.amount(row.close)).mbText(.dashFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.5)
            if history.count >= 2 {
                MBGlowLine(points: history, label: "Share price", spoken: "From \(cur.amount(history.first ?? 0)) to \(cur.amount(history.last ?? 0))", height: 150)
                if let first = days.first, let last = days.last {
                    HStack {
                        Text(axis(first)).mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        if days.count > 4 {
                            Text(axis(days[days.count / 2])).mbText(.caption, color: MB.inkSoft)
                            Spacer(minLength: MB.Space.s)
                        }
                        Text(axis(last)).mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
        }
    }

    private func actions(_ s: PublicPageSummary, _ cur: Currency) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { buttons(s, cur) }
            VStack(spacing: MB.Space.s) { buttons(s, cur) }
        }
    }

    @ViewBuilder private func buttons(_ s: PublicPageSummary, _ cur: Currency) -> some View {
        let id: Int = companyID
        if let h = s.publicHolder, let p = h.buyBackPrice {
            Button {
                MBHaptics.play(.tick)
                pending = OwnerBuyBack.ask(store: store, companyID: id, holder: h.name, percent: h.percent, price: p, currency: cur) {}
            } label: { Text("Buy shares back").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("public-buy-back")
        }
        if let row = s.row, !row.halted {
            Button { MBHaptics.play(.tick); ticket = .exchange(instrumentID: row.id) } label: { Text("Sell more").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("public-sell-more")
        }
    }

    private func axis(_ day: Int) -> String {
        let d: GameCalendar.Date = GameCalendar.date(week: day / 7, dayOffset: day % 7)
        return "\(d.day) \(GameCalendar.monthNames[d.month])"
    }

    private func change(_ c: Double) -> String {
        let pct: Double = (c * 1000).rounded() / 10
        return (pct >= 0 ? "up " : "down ") + NumberStyle.home.number(abs(pct), decimals: 1) + "% today"
    }
}
