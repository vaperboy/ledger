import Foundation
import GameCore
import Businesses
import Property
import Simulation

struct SupplierPlacesSummary: ScreenSummary {
    var lines: [String: String] = [:]
    var metres: [String: Int] = [:]
    var towns: [String: String] = [:]

    static func make(_ e: GameEngine, companyID: Int, good: GoodID) -> SupplierPlacesSummary {
        let hauls = e.supplierHauls(companyID: companyID, good: good)
        return SupplierPlacesSummary(lines: hauls.mapValues { (haul: SupplierHaul) -> String in line(haul) },
                                     metres: hauls.compactMapValues { (haul: SupplierHaul) -> Int? in sortMetres(haul) },
                                     towns: hauls.mapValues { (haul: SupplierHaul) -> String in haul.from.cityName })
    }

    static func sortMetres(_ haul: SupplierHaul) -> Int? {
        haul.metres ?? (haul.range == .sameCity ? 0 : nil)
    }

    static func line(_ haul: SupplierHaul) -> String {
        let place: String
        if let port = haul.port {
            place = haul.from.cityName + (port == .harbour ? " harbour" : " airport")
        } else if haul.range == .sameCity, let area = haul.from.area {
            place = CityZones.name(area, country: haul.from.countryCode, city: haul.from.cityID)
        } else {
            place = haul.from.cityName
        }
        let far: String? = haul.metres.map(distance) ?? (haul.range == .sameCity ? "in your city" : nil)
        return [place, far].compactMap { $0 }.joined(separator: ", ")
    }

    static func distance(_ metres: Int) -> String {
        if metres < 1000 { return "\(max(10, (metres + 5) / 10 * 10)) m" }
        if metres < 10_000 { return "\(metres / 1000).\(metres % 1000 / 100) km" }
        return "\((metres + 500) / 1000) km"
    }
}
