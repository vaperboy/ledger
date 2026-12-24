import Foundation
import GameCore
import Countries
import Businesses

public struct TradeSupply: Equatable, Sendable, Identifiable {
    public var id: String { tradeID }
    public var tradeID: String
    public var name: String
    public var noun: String
    public var cityID: String
    public var cityName: String
    public var open: Int
    public var held: Int
    public var capacity: Int
    public var peoplePerBusiness: Int
    public var reason: String

    public var shortage: Double { clamp(Double(capacity - open - held) / Double(max(1, capacity)), -1, 1) }
}

public struct CityTradeCount: Equatable, Sendable {
    public var open: Int
    public var held: Int
    public init(open: Int, held: Int = 0) {
        self.open = open
        self.held = held
    }
}

public enum TradeSupplyBook {
    public struct Row: Decodable, Equatable, Sendable {
        public var people: Double
        public var one: String
        public var kind: String
    }

    public static let rows: [String: Row] = {
        guard let url = Bundle.module.url(forResource: "trade_supply", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url), let out = try? JSONDecoder().decode([String: Row].self, from: data) else { return [:] }
        return out
    }()

    static let fillFloor = 0.6
    static let fillSpread = 0.32
    static let dailySpread = 0.05
    static let holdersPerBusiness = 4.0

    public static func openCity(_ country: Country) -> Country.City {
        country.cities.max { $0.population < $1.population } ?? country.cities[0]
    }

    static func capacity(_ row: Row, city: Country.City) -> Int { max(1, Int(saturating: jsRound(city.population * 1000 / row.people))) }

    static func modelledFill(tradeID: String, countryCode: String, cityID: String, day: Int) -> Double {
        let week = HashedRandom.first("supply:\(countryCode):\(cityID):\(tradeID):w\(day / 7)")
        let today = HashedRandom.first("supply:\(countryCode):\(cityID):\(tradeID):d\(day)")
        return fillFloor + fillSpread * week + dailySpread * today
    }

    static func rounded(_ people: Double) -> Int {
        guard people >= 100 else { return max(1, Int(saturating: jsRound(people))) }
        let step = pow(10, floor(log10(people)) - 1)
        return Int(saturating: jsRound(people / step) * step)
    }
}

public extension GameEngine {
    var openCityID: String { TradeSupplyBook.openCity(homeCountry).id }

    func tradeID(named name: String) -> String? {
        let wanted = name.lowercased()
        return data.catalog.all.first { $0.name.lowercased() == wanted }?.id
    }

    func tradeSupply(day: Int, counts: [String: CityTradeCount]? = nil, tradeIDs: [String]? = nil) -> [TradeSupply] {
        let country = homeCountry
        let city = TradeSupplyBook.openCity(country)
        let tables = data.balance.cityMarket
        let wanted: [Trade] = tradeIDs.map { ids in ids.compactMap { data.catalog[$0] } } ?? data.catalog.all.filter { SpecialFamilies.isStartable($0) }
        return wanted.compactMap { (bd: Trade) -> TradeSupply? in
            guard let row = TradeSupplyBook.rows[bd.id] else { return nil }
            let capacity = TradeSupplyBook.capacity(row, city: city)
            var fill = TradeSupplyBook.modelledFill(tradeID: bd.id, countryCode: country.code, cityID: city.id, day: day)
            if let market = state.rest[StateKey.cityMarkets]?[bd.id + "|" + city.id], !market.isNull {
                fill *= clamp(market["n"].double / CityMarket.expectedRivals(trade: bd, country: country, city: city, tables: tables), 0.6, 1.3)
            }
            let own = state.companies.filter { $0.status == .open && $0.type == bd.id && $0.cityID == city.id }.count
            let real = counts.map { $0[bd.id]?.open ?? 0 } ?? own
            let open = max(1, Int(saturating: jsRound(Double(capacity) * fill))) + real
            let held = Int(saturating: jsRound(Double(counts?[bd.id]?.held ?? 0) / TradeSupplyBook.holdersPerBusiness))
            let people = TradeSupplyBook.rounded(city.population * 1000 / Double(open))
            return TradeSupply(tradeID: bd.id, name: bd.name, noun: row.one, cityID: city.id, cityName: city.name, open: open, held: held, capacity: capacity,
                               peoplePerBusiness: people, reason: "1 \(row.one) for every \(NumberStyle.home.number(Double(people))) people")
        }
    }
}
