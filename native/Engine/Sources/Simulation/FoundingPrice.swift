import Foundation
import GameCore
import Countries
import Businesses

public extension FirstRunQuote {
    var price: Double { refusal == nil ? paidFromSavings + loan + grant : max(0, savings - cashAfter) }
}

public extension NewCompanyPlan {
    var price: Double { firstRun?.price ?? (lines.reduce(0) { $0 + $1.amount } + estimate.shareCapital) }
}

public extension GameEngine {
    func openingSize(tradeID: String, cityID: String) -> Double? {
        guard let t = data.catalog[tradeID] else { return nil }
        let country = homeCountry
        let city: Country.City = country.cities.first { $0.id == cityID } ?? country.cities[0]
        return affordableStartSize(tradeID: tradeID, cityID: cityID) ?? CompanySetup.recommendedSize(t, city: city)
    }

    func openingPrice(tradeID: String, cityID: String) -> Double? {
        readMemo.value(stateStamp, "openingPrice|\(tradeID)|\(cityID)") {
            openingSize(tradeID: tradeID, cityID: cityID).flatMap { newCompanyPlan(tradeID: tradeID, cityID: cityID, size: $0, withAlternatives: false)?.price }
        }
    }
}
