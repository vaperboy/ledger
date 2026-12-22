import SwiftUI
import GameCore
import Countries
import Simulation

struct ContractRowSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var title: String
    var line: String
    var left: String
    var isLate: Bool

    static func make(_ e: GameEngine, _ status: ContractStatus) -> ContractRowSummary {
        let cur: Currency = e.homeCurrency
        let kind: String = ContractAgreementSummary.kindTitle(status.subject, mortgage: status.financing == .bankMortgage)
        let line: String = status.state == .late
            ? "\(kind) \u{00B7} late, frozen"
            : "\(kind) \u{00B7} \(cur.amount(status.dailyPayment)) a day"
        return ContractRowSummary(id: status.id, title: status.title, line: line, left: cur.amount(status.remaining), isLate: status.state == .late)
    }
}

struct ContractListSummary: ScreenSummary {
    var rows: [ContractRowSummary]

    static func running(_ e: GameEngine) -> ContractListSummary {
        make(e) { $0.financing == .sellerContract && $0.state != .settled }
    }

    static func on(_ e: GameEngine, asset: AssetRef) -> ContractListSummary {
        let ids = Set(e.state.openContracts(on: asset).map(\.id))
        return make(e) { $0.financing == .sellerContract && ids.contains($0.id) }
    }

    static func project(_ e: GameEngine, projectID: Int) -> ContractListSummary {
        let ids = Set(e.state.paymentContracts.filter { $0.isOpen && $0.projectID == projectID }.map(\.id))
        return make(e) { $0.financing == .sellerContract && ids.contains($0.id) }
    }

    static func business(_ e: GameEngine, companyID: Int) -> ContractListSummary {
        let ids = Set(e.state.openContracts(ofBusiness: companyID).map(\.id))
        return make(e) { $0.financing == .sellerContract && ids.contains($0.id) }
    }

    private static func make(_ e: GameEngine, _ keep: (ContractStatus) -> Bool) -> ContractListSummary {
        ContractListSummary(rows: e.contractStatuses.filter(keep).map { ContractRowSummary.make(e, $0) })
    }
}

struct ContractRowsCard: View {
    enum Source: Hashable {
        case running
        case asset(AssetRef)
        case business(Int)
        case project(Int)
    }

    let source: Source
    @Environment(GameStore.self) private var store

    var body: some View {
        let target: Source = source
        let rows: [ContractRowSummary] = store.summary("contracts.\(target)") { (e: GameEngine) -> ContractListSummary in
            switch target {
            case .running: return ContractListSummary.running(e)
            case .asset(let ref): return ContractListSummary.on(e, asset: ref)
            case .business(let id): return ContractListSummary.business(e, companyID: id)
            case .project(let id): return ContractListSummary.project(e, projectID: id)
            }
        }?.rows ?? []
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(rows.count == 1 ? "Contract" : "Contracts").mbText(.cardTitle, color: MB.inkBright)
                if case .business(_) = source, rows.contains(where: { $0.isLate }) {
                    Text(ContractRefusal.assetFrozen.message).mbText(.caption, color: MB.loss)
                        .fixedSize(horizontal: false, vertical: true)
                }
                MBRowStack {
                    ForEach(rows) { (r: ContractRowSummary) in
                        Button {
                            MBHaptics.play(.tick)
                            store.push(.contract(r.id))
                        } label: {
                            MBRow(title: r.title, subtitle: r.line, chevron: true,
                                  leading: { MBIconView(r.isLate ? .warning : .signature, size: MB.Icon.l, color: r.isLate ? MB.loss : MB.brass) },
                                  trailing: { Text(r.left).mbText(.rowFigure, color: r.isLate ? MB.loss : MB.ink) })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("contract-row-\(r.id)")
                    }
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }
}

struct FrozenNotice: View {
    let asset: AssetRef
    @Environment(GameStore.self) private var store

    var body: some View {
        if let why = store.engine?.frozenReason(asset) {
            Text(why.message).mbText(.caption, color: MB.loss)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("frozen-reason")
        }
    }
}
