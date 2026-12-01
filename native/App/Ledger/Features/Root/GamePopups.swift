import SwiftUI
import GameCore
import Countries
import Events
import Simulation

struct PopupLayer: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .hostedPopup(key: "outcome-\(store.outcomes.first?.id.uuidString ?? "")", priority: .notice, active: !store.outcomes.isEmpty, onClose: { store.dismissOutcome() }) {
                if let n = store.outcomes.first { OutcomePopup(note: n).environment(store) }
            }
            .groupReviewPopup(store)
            .homePopups(store)
    }
}

struct OutcomePopup: View {
    @Environment(GameStore.self) var store
    var note: OutcomeNote

    private var showsChoice: Bool { note.result != "Done: " + note.chosen }
    private var lines: [String] { note.result.split(separator: "\n").map { String($0) } }

    var body: some View {
        GamePopup(title: "Done", showsClose: false, category: .compact, tone: .success, icon: "checkmark", onClose: { store.dismissOutcome() }) {
            PopupBody {
                if showsChoice { Text("You chose: " + note.chosen).popupText(.title).fixedSize(horizontal: false, vertical: true) }
                ForEach(Array(lines.enumerated()), id: \.offset) { (pair: (offset: Int, element: String)) in
                    Text(pair.element.tidyMoney).popupText(.body).fixedSize(horizontal: false, vertical: true)
                }
                if let link = note.link {
                    PopupOptionButton(title: link.title, identifier: "outcome-link") {
                        store.dismissOutcome()
                        store.openDecisionLink(link)
                    }
                }
                PopupOptionButton(title: "OK", highlighted: true, identifier: "outcome-ok") { store.dismissOutcome() }
            }
        }
    }
}

enum DecisionAnswering {
    /// The answers' labels as the player reads them, in their original order.
    @MainActor static func labels(_ e: GameEngine, _ m: Message) -> [String] {
        m.options.map { (o: JSONValue) -> String in e.displayText(o["l"].string, companyID: m.companyID) }
    }

    /// Asks before a costly or final answer, with one plain line: what it costs, or what the decision is about.
    @MainActor static func choose(_ store: GameStore, _ e: GameEngine, _ m: Message, _ index: Int,
                                  ask: @escaping (PendingAction) -> Void, done: @escaping () -> Void) {
        guard m.options.indices.contains(index) else { return }
        let label: String = e.displayText(m.options[index]["l"].string, companyID: m.companyID)
        let need: DecisionConfirmation = DecisionConfirm.confirmation(for: m, option: index)
        guard need.needsQuestion else { send(store, e, m, index, label, done); return }
        let company: Company? = m.companyID != 0 ? e.state.company(m.companyID) : nil
        let cur: Currency = company.map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency
        let place: String = company?.name ?? ""
        let line: String = need.irreversible && need.amount != nil
            ? "It costs " + cur.display(need.amount ?? 0) + "."
            : e.displayText(m.title, companyID: m.companyID)
        var action = DecisionAnswering.confirmAction(title: label + (place.isEmpty ? "" : " · " + place), message: line,
                                               button: label, need: need) { send(store, e, m, index, label, done) }
        if !need.irreversible, let amount = need.amount {
            action.amount = amount
            action.currency = cur
        }
        if ConfirmThreshold.skips(action) { send(store, e, m, index, label, done); return }
        ask(action)
    }

    /// Applies exactly the tapped answer and shows what it actually did.
    @MainActor private static func send(_ store: GameStore, _ e: GameEngine, _ m: Message, _ index: Int, _ label: String, _ done: () -> Void) {
        let before: Set<Int> = Set(store.engine?.volumeContracts(companyID: m.companyID).map(\.id) ?? [])
        let result: DecisionAnswer? = store.act { (g: inout GameEngine) -> DecisionAnswer in g.answerDecision(messageID: m.id, option: index) }
        done()
        store.announceDecision(label: label, answer: result, message: m, contractsBefore: before)
    }
}
