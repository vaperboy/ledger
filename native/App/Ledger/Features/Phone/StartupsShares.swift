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

struct StartupSharesSection: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market = StartupMarketStore.shared
    var engine: GameEngine
    var onBrowse: () -> Void = {}

    private func summary() -> SharesSummary {
        let held: [CrowdHolding] = market.service.myHoldings()
        let rows: [SharesSummary.Holding] = held.compactMap { (h: CrowdHolding) -> SharesSummary.Holding? in
            guard let s = market.service.startup(h.startupID) else { return nil }
            let value: Double = s.status == .failed || s.status == .closed ? 0 : CrowdStartupRules.fairPrice(s, percent: h.percent)
            return SharesSummary.Holding(id: s.id, name: s.name, tradeKey: StartupText.tradeKey(s.trade, engine),
                                         detail: NumberStyle.home.percentPoints(h.percent) + " \u{00B7} " + StartupText.stageName(s), value: value, gain: value - h.paid)
        }
        return SharesSummary(holdings: rows)
    }

    var body: some View {
        let cur: Currency = engine.homeCurrency
        let data = summary()
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if data.holdings.isEmpty && market.busy {
                ForEach(0..<3, id: \.self) { (_: Int) in MBSkeletonCard(kind: .half) }
            } else if data.holdings.isEmpty {
                MBEmptyState(drawing: .emptyShares, title: "You hold no startup shares. Back one under Browse.", actionTitle: "Browse", action: onBrowse)
                    .mbCard()
                    .accessibilityIdentifier("empty-shares")
            }
            if !data.holdings.isEmpty {
                LazyVStack(spacing: MB.Space.m) {
                    ForEach(data.holdings) { (h: SharesSummary.Holding) in holdingCard(h, cur) }
                }
            }
        }
    }

    private func pill(_ gain: Double, _ cur: Currency) -> MBPill {
        MBPill(text: (gain >= 0 ? "+" : "\u{2212}") + cur.short(abs(gain)), direction: gain > 0 ? .up : gain < 0 ? .down : .flat)
    }

    private func holdingCard(_ h: SharesSummary.Holding, _ cur: Currency) -> some View {
        Button { store.push(.startup(h.id)) } label: {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: .file("trade." + h.tradeKey), size: .s44, label: h.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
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
}
