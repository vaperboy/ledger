import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct TradeMineView: View {
    var listSomething: () -> Void
    @Environment(GameStore.self) private var store
    @State private var refusals: [Int: String] = [:]

    @ViewBuilder var body: some View {
        let summary = store.summary("trade.mine") { TradeMineSummary.make($0) }
        Button("List something for sale") { listSomething() }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("trade-new-listing")
        if let summary {
            listings(summary.listings)
            if !summary.deliveries.isEmpty { deliveries(summary.deliveries) }
        }
    }

    @ViewBuilder private func listings(_ rows: [MarketListingRow]) -> some View {
        if rows.isEmpty {
            MBEmptyState.nothingYet(title: "You have nothing for sale. List stock, a machine, a building, a plot or a whole business.")
        } else {
            TradePanel(title: "For sale by you") {
                ForEach(rows) { (row: MarketListingRow) in
                    listingRow(row)
                    if row.id != rows.last?.id { MBHairline() }
                }
            }
        }
    }

    private func listingRow(_ row: MarketListingRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(row.title).mbText(.name)
                    Text(TradeWords.title(of: row.kind) + (row.kind == .goods ? " \u{00B7} " + TradeWords.quantity(row.quantity, unit: row.unitName) : "") + (row.sharePercent.map { (p: Int) -> String in " \u{00B7} " + TradeWords.share(p) } ?? "")).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Text(store.unitPrice(row.unitPrice) + (row.kind == .goods ? " each" : "")).mbText(.rowFigure, color: MB.inkBright)
            }
            if row.kind == .goods { TradeBand(band: row.band, price: row.unitPrice) } else { TradeFairness(row: row) }
            Text(TradeWords.daysLeft(row.daysLeft)).mbText(.caption, color: row.daysLeft <= 5 ? MB.caution : MB.inkSoft)
            HStack(spacing: MB.Space.s) {
                Button("Renew") { renew(row) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("trade-renew-\(row.id)")
                Button("Withdraw") { withdraw(row) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("trade-withdraw-\(row.id)")
            }
            if let why = refusals[row.id] { Text(why).mbText(.caption, color: MB.caution) }
        }
        .padding(.vertical, MB.Space.xs)
    }

    private func deliveries(_ rows: [MarketDeliveryRow]) -> some View {
        TradePanel(title: "On the way to you") {
            ForEach(rows) { (d: MarketDeliveryRow) in
                TradeFigure(label: "\(d.quantity > 1 ? "\(d.quantity) \u{00D7} " : "")\(d.title) from \(store.engine?.marketCountryName(d.fromCountryCode) ?? d.fromCountryCode)",
                            value: d.daysLeft <= 1 ? "Tomorrow" : "\(d.daysLeft) days")
            }
        }
    }

    private func renew(_ row: MarketListingRow) {
        let id: Int = row.id
        Task { refusals[id] = await store.tradeActOnline("Renewed.", { await PlayerMarketGateway.shared.renew(store: store, listingID: id) }) }
    }

    private func withdraw(_ row: MarketListingRow) {
        let id: Int = row.id
        Task { refusals[id] = await store.tradeActOnline("Withdrawn.", { await PlayerMarketGateway.shared.withdraw(store: store, listingID: id) }) }
    }
}
