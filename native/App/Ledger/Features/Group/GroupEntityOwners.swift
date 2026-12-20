import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct EntityOwnersSummary: ScreenSummary {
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

    var dividends: [DividendLine]

    static func make(_ e: GameEngine, entity: GroupEntity) -> EntityOwnersSummary {
        var lines: [DividendLine] = []
        let live = entity.members.compactMap { (id: Int) -> Company? in e.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
        for c in live {
            if e.isListed(companyID: c.id) || Shareholders.outside(c) <= 0 { continue }
            let cur = e.currency(for: c)
            let last = e.lastDividendDecision(companyID: c.id)
            let paid: Double = last?.paid ?? 0
            func payout(_ percent: Double) -> String? { paid > 0 ? cur.compact(paid * percent / 100) : nil }
            var owners = [Owner(id: "you", name: "You", percent: c.ownership, payoutText: payout(c.ownership))]
            for h in e.owners(companyID: c.id).sorted(by: { $0.pct > $1.pct }) {
                owners.append(Owner(id: h.name, name: h.name, percent: h.pct, payoutText: payout(h.pct)))
            }
            let policy = e.dividendPolicy(companyID: c.id)
            let lastText: String
            if let last {
                lastText = (last.paid > 0 ? "Last payout \(cur.compact(last.paid))" : "Last quarter skipped") + " on profit \(cur.compact(last.profit))"
            } else {
                lastText = "No dividend paid yet"
            }
            lines.append(DividendLine(companyID: c.id, name: c.name, policyName: Shareholders.policyNames[policy] ?? policy, lastText: lastText, owners: owners))
        }
        return EntityOwnersSummary(dividends: lines)
    }
}

struct GroupEntityOwners: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var entity: GroupEntity
    @State private var policyFor: PolicyTarget?

    private struct PolicyTarget: Identifiable { var id: Int }

    var body: some View {
        let key = "entityOwners.\(entity.id)"
        let s = store.summary(key) { EntityOwnersSummary.make($0, entity: entity) } ?? EntityOwnersSummary.make(engine, entity: entity)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            ForEach(s.dividends) { line in
                OwnersCard(line: line) { policyFor = PolicyTarget(id: line.companyID) }
            }
        }
        .mbSheet(item: $policyFor) { (t: PolicyTarget) in DividendPolicySheet(companyID: t.id).environment(store) }
    }
}

private struct OwnersCard: View {
    var line: EntityOwnersSummary.DividendLine
    var openPolicy: () -> Void

    private var parts: [MBShareBar.Part] {
        line.owners.enumerated().map { (n: Int, o: EntityOwnersSummary.Owner) -> MBShareBar.Part in
            MBShareBar.Part(id: o.id, name: o.name, percent: o.percent, color: MBShareBar.palette[n % MBShareBar.palette.count])
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Owners \u{00B7} \(line.name)").mbText(.cardTitle, color: MB.ink)
            MBShareBar(parts: parts)
            VStack(spacing: 0) {
                ForEach(Array(line.owners.enumerated()), id: \.element.id) { (n: Int, o: EntityOwnersSummary.Owner) in
                    if n > 0 { MBHairline() }
                    MBRow(title: o.name, subtitle: "\(Figures.percentPoints(o.percent, decimals: 0))", leading: {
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
