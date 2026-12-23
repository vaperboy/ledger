import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct InventorySectionSummary {
    struct Row: Identifiable {
        var id: String
        var title: String
        var detail: String
        var art: String
        var paidText: String
        var repairPriceText: String
        var repairWeeks: Int
        var repairGainText: String
        var repairPrice: Double
        var canRepair: Bool
    }

    var rows: [Row]

    static func make(engine e: GameEngine, companyID: Int, isDealer: Bool) -> InventorySectionSummary {
        let cur: Currency = e.homeCurrency
        func short(_ v: Double) -> String { cur.compact(v) }
        var rows: [Row] = []
        for i in e.inventoryItems where i.isFree {
            var offer: InventoryRepairOffer?
            if isDealer {
                guard e.inventoryStockProblem(itemID: i.id, companyID: companyID) == nil else { continue }
            } else {
                offer = e.inventoryRepairOffers(itemID: i.id).first { (o: InventoryRepairOffer) -> Bool in o.shopID == companyID }
                guard offer != nil else { continue }
            }
            rows.append(Row(id: i.id, title: i.title, detail: ListingFormat.condition(i.cond) + " \u{00B7} worth " + short(i.value),
                            art: ListingFormat.photo(i.family), paidText: short(i.paid), repairPriceText: offer.map { short($0.price) } ?? "",
                            repairWeeks: offer?.weeks ?? 0, repairGainText: offer.map { short($0.valueGain) } ?? "", repairPrice: offer?.price ?? 0,
                            canRepair: offer != nil))
        }
        return InventorySectionSummary(rows: rows)
    }
}

struct CompanyInventorySection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var tradeID: String
    @State private var pending: PendingAction? = nil

    private var isDealer: Bool { tradeID == UsedCarDealer.tradeID }

    var body: some View {
        let summary: InventorySectionSummary? = store.memo("inventory-section-\(companyID)-\(tradeID)") { (e: GameEngine) -> InventorySectionSummary in
            InventorySectionSummary.make(engine: e, companyID: companyID, isDealer: isDealer)
        }
        if let summary, !summary.rows.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(isDealer ? "From your inventory" : "Your inventory to repair").mbText(.overline, color: MB.inkSoft)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(summary.rows) { (r: InventorySectionSummary.Row) in
                        row(r).transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .animation(MBMotion.exit, value: summary.rows.map { (r: InventorySectionSummary.Row) -> String in r.id })
            }
            .mbConfirm($pending)
        }
    }

    private func row(_ r: InventorySectionSummary.Row) -> some View {
        MBRow(title: r.title, subtitle: r.detail, leading: {
            MBArt(.file(r.art), contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
        }, trailing: {
            if isDealer {
                Button("Stock it") { askStock(r) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
            } else if r.canRepair {
                Button("Repair \(r.repairPriceText)") { askRepair(r) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
            }
        })
    }

    private func askStock(_ r: InventorySectionSummary.Row) {
        let itemID: String = r.id, cid: Int = companyID, title: String = r.title
        pending = PendingAction(title: "Stock in the dealership", message: "The company buys \(title) from you for \(r.paidText) and sells it to customers.", button: "Stock it") {
            let res: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.stockInventoryItem(itemID: itemID, companyID: cid) }
            if let why = res?.reason {
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                store.show("\(title) is in the showroom.", tone: "good")
            }
        }
    }

    private func askRepair(_ r: InventorySectionSummary.Row) {
        let itemID: String = r.id, cid: Int = companyID, title: String = r.title
        pending = PendingAction(title: "Repair here", message: "Ready in \(Figures.counted(r.repairWeeks, "week", "weeks")). It should be worth about \(r.repairGainText) more.", button: "Repair", amount: r.repairPrice) {
            let res: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.startInventoryRepair(itemID: itemID, shopID: cid) }
            if let why = res?.reason {
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                store.show("\(title) is being repaired.", tone: "good")
            }
        }
    }
}
