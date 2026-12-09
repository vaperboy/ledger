import Foundation
import GameCore
import Countries
import Employees

public enum PlayerPayroll {
    public static func contracts(_ s: GameState) -> [StaffMember] { s.allStaffContracts }

    public static func weeklyCost(_ s: GameState, businessID: Int, data: GameData) -> Double {
        guard let co = s.company(businessID) else { return 0 }
        let w = World(state: s, data: data)
        return Payroll.weeklyCost(s.payrollMembers(of: co), country: w.country(co), capScale: w.inflationIndex)
    }

    public static func headOfficeWeeklyCost(_ s: GameState, data: GameData) -> Double {
        let w = World(state: s, data: data)
        guard let home = w.countries[s.homeCountryCode] else { return 0 }
        return Payroll.weeklyCost(s.headOfficeStaff(), country: home, capScale: w.inflationIndex)
    }

    public static func weeklyCost(_ s: GameState, data: GameData) -> Double {
        s.companies.filter { $0.status.isLive }.reduce(headOfficeWeeklyCost(s, data: data)) { $0 + weeklyCost(s, businessID: $1.id, data: data) }
    }
}
