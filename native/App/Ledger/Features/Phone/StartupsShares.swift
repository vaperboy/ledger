import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

/// Every share the player holds in someone else's startup: in players' startups, and stakes backed before founders' pitches were retired.
struct StartupSharesSection: View {
    @EnvironmentObject var store: GameStore
    @ObservedObject private var market = StartupMarketStore.shared
    var engine: GameEngine
    @Binding var sheet: StartupSheet?
    @State private var open: Int?

    var body: some View {
        let cur: Currency = engine.homeCurrency
        let held: [CrowdHolding] = market.service.myHoldings()
        let stakes: [Startups.Stake] = engine.startupStakes.filter { (s: Startups.Stake) -> Bool in s.live }
        return VStack(alignment: .leading, spacing: Theme.Space.xl) {
            if held.isEmpty && stakes.isEmpty {
                EmptyState(glyph: Glyph.ventures, title: "You hold no startup shares",
                           message: "Back a startup under Browse. Your shares show here with what they are worth, and you can sell them after the lock-up.", centered: false)
            }
            if !held.isEmpty {
                LedgerSection("In players' startups") {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(held.enumerated()), id: \.element.id) { (n: Int, h: CrowdHolding) in
                            if n > 0 { Hairline() }
                            if let s = market.service.startup(h.startupID) { holdingRow(s, h, cur) }
                        }
                    }
                }
            }
            if !stakes.isEmpty {
                LedgerSection("Earlier stakes") {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(stakes.enumerated()), id: \.element.id) { item in
                            if item.offset > 0 { Hairline() }
                            stakeRow(item.element, cur)
                        }
                    }
                }
            }
        }
    }

    private func holdingRow(_ s: CrowdStartup, _ h: CrowdHolding, _ cur: Currency) -> some View {
        let value: Double = s.status == .failed || s.status == .closed ? 0 : CrowdStartupRules.fairPrice(s, percent: h.percent)
        return NavigationLink {
            StartupPageView(startupID: s.id).environment(\.outsidePalette, OutsidePalette.game)
        } label: {
            LedgerRow(leading: .thumb(ThumbSpec(kind: .trade, key: s.trade, glyph: Glyph.ventures, initials: s.name, shape: .square)),
                      title: s.name, subtitle: String(format: "%.1f%% \u{00B7} ", h.percent) + StartupText.stageName(s),
                      gain: value - h.paid, gainFormat: { (v: Double) -> String in cur.tidyShort(abs(v)) }, chevron: true, identifier: "startups-share-\(s.id)")
        }
        .buttonStyle(AcctPressStyle())
    }

    private func stakeRow(_ st: Startups.Stake, _ cur: Currency) -> some View {
        let gain: Double = st.value - st.invested
        let isOpen: Bool = open == st.id
        return VStack(alignment: .leading, spacing: 0) {
            LedgerRow(leading: .thumb(ThumbSpec(kind: .trade, key: st.sector, glyph: Glyph.ventures, initials: st.name, shape: .square)),
                      title: st.name,
                      subtitle: "\(st.sector) \u{00B7} \(st.stageName) \u{00B7} \(String(format: "%.1f", st.ownership))%" + (st.boardSeat ? " \u{00B7} board seat" : ""),
                      value: cur.tidyShort(st.value),
                      valueNote: (gain >= 0 ? "+" : "\u{2212}") + cur.tidyShort(abs(gain)) + " on \(cur.tidyShort(st.invested))",
                      valueNoteTint: Theme.change(gain),
                      chevron: false, identifier: "startups-stake-\(st.id)") { open = isOpen ? nil : st.id }
            if isOpen {
                WrapRow {
                    Group {
                        if st.boardSeat {
                            Button("Help the team") {
                                let ok = store.act { $0.helpStartupOnBoard(stakeID: st.id) } ?? false
                                store.show(ok ? "You spent time with the team." : "You helped recently.", tone: ok ? "good" : "n")
                            }.buttonStyle(SecondaryButtonStyle(size: .compact))
                        }
                        Button("Sell part") { sheet = .sellStake(st.id) }.buttonStyle(SecondaryButtonStyle(size: .compact))
                            .accessibilityIdentifier("startups-stake-sell-\(st.id)")
                    }
                }
                .padding(.bottom, Theme.Space.m)
            }
        }
    }
}

struct SellStakeSheet: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var stakeID: Int
    @State private var fraction = 0.5
    @State private var multiplier = 1.0
    @State private var reply: VentureSale.Outcome?
    @State private var pending: PendingAction?

    var body: some View {
        Group {
            if let e = store.engine, let st = e.startupStakes.first(where: { (x: Startups.Stake) -> Bool in x.id == stakeID && x.live }) {
                content(e, st)
            } else {
                Text("This stake is no longer held.").popupText(.body)
            }
        }
        .confirmAction($pending)
        .centerSheetTitle("Sell shares")
    }

    private func content(_ e: GameEngine, _ st: Startups.Stake) -> some View {
        let cur: Currency = e.homeCurrency
        let q: VentureSale.Quote = e.startupStakeSellQuote(stakeID: st.id, fraction: fraction)
        let ask: Double = (q.proceeds * multiplier).rounded()
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(st.name).popupText(.figure)
            PopupRow(label: "You hold", value: String(format: "%.1f%% worth ", st.ownership) + cur.tidyShort(st.value))
            SegmentedPill(items: [0.25, 0.5, 0.75, 1.0], title: { (f: Double) -> String in "\(Int(saturating: (f * 100).rounded()))%" }, selection: $fraction)
            if q.ok {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    PopupRow(label: "Fair value of these shares", value: cur.tidyShort(q.fairValue))
                    PopupRow(label: "Buyer pays at the quote", value: cur.tidyShort(q.proceeds))
                    VenturesAskControl(quote: q, cur: cur, multiplier: $multiplier)
                    PopupRow(label: "Against what you put in", value: (ask >= q.costBasis ? "+" : "\u{2212}") + cur.tidyShort(abs(ask - q.costBasis)))
                    PopupRow(label: "You hold after", value: q.closesStake ? "Nothing" : String(format: "%.1f%%", q.remainingPercent))
                    Text("Shares sold early go for \(Int(saturating: ((1 - q.factor) * 100).rounded()))% under their fair value. A gain is taxed." + (st.boardSeat && !q.keepsBoardSeat && !q.closesStake ? " Under 20% you lose the board seat." : ""))
                        .popupText(.caption).fixedSize(horizontal: false, vertical: true)
                    VenturesSaleReply(reply: reply, cur: cur) { (c: Double) in sell(st, cur, multiplier: c / max(1, q.proceeds)) }
                    Button("Ask \(cur.tidyShort(ask))") { askConfirm(st, q, ask, cur) }.buttonStyle(PrimaryButtonStyle(fullWidth: true))
                        .accessibilityIdentifier("ventures-sell-go")
                }
            } else {
                Text(q.reason).popupText(.risk).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: fraction) { _, _ in reply = nil }
    }

    private func askConfirm(_ st: Startups.Stake, _ q: VentureSale.Quote, _ ask: Double, _ cur: Currency) {
        let m: Double = multiplier
        pending = PendingAction(title: "Sell \(Int(saturating: (q.fraction * 100).rounded()))% of your stake in \(st.name)?",
                                message: "You ask \(cur.tidyShort(ask)). The buyer may take it, offer less, or refuse. A sale cannot be undone.",
                                button: "Sell", destructive: true, tone: .investment, icon: "arrow.up.right") {
            sell(st, cur, multiplier: m)
        }
    }

    private func sell(_ st: Startups.Stake, _ cur: Currency, multiplier m: Double) {
        let f: Double = fraction
        let id: Int = st.id
        let out: VentureSale.Outcome = store.act { (e: inout GameEngine) -> VentureSale.Outcome in
            e.sellStartupStake(stakeID: id, fraction: f, askingMultiplier: m)
        } ?? .unavailable("That stake could not be sold.")
        if case .sold(let v) = out {
            Haptics.success(); store.show("Sold for \(cur.tidyShort(v)).", tone: "good"); dismiss()
        } else {
            Haptics.warning(); reply = out
        }
    }
}
