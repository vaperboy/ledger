import Foundation
import GameCore
import Countries

public struct RealCompany: Equatable, Sendable {
    public var name: String, owner: String, trade: String, city: String, countryCode: String, size: Double, id: String
    public var priceLevel: Int, rank: Int, placeID: String
    public init(name: String, owner: String, trade: String, city: String, countryCode: String, size: Double = 1, id: String = "", priceLevel: Int = 0, rank: Int = 0, placeID: String = "") {
        self.priceLevel = priceLevel; self.rank = rank; self.placeID = placeID
        self.id = id; self.name = name; self.owner = owner; self.trade = trade; self.city = city; self.countryCode = countryCode; self.size = size
    }
}

public enum RealPlayers {
    public static func isShared(_ s: GameState) -> Bool { s.rest["sharedRivals"]?.bool == true }

    public static func set(_ s: inout GameState, _ list: [RealCompany], shared: Bool = false) {
        if isShared(s), !shared, var markets = s.rest[StateKey.cityMarkets] {
            for key in markets.object.keys { markets[key][Competitors.membersKey] = .null }
            s.rest[StateKey.cityMarkets] = markets
        }
        s.rest["sharedRivals"] = shared ? .bool(true) : nil
        let sorted = list.sorted { ($0.countryCode, $0.city, $0.trade, $0.name) < ($1.countryCode, $1.city, $1.trade, $1.name) }
        s.rest["real"] = .array(sorted.map {
            .object(["name": .string($0.name), "owner": .string($0.owner), "trade": .string($0.trade), "city": .string($0.city),
                     "cc": .string($0.countryCode), "size": .number($0.size), "id": .string($0.id),
                     "pl": .number(Double($0.priceLevel)), "rank": .number(Double($0.rank)), "at": .string($0.placeID)])
        })
    }

    static func matching(_ s: GameState, key: String, trade bd: Trade, countryCode: String, data: GameData) -> [RealCompany] {
        guard let list = s.rest["real"]?.array, !list.isEmpty else { return [] }
        let cityID = String(key.split(separator: "|", maxSplits: 1).last ?? "")
        guard let cityName = data.countries.city(cityID, preferring: countryCode)?.city.name else { return [] }
        return list.compactMap { j -> RealCompany? in
            guard j["cc"].string == countryCode, j["trade"].string.lowercased() == bd.name.lowercased(), j["city"].string.lowercased() == cityName.lowercased() else { return nil }
            return RealCompany(name: j["name"].string, owner: j["owner"].string, trade: j["trade"].string, city: j["city"].string, countryCode: countryCode,
                               size: j["size"].double > 0 ? j["size"].double : 1, id: j["id"].string,
                               priceLevel: j["pl"].int, rank: j["rank"].int, placeID: j["at"].string)
        }
    }
}
