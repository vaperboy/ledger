import Foundation
import GameCore
import Businesses
import Countries
import Employees
import PlayerMarket
import Property

public enum CityTenure: String, Codable, Sendable {
    case lease, own
}

public struct CityHolder: Codable, Equatable, Sendable {
    public var placeID: String
    public var name: String
    public var mine: Bool
    public var tenure: CityTenure
    public var companyKey: String?
    public var askPrice: Int?
    public var trade: String?
    public var company: String?
    public var style: String?
    public var floors: Int? = nil
    public var floorM2: Int? = nil
    public var joined: String? = nil
    public var look: [String: String]? = nil

    public init(placeID: String, name: String, mine: Bool, tenure: CityTenure, companyKey: String? = nil, askPrice: Int? = nil, trade: String? = nil, company: String? = nil, style: String? = nil,
                floors: Int? = nil, floorM2: Int? = nil, joined: String? = nil, look: [String: String]? = nil) {
        self.placeID = placeID
        self.name = name
        self.mine = mine
        self.tenure = tenure
        self.companyKey = companyKey
        self.askPrice = askPrice
        self.trade = trade
        self.company = company
        self.style = style
        self.floors = floors
        self.floorM2 = floorM2
        self.joined = joined
        self.look = look
    }
}

public enum CityPeopleFaces {
    public static func keys(_ people: [CityPerson]) -> [String: String] {
        let traits: [FaceTraits] = people.map { person in
            let seed = person.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 1_000_003 }
            return FaceTraits.of(id: seed, name: person.name, age: person.age, countryCode: String(person.id.prefix { $0 != "." }))
        }
        var found: [String: String] = [:]
        for (person, key) in zip(people, FaceCatalog.together(traits, style: .casual)) { found[person.id] = key?.string }
        return found
    }
}

public struct CityTownState: Equatable, Sendable {
    public var holders: [CityHolder]
    public var openBlocks: [CityArea: Int]
    public var taxPercent: [CityArea: Int]
    public var demandMille: [CityArea: Int]

    public init(holders: [CityHolder] = [], openBlocks: [CityArea: Int] = [:], taxPercent: [CityArea: Int] = [:], demandMille: [CityArea: Int] = [:]) {
        self.holders = holders
        self.openBlocks = openBlocks
        self.taxPercent = taxPercent
        self.demandMille = demandMille
    }
}

public enum CityPlaceStatus: String, Codable, Sendable {
    case free, mine, taken
}

public struct CityPlaceRead: Equatable, Sendable, Identifiable {
    public var place: CityPlace
    public var status: CityPlaceStatus
    public var holder: CityHolder?
    public var price: Int
    public var monthlyRent: Int
    public var monthlyLandTax: Int
    public var landValue: Int
    public var buildingValue: Int
    public var offer: CityOffer? = nil
    public var countryCode = ""
    public var cityID = ""
    public var zoneName = ""
    public var allowed: [String] = []
    public var hoardingFee = 0

    public var civic: String? { place.civic }
    public var role: CityRole { place.role }

    public func rules(trade: String? = nil) -> CityPlaceRules { CityZones.placeRules(trade: trade ?? holder?.trade, at: place, country: countryCode, city: cityID) }

    public func refusal(trade: String) -> String? { CityZones.refusal(trade: trade, at: place, country: countryCode, city: cityID) }

    public func refusal(building kind: BuildingKind) -> String? {
        CityZones.category(kind).flatMap { CityZones.refusal($0, at: place, country: countryCode, city: cityID) }
    }

    public var customerCapacity: Int { place.customerCapacity }
    public var style: String { holder?.style ?? place.style }

    public var id: String { place.id }
    public var forSaleByPlayer: Bool { status == .taken && holder?.askPrice != nil }
}

public struct CityAreaRead: Equatable, Sendable, Identifiable {
    public var area: CityArea
    public var name: String
    public var openBlocks: Int
    public var places: Int
    public var free: Int
    public var mine: Int
    public var share: Double
    public var priceMultiplier: Double
    public var yearlyLandTaxRate: Double
    public var zoneName = ""
    public var borderBlocks = 0
    public var allowed: [String] = []

    public var id: Int { area.rawValue }
}

public struct CityNeighbour: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var trade: String?
    public var mine: Bool
    public var priceLevel: Double?

    public var id: String { placeID }
}

public struct CityTransportStop: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var passengers: Int

    public init(x: Int, y: Int, passengers: Int) {
        self.x = x
        self.y = y
        self.passengers = passengers
    }
}

public struct CityCustomerInputs: Equatable, Sendable {
    public var placeID: String
    public var residents: Int
    public var workers: Int
    public var neighbours: [CityNeighbour]
    public var transportStops: [CityTransportStop]
    public var hourlyPassing: [Int]
}

public struct CityMapRead: Equatable, Sendable {
    public var countryCode: String
    public var cityID: String
    public var cityName: String
    public var layoutVersion: Int
    public var areas: [CityAreaRead]
    public var places: [CityPlaceRead]

    public func place(_ id: String) -> CityPlaceRead? { places.first { $0.id == id } }

    public func neighbourhood() -> CityNeighbourhood {
        CityNeighbourhood(countryCode: countryCode, cityID: cityID, places: places.map(\.place))
    }

    public func customerInputs(for placeID: String, transportStops: [CityTransportStop] = [], priceLevels: [String: Double] = [:], in known: CityNeighbourhood? = nil) -> CityCustomerInputs? {
        guard let here = place(placeID)?.place else { return nil }
        let map = known ?? neighbourhood()
        let reach = CityTuning.bundled.rules.walkDistance * CityNeighbourhood.walkPerStep
        let near = walkable(from: placeID, in: map)
        let spot = map.plan.spots[placeID]
        return CityCustomerInputs(
            placeID: placeID,
            residents: near.reduce(here.residents()) { $0 + $1.place.residents() },
            workers: near.reduce(here.workers()) { $0 + $1.place.workers() },
            neighbours: near.compactMap { read in
                read.holder.map { CityNeighbour(placeID: read.id, trade: $0.trade, mine: $0.mine, priceLevel: priceLevels[read.id]) }
            },
            transportStops: transportStops.filter { stop in
                guard let spot else { return false }
                let cell = CityPlan.cell, size = spot.side * cell
                let x = stop.x * cell, y = stop.y * cell
                return max(0, max(spot.x - x, x - spot.x - size)) + max(0, max(spot.y - y, y - spot.y - size)) <= reach
            },
            hourlyPassing: here.hourlyProfile())
    }

    public func walkable(from placeID: String, in map: CityNeighbourhood) -> [CityPlaceRead] {
        places.filter { map.walkable(placeID, $0.id) }
    }

    public func free(suiting trade: String? = nil) -> [CityPlaceRead] {
        places.filter { read in read.status == .free && (trade.map { read.place.suits(trade: $0) && read.refusal(trade: $0) == nil } ?? true) }
    }
}

public extension GameEngine {
    func cityProfile(cityID: String? = nil, countryCode: String? = nil) -> CityProfile? {
        let code = countryCode ?? state.homeCountryCode
        guard let country = data.countries[code], let city = country.city(cityID ?? state.player.cityID) else { return nil }
        return CityProfile(countryCode: code, city: city)
    }

    func cityMap(cityID: String? = nil, countryCode: String? = nil, holders: [CityHolder] = [], openBlocks: [CityArea: Int] = [:], taxPercent: [CityArea: Int] = [:], demandMille: [CityArea: Int] = [:]) -> CityMapRead? {
        guard let profile = cityProfile(cityID: cityID, countryCode: countryCode), let country = data.countries[profile.countryCode] else { return nil }
        var placed = state
        placed.settleCityPlaces(data: data)
        var byPlace = Dictionary(placed.localCityHolders().map { ($0.placeID, $0) }, uniquingKeysWith: { first, _ in first })
        for holder in holders { byPlace[holder.placeID] = holder }
        for holder in holders {
            guard let other = holder.joined, byPlace[other] == nil else { continue }
            var same = holder
            same.placeID = other
            (same.floors, same.floorM2, same.joined, same.look, same.askPrice) = (nil, nil, nil, nil, nil)
            byPlace[other] = same
        }
        let offers = placed.cityOfferPlaces(profile, taken: Set(byPlace.keys), data: data)

        var blocks: [CityArea: Int] = [:]
        for area in CityArea.allCases {
            var open = max(openBlocks[area] ?? 0, CityLayout.initialBlocks(profile, area))
            for id in Array(byPlace.keys) + Array(offers.keys) {
                if let place = CityLayout.place(id: id, city: profile), place.area == area { open = max(open, place.block + 1) }
            }
            blocks[area] = open
        }

        var areas: [CityAreaRead] = []
        var reads: [CityPlaceRead] = []
        for area in CityArea.allCases {
            let places = CityLayout.places(profile, area, blocks: 0..<(blocks[area] ?? 0))
            let held = places.filter { byPlace[$0.id]?.mine == true }.count
            let taken = places.filter { $0.role.heldByState || byPlace[$0.id] != nil || offers[$0.id] != nil }.count
            let zoneName = CityZones.name(area, country: profile.countryCode, city: profile.cityID)
            let allowed = CityZones.allowed(area, country: profile.countryCode, city: profile.cityID)
            for place in places {
                let holder = byPlace[place.id]
                let mine = holder?.mine == true
                var shown = place
                if let holder, !holder.mine, let floors = holder.floors, floors > place.floors, place.floors > 0 {
                    shown.floors = floors
                    shown.floorM2 = max(place.floorM2, holder.floorM2 ?? place.floorM2)
                }
                reads.append(CityPlaceRead(
                    place: shown,
                    status: mine ? .mine : holder == nil && offers[place.id] == nil && !place.role.heldByState ? .free : .taken,
                    holder: holder,
                    price: CityHoldingRules.demanded(CityHoldingRules.askingPrice(place, heldAlready: held, open: places.count), mille: demandMille[area]),
                    monthlyRent: CityHoldingRules.demanded(CityHoldingRules.askingRent(place, heldAlready: held, open: places.count), mille: demandMille[area]),
                    monthlyLandTax: CityHoldingRules.monthlyLandTax(value: place.basePrice, held: mine ? held : held + 1, open: places.count, areaTaxPercent: taxPercent[area] ?? 100),
                    landValue: place.landValue(in: profile),
                    buildingValue: place.buildingValue(in: profile),
                    offer: offers[place.id], countryCode: profile.countryCode, cityID: profile.cityID, zoneName: zoneName, allowed: allowed,
                    hoardingFee: CityHoldingRules.demanded(CityHoldingRules.hoardingLevy(place, heldAlready: held, open: places.count), mille: demandMille[area])))
            }
            areas.append(CityAreaRead(
                area: area, name: area.name(), openBlocks: blocks[area] ?? 0, places: places.count, free: places.count - taken, mine: held,
                share: CityHoldingRules.share(held: held, open: places.count),
                priceMultiplier: Double(CityHoldingRules.priceMultiplierMille(held: held + 1, open: places.count)) / 1000,
                yearlyLandTaxRate: Double(CityHoldingRules.landTaxPpm(held: held, open: places.count) * (taxPercent[area] ?? 100)) / 100_000_000,
                zoneName: zoneName, borderBlocks: CityLayout.borderBlocks(profile, area), allowed: allowed))
        }
        return CityMapRead(countryCode: profile.countryCode, cityID: profile.cityID, cityName: country.city(profile.cityID)?.name ?? profile.cityID,
                           layoutVersion: CityTuning.bundled.rules.layoutVersion, areas: areas, places: reads)
    }

    func cityResaleAllowed(price: Int, place: CityPlace) -> Bool {
        PriceBand.contains(Double(price), reference: Double(place.basePrice))
    }
}
