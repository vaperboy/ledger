import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct EntityMoneySummary: ScreenSummary {
    struct Owner: Identifiable, Equatable, Sendable {
        var id: String
        var name: String
        var percent: Double
        var payoutText: String?
    }

    struct DividendLine: Identifiable, Equatable, Sendable {
        var id: Int { companyID }
        var companyID: Int
        var name: String
        var policyName: String
        var lastText: String
        var owners: [Owner]
    }

    var profit: Double
    var revenue: Double
    var month: Double
    var dividends: [DividendLine]

    static func make(_ e: GameEngine, entity: GroupEntity) -> EntityMoneySummary {
        var profit = 0.0
        var revenue = 0.0
        var month = 0.0
        var lines: [DividendLine] = []
        let live = entity.members.compactMap { (id: Int) -> Company? in e.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
        for c in live {
            let f = e.financeOverview(companyID: c.id)
            profit += f.yearProfit
            revenue += f.yearRevenue
            month += f.monthProfit
            if e.isListed(companyID: c.id) || Shareholders.outside(c) <= 0 { continue }
            let cur = e.currency(for: c)
            let last = e.lastDividendDecision(companyID: c.id)
            let paid: Double = last?.paid ?? 0
            func payout(_ percent: Double) -> String? { paid > 0 ? cur.short(paid * percent / 100) : nil }
            var owners = [Owner(id: "you", name: "You", percent: c.ownership, payoutText: payout(c.ownership))]
            for h in e.owners(companyID: c.id).sorted(by: { $0.pct > $1.pct }) {
                owners.append(Owner(id: h.name, name: h.name, percent: h.pct, payoutText: payout(h.pct)))
            }
            let policy = e.dividendPolicy(companyID: c.id)
            let lastText: String
            if let last {
                lastText = (last.paid > 0 ? "Last payout \(cur.short(last.paid))" : "Last quarter skipped") + " on profit \(cur.short(last.profit))"
            } else {
                lastText = "No dividend paid yet"
            }
            lines.append(DividendLine(companyID: c.id, name: c.name, policyName: Shareholders.policyNames[policy] ?? policy, lastText: lastText, owners: owners))
        }
        return EntityMoneySummary(profit: profit, revenue: revenue, month: month, dividends: lines)
    }
}

struct GroupEntityMoney: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var entity: GroupEntity
    @State private var policyFor: PolicyTarget?

    private struct PolicyTarget: Identifiable { var id: Int }

    var body: some View {
        let key = "entityMoney.\(entity.id)"
        let s = store.summary(key) { EntityMoneySummary.make($0, entity: entity) } ?? EntityMoneySummary.make(engine, entity: entity)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            profitCard(s)
            ForEach(s.dividends) { line in
                DividendCard(line: line) { policyFor = PolicyTarget(id: line.companyID) }
            }
        }
        .mbSheet(item: $policyFor) { (t: PolicyTarget) in DividendPolicySheet(companyID: t.id).environment(store) }
    }

    private func profitCard(_ s: EntityMoneySummary) -> some View {
        let cur = engine.homeCurrency
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Profit and loss").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBInfoButton(title: "Profit and loss", text: "Every cost and every sale goes through your own account. There is no separate company money.")
            }
            MBFigureGrid(items: [
                MBFigureItem(label: "Profit this year", value: cur.short(s.profit, signed: true), tint: s.profit >= 0 ? MB.gain : MB.loss),
                MBFigureItem(label: "Revenue this year", value: cur.short(s.revenue)),
                MBFigureItem(label: "Profit this month", value: cur.short(s.month, signed: true), tint: s.month >= 0 ? MB.gain : MB.loss),
            ], columns: 3)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

private struct DividendCard: View {
    var line: EntityMoneySummary.DividendLine
    var openPolicy: () -> Void

    private var parts: [MBShareBar.Part] {
        line.owners.enumerated().map { (n: Int, o: EntityMoneySummary.Owner) -> MBShareBar.Part in
            MBShareBar.Part(id: o.id, name: o.name, percent: o.percent, color: MBShareBar.palette[n % MBShareBar.palette.count])
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Owners \u{00B7} \(line.name)").mbText(.cardTitle, color: MB.ink)
            MBShareBar(parts: parts)
            VStack(spacing: 0) {
                ForEach(Array(line.owners.enumerated()), id: \.element.id) { (n: Int, o: EntityMoneySummary.Owner) in
                    if n > 0 { MBHairline() }
                    MBRow(title: o.name, subtitle: "\(Int(o.percent.rounded()))%", leading: {
                        Circle().fill(MBShareBar.palette[n % MBShareBar.palette.count]).frame(width: 10, height: 10)
                    }, trailing: {
                        if let text = o.payoutText { Text(text).mbText(.rowFigure, color: MB.gain) }
                    })
                }
            }
            Button(action: openPolicy) {
                MBRow(title: "Policy", chevron: true) {
                    Text(line.policyName).mbText(.rowFigure, color: MB.inkBright)
                }
            }
            .buttonStyle(.plain)
            Text(line.lastText).mbText(.caption, color: MB.inkSoft).lineLimit(2)
        }
        .padding(MB.Space.l)
        .mbCard()
    }
}

struct DividendPolicySheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    @State private var flow: JVCallFlow?
    @State private var chosen: String = "none"

    var body: some View {
        let payout: Double = Shareholders.payout[chosen] ?? 0
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let board = store.engine?.jvBoardCompany(companyID: companyID) {
                Text("\(board.name) has co-owners, so a new policy is a proposal the owners vote on.").mbText(.caption, color: MB.inkSoft)
            }
            HStack(alignment: .top, spacing: MB.Space.l) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: MB.Space.s) {
                    ForEach(Shareholders.policies, id: \.self) { (p: String) in
                        MBChip(title: Shareholders.policyNames[p] ?? p, isSelected: chosen == p) { pick(p) }
                    }
                }
                MBRingGauge(value: payout, label: "Paid out", tone: .brass, size: .s64, centre: "\(Int((payout * 100).rounded()))%")
            }
            Text(blurb(chosen)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { chosen = store.engine?.dividendPolicy(companyID: companyID) ?? "none" }
        .fullScreenCover(item: $flow) { (f: JVCallFlow) in JVCallTalkView(flow: f).mbUndocked() }
        .mbSheetTitle("Dividend policy")
    }

    private func blurb(_ p: String) -> String {
        switch p {
        case "none": return "Keep all profit in the company; no dividend."
        case "low": return "Once a quarter, a quarter of the quarter's profit goes to the owners."
        case "mid": return "Once a quarter, half of the quarter's profit goes to the owners."
        default: return "Once a quarter, most of the quarter's profit goes to the owners."
        }
    }

    private func pick(_ p: String) {
        let id: Int = companyID
        let name: String = Shareholders.policyNames[p] ?? p
        if let board = store.engine?.jvBoardCompany(companyID: id) {
            if p == store.engine?.dividendPolicy(companyID: id) { store.show("That is already the dividend policy."); return }
            flow = JVCallFlow(store: store, proposal: BoardProposal(companyID: id, boardName: board.name, change: .policy(p), title: "Dividend policy: \(name.lowercased())", effect: blurb(p)))
            return
        }
        MBHaptics.play(.select)
        withAnimation(MBMotion.gauge) { chosen = p }
        store.settle(store.act { $0.setDividendPolicy(companyID: id, policy: p) }, "Dividend policy: \(name).", same: "That is already the dividend policy.", tone: "good")
    }
}
