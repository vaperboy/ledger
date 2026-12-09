import Foundation
import GameCore
import Countries

enum LocationDemand {
    static let sameCityOverlap = 0.7

    static func factor(_ co: Company, _ w: World) -> Double {
        let records = w.state.locationRecords(ofBusiness: co.id)
        guard records.count > 1 else { return 1 }
        let weights = weights(records, co, w)
        guard let first = weights.first, first > 0 else { return 1 }
        return weights.reduce(0, +) / first
    }

    static func weights(_ records: [HoldingRecord], _ co: Company, _ w: World) -> [Double] {
        var seenInCity: [String: Int] = [:]
        return records.map { record in
            let cityID = w.state.cityID(ofBuilding: record, fallback: co.cityID)
            let country = w.state.countryCode(ofBuilding: record, fallback: co.countryCode)
            let cityDemand = w.countries.city(cityID, preferring: country)?.city.demand ?? 1
            let kind = record.detail[BuildingDetail.placeKind]?.string ?? ""
            let location = record.detail[BuildingDetail.location].flatMap { $0.isNull ? nil : $0.double } ?? 1
            let footTraffic = Competition.isFootTraffic(kind) && location != 0 ? location : 1
            let earlier = seenInCity[cityID, default: 0]
            seenInCity[cityID] = earlier + 1
            return cityDemand * footTraffic * pow(sameCityOverlap, Double(earlier))
        }
    }
}
