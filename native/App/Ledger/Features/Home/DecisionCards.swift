import SwiftUI
import Observation
import GameCore
import Events
import Simulation

struct ResolvedLine: Equatable, Sendable {
    var good: Bool
    var text: String
    var amount: Double?
    var currencyCode: String
    var link: NavRoute?
    var mood: MBManagerMood
}

enum DecisionCardState: Equatable {
    case asked
    case resolved(ResolvedLine)
}

struct DecisionOptionSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var title: String
    var effect: String
    var holds: Bool
}

extension Message {
    var isManagerDecision: Bool { isOwnerAddressed && !options.isEmpty && doc == nil }
    var isFromManager: Bool { isManagerDecision || companyID != 0 }
    var managerMood: MBManagerMood { isAlert ? .worried : MBManagerMood.forTone(MBEvent.Tone(store: tone)) }
}

struct DecisionCardSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var sender: String
    var role: String
    var mood: MBManagerMood
    var companyID: Int
    var question: String
    var options: [DecisionOptionSummary]
    var waiting: Int
    var isStrategic: Bool
    var look: MBDecisionLook

    @MainActor
    static func make(_ m: Message, in e: GameEngine) -> DecisionCardSummary {
        let company: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
        let look: MBDecisionLook = MBDecisionEvents.decisionLook(m, e) ?? .plain
        let options: [DecisionOptionSummary] = MBTalkRouter.decisionOptions(for: m, in: e).compactMap { (o: MBChatOption) -> DecisionOptionSummary? in
            guard o.role != .postpone else { return nil }
            return Int(o.id).map { (i: Int) -> DecisionOptionSummary in
                DecisionOptionSummary(id: i, title: o.title, effect: o.consequence, holds: o.holds)
            }
        }
        return DecisionCardSummary(
            id: m.id, sender: MBManager.name, role: company.isEmpty ? MBManager.role : company,
            mood: m.managerMood, companyID: m.companyID,
            question: withoutCompany(e.displayText(look.intro ?? m.title, companyID: m.companyID), company: company),
            options: options, waiting: e.pendingDecisionCount,
            isStrategic: m.sev >= 3 && m.kind == "decision",
            look: look)
    }

    private static func withoutCompany(_ text: String, company: String) -> String {
        guard !company.isEmpty else { return text }
        return text.replacingOccurrences(of: " from \(company)", with: "")
    }
}

@MainActor @Observable
final class DecisionBoard {
    static let shared = DecisionBoard()

    var resolved: [Int: ResolvedLine] = [:]

    func clearResolved() {
        resolved = [:]
    }
}

extension DecisionAnswering {
    @MainActor
    static func applyOnCard(_ store: GameStore, messageID: Int, option: Int) -> DecisionAnswer? {
        let m: Message? = store.engine?.state.inbox.first { $0.id == messageID }
        let before: Set<Int> = Set(store.engine?.volumeContracts(companyID: m?.companyID ?? 0).map(\.id) ?? [])
        let a: DecisionAnswer? = store.act { (g: inout GameEngine) -> DecisionAnswer in g.answerDecision(messageID: messageID, option: option) }
        if let a, a.applied, let m { store.postAnswerExtras(message: m, answer: a, contractsBefore: before) }
        return a
    }
}

struct HomeDecisionCard: View, Equatable {
    let summary: DecisionCardSummary
    let board: DecisionBoard
    let currencyCode: String
    let onOpen: () -> Void

    @Environment(GameStore.self) private var store

    static func == (a: HomeDecisionCard, b: HomeDecisionCard) -> Bool {
        a.summary == b.summary && a.currencyCode == b.currencyCode
    }

    private var state: DecisionCardState {
        if let line = board.resolved[summary.id] { return .resolved(line) }
        return .asked
    }

    var body: some View {
        MBDecisionCard(summary: summary, state: state, currencyCode: currencyCode,
                       onOpen: onOpen,
                       onAnswer: answer,
                       onOpenInbox: { store.openApp(.inbox) },
                       onOpenLink: { (r: NavRoute) in store.push(r) })
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    private func answer(_ option: DecisionOptionSummary) {
        guard !option.holds else {
            onOpen()
            return
        }
        guard let a = DecisionAnswering.applyOnCard(store, messageID: summary.id, option: option.id), a.applied else { return }
        board.resolved[summary.id] = ResolvedLine(good: a.good, text: a.lines.first ?? option.title, amount: a.cashChange != 0 ? a.cashChange : nil,
                                                  currencyCode: currencyCode, link: a.link?.route, mood: MBManagerMood.forAnswer(good: a.good, cash: a.cashChange))
    }
}
