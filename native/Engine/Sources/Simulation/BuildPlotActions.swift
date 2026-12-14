import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Property

extension BuildRules {
    func buyPlot(_ s: inout GameState, data: GameData, countryCode: String, cityID: String, districtName: String, intendedKind: BuildingKind, sizeM2: Double?) -> Result<AssetRef, BuildRefusal> {
        guard let country = data.countries[countryCode], let city = country.cities.first(where: { $0.id == cityID }) else { return .failure(.unknownCity) }
        s.ensureDistricts(country: countryCode, city: cityID)
        guard let district = s.district(country: countryCode, city: cityID, name: districtName) else { return .failure(.unknownDistrict) }
        let spec = property.spec(for: intendedKind)
        let size = max(sizeM2 ?? spec.plotSizeM2, spec.plotSizeM2)
        let plot = PlotPricing.plot(id: s.makeID(), country: countryCode, city: cityID, district: district, sizeM2: size, cityPriceLevel: city.rent, landPriceFactor: spec.landPriceFactor, tuning: property)
        guard size <= LandRules.totalSquareMetres(populationMillions: country.populationMillions) * LandRules.released(countryCode: countryCode, state: s) - s.landUsedM2(country: countryCode) else { return .failure(.noLandLeft) }
        guard s.cash >= plot.price else { return .failure(.notEnoughCash) }
        s.addLandUsed(country: countryCode, m2: size)
        BuildEffects.apply(PlotPricing.purchase(plot), to: &s, name: districtName)
        s.addPlot(plot, intendedKind: intendedKind, value: plot.currentValue(districtIndex: district.valueIndex))
        return .success(plot.assetRef)
    }
}

public extension GameEngine {
    @discardableResult
    mutating func buyPlot(cityID: String, district: String, intendedKind: BuildingKind, sizeM2: Double? = nil, countryCode: String? = nil) -> Result<AssetRef, BuildRefusal> {
        let code = countryCode ?? state.homeCountryCode
        let rules = BuildRules(state: state, data: data)
        return holdingBigPurchaseDuringGrace(refused: .failure(.graceHold)) { engine in
            var result: Result<AssetRef, BuildRefusal> = .failure(.unknownCity)
            engine.update { s, d, _ in result = rules.buyPlot(&s, data: d, countryCode: code, cityID: cityID, districtName: district, intendedKind: intendedKind, sizeM2: sizeM2) }
            return result
        }
    }
}
