import SwiftUI
import GameCore
import Businesses
import Simulation

extension ManagerDesk: @retroactive ScreenSummary {}

struct ManagerAuthorityBlock: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        let id: Int = companyID
        let desk: ManagerDesk? = store.summary("authority.\(id)") { (e: GameEngine) -> ManagerDesk? in e.managerDesk(companyID: id) } ?? nil
        if let desk {
            let current: Authority = desk.authority
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBSegmented(selection: Binding<Authority>(get: { current }, set: { (a: Authority) in
                    guard a != current else { return }
                    _ = store.settle(store.act { $0.setManagerAuthority(companyID: id, authority: a) }, "Authority: \(a.title).", same: "That authority is set already.")
                }), items: Authority.allCases, title: { $0.title }, style: .tabs, label: "Authority", identifier: { "manager-authority-\($0.rawValue)" })
                VStack(spacing: 0) {
                    ForEach(desk.powers) { (p: ManagerDesk.Power) in
                        MBRow(title: p.title) {
                            Text(p.text).mbText(.buttonS, color: p.allowed ? MB.gain : MB.caution)
                        }
                        .accessibilityIdentifier("manager-power-" + p.id)
                    }
                }
            }
        }
    }
}

extension GameStore {
    var ownerSetsAuthorityInGroup: Bool { tabLockReason(.group) == nil }
}
