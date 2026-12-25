import Foundation
import GameCore
import Businesses
import Property
import Production

private enum CityServiceGoods {
    static let catalogue = try? ProductionCatalogue.bundled()
}

public extension GameEngine {
    func cityServiceMoney(nok: Double) -> Double { nok * OnlineSettlements.rate("NOK", state, data) }

    func cityServiceNOK(_ game: Double) -> Int { Int((game / max(OnlineSettlements.rate("NOK", state, data), 0.000001)).rounded()) }

    func cityServiceTradeName(_ trade: String) -> String { data.catalog[trade]?.name ?? trade }

    func cityServiceGoodName(_ good: String) -> String { CityServiceGoods.catalogue?.good(GoodID(rawValue: good))?.name ?? good }

    mutating func applyCityServiceTravel(companyID: Int, percent: Int) {
        update { s, _, _ in CityWork.setTravel(&s, companyID: companyID, percent: percent) }
    }
}
