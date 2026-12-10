import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct TradeMineView: View {
    var listSomething: () -> Void
    @Environment(GameStore.self) private var store
    @State private var refusals: [Int: String] = [:]

    var body: some View {
        let summary = store.summary("trade.mine") { TradeMineSummary.make($0) }
        MBScroll {
            Button("List something for sale") { listSomething() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("trade-new-listing")
            if let summary {
                listings(summary.listings)
                if !summary.deliveries.isEmpty { deliveries(summary.deliveries) }
                if !summary.leases.isEmpty { leases(summary.leases) }
            }
        }
        .accessibilityIdentifier("trade-mine")
    }

    @ViewBuilder private func listings(_ rows: [MarketListingRow]) -> some View {
        if rows.isEmpty {
            MBEmptyState.nothingYet(title: "You have nothing for sale. List stock, a machine, a building, a plot or a whole business.")
        } else {
            TradePanel(title: "For sale or rent by you") {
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
                    Text(TradeWords.title(of: row.kind) + (row.kind == .goods ? " \u{00B7} " + TradeWords.quantity(row.quantity, unit: row.unitName) : "")).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Text(row.kind == .buildingForRent ? store.short(row.unitPrice) + " a month" : store.short(row.unitPrice) + (row.kind == .goods ? " each" : "")).mbText(.rowFigure, color: MB.inkBright)
            }
            TradeBand(band: MarketReferenceBand(referencePrice: row.referencePrice, lowestPrice: row.lowestPrice, highestPrice: row.highestPrice, fromTrades: true), price: row.unitPrice)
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
        .accessibilityIdentifier("trade-mine-listing-\(row.id)")
    }

    private func deliveries(_ rows: [MarketDeliveryRow]) -> some View {
        TradePanel(title: "On the way to you") {
            ForEach(rows) { (d: MarketDeliveryRow) in
                TradeFigure(label: "\(d.quantity > 1 ? "\(d.quantity) \u{00D7} " : "")\(d.title) from \(store.engine?.marketCountryName(d.fromCountryCode) ?? d.fromCountryCode)",
                            value: d.daysLeft <= 1 ? "Tomorrow" : "\(d.daysLeft) days")
            }
        }
        .accessibilityIdentifier("trade-deliveries")
    }

    private func leases(_ rows: [MarketLeaseRow]) -> some View {
        TradePanel(title: "Leases") {
            ForEach(rows) { (l: MarketLeaseRow) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    TradeFigure(label: l.title, value: store.short(l.monthlyRent) + " a month")
                    Text((l.iAmTenant ? "You rent from " : "You let to ") + l.counterpartName + ". " + leaseState(l)).mbText(.caption, color: l.missedPayments > 0 ? MB.caution : MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    if !l.noticeGiven {
                        Button("Give notice") { giveNotice(l) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("trade-notice-\(l.id)")
                    }
                    if let why = refusals[-l.id] { Text(why).mbText(.caption, color: MB.caution) }
                }
            }
        }
    }

    private func leaseState(_ l: MarketLeaseRow) -> String {
        if l.noticeGiven, let ends = l.endsInDays { return "Notice given, ends in \(ends) days." }
        if l.missedPayments > 0 { return "\(l.missedPayments) missed \(l.missedPayments == 1 ? "payment" : "payments")." }
        return "Next rent in \(l.nextRentDueInDays) days. Term \(TradeWords.months(l.termMonths))."
    }

    private func renew(_ row: MarketListingRow) {
        let id: Int = row.id
        refusals[id] = store.tradeAct("Renewed.", { (e: inout GameEngine) -> MarketActionResult in e.renewMarketListing(id) })
    }

    private func withdraw(_ row: MarketListingRow) {
        let id: Int = row.id
        refusals[id] = store.tradeAct("Withdrawn.", { (e: inout GameEngine) -> MarketActionResult in e.withdrawMarketListing(id) })
    }

    private func giveNotice(_ lease: MarketLeaseRow) {
        let id: Int = lease.id
        refusals[-id] = store.tradeAct("Notice given.", { (e: inout GameEngine) -> MarketActionResult in e.giveMarketLeaseNotice(leaseID: id) })
    }
}
