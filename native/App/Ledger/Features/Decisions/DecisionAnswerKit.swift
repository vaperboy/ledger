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
    func announceDecision(answer: DecisionAnswer?) {
        guard answer?.applied == true else {
            tell("Not applied", "That answer could not be applied: the message is no longer open.", tone: "warn")
            return
        }
    }
}
