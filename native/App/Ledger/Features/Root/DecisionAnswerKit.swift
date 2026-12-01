import SwiftUI
import GameCore
import Events
import Simulation

extension DecisionLink {
    var route: NavRoute? {
        if app == PhoneApp.bank.rawValue { return .app(.bank) }
        if !app.isEmpty, let a = PhoneApp(rawValue: app) { return .app(a) }
        return CompanySection(key: section).map { NavRoute.companyAt(companyID, $0) } ?? .company(companyID)
    }
}

extension GameStore {
    /// Shows what an answer actually did, with at most one link to the screen it is about.
    func announceDecision(label: String, answer: DecisionAnswer?) {
        guard let a = answer, a.applied else {
            announceAnswer(label: label, effects: [], ok: false)
            return
        }
        outcome(chosen: label, result: a.lines.joined(separator: "\n"), link: a.link)
    }

    /// Opens the one screen an answered decision is about.
    func openDecisionLink(_ l: DecisionLink) {
        if l.app == PhoneApp.bank.rawValue {
            openBank(.personal, tab: .loans)
        } else if !l.app.isEmpty, let app = PhoneApp(rawValue: l.app) {
            openApp(app)
        } else {
            openCompany(l.companyID, section: CompanySection(key: l.section))
        }
    }
}

extension DecisionAnswering {
    static func confirmAction(title: String, message: String, button: String, need: DecisionConfirmation, run: @escaping () -> Void) -> PendingAction {
        let words: String = button.lowercased()
        let hold: Bool = need.irreversible && ["sell", "fire", "dismiss", "sack", "let go", "wind up", "terminate"].contains { words.contains($0) }
        return PendingAction(title: title, message: message, button: button, destructive: hold, alwaysAsk: need.irreversible && !hold,
                             tone: hold ? nil : .warning, run: run)
    }
}
