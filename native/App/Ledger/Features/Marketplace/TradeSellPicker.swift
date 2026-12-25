import SwiftUI
import Countries
import GameCore
import PlayerMarket
import Simulation

struct TradeSellPicker: View {
    var includeMachines = true
    var choose: (TradeSellTarget) -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let summary = store.summary("trade.sell") { TradeSellSummary.make($0) }
        if let summary {
            let empty: Bool = (summary.machines.isEmpty || !includeMachines) && summary.properties.isEmpty && summary.businesses.isEmpty
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if empty && includeMachines { MBEmptyState.nothingYet(title: "You have nothing to sell yet. Machines, buildings, plots and businesses show up here.") }
                if includeMachines && !summary.machines.isEmpty {
                    MBCardSection("Machines and vehicles") {
                        MBRowStack {
                            ForEach(summary.machines) { (m: MarketOwnedMachine) in
                                pickRow(title: m.name, detail: TradeWords.age(m.ageYears), photo: store.engine.flatMap { MarketPictures.ownedMachine(m, $0) }, icon: .wrench, block: m.block ?? (m.band == nil ? "It cannot be priced." : nil), id: "machine-\(m.id)") { choose(.machine(m.ref)) }
                            }
                        }
                    }
                }
                if !summary.properties.isEmpty {
                    MBCardSection("Buildings and plots") {
                        MBRowStack {
                            ForEach(summary.properties) { (p: MarketSellableProperty) in
                                pickRow(title: p.title + (p.isPlot ? "" : ", to sell"), detail: p.usage, photo: MarketPictures.property(p), icon: .building, block: p.saleBlock, id: "sale-\(p.id)") { choose(.property(p.ref)) }
                            }
                        }
                    }
                }
                if !summary.businesses.isEmpty {
                    MBCardSection("Whole businesses") {
                        MBRowStack {
                            ForEach(summary.businesses) { (b: MarketSellableBusiness) in
                                pickRow(title: b.name, detail: "\(Figures.counted(b.machineCount, "machine", "machines")), \(b.staffCount) staff", photo: MarketPictures.business(b.companyID), icon: .storefront, block: b.block, id: "business-\(b.id)") { choose(.business(b.companyID)) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func pickRow(title: String, detail: String, photo: ArtSource?, icon: MBIcon, block: String?, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                MBRow(title: title, subtitle: detail, chevron: block == nil, leading: { MarketThumb(source: photo, icon: icon) })
                    .leadingPicture()
                if let block { Text(block).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(block != nil)
        .accessibilityIdentifier("trade-pick-" + id)
    }
}

struct TradeSellPickerPage<Editor: View>: View {
    @ViewBuilder var editor: (TradeSellTarget) -> Editor
    @State private var chosen: TradeSellTarget?

    var body: some View {
        MBTaskPage(title: "What do you want to sell?", subtitle: "Marketplace") {
            TradeSellPicker(choose: { (t: TradeSellTarget) in chosen = t })
        }
        .navigationDestination(item: $chosen) { (t: TradeSellTarget) in editor(t) }
    }
}
