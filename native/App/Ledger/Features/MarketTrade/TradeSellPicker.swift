import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct TradeSellPicker: View {
    var choose: (TradeSellTarget) -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let summary = store.summary("trade.sell") { TradeSellSummary.make($0) }
        if let summary {
            let empty: Bool = summary.goods.isEmpty && summary.machines.isEmpty && summary.properties.isEmpty && summary.businesses.isEmpty
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if empty { MBEmptyState.nothingYet(title: "You have nothing to sell yet. Stock, machines, buildings, plots and businesses show up here.") }
                if !summary.goods.isEmpty {
                    TradePanel(title: "Goods from your stock") {
                        ForEach(summary.goods) { (g: MarketSellableGood) in
                            pickRow(title: g.name, detail: "\(TradeWords.quantity(g.quantity, unit: g.unitName)) in \(store.engine?.marketCountryName(g.countryCode) ?? g.countryCode)", block: g.block, id: "good-" + g.id) { choose(.good(g.id)) }
                        }
                    }
                }
                if !summary.machines.isEmpty {
                    TradePanel(title: "Machines and vehicles") {
                        ForEach(summary.machines) { (m: MarketOwnedMachine) in
                            pickRow(title: m.name, detail: TradeWords.age(m.ageYears), block: m.block ?? (m.band == nil ? "It cannot be priced." : nil), id: "machine-\(m.id)") { choose(.machine(m.ref)) }
                        }
                    }
                }
                if !summary.properties.isEmpty {
                    TradePanel(title: "Buildings and plots") {
                        ForEach(summary.properties) { (p: MarketSellableProperty) in
                            pickRow(title: p.title + (p.isPlot ? "" : ", to sell"), detail: p.usage, block: p.saleBlock, id: "sale-\(p.id)") { choose(.property(p.ref, rent: false)) }
                            if p.rentBand != nil {
                                pickRow(title: p.title + ", to rent out", detail: p.usage, block: p.rentBlock, id: "rent-\(p.id)") { choose(.property(p.ref, rent: true)) }
                            }
                        }
                    }
                }
                if !summary.businesses.isEmpty {
                    TradePanel(title: "Whole businesses") {
                        ForEach(summary.businesses) { (b: MarketSellableBusiness) in
                            pickRow(title: b.name, detail: "\(b.machineCount) machines, \(b.staffCount) staff", block: b.block, id: "business-\(b.id)") { choose(.business(b.companyID)) }
                        }
                    }
                }
            }
        }
    }

    private func pickRow(title: String, detail: String, block: String?, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                MBRow(title: title, subtitle: detail, chevron: block == nil)
                if let block { Text(block).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(block != nil)
        .accessibilityIdentifier("trade-pick-" + id)
    }
}
