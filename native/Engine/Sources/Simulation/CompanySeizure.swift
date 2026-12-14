import Foundation
import GameCore
import Businesses
import Property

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
        let seized = Set(s.holdings.used(by: id, kind: .building).filter { $0.owner == s.playerOwner }.map(\.ref))
        for building in s.buildingsOwned() where seized.contains(building.assetRef) {
            s.addLandUsed(country: building.plot.country, m2: -building.plot.sizeM2)
        }
        s.removeOwnedBuildings(of: id)
        s.endLeasedBuildings(of: id)
        s.companies[i].status = .bust
        s.bills.clear(business: id)
    }
}
