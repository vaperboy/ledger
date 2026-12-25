import SwiftUI
import GameCore
import Finance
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
            MBCardSection("Machines and vehicles") {
                MBRowStack {
                    ForEach(summary.machines) { (m: MarketOwnedMachine) in machineRow(m) }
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
                MBRow(title: m.name, subtitle: TradeWords.age(m.ageYears) + " \u{00B7} " + stateText(m), chevron: m.band != nil, leading: { MarketThumb(source: store.engine.flatMap { MarketPictures.ownedMachine(m, $0) }, icon: .wrench) })
                    .leadingPicture()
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
            }
            if let why = refusals[m.id] { Text(why).mbText(.caption, color: MB.caution) }
        }
    }

    private func attach(_ m: MarketOwnedMachine, _ companyID: Int) {
        let ref: AssetRef = m.ref
        refusals[m.id] = store.tradeAct("Put to work.", { (e: inout GameEngine) -> MarketActionResult in e.attachToBusiness(ref, companyID: companyID) })
    }
}

struct TradeLeasedMachine: Equatable, Identifiable, Sendable {
    var ref: AssetRef
    var name: String
    var monthly: Double
    var weeksLeft: Int
    var buyout: Double
    var returnFee: Double
    var id: Int { ref.id }
}

struct TradeLeasedMachinesSummary: ScreenSummary {
    var machines: [TradeLeasedMachine] = []

    static func make(_ e: GameEngine) -> TradeLeasedMachinesSummary {
        TradeLeasedMachinesSummary(machines: MachineLeases.leased(e.state).map { (r: HoldingRecord) -> TradeLeasedMachine in
            TradeLeasedMachine(ref: r.ref, name: r.leaseName, monthly: r.leaseMonthly, weeksLeft: max(0, r.leaseEndWeek - e.state.week),
                               buyout: MachineLeases.buyoutPrice(of: r), returnFee: MachineLeases.earlyReturnFee(of: r))
        })
    }
}

struct TradeLeasedMachinesSection: View {
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction? = nil
    @State private var refusals: [Int: String] = [:]

    var body: some View {
        let summary = store.summary("trade.leased") { TradeLeasedMachinesSummary.make($0) }
        if let summary, !summary.machines.isEmpty {
            MBCardSection("Machines you lease") {
                MBRowStack {
                    ForEach(summary.machines) { (m: TradeLeasedMachine) in leaseRow(m) }
                }
            }
            .mbConfirm($pending)
        }
    }

    private func leaseRow(_ m: TradeLeasedMachine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: m.name, subtitle: store.unitPrice(m.monthly) + " a month, " + HireWords.weeksText(m.weeksLeft) + " left", leading: { MBIconWell(icon: .wrench) })
            WrapRow(spacing: MB.Space.s) {
                Button("Buy it out \u{00B7} " + store.unitPrice(m.buyout)) { confirmBuyOut(m) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("trade-lease-buyout-\(m.id)")
                Button("Give it back \u{00B7} " + store.unitPrice(m.returnFee)) { confirmGiveBack(m) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("trade-lease-return-\(m.id)")
            }
            if let why = refusals[m.id] { Text(why).mbText(.caption, color: MB.caution) }
        }
    }

    private func confirmBuyOut(_ m: TradeLeasedMachine) {
        pending = PendingAction(title: "Buy out \(m.name)?", message: "You pay " + store.unitPrice(m.buyout) + " and the machine is yours. No more monthly fee.",
                                button: "Buy it out", alwaysAsk: true) {
            finish(m, store.act { (e: inout GameEngine) -> Bool in e.buyOutLeasedMachine(m.ref) })
        }
    }

    private func confirmGiveBack(_ m: TradeLeasedMachine) {
        pending = PendingAction(title: "Give back \(m.name)?", message: "You pay " + store.unitPrice(m.returnFee) + " to end the lease early and the machine leaves you.",
                                button: "Give it back", destructive: true, alwaysAsk: true) {
            finish(m, store.act { (e: inout GameEngine) -> Bool in e.giveBackLeasedMachine(m.ref) })
        }
    }

    private func finish(_ m: TradeLeasedMachine, _ done: Bool?) {
        if done == true {
            refusals[m.id] = nil
            MBHaptics.play(.outcomeGood)
        } else {
            refusals[m.id] = "You do not have the cash for this."
            MBHaptics.play(.refuse)
        }
    }
}
