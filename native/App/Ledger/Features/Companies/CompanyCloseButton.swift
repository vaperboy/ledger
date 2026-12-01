import Countries
import SwiftUI
import GameCore
import Finance
import Businesses
import Simulation

struct HoldButton: View {
    var title: String
    var seconds: Double
    var tint: Color
    var identifier: String
    var onDone: () -> Void

    var body: some View {
        MBHoldButton(title: title, doneTitle: "Done", tone: .danger, duration: seconds, identifier: identifier, action: onDone)
    }
}

struct CompanyCloseButton: View {
    @EnvironmentObject var store: GameStore
    var engine: GameEngine
    var company: Company
    @State private var pending: PendingAction?

    var body: some View {
        if company.status.isLive && !engine.isBranch(companyID: company.id) {
            HoldButton(title: "Close company", seconds: 3, tint: Theme.loss, identifier: "company-close") { ask() }
                .confirmAction($pending)
        }
    }

    private func ask() {
        let name: String = company.name
        let id: Int = company.id
        let staff: Int = company.staff.count
        let cur: Currency = engine.currency(for: company)
        let terms: GameEngine.WindUpTerms? = engine.windUpTerms(companyID: id)
        if let why = terms?.refusal {
            pending = PendingAction(title: "It cannot be closed", message: why, button: "File for bankruptcy", destructive: true, alwaysAsk: true, tone: .danger, icon: "exclamationmark.triangle") {
                if store.act({ $0.fileForBankruptcy(companyID: id) }) == true {
                    MBHaptics.play(.refuse)
                    store.show("\(name) is bankrupt.", tone: "warn")
                }
            }
            return
        }
        let back: Double = terms?.toOwner ?? 0
        let fromAccount: Double = terms?.fromAccount ?? 0
        let debts: String = fromAccount > 0 ? " Its debts take \(cur.tidyDisplay(fromAccount)) from your account." : ""
        pending = PendingAction(title: "Are you sure?", message: "Closing \(name) is permanent. \(staff) \(staff == 1 ? "person loses their job" : "people lose their jobs"), the assets are sold off and you receive about \(cur.tidyDisplay(back))." + debts,
                                button: "Close it for good", destructive: true, alwaysAsk: true, tone: .danger, icon: "xmark.octagon") {
            let alone: Bool = engine.boardVote(kind: "close", companyID: id).pushedThroughAlone
            if store.act({ $0.windUpCompany(companyID: id) }) == true {
                if alone { store.act { $0.recordPushedThrough(companyID: id) } }
                MBHaptics.play(.refuse)
                store.show("\(name) is closed down, its things sold and its debts paid." + (alone ? " The other owners did not want this." : ""), tone: "n")
            } else {
                MBHaptics.play(.refuse)
                store.show("\(name) could not be closed.", tone: "warn")
            }
        }
    }
}
