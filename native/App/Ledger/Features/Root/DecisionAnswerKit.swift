import SwiftUI
import GameCore
import Events
import Simulation

extension DecisionLink {
    var route: NavRoute? {
        if app == PhoneApp.bank.rawValue { return .app(.bank) }
        if !app.isEmpty, let target = PhoneLink(key: app) { return target.route }
        return CompanySection(key: section).map { NavRoute.companyAt(companyID, $0) } ?? .company(companyID)
    }
}

extension GameStore {
    func announceDecision(label: String, answer: DecisionAnswer?, message: Message?, contractsBefore: Set<Int> = []) {
        guard let a = answer, a.applied else {
            tell("Not applied", "That answer could not be applied: the message is no longer open.", tone: "warn")
            return
        }
        if let m = message {
            postAnswer(message: m, label: label, answer: a, contractsBefore: contractsBefore)
            return
        }
        guard !a.lines.isEmpty else { return }
        postSource(.notice(title: label, text: a.lines.joined(separator: " "), tone: a.good ? "good" : "bad", link: a.link?.route))
    }
}

extension DecisionAnswering {
    static func pendingAction(title: String, message: String, button: String, need: DecisionConfirmation, run: @escaping () -> Void) -> PendingAction {
        let words: String = button.lowercased()
        let hold: Bool = need.irreversible && ["sell", "fire", "dismiss", "sack", "let go", "wind up", "terminate"].contains { words.contains($0) }
        return PendingAction(title: title, message: message, button: button, destructive: hold, alwaysAsk: need.irreversible && !hold,
                             tone: hold ? nil : .warning, run: run)
    }
}
