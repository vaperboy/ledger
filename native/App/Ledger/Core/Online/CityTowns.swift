import Foundation
import Observation
import Simulation

@MainActor @Observable final class CityTowns {
    static let shared = CityTowns()

    private(set) var reads: [String: CityCountryRead] = [:]
    private(set) var revision = 0
    var service: any CityService = OnlineBackend.shared

    func load(_ countries: [String]) async {
        for country in Set(countries).sorted() where !country.isEmpty {
            guard let read = try? await service.cityList(country: country), reads[country] != read else { continue }
            reads[country] = read
            revision &+= 1
        }
    }
}
