import Foundation
import GameCore
import Businesses

enum CompanySeizure {
    static func seize(_ s: inout GameState, companyIndex i: Int) {
        guard s.companies[i].status.isLive else { return }
        let id = s.companies[i].id
        var closing = s.companies[i].activity
        closing.retained = 0
        s.companies[i].activity = closing
        s.endContracts(ofBusiness: id)
        EquipmentMarket.endAllLeases(&s, companyIndex: i)
        s.releaseEquipmentAndVehicles(of: id)
        s.removeOwnedBuildings(of: id)
        s.endLeasedBuildings(of: id)
        s.companies[i].status = .bust
        s.bills.clear(business: id)
    }
}
