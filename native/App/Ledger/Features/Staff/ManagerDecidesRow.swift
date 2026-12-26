import SwiftUI
import GameCore
import Businesses
import Simulation

struct ManagerDecidesRow: View {
    @Environment(GameStore.self) private var store
    var companyID: Int

    var body: some View {
        let id: Int = companyID
        let desk: ManagerDesk? = store.summary("authority.\(id)") { (e: GameEngine) -> ManagerDesk? in e.managerDesk(companyID: id) } ?? nil
        if let desk, let e = store.engine, let mid = e.state.company(id)?.managerID, let name = e.state.people[mid]?.name {
            let first: String = name.split(separator: " ").first.map(String.init) ?? "the manager"
            MBRow(title: "Let \(first) decide", subtitle: "Orders, repairs, hiring", leading: { MBIconView(.settings, size: MB.Icon.m, color: MB.brass) }, trailing: {
                MBSwitch(isOn: Binding(get: { desk.authority.actsAlone }, set: { (on: Bool) in decide(on) }), label: "Let \(first) decide")
            })
            .accessibilityIdentifier("manager-decides")
        }
    }

    private func decide(_ on: Bool) {
        let id: Int = companyID
        store.act { $0.setManagerAuthority(companyID: id, authority: on ? .withinBudget : .asksFirst) }
    }
}
