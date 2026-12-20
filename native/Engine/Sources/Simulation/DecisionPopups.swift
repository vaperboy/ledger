import Foundation
import GameCore
import Finance
import Businesses

public enum DecisionChannel: Equatable, Sendable {
    case home
    case inbox
    case desk
}

public enum DecisionPopups {
    static let inboxOnlyActions: Set<String> = [PersonalFinance.dueAction]

    public static func channel(_ m: Message, _ s: GameState) -> DecisionChannel {
        if m.actionID == WeeklyFocus.action && DeskStories.isOpen(s) { return .desk }
        if m.deferred || m.route != .decision || inboxOnlyActions.contains(m.actionID) { return .inbox }
        return .home
    }

    static func waiting(_ m: Message) -> Bool { m.status == "open" && m.isOwnerAddressed && !m.options.isEmpty }

    public static func countsForBadge(_ m: Message) -> Bool { waiting(m) && m.actionID != WeeklyFocus.action }
}

public extension GameEngine {
    var needsYou: [Message] {
        state.messages.filter { (m: Message) -> Bool in DecisionPopups.waiting(m) && DecisionPopups.channel(m, state) != .desk }
            .sorted { (a: Message, b: Message) -> Bool in a.id < b.id }
    }

    var inboxBadgeCount: Int {
        state.messages.filter { (m: Message) -> Bool in DecisionPopups.countsForBadge(m) || (!m.isRead && m.status != "open") }.count
    }

    var pendingDecisionCount: Int { needsYou.count + payrollAlerts().count }

    var popupDecisions: [Message] {
        needsYou.filter { (m: Message) -> Bool in DecisionPopups.channel(m, state) == .home }
    }

    var popupAlerts: [Message] {
        state.messages.filter { (m: Message) -> Bool in m.route == .alert && !m.alertShown && !m.isRead }
            .sorted { (a: Message, b: Message) -> Bool in a.id < b.id }
    }

    func decisionChannel(_ m: Message) -> DecisionChannel { DecisionPopups.channel(m, state) }

    mutating func deferDecision(messageID: Int) {
        update { s, _, _ in if let k = s.messages.firstIndex(where: { (m: Message) -> Bool in m.id == messageID }) { s.messages[k].deferred = true } }
    }

    mutating func markAlertShown(messageID: Int) {
        update { s, _, _ in if let k = s.messages.firstIndex(where: { (m: Message) -> Bool in m.id == messageID }) { s.messages[k].alertShown = true } }
    }
}
