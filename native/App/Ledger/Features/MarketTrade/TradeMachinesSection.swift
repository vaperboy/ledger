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
            TradePanel(title: "Your machines and vehicles") {
                ForEach(summary.machines) { (m: MarketOwnedMachine) in
                    machineRow(m)
                    if m.id != summary.machines.last?.id { MBHairline() }
                }
            }
            .accessibilityIdentifier("trade-your-machines")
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
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(m.name).mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(TradeWords.age(m.ageYears)).mbText(.caption, color: MB.inkSoft)
            }
            Text(stateText(m)).mbText(.caption, color: m.state == .idle ? MB.caution : MB.inkSoft)
            WrapRow(spacing: MB.Space.s) {
                if m.state == .idle {
                    ForEach(m.attachTargets) { (t: MarketAttachTarget) in
                        Button("Put it to work in \(t.name)") { attach(m, t.id) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("trade-machine-attach-\(m.id)-\(t.id)")
                    }
                }
                if case .working = m.state {
                    Button("Take out of work") { detach(m) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("trade-machine-detach-\(m.id)")
                }
                if m.band != nil {
                    Button("Sell") { sell(m.ref) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("trade-machine-sell-\(m.id)")
                }
            }
            if let why = refusals[m.id] { Text(why).mbText(.caption, color: MB.caution) }
        }
        .padding(.vertical, MB.Space.xs)
    }

    private func attach(_ m: MarketOwnedMachine, _ companyID: Int) {
        let ref: AssetRef = m.ref
        refusals[m.id] = store.tradeAct("Put to work.", { (e: inout GameEngine) -> MarketActionResult in e.attachToBusiness(ref, companyID: companyID) })
    }

    private func detach(_ m: MarketOwnedMachine) {
        let ref: AssetRef = m.ref
        refusals[m.id] = store.tradeAct("Taken out of work.", { (e: inout GameEngine) -> MarketActionResult in e.detachFromBusiness(ref) })
    }
}
