import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

struct SharesSummary: ScreenSummary {
    struct Holding: Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var tradeKey: String
        var detail: String
        var value: Double
        var gain: Double
    }

    var holdings: [Holding]
}

/// Every share the player holds in someone else's startup: in players' startups, and stakes backed before founders' pitches were retired.
struct StartupSharesSection: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    @ObservedObject private var market = StartupMarketStore.shared
    var engine: GameEngine
    @Binding var sheet: StartupSheet?
    var onBrowse: () -> Void = {}
    @State private var open: Int?

    private func summary() -> SharesSummary {
        let held: [CrowdHolding] = market.service.myHoldings()
        let rows: [SharesSummary.Holding] = held.compactMap { (h: CrowdHolding) -> SharesSummary.Holding? in
            guard let s = market.service.startup(h.startupID) else { return nil }
            let value: Double = s.status == .failed || s.status == .closed ? 0 : CrowdStartupRules.fairPrice(s, percent: h.percent)
            return SharesSummary.Holding(id: s.id, name: s.name, tradeKey: StartupText.tradeKey(s.trade, engine),
                                         detail: String(format: "%.1f%% \u{00B7} ", h.percent) + StartupText.stageName(s), value: value, gain: value - h.paid)
        }
        return SharesSummary(holdings: rows)
    }

    var body: some View {
        let cur: Currency = engine.homeCurrency
        let data = summary()
        let stakes: [Startups.Stake] = engine.startupStakes.filter { (s: Startups.Stake) -> Bool in s.live }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if data.holdings.isEmpty && stakes.isEmpty && market.busy {
                ForEach(0..<3, id: \.self) { (_: Int) in MBSkeletonCard(kind: .half) }
            } else if data.holdings.isEmpty && stakes.isEmpty {
                MBEmptyState(drawing: .glyph(.emptyShares), title: "You hold no startup shares. Back one under Browse.", actionTitle: "Browse", action: onBrowse)
                    .mbCard()
                    .accessibilityIdentifier("empty-shares")
            }
            if !data.holdings.isEmpty {
                Text("In players' startups").mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: MB.Space.m) {
                    ForEach(data.holdings) { (h: SharesSummary.Holding) in holdingCard(h, cur) }
                }
            }
            if !stakes.isEmpty {
                Text("Earlier stakes").mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: MB.Space.m) {
                    ForEach(stakes) { (st: Startups.Stake) in stakeCard(st, cur) }
                }
            }
        }
    }

    private func pill(_ gain: Double, _ cur: Currency) -> MBPill {
        MBPill(text: (gain >= 0 ? "+" : "\u{2212}") + cur.tidyShort(abs(gain)), direction: gain > 0 ? .up : gain < 0 ? .down : .flat)
    }

    private func holdingCard(_ h: SharesSummary.Holding, _ cur: Currency) -> some View {
        Button { store.push(.startup(h.id)) } label: {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: .file("trade." + h.tradeKey), size: .s44, label: h.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(h.name).mbText(.name).lineLimit(1)
                    Text(h.detail).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: MB.Space.xs) {
                    MBMoney(amount: h.value, currency: cur)
                    pill(h.gain, cur)
                }
            }
            .padding(MB.Space.l)
            .mbCard(lift: .flat)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBRowButtonStyle())
        .mbGrowSource(.startup(h.id))
        .accessibilityIdentifier("startups-share-\(h.id)")
    }

    private func stakeCard(_ st: Startups.Stake, _ cur: Currency) -> some View {
        let gain: Double = st.value - st.invested
        let isOpen: Bool = open == st.id
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Button {
                withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter) { open = isOpen ? nil : st.id }
            } label: {
                HStack(spacing: MB.Space.m) {
                    MBCrestWell(art: EmpireArt.trade(StartupText.tradeKey(st.sector, engine)), size: .s44, label: st.name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(st.name).mbText(.name).lineLimit(1)
                        Text("\(st.sector) \u{00B7} \(st.stageName) \u{00B7} \(String(format: "%.1f", st.ownership))%" + (st.boardSeat ? " \u{00B7} board seat" : ""))
                            .mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: MB.Space.xs) {
                        MBMoney(amount: st.value, currency: cur)
                        pill(gain, cur)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("startups-stake-\(st.id)")
            if isOpen {
                HStack(spacing: MB.Space.s) {
                    if st.boardSeat {
                        Button("Help the team") { help(st) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .mbStagger(0)
                    }
                    Button("Sell part") { sheet = .sellStake(st.id) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .mbStagger(1)
                        .accessibilityIdentifier("startups-stake-sell-\(st.id)")
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func help(_ st: Startups.Stake) {
        let ok = store.act { $0.helpStartupOnBoard(stakeID: st.id) } ?? false
        if ok {
            MBHaptics.play(.outcomeGood)
            store.show("You spent time with the team.", tone: "good")
        } else {
            store.show("You helped recently. Try again next week.", tone: "n")
        }
    }
}

struct SellStakeSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var stakeID: Int
    @State private var fraction = 0.5
    @State private var chosen: Double?
    @State private var reply: VentureSale.Outcome?
    @State private var phase: MBOrderPhase = .idle

    var body: some View {
        Group {
            if let e = store.engine, let st = e.startupStakes.first(where: { (x: Startups.Stake) -> Bool in x.id == stakeID && x.live }) {
                content(e, st)
            } else {
                MBEmptyState(drawing: .nothingYet, title: "This stake is no longer held.")
            }
        }
        .mbSheetTitle("Sell shares")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ st: Startups.Stake) -> some View {
        let cur: Currency = e.homeCurrency
        let q: VentureSale.Quote = e.startupStakeSellQuote(stakeID: st.id, fraction: fraction)
        if q.ok {
            let low: Double = q.proceeds * 0.8
            let high: Double = q.proceeds * 1.3
            let ask = Binding<Double>(get: { min(max(chosen ?? q.proceeds, low), high) }, set: { (v: Double) in chosen = v })
            let price: Double = ask.wrappedValue.rounded()
            let against: Double = price - q.costBasis
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBOrderTicket(
                    subject: st.name,
                    crest: EmpireArt.trade(StartupText.tradeKey(st.sector, e)),
                    caption: String(format: "You hold %.1f%% worth ", st.ownership) + cur.tidyShort(st.value),
                    amount: ask,
                    range: high > low ? low...high : nil,
                    step: max(1, (q.fairValue * 0.01).rounded()),
                    marks: [(q.fairValue, "Fair")],
                    currencyCode: e.homeCurrencyCode,
                    lines: [
                        .init(id: "fair", label: "Fair value", amount: q.fairValue, text: nil),
                        .init(id: "quote", label: "Buyer pays at the quote", amount: q.proceeds, text: nil),
                        .init(id: "against", label: "Against what you put in", amount: nil, text: (against >= 0 ? "+" : "\u{2212}") + cur.tidyShort(abs(against))),
                        .init(id: "after", label: "You hold after", amount: nil, text: q.closesStake ? "Nothing" : String(format: "%.1f%%", q.remainingPercent)),
                    ],
                    holdTitle: "Hold to sell",
                    doneTitle: "Sold",
                    tone: .danger,
                    phase: $phase,
                    onHold: {
                        let out = run(st, multiplier: price / max(1, q.proceeds))
                        reply = out
                        switch out {
                        case .sold(let v): return .filled("Sold for \(cur.tidyShort(v)).")
                        case .counter: return .refused("The buyer offers less.")
                        case .declined(let why), .unavailable(let why): return .refused(why)
                        }
                    },
                    onFilled: { (words: String) in
                        store.show(words, tone: "good")
                        dismiss()
                    }
                ) {
                    MBSegmented(selection: $fraction, items: [0.25, 0.5, 0.75, 1.0], title: { (f: Double) -> String in "\(Int(saturating: (f * 100).rounded()))%" }, style: .range, label: "How much")
                }
                Text("Shares sold early go for \(Int(saturating: ((1 - q.factor) * 100).rounded()))% under their fair value. A gain is taxed. A sale cannot be undone."
                     + (st.boardSeat && !q.keepsBoardSeat && !q.closesStake ? " Under 20% you lose the board seat." : ""))
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if case .counter(let c)? = reply {
                    counter(c, st, q, cur)
                }
            }
            .onChange(of: fraction) { _, _ in
                reply = nil
                chosen = nil
                phase = .idle
            }
        } else {
            MBEmptyState(drawing: .nothingYet, title: q.reason)
        }
    }

    private func counter(_ c: Double, _ st: Startups.Stake, _ q: VentureSale.Quote, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("The buyer offers this instead, the most they will pay this week.").mbText(.caption, color: MB.inkSoft)
            MBRollingFigure(value: c, currency: cur, role: .bigFigure, kind: .amount, start: .zero)
            Button("Take \(cur.tidyShort(c))") {
                phase = .working
                let out = run(st, multiplier: c / max(1, q.proceeds))
                if case .sold(let v) = out {
                    phase = .filled("Sold for \(cur.tidyShort(v)).")
                } else {
                    reply = out
                    phase = .refused("That sale could not be made.")
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .accessibilityIdentifier("ventures-take-counter")
        }
        .transition(.opacity)
    }

    private func run(_ st: Startups.Stake, multiplier m: Double) -> VentureSale.Outcome {
        let f: Double = fraction
        let id: Int = st.id
        return store.act { (e: inout GameEngine) -> VentureSale.Outcome in
            e.sellStartupStake(stakeID: id, fraction: f, askingMultiplier: m)
        } ?? .unavailable("That stake could not be sold.")
    }
}
