import Foundation

public enum GroupCostRule {
    public static func rate(companies: Int, tuning: LateTuning = .bundled) -> Double {
        let g = tuning.group
        if companies <= g.freeCompanies { return 0 }
        if companies <= g.midCompanies {
            return g.midRate * Double(companies - g.freeCompanies) / Double(g.midCompanies - g.freeCompanies)
        }
        let share = Double(min(companies, g.topCompanies) - g.midCompanies) / Double(g.topCompanies - g.midCompanies)
        return g.midRate + (g.topRate - g.midRate) * share
    }

    public static func phase(daysSinceStart: Int, tuning: LateTuning = .bundled) -> Double {
        min(1, max(0, Double(daysSinceStart) / Double(max(1, tuning.group.phaseDays))))
    }
}
