import Foundation
import GameCore
import Businesses

public extension GameEngine {

    var competitorsOpen: Bool { Unlocks.isOpen(state, "rivals") }

    func competitorCompanyNames() -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for co in state.companies where co.status == .open && co.type != "club" {
            guard seen.insert(Competitors.key(co)).inserted else { continue }
            out += Competitors.members(state, for: co).filter { !$0.cheapEntrant }.map { $0.companyName }
        }
        return out
    }

    var weeklyPlanOpen: Bool { Unlocks.isOpen(state, "focus") }
    var weeklyPlan: WeeklyFocus.Summary { WeeklyFocus.summary(state) }
    var weeklyPlanResults: [WeeklyFocus.Result] { WeeklyFocus.results(state) }
}
