import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct MarketTickerSummary: ScreenSummary {
    var items: [MBTickerItem]
    private var base: [MBTickerItem]

    init(items: [MBTickerItem]) {
        self.items = items
        self.base = items
    }

    static func make(_ e: GameEngine, exchangeOpen: Bool) -> MarketTickerSummary {
        var out: [MBTickerItem] = []
        let cur = e.homeCurrency
        if exchangeOpen {
            let rows = e.exchangeMarket
            if let w = rows.first(where: { $0.id == PublicExchange.worldIndex }) {
                out.append(MBTickerItem(id: w.id, label: "World Index, today", value: w.close, currency: cur, unit: "",
                                        decimals: MBMoneyFormat.priceDecimals(w.close, cur), change: w.change, headline: nil))
            }
            if let r = rows.filter({ $0.id != PublicExchange.worldIndex }).max(by: { abs($0.change) < abs($1.change) }) {
                out.append(MBTickerItem(id: r.id, label: r.name + ", today", value: r.close, currency: cur, unit: "",
                                        decimals: MBMoneyFormat.priceDecimals(r.close, cur), change: r.change, headline: nil))
            }
        }
        let snap = EnergyMarket.snapshot(e.state)
        out.append(MBTickerItem(id: "power", label: "Electricity index, week", value: snap.priceIndex * 100, currency: nil, unit: "",
                                decimals: 0, change: snap.weekChange, headline: nil))
        let goods = EnergyMarket.worldPrices(e.state).filter { $0.id != "power" }
            .sorted { abs($0.change) > abs($1.change) }.prefix(4)
        for row in goods {
            out.append(MBTickerItem(id: "com:" + row.id, label: row.name + " index, week", value: row.index * 100, currency: nil, unit: "",
                                    decimals: 0, change: row.weekChange, headline: nil))
        }
        if !exchangeOpen {
            for m in MarketData.movers(e).prefix(2) {
                out.append(MBTickerItem(id: "mover:" + m.id, label: m.title, value: m.points ? m.change : m.change * 100, currency: nil, unit: m.points ? " pts" : "%",
                                        decimals: 1, change: m.points ? m.change / 100 : m.change, headline: nil))
            }
        }
        return MarketTickerSummary(items: Array(out.prefix(10)))
    }

    func adding(_ headlines: [MBEvent]) -> MarketTickerSummary {
        let news = headlines.prefix(2).map { (ev: MBEvent) -> MBTickerItem in
            MBTickerItem(id: "news:" + ev.id, label: ev.title, value: 0, currency: nil, unit: "", decimals: 0, change: 0, headline: ev.title)
        }
        var out = self
        out.items = base + news
        return out
    }
}

struct MarketTickerBand: View, Equatable {
    var summary: MarketTickerSummary
    var onTap: (String) -> Void
    @Environment(\.mbPalette) private var palette

    static func == (l: MarketTickerBand, r: MarketTickerBand) -> Bool { l.summary == r.summary }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.xl) {
                ForEach(summary.items) { (item: MBTickerItem) in
                    Button {
                        MBHaptics.play(.tick)
                        onTap(item.id)
                    } label: { cell(item).frame(minHeight: MB.Space.touch).contentShape(Rectangle()).padding(.vertical, -MB.Space.s) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, MB.Space.page)
            .frame(minHeight: 32)
        }
        .scrollIndicators(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .background(palette.isPhone ? Color.clear : MB.chromeTop)
        .overlay(alignment: .top) { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
        .overlay(alignment: .bottom) { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
        .accessibilityLabel("Market ticker")
    }

    @ViewBuilder private func cell(_ item: MBTickerItem) -> some View {
        HStack(spacing: MB.Space.xs) {
            if let headline = item.headline {
                Circle().fill(MBInk(MB.info)).frame(width: 6, height: 6)
                Text(headline).mbText(.micro, color: MB.inkSoft).lineLimit(1)
            } else {
                Text(item.label).mbText(.micro, color: MB.inkSoft)
                MBRollingFigure(value: item.value, currency: item.currency, role: .smallFigure, kind: .amount,
                                unit: item.unit, decimals: item.decimals)
                MBPill(text: Figures.percentChange(abs(item.change) < 0.0005 ? 0 : item.change), direction: direction(item.change))
            }
        }
        .fixedSize()
    }

    private func direction(_ change: Double) -> MBPill.Direction {
        change > 0.0005 ? .up : change < -0.0005 ? .down : .flat
    }
}
