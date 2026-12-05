import SwiftUI
import GameCore
import Countries
import Simulation

struct CompanyTeam: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var hiring = false
    @State private var showPerks = false
    @State private var showLayoff = false
    @State private var managerOpen = false
    @State private var managerCands: [Int] = []

    var body: some View {
        let id = company.id
        let summary = store.summary("team.\(id)") { TeamWallSummary.make($0, companyID: id) } ?? nil
        let currency: Currency? = store.memo("team-currency.\(id)") { e in e.state.company(id).map { e.currency(for: $0) } } ?? nil
        VStack(spacing: MB.Space.gutter) {
            if let summary, let currency {
                if summary.headcount == 0 && summary.manager == nil {
                    MBEmptyState(drawing: .emptyTeam, title: "No staff yet. Hire people to cover the work.", actionTitle: "Hire", action: { hiring = true }, actionID: "team-hire-workers")
                        .mbCard()
                        .coachAnchor(.teamHire)
                        .accessibilityIdentifier("empty-team")
                } else {
                    TeamHeadline(summary: summary, currency: currency, onHire: { hiring = true })
                }
                if summary.headcount > 0 || summary.manager != nil {
                    TeamWall(summary: summary, onManager: { managerOpen = true })
                }
                Button { showPerks = true } label: {
                    MBRow(title: "Perks", subtitle: "Cars and benefits for every worker", chevron: true, leading: {
                        MBIconView(.gift, size: MB.Icon.m, color: MB.brass).frame(width: 36, height: 36).mbWell(radius: 18)
                    }, trailing: {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            Text(summary.perksOn == 0 ? "None" : "\(summary.perksOn) on").mbText(.caption)
                            if summary.perksOn > 0 { MBMoney(amount: summary.perksMonthly, currency: currency, role: .smallFigure, kind: .cost) }
                        }
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("team-perks")
                if summary.canLayOff {
                    Button { showLayoff = true } label: {
                        MBRow(title: "Lay off the weakest", subtitle: "Cuts the wage bill; severance is paid now", chevron: true, leading: {
                            MBIconView(.personMinus, size: MB.Icon.m, color: MB.loss).frame(width: 36, height: 36).mbWell(radius: 18)
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("team-layoff")
                }
            }
        }
        .navigationDestination(isPresented: $hiring) {
            HireWorkersView(companyID: id)
        }
        .mbSheet(isPresented: $showPerks, title: "Perks", detent: .fit) {
            CompanyPerksPopup(companyID: id, onClose: { showPerks = false })
        }
        .mbSheet(isPresented: $showLayoff, title: "Lay off", detent: .fit) {
            LayoffSheet(companyID: id, counts: summary?.layoffCounts ?? [], onClose: { showLayoff = false })
        }
        .mbSheet(item: Binding<WorkerPopupRef?>(get: { store.workerPopup }, set: { store.workerPopup = $0 }), title: { _ in "Worker" }, detent: .full) { w in
            WorkerProfileSheet(companyID: w.companyID, employeeID: w.id)
        }
        .mbSheet(isPresented: $managerOpen, title: "Manager", detent: .full) {
            ManagerSheet(companyID: id, candidates: $managerCands)
        }
    }
}

private struct TeamHeadline: View {
    var summary: TeamWallSummary
    var currency: Currency
    var onHire: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.l) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("\(summary.headcount)").mbText(.bigFigure).contentTransition(.numericText(value: Double(summary.headcount)))
                    Text(summary.headcount == 1 ? "person" : "people").mbText(.caption)
                }
                Rectangle().fill(MB.hair).frame(width: 1, height: 40)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    MBRollingFigure(value: summary.monthlyCost, currency: currency, role: .bigFigure, kind: .cost, feedback: false)
                    Text("a month").mbText(.caption)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(summary.headcount) \(summary.headcount == 1 ? "person" : "people"), \(Int(summary.monthlyCost.rounded())) a month")
            .accessibilityIdentifier("people-cost-card")
            if !summary.wagesLine.isEmpty { Text(summary.wagesLine).mbText(.caption) }
            Button("Hire", action: onHire)
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(summary.hireBlock != nil)
                .coachAnchor(.teamHire, enabled: summary.hireBlock == nil)
                .accessibilityIdentifier("team-hire-workers")
            if let block = summary.hireBlock {
                Text(block).mbText(.caption, color: MB.caution)
            } else if !summary.placesLine.isEmpty {
                Text(summary.placesLine).mbText(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
    }
}
