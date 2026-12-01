import SwiftUI
import GameCore
import Countries
import Events
import Simulation

/// One decision on Home: its answers, plus "Later", which moves it to the inbox until it expires.
struct HomeDecisionPopup: View {
    @Environment(GameStore.self) var store
    var messageID: Int
    @State private var pending: PendingAction?

    var body: some View {
        Group {
            if let e = store.engine, let m = e.state.inbox.first(where: { (x: Message) -> Bool in x.id == messageID }), m.status == "open" {
                GamePopup(title: e.displayText(m.title, companyID: m.companyID), showsClose: false, category: .medium, tone: m.tone == "bad" ? .warning : .info,
                          onClose: { store.laterDecision(m) }) {
                    content(e, m)
                }
            }
        }
        .mbConfirm($pending)
    }

    private func content(_ e: GameEngine, _ m: Message) -> some View {
        PopupBody {
            let intro: String = e.displayText(m.body, companyID: m.companyID)
            if !intro.isEmpty { Text(intro.tidyMoney).popupText(.subtitle) }
            if m.companyID != 0, let co = e.state.company(m.companyID) {
                Text(co.name).popupText(.caption)
            }
            ForEach(Array(DecisionAnswering.labels(e, m).enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
                Button(p.element) {
                    DecisionAnswering.choose(store, e, m, p.offset, ask: { (a: PendingAction) in pending = a }, done: { })
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("home-decision-\(p.offset)")
            }
            Button("Later") { store.laterDecision(m) }
                .buttonStyle(MBPostponeButtonStyle(size: .small))
                .accessibilityIdentifier("home-decision-later")
        }
    }
}
