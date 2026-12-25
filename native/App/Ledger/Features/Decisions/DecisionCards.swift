import SwiftUI
import GameCore
import Events
import Simulation

struct ResolvedLine: Equatable, Sendable {
    var good: Bool
    var text: String
    var amount: Double?
    var currencyCode: String
    var link: NavRoute?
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
    var refusal: String? = nil
}

extension Message {
    var isManagerDecision: Bool { isOwnerAddressed && !options.isEmpty && doc == nil }
    var senderName: String { from.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? "" }
}

struct DecisionCardSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var sender: String
    var role: String
    var face: MBArtKey? = nil
    var crest: MBArtKey? = nil
    var companyID: Int
    var question: String
    var options: [DecisionOptionSummary]
    var waiting: Int
    var isStrategic: Bool
    var look: MBDecisionLook
    var facts: String = ""

    var hasSenderArt: Bool { face != nil || crest != nil }

    @MainActor
    static func make(_ m: Message, in e: GameEngine) -> DecisionCardSummary {
        let company: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
        let look: MBDecisionLook = MBDecisionEvents.decisionLook(m, e) ?? .plain
        let options: [DecisionOptionSummary] = MBTalkRouter.decisionOptions(for: m, in: e).compactMap { (o: MBChatOption) -> DecisionOptionSummary? in
            guard o.role != .postpone else { return nil }
            return Int(o.id).map { (i: Int) -> DecisionOptionSummary in
                DecisionOptionSummary(id: i, title: o.title, effect: o.consequence, holds: o.holds, refusal: e.refusal(messageID: m.id, option: i))
            }
        }
        let name: String = m.senderName
        let sender: String = name.isEmpty ? company : name
        let title: String = m.from.split(separator: ",").dropFirst().joined(separator: ",").trimmingCharacters(in: .whitespaces)
        let face: MBArtKey? = m.inboxFace(e).map { MBArtKey.face($0) }
        let trade: MBArtKey? = face == nil && !company.isEmpty && m.from.hasPrefix(company)
            ? e.state.company(m.companyID).map { MBArtKey.file("trade." + $0.type) }
            : nil
        return DecisionCardSummary(
            id: m.id, sender: sender, role: company.isEmpty ? title : (sender == company ? "" : company),
            face: face, crest: m.senderCrest(e) ?? trade, companyID: m.companyID,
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

enum DecisionAnswering {
    @MainActor
    static func applyOnCard(_ store: GameStore, messageID: Int, option: Int) -> DecisionAnswer? {
        store.answerDecision(messageID: messageID, option: option)
    }
}
