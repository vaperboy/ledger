import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Property

struct PlotOffer {
    var plot: Plot
    var district: District
    var intendedKind: BuildingKind
}

extension BuildRules {
    func plotOffer(_ s: inout GameState, data: GameData, countryCode: String, cityID: String, districtName: String, intendedKind: BuildingKind, sizeM2: Double?) -> Result<PlotOffer, BuildRefusal> {
        guard let country = data.countries[countryCode], let city = country.cities.first(where: { $0.id == cityID }) else { return .failure(.unknownCity) }
        s.ensureDistricts(country: countryCode, city: cityID)
        guard let district = s.district(country: countryCode, city: cityID, name: districtName) else { return .failure(.unknownDistrict) }
        let spec = property.spec(for: intendedKind)
        let size = max(sizeM2 ?? s.wantedPlotSize(intendedKind) ?? spec.plotSizeM2, spec.plotSizeM2)
        var plot = PlotPricing.plot(id: s.makeID(), country: countryCode, city: cityID, district: district, sizeM2: size, cityPriceLevel: city.rent, landPriceFactor: spec.landPriceFactor, tuning: property)
        plot.zoned = true
        let area = GameState.area(district: districtName, kind: intendedKind)
        if let why = Self.zoneRefusal(intendedKind, area: area, sizeM2: size, country: countryCode, city: cityID) { return .failure(.zone(why)) }
        guard size <= LandRules.totalSquareMetres(populationMillions: country.populationMillions) * LandRules.released(countryCode: countryCode, state: s) - s.landUsedM2(country: countryCode) else { return .failure(.noLandLeft) }
        return .success(PlotOffer(plot: plot, district: district, intendedKind: intendedKind))
    }

    static func zoneRefusal(_ kind: BuildingKind, area: CityArea, sizeM2: Double, country: String, city: String) -> String? {
        CityZones.category(kind).flatMap {
            CityZones.refusal($0, area: area, m2: Int(sizeM2), side: CityPlace.side(landM2: Int(sizeM2)), country: country, city: city)
        }
    }

    func takePlot(_ s: inout GameState, _ offer: PlotOffer) {
        s.addLandUsed(country: offer.plot.country, m2: offer.plot.sizeM2)
        var record = s.homesRecord
        if record.landSize != nil {
            record.landSize = nil
            s.homesRecord = record
        }
        s.addPlot(offer.plot, intendedKind: offer.intendedKind, value: offer.plot.currentValue(districtIndex: offer.district.valueIndex))
    }

    func buyPlot(_ s: inout GameState, data: GameData, countryCode: String, cityID: String, districtName: String, intendedKind: BuildingKind, sizeM2: Double?) -> Result<AssetRef, BuildRefusal> {
        switch plotOffer(&s, data: data, countryCode: countryCode, cityID: cityID, districtName: districtName, intendedKind: intendedKind, sizeM2: sizeM2) {
        case .failure(let why): return .failure(why)
        case .success(let offer):
            guard s.cash >= offer.plot.price else { return .failure(.notEnoughCash) }
            BuildEffects.apply(PlotPricing.purchase(offer.plot), to: &s, name: districtName)
            takePlot(&s, offer)
            return .success(offer.plot.assetRef)
        }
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
