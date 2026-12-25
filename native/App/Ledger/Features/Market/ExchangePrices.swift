import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

private func priceDirection(_ d: EnergyMarket.Direction) -> MBPill.Direction {
    switch d {
    case .up: return .up
    case .down: return .down
    case .flat: return .flat
    }
}

private func priceTone(_ d: EnergyMarket.Direction) -> MBSparkline.Tone {
    switch d {
    case .up: return .gain
    case .down: return .loss
    case .flat: return .neutral
    }
}

struct PriceBoardSummary: ScreenSummary {
    var snapshot: EnergyMarket.Snapshot
    var rows: [EnergyMarket.PriceRow]
    var histories: [String: [Double]]
    var exchangeIDs: Set<String>

    static func make(_ e: GameEngine) -> PriceBoardSummary {
        let rows: [EnergyMarket.PriceRow] = EnergyMarket.worldPrices(e.state).filter { (r: EnergyMarket.PriceRow) -> Bool in r.id != "power" }
        let x: JSONValue = (e.state.rest["emkt"] ?? .object([:]))["x"]
        var histories: [String: [Double]] = [:]
        for r in rows { histories[r.id] = Array(x[r.id].array.map { (v: JSONValue) -> Double in v.double }.suffix(26)) }
        let ids: Set<String> = Set(e.exchangeMarket.map { (r: ExchangeRow) -> String in r.id })
        return PriceBoardSummary(snapshot: EnergyMarket.snapshot(e.state), rows: rows, histories: histories, exchangeIDs: ids)
    }
}

struct ExchangePriceBoard: View {
    @Environment(GameStore.self) var store
    var open: (MarketRoute) -> Void = { _ in }

    var body: some View {
        if let s = store.summary("market.prices", { (e: GameEngine) -> PriceBoardSummary in PriceBoardSummary.make(e) }) {
            MBScroll {
                energy(s.snapshot)
                if s.rows.isEmpty {
                    MBEmptyState.nothingYet(title: "Raw material prices show after the first week.")
                } else {
                    InvestSection(title: "Raw materials", trailing: { Text("against 12 weeks ago").mbText(.caption, color: MB.inkSoft) }) {
                        MBRowStack {
                            ForEach(s.rows) { (r: EnergyMarket.PriceRow) in
                                row(r, s)
                            }
                        }
                    }
                }
            }
            .accessibilityIdentifier("exchange-price-board")
        }
    }

    private func energy(_ snap: EnergyMarket.Snapshot) -> some View {
        let percent: Int = Int((snap.priceIndex * 100).rounded())
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: min(1, snap.priceIndex / 2), label: "Electricity price", tone: snap.priceIndex > 1.15 ? .caution : .brass, size: .s64, centre: "\(Figures.percentPoints(Double(percent), decimals: 0))")
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("of normal").mbText(.caption, color: MB.inkSoft)
                    Text("Demand \(snap.demandWord.lowercased()), supply \(snap.supplyWord.lowercased())").mbText(.caption, color: MB.inkSoft)
                    HStack(spacing: MB.Space.s) {
                        MBPill(text: Figures.percentChange(snap.change, decimals: 0), direction: priceDirection(snap.direction))
                        Text("in 12 weeks").mbText(.caption, color: MB.inkSoft)
                    }
                }
                Spacer(minLength: 0)
            }
            Text(snap.summary).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exchange-energy-row")
    }

    private func row(_ r: EnergyMarket.PriceRow, _ s: PriceBoardSummary) -> some View {
        let target: String = "com:" + r.id
        let history: [Double] = s.histories[r.id] ?? []
        let tappable: Bool = s.exchangeIDs.contains(target)
        return Button {
            guard tappable else { return }
            MBHaptics.play(.tick)
            open(.stock(target))
        } label: {
            MBRow(title: r.name, leading: { MarketCodeText(code: MarketCode.of(r.name)) }, trailing: {
                HStack(spacing: MB.Space.s) {
                    if history.count >= 2 {
                        MBSparkline(points: history, tone: priceTone(r.direction)).frame(width: MarketMetrics.spark.width, height: MarketMetrics.spark.height)
                    }
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        MBRollingFigure(value: r.index * 100, format: { (v: Double) -> String in Figures.percentPoints(v, decimals: 0) }).mbText(.rowFigure)
                        MBPill(text: Figures.percentChange(r.change, decimals: 0), direction: priceDirection(r.direction))
                    }
                }
            })
            .frame(minHeight: MarketMetrics.row)
        }
        .buttonStyle(MBRowButtonStyle())
    }
}
