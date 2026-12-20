import SwiftUI
import GameCore
import Simulation

struct TradeMachinesSummary: ScreenSummary {
    var machines: [MarketOwnedMachine] = []

    static func make(_ e: GameEngine) -> TradeMachinesSummary { TradeMachinesSummary(machines: e.marketOwnedMachines()) }
}

struct TradeMachinesSection: View {
    var sell: (AssetRef) -> Void
    @Environment(GameStore.self) private var store
    @State private var refusals: [Int: String] = [:]

    var body: some View {
        let summary = store.summary("trade.machines") { TradeMachinesSummary.make($0) }
        if let summary, !summary.machines.isEmpty {
            TradePanel(title: "Machines and vehicles") {
                ForEach(summary.machines) { (m: MarketOwnedMachine) in
                    machineRow(m)
                    if m.id != summary.machines.last?.id { MBHairline() }
                }
            }
        }
    }

    private func stateText(_ m: MarketOwnedMachine) -> String {
        switch m.state {
        case .inTransit(let days): return TradeWords.arrival(days: days)
        case .idle: return "Idle, not working"
        case .working(_, let name): return "Working in \(name)"
        }
    }

    private func machineRow(_ m: MarketOwnedMachine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button { sell(m.ref) } label: {
                MBRow(title: m.name, subtitle: TradeWords.age(m.ageYears) + " \u{00B7} " + stateText(m), chevron: m.band != nil)
            }
            .buttonStyle(MBRowButtonStyle())
            .disabled(m.band == nil)
            .accessibilityIdentifier("trade-machine-sell-\(m.id)")
            if m.state == .idle && !m.attachTargets.isEmpty {
                WrapRow(spacing: MB.Space.s) {
                    ForEach(m.attachTargets) { (t: MarketAttachTarget) in
                        Button("Use in \(t.name)") { attach(m, t.id) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .lineLimit(1)
                            .accessibilityIdentifier("trade-machine-attach-\(m.id)-\(t.id)")
                    }
                }
                .padding(.horizontal, MB.Space.l)
            }
            if let why = refusals[m.id] { Text(why).mbText(.caption, color: MB.caution).padding(.horizontal, MB.Space.l) }
        }
    }

    private func attach(_ m: MarketOwnedMachine, _ companyID: Int) {
        let ref: AssetRef = m.ref
        refusals[m.id] = store.tradeAct("Put to work.", { (e: inout GameEngine) -> MarketActionResult in e.attachToBusiness(ref, companyID: companyID) })
    }
}
