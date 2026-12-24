import Foundation
import GameCore
import Businesses
import Countries
import Property

public enum CityFootfall {
    static let crowdPower = 0.35
    static let passingPower = 0.2
    static let sameTradeSplit = 0.2
    static let otherLift = 0.01
    static let otherMost = 6
    static let priceSpan = 0.1
    static let stopLift = 0.08
    static let lowest = 0.6
    static let highest = 1.45
    static let samples = 40

    public struct Town: Sendable {
        var read: CityMapRead
        var people: Double
        var passing: Double
        var index: [String: Int]
        var map: CityNeighbourhood
    }

    struct Live {
        var town: Town
        var read: CityMapRead
        var prices: [String: Double]
    }

    static func town(_ found: CityMapRead) -> Town {
        var read = found
        for index in read.places.indices { read.places[index].holder = nil }
        let shops = read.places.filter { $0.place.role == .firm || $0.place.role == .ready }.map(\.id)
        let step = max(1, shops.count / samples)
        var people = 0.0, passing = 0.0, count = 0.0
        let map = read.neighbourhood()
        for start in stride(from: 0, to: shops.count, by: step) {
            guard let inputs = read.customerInputs(for: shops[start], in: map) else { continue }
            people += Double(inputs.residents + inputs.workers)
            passing += Double(inputs.hourlyPassing.reduce(0, +))
            count += 1
        }
        let index = Dictionary(read.places.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        return Town(read: read, people: people / max(1, count), passing: passing / max(1, count), index: index, map: map)
    }

    public static func factor(_ inputs: CityCustomerInputs, trade: String?, price: Double, people: Double, passing: Double) -> Double {
        let around = Double(inputs.residents + inputs.workers)
        var found = min(1.3, max(0.75, pow((around + 1) / (people + 1), crowdPower)))
        found *= min(1.1, max(0.9, pow((Double(inputs.hourlyPassing.reduce(0, +)) + 1) / (passing + 1), passingPower)))
        let same = inputs.neighbours.filter { $0.trade != nil && $0.trade == trade }
        let others = inputs.neighbours.count - same.count
        found /= 1 + sameTradeSplit * Double(same.count)
        found *= 1 + otherLift * Double(min(others, otherMost))
        let asked = same.compactMap(\.priceLevel)
        if !asked.isEmpty && price > 0 {
            let average = asked.reduce(0, +) / Double(asked.count)
            found *= min(1 + priceSpan, max(1 - priceSpan, average / price))
        }
        let riders = inputs.transportStops.reduce(0) { $0 + $1.passengers }
        found *= 1 + min(stopLift, Double(riders) / 50_000)
        return min(highest, max(lowest, found))
    }
}

final class CityTownCache: @unchecked Sendable {
    static let shared = CityTownCache()
    private let lock = NSLock()
    private var towns: [String: CityFootfall.Town] = [:]

    func town(_ key: String, make: () -> CityFootfall.Town?) -> CityFootfall.Town? {
        lock.lock()
        defer { lock.unlock() }
        if let found = towns[key] { return found }
        guard let made = make() else { return nil }
        if towns.count >= 8 { towns.removeAll() }
        towns[key] = made
        return made
    }
}

extension GameState {
    mutating func refreshCityFootfall(companies: [Int], data: GameData, engine: GameEngine) {
        var wanted: [(index: Int, place: String)] = []
        for i in companies {
            let company = self.companies[i]
            let premises = self.premises(of: company)
            var placeID: String?
            if Competition.isFootTraffic(premises.kind ?? ""), let record = premisesRecord(ofBusiness: company.id) { placeID = cityPlaceID(of: record.ref) }
            if let placeID {
                wanted.append((i, placeID))
            } else if !company.value(CompanyKey.cityFootfall).isNull {
                self.companies[i].set(CompanyKey.cityFootfall, JSONValue.null)
            }
        }
        guard !wanted.isEmpty else { return }
        var towns: [String: CityFootfall.Live] = [:]
        let world = World(state: self, data: data)
        for (index, placeID) in wanted {
            let parts = placeID.split(separator: ".").map(String.init)
            guard parts.count > 2 else { continue }
            let key = parts[0] + "." + parts[1]
            if towns[key] == nil { towns[key] = liveCityTown(country: parts[0], city: parts[1], engine: engine, world: world) }
            guard let held = towns[key], let inputs = held.read.customerInputs(for: placeID, priceLevels: held.prices, in: held.town.map) else { continue }
            let company = self.companies[index]
            let found = CityFootfall.factor(inputs, trade: company.type, price: Pricing.priceIndex(company, world), people: held.town.people, passing: held.town.passing)
            self.companies[index].set(CompanyKey.cityFootfall, .number((found * 1000).rounded() / 1000))
        }
    }

    func liveCityTown(country: String, city: String, placeID: String? = nil, engine: GameEngine, world: World) -> CityFootfall.Live? {
        let key = country + "." + city
        guard var base = CityTownCache.shared.town(key, make: {
            engine.cityBaseRead(cityID: city, countryCode: country).map(CityFootfall.town)
        }) else { return nil }
        if let placeID, base.index[placeID] == nil, let profile = engine.cityProfile(cityID: city, countryCode: country),
           let place = CityLayout.place(id: placeID, city: profile),
           let wider = engine.cityMap(cityID: city, countryCode: country, openBlocks: [place.area: place.block + 1]) {
            base = CityFootfall.town(wider)
        }
        var read = base.read
        var prices: [String: Double] = [:]
        var holders: [String: CityHolder] = [:]
        for (place, trade) in cityNeighbours(key) {
            holders[place] = CityHolder(placeID: place, name: "", mine: false, tenure: .lease, trade: trade)
        }
        for holder in localCityHolders() {
            holders[holder.placeID] = holder
            if let company = companies.first(where: { "own.\($0.id)" == holder.companyKey }) { prices[holder.placeID] = Pricing.priceIndex(company, world) }
        }
        for (place, holder) in holders {
            if let at = base.index[place] { read.places[at].holder = holder }
        }
        return CityFootfall.Live(town: base, read: read, prices: prices)
    }

    public func cityNeighbours(_ key: String) -> [String: String] {
        var found: [String: String] = [:]
        if case .object(let towns)? = rest[StateKey.cityNeighbours], case .object(let listed)? = towns[key] {
            for (place, trade) in listed { found[place] = trade.string }
        }
        return found
    }
}

public extension GameEngine {
    func cityBaseRead(cityID: String, countryCode: String) -> CityMapRead? {
        cityMap(cityID: cityID, countryCode: countryCode)
    }

    mutating func rememberCityNeighbours(_ key: String, holders: [CityHolder]) {
        update { s, _, _ in
            var towns: [String: JSONValue] = [:]
            if case .object(let held)? = s.rest[StateKey.cityNeighbours] { towns = held }
            var listed: [String: JSONValue] = [:]
            for holder in holders where !holder.mine {
                if let trade = holder.trade { listed[holder.placeID] = .string(trade) }
            }
            towns[key] = .object(listed)
            s.rest[StateKey.cityNeighbours] = .object(towns)
        }
    }
}
