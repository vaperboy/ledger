import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct EntityMoneySummary: ScreenSummary {
    struct LastPayout: Equatable, Sendable {
        var week: Int
        var paid: Double
        var profit: Double
    }

    struct DividendLine: Identifiable, Equatable, Sendable {
        var id: Int { companyID }
        var companyID: Int
        var name: String
        var policy: String
        var policyName: String
        var last: LastPayout?
        var lastText: String
        var table: MBBoardTableSummary
        var split: MBDividendSplit?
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
            let holders = e.owners(companyID: c.id)
            var seats = [MBBoardSeat(id: "you", name: "You", title: "You", percent: c.ownership, face: nil, isYou: true, isChair: false, isOpen: false, vote: .none, mood: nil)]
            for h in holders.sorted(by: { $0.pct > $1.pct }) {
                seats.append(MBBoardSeat(id: h.name, name: h.name, title: "Co-owner", percent: h.pct, face: nil, isYou: false, isChair: false, isOpen: false, vote: .none, mood: h.mood / 100))
            }
            let d = e.lastDividendDecision(companyID: c.id)
            let last = d.map { LastPayout(week: $0.week, paid: $0.paid, profit: $0.profit) }
            var split: MBDividendSplit?
            if let last, last.paid > 0 {
                var shares: [String: Double] = [:]
                for seat in seats { shares[seat.id] = last.paid * seat.percent / 100 }
                split = MBDividendSplit(total: last.paid, currencyCode: cur.country.currencyCode, shares: shares, week: last.week)
            }
            let policy = e.dividendPolicy(companyID: c.id)
            let lastText: String
            if let last {
                lastText = (last.paid > 0 ? "Last payout \(cur.short(last.paid).tidyMoney)" : "Last quarter skipped") + " on profit \(cur.short(last.profit).tidyMoney)"
            } else {
                lastText = "No dividend paid yet"
            }
            lines.append(DividendLine(companyID: c.id, name: c.name, policy: policy, policyName: Shareholders.policyNames[policy] ?? policy, last: last, lastText: lastText, table: MBBoardTableSummary(seats: seats, yesPercent: 0, showsTally: false, seal: nil, dividend: nil, spoken: "Owners of \(c.name), you hold \(Int(c.ownership.rounded())) percent"), split: split))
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
        let items = [
            MBGridItem(id: "profit", span: .half, kind: .half, priority: 0),
            MBGridItem(id: "revenue", span: .half, kind: .half, priority: 1),
            MBGridItem(id: "month", span: .half, kind: .half, priority: 2)
        ]
        let cur = engine.homeCurrency
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Profit and loss").mbText(.cardTitle, color: MB.ink)
            MBCardGrid(items: items) { (item: MBGridItem) in
                switch item.id {
                case "profit": tile("Profit", s.profit, cur, change: true)
                case "revenue": tile("Revenue", s.revenue, cur, change: false)
                default: tile("This month", s.month, cur, change: true)
                }
            }
            Text("Every cost and every sale goes through your own account. There is no separate company money.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.l)
        .mbCard()
    }

    private func tile(_ label: String, _ amount: Double, _ cur: Currency, change: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            MBMoney(amount: amount, currency: cur, role: .rowFigure, kind: change ? .change : .amount)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.m)
        .mbWell()
    }
}

private struct DividendCard: View {
    var line: EntityMoneySummary.DividendLine
    var openPolicy: () -> Void
    @State private var dividend: MBDividendSplit?
    @Namespace private var ns

    private var table: MBBoardTableSummary {
        var t = line.table
        t.dividend = dividend
        return t
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Dividends \u{00B7} \(line.name)").mbText(.cardTitle, color: MB.ink)
            MBBoardTable(summary: table, namespace: ns)
            Button(action: openPolicy) {
                MBRow(title: "Policy", chevron: true) {
                    Text(line.policyName).mbText(.rowFigure, color: MB.inkBright)
                }
            }
            .buttonStyle(.plain)
            HStack {
                Text(line.lastText).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                Spacer(minLength: MB.Space.s)
                if let split = line.split {
                    Button("Play again") {
                        dividend = nil
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 16_000_000)
                            dividend = split
                        }
                    }
                    .buttonStyle(MBQuietButtonStyle())
                }
            }
        }
        .padding(MB.Space.l)
        .mbCard()
        .onAppear {
            guard let split = line.split else { return }
            let key = "dividend.\(line.companyID)"
            guard EmpireSeenStore.lastSeen(key) < split.week else { return }
            dividend = split
            EmpireSeenStore.markSeen(key, split.week)
        }
    }
}

struct DividendPolicySheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    @State private var proposal: BoardProposal?
    @State private var chosen: String = "none"

    var body: some View {
        let payout: Double = Shareholders.payout[chosen] ?? 0
        ZStack {
            if let proposal {
                BoardProposalSheet(proposal: proposal, onDone: { withAnimation(MBMotion.enter) { self.proposal = nil } })
                    .transition(.asymmetric(insertion: .offset(x: 12).combined(with: .opacity), removal: .opacity))
            } else {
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
                        MBRingGauge(value: payout, label: "Paid out", tone: .brass, size: .s64, centreText: "\(Int((payout * 100).rounded()))%")
                    }
                    Text(blurb(chosen)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .transition(.asymmetric(insertion: .offset(x: -12).combined(with: .opacity), removal: .opacity))
            }
        }
        .animation(MBMotion.enter, value: proposal == nil)
        .onAppear { chosen = store.engine?.dividendPolicy(companyID: companyID) ?? "none" }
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
            withAnimation(MBMotion.enter) {
                proposal = BoardProposal(companyID: id, boardName: board.name, change: .policy(p), title: "Dividend policy: \(name.lowercased())", effect: blurb(p))
            }
            return
        }
        MBHaptics.play(.select)
        withAnimation(MBMotion.gauge) { chosen = p }
        store.settle(store.act { $0.setDividendPolicy(companyID: id, policy: p) }, "Dividend policy: \(name).", same: "That is already the dividend policy.", tone: "good")
    }
}
