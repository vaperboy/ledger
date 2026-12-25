import GameCore
@testable import Businesses
import Simulation

extension GameEngine {
    mutating func hireOpeningTeam(companyID: Int) {
        update { s, data, _ in
            guard let co = s.company(companyID), let bd = data.catalog[co.type], let need = CompanySetup.minimumTeam(co, bd) else { return }
            let missing = need.count - s.staff(of: co).filter { $0.role == need.role }.count
            if missing > 0 { _ = CompanySetup.hireTeam(&s, companyID: companyID, needs: [(role: need.role, count: missing)], data: data) }
        }
    }
}
