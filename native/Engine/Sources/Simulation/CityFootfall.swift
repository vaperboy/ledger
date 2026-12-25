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

    struct Parts: Sendable {
        var crowd: Double
        var passing: Double
        var sameTrade: Double
        var others: Double
        var price: Double
        var stops: Double

        var factor: Double { min(highest, max(lowest, crowd * passing * sameTrade * others * price * stops)) }
    }

    static func parts(_ inputs: CityCustomerInputs, trade: String?, price: Double, people: Double, passing: Double) -> Parts {
        let around = Double(inputs.residents + inputs.workers)
        let crowd = min(1.3, max(0.75, pow((around + 1) / (people + 1), crowdPower)))
        let street = min(1.1, max(0.9, pow((Double(inputs.hourlyPassing.reduce(0, +)) + 1) / (passing + 1), passingPower)))
        let same = inputs.neighbours.filter { $0.trade != nil && $0.trade == trade }
        let others = inputs.neighbours.count - same.count
        let asked = same.compactMap(\.priceLevel)
        var priced = 1.0
        if !asked.isEmpty && price > 0 {
            let average = asked.reduce(0, +) / Double(asked.count)
            priced = min(1 + priceSpan, max(1 - priceSpan, average / price))
        }
        let riders = inputs.transportStops.reduce(0) { $0 + $1.passengers }
        return Parts(crowd: crowd, passing: street, sameTrade: 1 / (1 + sameTradeSplit * Double(same.count)),
                     others: 1 + otherLift * Double(min(others, otherMost)), price: priced, stops: 1 + min(stopLift, Double(riders) / 50_000))
    }

    public static func factor(_ inputs: CityCustomerInputs, trade: String?, price: Double, people: Double, passing: Double) -> Double {
        parts(inputs, trade: trade, price: price, people: people, passing: passing).factor
    }
}

struct CityTownView {
    var town: CityFootfall.Town
    var read: CityMapRead
    var map: CityNeighbourhood
    var prices: [String: Double]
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
        refreshStaffTravel(companies: companies, engine: engine)
        var wanted: [(index: Int, place: String, walkIn: Bool)] = []
        for i in companies {
            let company = self.companies[i]
            let premises = self.premises(of: company)
            let walkIn = Competition.isFootTraffic(premises.kind ?? "") || AreaTuning.bundled.crowd.earnShare[company.type] != nil
            let placeID = premisesRecord(ofBusiness: company.id).flatMap { $0.detail[BuildingDetail.centre]?.string ?? cityPlaceID(of: $0.ref) }
            if let placeID { wanted.append((i, placeID, walkIn)) } else { clearCityStaffHomes(companyIndex: i) }
            if (placeID == nil || !walkIn) && !company.value(CompanyKey.cityFootfall).isNull {
                self.companies[i].set(CompanyKey.cityFootfall, JSONValue.null)
            }
        }
        guard !wanted.isEmpty else { return }
        var towns: [String: CityTownView] = [:]
        let world = World(state: self, data: data)
        for (index, placeID, walkIn) in wanted {
            guard let key = Self.cityKey(ofPlace: placeID) else { continue }
            if towns[key] == nil { towns[key] = cityTownView(key, data: data, engine: engine) }
            guard let held = towns[key] else { continue }
            refreshCityStaffHomes(companyIndex: index, placeID: placeID, view: held)
            guard walkIn, let inputs = held.read.customerInputs(for: placeID, transportStops: cityStops(key, map: held.map), priceLevels: held.prices, in: held.map) else { continue }
            let company = self.companies[index]
            let foot = !Competition.isFootTraffic(premisesKind(company)) ? 1 : cityParkLift(key, placeID: placeID, map: held.map,
                                     on: CityFootfall.factor(inputs, trade: company.type, price: Pricing.priceIndex(company, world), people: held.town.people, passing: held.town.passing)) * cityLandmarkLift(key)
            let area = CityAreaView(read: held.read, map: held.map, built: areaBuilt(), rise: areaRiseLevels(key), week: week).footfallPercent(placeID, trade: company.type)
            let inCentre = premisesRecord(ofBusiness: company.id)?.detail[BuildingDetail.centre] != nil
            let pull = inCentre && !company.value(CompanyKey.cityCentre).isNull ? company.value(CompanyKey.cityCentre).double / 1000 : 1
            let total = min(CityFootfall.highest, max(CityFootfall.lowest, foot * pull * Double(area) / 100))
            self.companies[index].set(CompanyKey.cityFootfall, .number((total * 1000).rounded() / 1000))
        }
    }

    static func cityKey(ofPlace placeID: String) -> String? {
        let parts = placeID.split(separator: ".").map(String.init)
        return parts.count > 2 ? parts[0] + "." + parts[1] : nil
    }

    func cityTownView(_ key: String, data: GameData, engine: GameEngine, holding placeID: String? = nil) -> CityTownView? {
        let parts = key.split(separator: ".").map(String.init)
        guard parts.count == 2, var base = CityTownCache.shared.town(key, make: {
            engine.cityBaseRead(cityID: parts[1], countryCode: parts[0]).map(CityFootfall.town)
        }) else { return nil }
        if let placeID, base.index[placeID] == nil, let profile = engine.cityProfile(cityID: parts[1], countryCode: parts[0]),
           let place = CityLayout.place(id: placeID, city: profile),
           let wider = engine.cityMap(cityID: parts[1], countryCode: parts[0], openBlocks: [place.area: place.block + 1]) {
            base = CityFootfall.town(wider)
        }
        let world = World(state: self, data: data)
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
        return CityTownView(town: base, read: read, map: base.map, prices: prices)
    }

    func premisesKind(_ company: Company) -> String { premises(of: company).kind ?? "" }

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
