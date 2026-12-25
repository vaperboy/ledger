import Foundation
import GameCore
import Countries
import Employees

public enum JobMarket {
    public static let demandKey = "cityJobs"
    public static let travelKey = "jobTravel"
    public static let wageMost = 1.2
    public static let travelMost = 1.06

    public static func townKey(_ co: Company) -> String { co.countryCode + "." + co.cityID }

    public static func demand(role: String, company co: Company, state s: GameState) -> Double {
        guard case .object(let towns)? = s.rest[demandKey], case .object(let roles)? = towns[townKey(co)], let found = roles[role]?.double else { return 1 }
        return min(wageMost, max(1, found))
    }

    public static func travel(_ co: Company) -> Double {
        let found = co.value(travelKey)
        return found.isNull ? 1 : min(travelMost, max(1, found.double))
    }

    public static func factor(role: String, company co: Company, state s: GameState) -> Double {
        demand(role: role, company: co, state: s) * travel(co)
    }
}
