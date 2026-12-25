import Foundation
import Observation
import GameCore
import Property
import Simulation

@MainActor @Observable final class CityFlips {
    static let shared = CityFlips()

    private(set) var mine: [HomeFlip] = []
    private(set) var revision = 0

    func load(country: String, service: any HomeFlipOnlineService) async {
        guard let board = try? await service.homeFlips(country: country) else { return }
        let running: [HomeFlip] = board.mine.filter { $0.status != "sold" }
        if running != mine {
            mine = running
            revision &+= 1
        }
    }

    static func area(_ district: String) -> CityArea {
        switch district {
        case "Centre": return .centre
        case "Old town": return .oldTown
        case "Outskirts": return .countryside
        default: return .suburbs
        }
    }

    static func placed(_ flips: [HomeFlip], in places: [CityPlaceRead]) -> [String: HomeFlip] {
        let houses: [CityPlaceRead] = places.filter { $0.status == .free && $0.place.kind == .house }.sorted { $0.id < $1.id }
        var found: [String: HomeFlip] = [:]
        for flip in flips.sorted(by: { $0.id < $1.id }) {
            let near: [CityPlaceRead] = houses.filter { $0.place.area == area(flip.district) && found[$0.id] == nil }
            let pool: [CityPlaceRead] = near.isEmpty ? houses.filter { found[$0.id] == nil } : near
            guard !pool.isEmpty else { break }
            found[pool[CityHash.text(flip.id) % pool.count].id] = flip
        }
        return found
    }

    func placed(key: CityKey, homeCity: String, places: [CityPlaceRead]) -> [String: HomeFlip] {
        guard key.cityID == homeCity else { return [:] }
        return CityFlips.placed(mine.filter { $0.countryCode == key.countryCode }, in: places)
    }
}
