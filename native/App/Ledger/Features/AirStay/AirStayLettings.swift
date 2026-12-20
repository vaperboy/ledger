import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct AirStayLettingsSummary: ScreenSummary {
    var places: [PlaceLettable] = []
    var listings: [MarketListingRow] = []
    var leases: [MarketLeaseRow] = []

    static func make(_ e: GameEngine) -> AirStayLettingsSummary {
        AirStayLettingsSummary(places: e.placeLettables(), listings: e.myPlaceListings(), leases: e.marketLeases())
    }
}

struct AirStayLettingsPage: View {
    @Environment(GameStore.self) private var store
    @State private var letting: LettingPick?
    @State private var refusals: [Int: String] = [:]

    private struct LettingPick: Identifiable, Equatable { let id: Int; let ref: AssetRef }

    var body: some View {
        let summary = store.summary("stay.lettings") { AirStayLettingsSummary.make($0) }
        MBScroll {
            if let summary {
                if summary.places.isEmpty && summary.listings.isEmpty && summary.leases.isEmpty {
                    MBEmptyState.nothingYet(title: "You own no building to let out yet.")
                } else {
                    if !summary.places.isEmpty { places(summary.places) }
                    if !summary.listings.isEmpty { listings(summary.listings) }
                    if !summary.leases.isEmpty { leases(summary.leases) }
                }
            }
        }
        .accessibilityIdentifier("stay-lettings")
        .mbSheet(item: $letting, title: { (_: LettingPick) -> String in "Let out a place" }, detent: .full) { (pick: LettingPick) in
            TradeListingEditor(target: .place(pick.ref), listed: {})
        }
    }

    private func places(_ rows: [PlaceLettable]) -> some View {
        TradePanel(title: "Places you can let out") {
            ForEach(rows) { (p: PlaceLettable) in
                Button { letting = LettingPick(id: p.id, ref: p.ref) } label: {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        MBRow(title: p.title, subtitle: p.usage, chevron: p.block == nil)
                        if let block = p.block { Text(block).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .buttonStyle(MBRowButtonStyle())
                .disabled(p.block != nil)
                .accessibilityIdentifier("stay-let-\(p.id)")
            }
        }
    }

    private func listings(_ rows: [MarketListingRow]) -> some View {
        TradePanel(title: "Waiting for a guest") {
            ForEach(rows) { (row: MarketListingRow) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    TradeFigure(label: row.title, value: store.unitPrice(row.unitPrice) + " a month")
                    Text(TradeWords.daysLeft(row.daysLeft)).mbText(.caption, color: row.daysLeft <= 5 ? MB.caution : MB.inkSoft)
                    HStack(spacing: MB.Space.s) {
                        Button("Renew") { renew(row) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("stay-renew-\(row.id)")
                        Button("Withdraw") { withdraw(row) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("stay-withdraw-\(row.id)")
                    }
                    if let why = refusals[row.id] { Text(why).mbText(.caption, color: MB.caution) }
                }
            }
        }
    }

    private func leases(_ rows: [MarketLeaseRow]) -> some View {
        TradePanel(title: "Lettings") {
            ForEach(rows) { (l: MarketLeaseRow) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    TradeFigure(label: l.title, value: store.unitPrice(l.monthlyRent) + " a month")
                    Text((l.iAmTenant ? "You rent from " : "You let to ") + (l.counterpartKind == .government ? "the government" : l.counterpartName) + ". " + state(l))
                        .mbText(.caption, color: l.missedPayments > 0 ? MB.caution : MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    if !l.noticeGiven {
                        Button("Give notice") { giveNotice(l) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("stay-notice-\(l.id)")
                    }
                    if let why = refusals[-l.id] { Text(why).mbText(.caption, color: MB.caution) }
                }
            }
        }
    }

    private func state(_ l: MarketLeaseRow) -> String {
        if l.noticeGiven, let ends = l.endsInDays { return "Notice given, ends in \(ends) days." }
        if l.missedPayments > 0 { return "\(l.missedPayments) missed \(l.missedPayments == 1 ? "payment" : "payments")." }
        return "Next rent in \(l.nextRentDueInDays) days. Term \(TradeWords.months(l.termMonths))."
    }

    private func renew(_ row: MarketListingRow) {
        let id: Int = row.id
        Task { refusals[id] = await store.tradeActOnline("Renewed.", { await PlayerMarketGateway.shared.renew(store: store, listingID: id) }) }
    }

    private func withdraw(_ row: MarketListingRow) {
        let id: Int = row.id
        Task { refusals[id] = await store.tradeActOnline("Withdrawn.", { await PlayerMarketGateway.shared.withdraw(store: store, listingID: id) }) }
    }

    private func giveNotice(_ lease: MarketLeaseRow) {
        let id: Int = lease.id
        refusals[-id] = store.tradeAct("Notice given.", { (e: inout GameEngine) -> MarketActionResult in e.giveMarketLeaseNotice(leaseID: id) })
    }
}
