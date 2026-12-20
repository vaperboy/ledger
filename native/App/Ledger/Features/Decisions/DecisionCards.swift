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
    var facts: String = ""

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
            look: look,
            facts: facts(m, in: e, company: company))
    }

    @MainActor
    private static func facts(_ m: Message, in e: GameEngine, company: String) -> String {
        let text: String = withoutCompany(e.displayText(m.body, companyID: m.companyID), company: company)
        return text == m.title ? "" : text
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
    var lingering: Int?

    func clearResolved() {
        resolved = [:]
    }
}

enum DecisionAnswering {
    @MainActor
    static func applyOnCard(_ store: GameStore, messageID: Int, option: Int) -> DecisionAnswer? {
        let m: Message? = store.engine?.state.messages.first { $0.id == messageID }
        let before: Set<Int> = Set(store.engine?.volumeContracts(companyID: m?.companyID ?? 0).map(\.id) ?? [])
        let a: DecisionAnswer? = store.act { (g: inout GameEngine) -> DecisionAnswer in g.answerDecision(messageID: messageID, option: option) }
        if let a, a.applied, let m { store.postAnswerExtras(message: m, answer: a, contractsBefore: before) }
        return a
    }
}
