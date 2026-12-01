import SwiftUI
import Charts
import GameCore
import Countries
import Events
import Simulation

struct CompanyOwnershipSection: View {
    @EnvironmentObject var store: GameStore
    var engine: GameEngine
    var company: Company
    @State private var pending: PendingAction?
    @State private var policyOpen = false

    private struct Piece: Identifiable {
        var id: String
        var pct: Double
        var tint: Color
    }

    private var palette: [Color] { [Theme.slateBlue, Theme.gain, Theme.roseGold, Theme.goldLight, Theme.loss, Theme.ivoryMuted] }

    var body: some View {
        let cur = engine.currency(for: company)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            control
            owners(cur)
        }
        .mbConfirm($pending)
        .mbSheet(isPresented: $policyOpen, detent: .fit) { DividendPolicySheet(companyID: company.id).environmentObject(store) }
    }

    private func pieces(_ owners: [Shareholders.Holder]) -> [Piece] {
        var out: [Piece] = [Piece(id: "You", pct: company.ownership, tint: Theme.gold)]
        for (n, h) in owners.enumerated() { out.append(Piece(id: h.name, pct: h.pct, tint: palette[n % palette.count])) }
        return out
    }

    private var control: some View {
        let owners = engine.owners(companyID: company.id)
        let all: [Piece] = pieces(owners)
        let power = Shareholders.power(company)
        let seats: Int = owners.filter { $0.boardSeat }.count
        let cells: [StatStrip.Cell] = [
            StatStrip.Cell(label: "Your votes", value: String(format: "%.1f%%", company.ownership)),
            StatStrip.Cell(label: "Other owners", value: String(format: "%.1f%%", Shareholders.outside(company))),
            StatStrip.Cell(label: "Board seats held", value: "\(seats)")
        ]
        return Card(padding: Theme.Space.l, radius: Theme.Radius.hero) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(alignment: .firstTextBaseline) {
                    Text("You own").capsLabel()
                    Spacer(minLength: 8)
                    GlyphView(glyph: Glyph.group, size: 17, weight: 1.6)
                }
                Text("\(Int(saturating: company.ownership.rounded()))%").textStyle(.display, tint: Theme.ink)
                ownershipBar(all)
                Text(power.text).textStyle(.caption, tint: power.kind == .control ? Theme.warn : Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                StatStrip(cells: cells)
                if let t = engine.capTable(companyID: company.id) {
                    Text("\(t.total) shares in issue, \(t.you) of them yours.").textStyle(.caption, tint: Theme.inkFaint)
                }
            }
        }
    }

    private func ownershipBar(_ all: [Piece]) -> some View {
        let names: [String] = all.map { $0.id }
        let tints: [Color] = all.map { $0.tint }
        return Chart(all) { s in
            BarMark(x: .value("Share", s.pct), y: .value("Company", "Shares"), width: .ratio(1))
                .foregroundStyle(by: .value("Holder", s.id))
                .cornerRadius(2)
        }
        .chartForegroundStyleScale(domain: names, range: tints)
        .chartLegend(.hidden)
        .chartXScale(domain: 0...100)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 22)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
        .accessibilityLabel("Ownership: you \(Int(saturating: company.ownership.rounded())) percent")
    }

    @ViewBuilder private func owners(_ cur: Currency) -> some View {
        let list = engine.owners(companyID: company.id)
        let all: [Piece] = pieces(list)
        if list.isEmpty {
            Card(padding: Theme.Space.l, radius: Theme.Radius.row) {
                HStack(spacing: Theme.Space.m) {
                    IconCircle(glyph: Glyph.person, size: 38)
                    Text("You are the only owner.").textStyle(.body, tint: Theme.inkSoft)
                }
            }
        } else {
            ForEach(Array(list.enumerated()), id: \.element.id) { n, h in
                if n > 0 { Hairline() }
                holderCard(h, tint: all[n + 1].tint, cur: cur)
            }
        }
        dividendPolicy
    }

    private func holderCard(_ h: Shareholders.Holder, tint: Color, cur: Currency) -> some View {
        let id = company.id
        let held: Int = engine.capTable(companyID: company.id)?.holders.first { $0.name == h.name }?.shares ?? 0
        let sub: String = "\(Shareholders.profileNames[h.profile] ?? "") · mood: \(h.moodWord)" + (held > 0 ? " · \(held) shares" : "")
        let buyBack: Double? = engine.buyBackPrice(companyID: id, holder: h.name)
        return Card(padding: Theme.Space.m, radius: Theme.Radius.row) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(spacing: Theme.Space.m) {
                    IconCircle(glyph: Glyph.person, size: 38, tint: tint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(h.name).textStyle(.body, tint: Theme.ink, weight: .medium).lineLimit(2)
                        Text(sub).textStyle(.caption, tint: Theme.inkFaint).lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: Theme.Space.xxs) {
                        Text(String(format: "%.1f%%", h.pct)).textStyle(.headline, tint: Theme.ink, numeric: true)
                        if h.boardSeat { Chip(text: "Board seat", tint: Theme.gold) }
                    }
                }
                if let p = buyBack {
                    QuietButton(title: "Buy back for " + cur.tidyShort(p) + "…", fullWidth: true) {
                        pending = PendingAction(title: "Buy back \(h.name)'s \(String(format: "%.1f", h.pct))%?", message: "\(cur.tidyDisplay(p)) from your own cash. Their votes and dividends come back to you.", button: "Buy back", destructive: true) {
                            let ok = store.act { $0.buyBackStake(companyID: id, holder: h.name) } ?? false
                            if !ok { MBHaptics.play(.refuse) }
                            store.show(ok ? "You bought back \(h.name)'s stake for \(cur.tidyShort(p))." : "Not enough cash, or they will not sell now.", tone: ok ? "good" : "warn")
                        }
                    }
                }
            }
        }
    }

    private var dividendPolicy: some View {
        let chosen: String = engine.dividendPolicy(companyID: company.id)
        return SharpTable {
            SettingsTableRow(title: "Dividend policy", value: Shareholders.policyNames[chosen] ?? chosen, opens: .sheet) { policyOpen = true }
        }
    }
}
