import Foundation
import GameCore
import Businesses
import Countries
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

    public init(placeID: String, name: String, mine: Bool, tenure: CityTenure, companyKey: String? = nil, askPrice: Int? = nil) {
        self.placeID = placeID
        self.name = name
        self.mine = mine
        self.tenure = tenure
        self.companyKey = companyKey
        self.askPrice = askPrice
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

    public var id: Int { area.rawValue }
}

public struct CityMapRead: Equatable, Sendable {
    public var countryCode: String
    public var cityID: String
    public var cityName: String
    public var layoutVersion: Int
    public var areas: [CityAreaRead]
    public var places: [CityPlaceRead]

    public func place(_ id: String) -> CityPlaceRead? { places.first { $0.id == id } }

    public func free(suiting trade: String? = nil) -> [CityPlaceRead] {
        places.filter { read in read.status == .free && (trade.map { read.place.suits(trade: $0) } ?? true) }
    }
}

public extension GameEngine {
    func cityProfile(cityID: String? = nil, countryCode: String? = nil) -> CityProfile? {
        let code = countryCode ?? state.homeCountryCode
        guard let country = data.countries[code], let city = country.city(cityID ?? state.player.cityID) else { return nil }
        return CityProfile(countryCode: code, city: city)
    }

    func cityMap(cityID: String? = nil, countryCode: String? = nil, holders: [CityHolder] = [], openBlocks: [CityArea: Int] = [:]) -> CityMapRead? {
        guard let profile = cityProfile(cityID: cityID, countryCode: countryCode), let country = data.countries[profile.countryCode] else { return nil }
        var byPlace = Dictionary(state.localCityHolders().map { ($0.placeID, $0) }, uniquingKeysWith: { first, _ in first })
        for holder in holders { byPlace[holder.placeID] = holder }

        var blocks: [CityArea: Int] = [:]
        for area in CityArea.allCases {
            var open = max(openBlocks[area] ?? 0, CityLayout.initialBlocks(profile, area))
            for id in byPlace.keys {
                if let place = CityLayout.place(id: id, city: profile), place.area == area { open = max(open, place.block + 1) }
            }
            blocks[area] = open
        }

        var areas: [CityAreaRead] = []
        var reads: [CityPlaceRead] = []
        for area in CityArea.allCases {
            let places = CityLayout.places(profile, area, blocks: 0..<(blocks[area] ?? 0))
            let held = places.filter { byPlace[$0.id]?.mine == true }.count
            let taken = places.filter { byPlace[$0.id] != nil }.count
            for place in places {
                let holder = byPlace[place.id]
                let mine = holder?.mine == true
                reads.append(CityPlaceRead(
                    place: place,
                    status: holder == nil ? .free : mine ? .mine : .taken,
                    holder: holder,
                    price: CityHoldingRules.askingPrice(place, heldAlready: held, open: places.count),
                    monthlyRent: CityHoldingRules.askingRent(place, heldAlready: held, open: places.count),
                    monthlyLandTax: CityHoldingRules.monthlyLandTax(value: place.basePrice, held: mine ? held : held + 1, open: places.count)))
            }
            areas.append(CityAreaRead(
                area: area, name: area.name(), openBlocks: blocks[area] ?? 0, places: places.count, free: places.count - taken, mine: held,
                share: CityHoldingRules.share(held: held, open: places.count),
                priceMultiplier: Double(CityHoldingRules.priceMultiplierMille(held: held + 1, open: places.count)) / 1000,
                yearlyLandTaxRate: Double(CityHoldingRules.landTaxPpm(held: held, open: places.count)) / 1_000_000))
        }
        return CityMapRead(countryCode: profile.countryCode, cityID: profile.cityID, cityName: country.city(profile.cityID)?.name ?? profile.cityID,
                           layoutVersion: CityTuning.bundled.rules.layoutVersion, areas: areas, places: reads)
    }

    func cityResaleAllowed(price: Int, place: CityPlace) -> Bool {
        PriceBand.contains(Double(price), reference: Double(place.basePrice))
    }
}
