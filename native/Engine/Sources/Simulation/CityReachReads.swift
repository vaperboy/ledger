import Foundation
import GameCore
import Businesses
import Countries
import PlayerMarket
import Property

public struct CityCircleShop: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var address: String
    public var trade: String?
    public var mine: Bool
    public var metres: Int
    public var priceLevel: Double?

    public var id: String { placeID }
}

public struct CityCircleSpot: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var name: String
    public var address: String
    public var metres: Int

    public var id: String { placeID }
}

public struct CityWalkingCircle: Equatable, Sendable {
    public var placeID: String
    public var countryCode: String
    public var cityID: String
    public var address: String
    public var area: CityArea
    public var radiusMetres: Int
    public var placeIDs: [String]
    public var homes: Int
    public var residents: Int
    public var workplaces: Int
    public var workers: Int
    public var sameTrade: [CityCircleShop]
    public var otherShops: [CityCircleShop]
    public var stops: [CityCircleSpot]
    public var civic: [CityCircleSpot]
    public var groups: [CityPeopleGroup]
    public var hourlyPassing: [Int]
    public var footfallFactor: Double?
}

public struct CitySite: Equatable, Sendable {
    public var countryCode: String
    public var cityID: String
    public var cityName: String
    public var placeID: String?
    public var address: String?
    public var area: CityArea?

    public init(countryCode: String, cityID: String, cityName: String, placeID: String?, address: String?, area: CityArea?) {
        self.countryCode = countryCode
        self.cityID = cityID
        self.cityName = cityName
        self.placeID = placeID
        self.address = address
        self.area = area
    }
}

public enum CityHaulRange: String, Sendable {
    case sameCity, sameCountry, abroad
}

public struct SupplierHaul: Equatable, Sendable, Identifiable {
    public var sellerID: String
    public var from: CitySite
    public var to: CitySite
    public var port: CityPortKind?
    public var range: CityHaulRange
    public var metres: Int?
    public var mode: TransportCost.Mode
    public var days: Int
    public var shippingPerUnit: Double

    public init(sellerID: String, from: CitySite, to: CitySite, port: CityPortKind?, range: CityHaulRange, metres: Int?, mode: TransportCost.Mode, days: Int, shippingPerUnit: Double) {
        self.sellerID = sellerID
        self.from = from
        self.to = to
        self.port = port
        self.range = range
        self.metres = metres
        self.mode = mode
        self.days = days
        self.shippingPerUnit = shippingPerUnit
    }

    public var id: String { sellerID }
}

public extension GameEngine {
    func walkingCircle(placeID: String, trade: String? = nil, price: Double = 1) -> CityWalkingCircle? {
        let parts = placeID.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return nil }
        guard let live = state.cityTownView(parts[0] + "." + parts[1], data: data, engine: self, holding: [placeID]),
              let here = live.read.place(placeID)?.place,
              let inputs = live.read.customerInputs(for: placeID, priceLevels: live.prices, in: live.map) else { return nil }
        let map = live.map
        let near = live.read.walkable(from: placeID, in: map)
        func metres(_ id: String) -> Int { map.metres(placeID, id) ?? 0 }
        let shops = near.compactMap { read in
            read.holder.map { CityCircleShop(placeID: read.id, address: read.place.address, trade: $0.trade, mine: $0.mine, metres: metres(read.id), priceLevel: live.prices[read.id]) }
        }.sorted { ($0.metres, $0.placeID) < ($1.metres, $1.placeID) }
        func spots(_ match: (String) -> Bool) -> [CityCircleSpot] {
            near.compactMap { read in
                read.civic.flatMap { name in match(name) ? CityCircleSpot(placeID: read.id, name: name, address: read.place.address, metres: metres(read.id)) : nil }
            }.sorted { ($0.metres, $0.placeID) < ($1.metres, $1.placeID) }
        }
        let inside = [here] + near.map(\.place)
        let homes = live.homes(inside.filter { $0.residents() > 0 }.map { (place: $0, distance: map.metres(placeID, $0.id) ?? 0) })
        let stages = Dictionary(homes.map { ($0.placeID, CityResidents.shares($0.surroundings)) }, uniquingKeysWith: { first, _ in first })
        return CityWalkingCircle(
            placeID: placeID, countryCode: parts[0], cityID: parts[1], address: here.address, area: here.area,
            radiusMetres: CityNeighbourhood.walkMetres(), placeIDs: near.map(\.id),
            homes: homes.count, residents: inputs.residents,
            workplaces: inside.filter { $0.workers() > 0 }.count, workers: inputs.workers,
            sameTrade: shops.filter { $0.trade != nil && $0.trade == trade }, otherShops: shops.filter { $0.trade == nil || $0.trade != trade },
            stops: spots { $0 == "Bus stop" }, civic: spots { $0 != "Bus stop" }, groups: CityPeople.groups(inside, stages: stages), hourlyPassing: inputs.hourlyPassing,
            footfallFactor: trade.map { CityFootfall.factor(inputs, trade: $0, price: price, people: live.town.people, passing: live.town.passing) * state.cityLandmarkLift(parts[0] + "." + parts[1]) })
    }

    func whoLivesNearby(companyID: Int) -> CityWalkingCircle? {
        guard let company = state.company(companyID), let placeID = companySite(companyID)?.placeID else { return nil }
        return walkingCircle(placeID: placeID, trade: company.type, price: Pricing.priceIndex(company, World(state: state, data: data)))
    }

    func companySite(_ companyID: Int) -> CitySite? {
        var placed = state
        if let record = state.premisesRecord(ofBusiness: companyID), state.cityPlaceID(of: record.ref) == nil { placed.settleCityPlaces(data: data) }
        guard let company = placed.company(companyID) else { return nil }
        let placeID = placed.premisesRecord(ofBusiness: companyID).flatMap { placed.cityPlaceID(of: $0.ref) }
        let parts = placeID?.split(separator: ".").map(String.init) ?? []
        if let placeID, parts.count > 2 { return citySite(country: parts[0], city: parts[1], placeID: placeID) }
        return citySite(country: company.countryCode, city: company.cityID, placeID: nil)
    }

    func supplierHaul(companyID: Int, good: GoodID, sellerID: String) -> SupplierHaul? {
        guard let company = state.company(companyID), let buyer = companySite(companyID) else { return nil }
        return haul(company: company, buyer: buyer, good: good, sellerID: sellerID, view: cityView(of: buyer))
    }

    func supplierHauls(companyID: Int, good: GoodID, offers: [SupplierOffer]? = nil) -> [String: SupplierHaul] {
        guard let company = state.company(companyID), let buyer = companySite(companyID) else { return [:] }
        var found: [String: SupplierHaul] = [:]
        guard !ServiceHelp.isService(good) else { return found }
        let view = cityView(of: buyer)
        for offer in offers ?? supplierOffers(companyID: companyID, good: good) {
            found[offer.sellerID] = haul(company: company, buyer: buyer, good: good, sellerID: offer.sellerID, view: view)
        }
        return found
    }

    func marketHaul(listingID: Int, companyID: Int) -> SupplierHaul? {
        guard let listing = state.marketWorld.market.listing(listingID), let buyer = companySite(companyID),
              listing.good.map({ !ServiceHelp.isService($0) }) ?? true,
              let row = marketListingRow(listingID), let country = data.countries[listing.countryCode], let start = country.startCity else { return nil }
        let abroad = listing.countryCode != buyer.countryCode
        guard let from = citySite(country: listing.countryCode, city: abroad ? start.id : buyer.cityID, placeID: nil) else { return nil }
        return SupplierHaul(sellerID: listing.seller.computerID, from: from, to: buyer, port: nil, range: range(from, buyer), metres: metres(from, buyer, view: cityView(of: buyer)),
                            mode: mode(from, buyer), days: row.deliveryDays, shippingPerUnit: row.shippingPerUnit)
    }
}

extension GameEngine {
    func citySite(country: String, city: String, placeID: String?) -> CitySite? {
        guard let found = data.countries[country]?.city(city), let profile = cityProfile(cityID: city, countryCode: country) else { return nil }
        let place = placeID.flatMap { CityLayout.place(id: $0, city: profile) }
        return CitySite(countryCode: country, cityID: city, cityName: found.name, placeID: place?.id, address: place?.address, area: place?.area)
    }

    func profiles(_ country: String) -> [CityProfile] {
        data.countries[country].map { found in found.coreCities.filter { CityPoints.point(country: found.code, city: $0.id) != nil }.map { CityProfile(countryCode: found.code, city: $0) } } ?? []
    }

    private func range(_ from: CitySite, _ to: CitySite) -> CityHaulRange {
        if from.countryCode != to.countryCode { return .abroad }
        return from.cityID == to.cityID ? .sameCity : .sameCountry
    }

    private func cityView(of site: CitySite) -> CityTownView? {
        state.cityTownView(site.countryCode + "." + site.cityID, data: data, engine: self)
    }

    private func metres(_ from: CitySite, _ to: CitySite, view: CityTownView?) -> Int? {
        guard range(from, to) == .sameCity else {
            return CityPoints.kilometres(country: from.countryCode, city: from.cityID, toCountry: to.countryCode, toCity: to.cityID).map { Int(($0 * 1000).rounded()) }
        }
        let middle = from.placeID == nil || to.placeID == nil ? centrePlaceID(from) : nil
        guard let first = from.placeID ?? middle, let second = to.placeID ?? middle else { return nil }
        if let found = view?.map.metres(first, second) { return found }
        guard let profile = cityProfile(cityID: from.cityID, countryCode: from.countryCode) else { return nil }
        let places = [first, second].compactMap { CityLayout.place(id: $0, city: profile) }
        var blocks: [CityArea: Int] = [:]
        for place in places { blocks[place.area] = max(blocks[place.area] ?? 0, place.block + 1) }
        return cityMap(cityID: from.cityID, countryCode: from.countryCode, openBlocks: blocks)?.neighbourhood().metres(first, second)
    }

    private func centrePlaceID(_ site: CitySite) -> String? {
        cityProfile(cityID: site.cityID, countryCode: site.countryCode).flatMap { CityPorts.place($0, .centre, tuning: .bundled)?.id }
    }

    private func mode(_ from: CitySite, _ to: CitySite) -> TransportCost.Mode {
        from.countryCode == to.countryCode ? .road : TransportCost.mode(from: from.countryCode, to: to.countryCode, cargo: .standard)
    }

    private func haul(company: Company, buyer: CitySite, good: GoodID, sellerID: String, view: CityTownView?) -> SupplierHaul? {
        var port: CityPortKind?
        let from: CitySite?
        if state.supplierIsExternal(sellerID) {
            from = Int(sellerID.dropFirst(GameState.externalPrefix.count)).flatMap { companySite($0) }
        } else if state.supplierIsFiller(sellerID) {
            guard let profile = cityProfile(cityID: buyer.cityID, countryCode: buyer.countryCode) else { return nil }
            if GoodsMarket.priceClass(of: good) != nil {
                let found = CityPorts.importPort(for: profile, others: profiles(buyer.countryCode))
                port = found.kind
                from = citySite(country: found.countryCode, city: found.cityID, placeID: found.placeID)
            } else {
                from = citySite(country: buyer.countryCode, city: buyer.cityID, placeID: CityPorts.firmPlace(seller: sellerID, among: [profile])?.place.id)
            }
        } else {
            from = CityPorts.firmPlace(seller: sellerID, among: profiles(company.countryCode)).flatMap {
                citySite(country: $0.city.countryCode, city: $0.city.cityID, placeID: $0.place.id)
            }
        }
        guard let from else { return nil }
        return SupplierHaul(sellerID: sellerID, from: from, to: buyer, port: port, range: range(from, buyer), metres: metres(from, buyer, view: view),
                            mode: mode(from, buyer), days: SupplyOrders.byHand(company) ? SupplyOrders.leadDays(state, sellerID: sellerID, good: good) : state.supplierShownDays(sellerID: sellerID, good: good), shippingPerUnit: 0)
    }
}
