import Foundation
import GameCore
import Countries
import Employees

public enum JobMarket {
    public static let demandKey = "cityJobs"
    public static let wageMost = 1.2
    public static let historyKey = "cityJobHistory"
    public static let historyWeeks = 9

    public static func townKey(_ co: Company) -> String { co.countryCode + "." + co.cityID }

    public static func demand(role: String, company co: Company, state s: GameState) -> Double {
        guard case .object(let towns)? = s.rest[demandKey], case .object(let roles)? = towns[townKey(co)], let found = roles[role]?.double else { return 1 }
        return min(wageMost, max(1, found))
    }
}
