import Foundation
import GameCore
import Businesses
import Countries
import Property

public struct CityDeed: Codable, Equatable, Sendable {
    public var placeID: String
    public var countryCode: String
    public var cityID: String
    public var tenure: CityTenure
    public var price: Int
    public var companyID: Int?

    public init(placeID: String, countryCode: String, cityID: String, tenure: CityTenure, price: Int = 0, companyID: Int? = nil) {
        self.placeID = placeID
        self.countryCode = countryCode
        self.cityID = cityID
        self.tenure = tenure
        self.price = price
        self.companyID = companyID
    }
}

public struct CityRegistrationItem: Codable, Equatable, Sendable {
    public var kind: String
    public var itemID: Int
    public var countryCode: String
    public var cityID: String
    public var area: Int
    public var placeID: String
    public var tenure: CityTenure
    public var companyKey: String?

    enum CodingKeys: String, CodingKey {
        case kind, itemID = "id", countryCode = "country", cityID = "city", area, placeID = "place", tenure, companyKey = "company"
    }
}

public struct CityPlacement: Codable, Equatable, Sendable {
    public var kind: String
    public var itemID: Int
    public var placeID: String

    public init(kind: String, itemID: Int, placeID: String) {
        self.kind = kind
        self.itemID = itemID
        self.placeID = placeID
    }

    enum CodingKeys: String, CodingKey {
        case kind, itemID = "id", placeID = "place"
    }
}

struct CityWish {
    var profile: CityProfile
    var area: CityArea
    var kinds: [CityPlaceKind]
    var squareMetres: Double
    var monthlyRent = 0.0

    func distance(to place: CityPlace) -> Double {
        let size = squareMetres > 0 ? abs(Double(place.usableM2) - squareMetres) / squareMetres : 0
        let rent = monthlyRent > 0 ? abs(Double(place.baseRent) - monthlyRent) / monthlyRent : 0
        return rent * 4 + size
    }
}

extension GameState {
    func cityRecords() -> [HoldingRecord] {
        let mine = playerOwner
        let rented = Set(leases.filter { $0.tenant == mine }.map(\.building))
        return holdings.records.filter { record in
            (record.ref.kind == .building || record.ref.kind == .plot) && (record.owner == mine || record.usedBy != nil || rented.contains(record.ref))
        }.sorted { ($0.ref.kind.rawValue, $0.ref.id) < ($1.ref.kind.rawValue, $1.ref.id) }
    }

    public func cityPlaceID(of ref: AssetRef) -> String? { holdings.record(ref)?.detail[BuildingDetail.cityPlace]?.string }

    public func cityRecord(placeID: String) -> HoldingRecord? {
        cityRecords().first { $0.detail[BuildingDetail.cityPlace]?.string == placeID }
    }

    public func localCityHolders() -> [CityHolder] {
        cityRecords().compactMap { record in
            guard let id = record.detail[BuildingDetail.cityPlace]?.string else { return nil }
            return CityHolder(placeID: id, name: player.name, mine: true, tenure: record.owner == playerOwner ? .own : .lease,
                              companyKey: record.usedBy.map { "own.\($0)" })
        }
    }

    func cityProfile(of record: HoldingRecord, data: GameData) -> CityProfile? {
        let plot = self.plot(record) ?? record.detail[BuiltDetail.plot]?.decoded(as: Plot.self)
        let company = record.usedBy.flatMap { self.company($0) }
        let code = plot?.country ?? record.detail[BuildingDetail.country]?.string ?? company?.countryCode ?? homeCountryCode
        let cityID = plot?.city ?? record.detail[BuildingDetail.city]?.string ?? company?.cityID ?? player.cityID
        let country = data.countries.resolve(code, orHome: homeCountryCode)
        guard let city = country.city(cityID) ?? country.cities.first else { return nil }
        return CityProfile(countryCode: country.code, city: city)
    }

    func cityWish(for record: HoldingRecord, data: GameData) -> CityWish? {
        guard let profile = cityProfile(of: record, data: data) else { return nil }
        let detail = record.detail
        let plot = self.plot(record) ?? detail[BuiltDetail.plot]?.decoded(as: Plot.self)
        let built = detail[BuiltDetail.kind].flatMap { BuildingKind(rawValue: $0.string) }
        let premises = detail[BuildingDetail.placeKind]?.string
        let company = record.usedBy.flatMap { self.company($0) }
        let squareMetres = plot?.sizeM2 ?? detail[BuildingDetail.squareMetres]?.double ?? 0

        if record.ref.kind == .plot {
            return CityWish(profile: profile, area: Self.area(district: plot?.district, kind: intendedKind(ofPlot: record.ref)), kinds: [.emptyPlot], squareMetres: squareMetres)
        }
        if let built {
            let kind: CityPlaceKind
            switch built {
            case .house, .apartments, .mansion: kind = .house
            case .hotel, .casino, .restaurant, .shop: kind = .shopBuilding
            case .office, .dataCentre: kind = .office
            case .factory, .warehouse: kind = .warehouse
            case .farm: kind = .farm
            case .parking: kind = .emptyPlot
            }
            return CityWish(profile: profile, area: Self.area(district: plot?.district, kind: built), kinds: [kind], squareMetres: squareMetres)
        }
        if let premises {
            let tiers: [CityArea] = [.suburbs, .suburbs, .riverside, .oldTown, .centre]
            let tier = detail[BuildingDetail.tierIndex]?.int
            var area = tier.map { tiers[min(max($0, 0), tiers.count - 1)] } ?? .riverside
            let kinds: [CityPlaceKind]
            switch premises {
            case "office", "clinic": kinds = [.office]
            case "industrial", "warehouse":
                kinds = [.warehouse]
                area = .harbour
            case "yard":
                let grows = ["farm", "vineyard"].contains(company?.type ?? "")
                kinds = grows ? [.farm] : [.emptyPlot]
                area = grows ? .countryside : .harbour
            case "slope":
                kinds = [.forest]
                area = .countryside
            default: kinds = [.shopBuilding]
            }
            return CityWish(profile: profile, area: area, kinds: kinds, squareMetres: squareMetres, monthlyRent: self.premises(of: record).monthlyRent)
        }
        let commercial = detail["kind"]?.string == "com"
        return CityWish(profile: profile, area: commercial ? .oldTown : .suburbs, kinds: [commercial ? .office : .house], squareMetres: 0)
    }

    static func area(district: String?, kind: BuildingKind?) -> CityArea {
        switch district {
        case CityArea.centre.name(): return .centre
        case CityArea.oldTown.name(): return .oldTown
        case CityArea.riverside.name(): return .riverside
        default:
            switch kind {
            case .warehouse, .factory, .dataCentre: return .harbour
            case .farm: return .countryside
            default: return .suburbs
            }
        }
    }

    public mutating func settleCityPlaces(data: GameData) {
        let records = cityRecords()
        let waiting = records.filter { $0.detail[BuildingDetail.cityPlace] == nil }
        guard !waiting.isEmpty else { return }
        var taken = Set(records.compactMap { $0.detail[BuildingDetail.cityPlace]?.string })
        var layouts: [String: [CityPlace]] = [:]
        for record in waiting {
            guard let wish = cityWish(for: record, data: data), let place = Self.freePlace(wish, taken: taken, layouts: &layouts) else { continue }
            taken.insert(place.id)
            setBuildingDetail(record.ref, BuildingDetail.cityPlace, .string(place.id))
        }
    }

    static func freePlace(_ wish: CityWish, taken: Set<String>, layouts: inout [String: [CityPlace]]) -> CityPlace? {
        guard wish.monthlyRent > 0 else { return freePlace(wish, in: wish.area, taken: taken, layouts: &layouts) }
        var best: (score: Double, place: CityPlace)?
        for area in CityArea.allCases where area == wish.area || CityTuning.bundled.area(area).mix.contains(where: { wish.kinds.contains($0.kind) }) {
            guard let place = freePlace(wish, in: area, taken: taken, layouts: &layouts) else { continue }
            let score = wish.distance(to: place) + (area == wish.area ? 0 : 0.1)
            if score < (best?.score ?? .infinity) { best = (score, place) }
        }
        return best?.place
    }

    static func freePlace(_ wish: CityWish, in area: CityArea, taken: Set<String>, layouts: inout [String: [CityPlace]]) -> CityPlace? {
        let profile = wish.profile
        let key = "\(profile.countryCode).\(profile.cityID).\(area.rawValue)"
        let offersKind = CityTuning.bundled.area(area).mix.contains { wish.kinds.contains($0.kind) }
        var places = layouts[key] ?? CityLayout.places(profile, area, blocks: 0..<CityLayout.initialBlocks(profile, area))
        var blocks = max(CityLayout.initialBlocks(profile, area), (places.last?.block ?? 0) + 1)
        while true {
            let free = places.filter { !taken.contains($0.id) && (!offersKind || wish.kinds.contains($0.kind)) }
            if let best = free.min(by: { (wish.distance(to: $0), $0.block, $0.lot) < (wish.distance(to: $1), $1.block, $1.lot) }) {
                layouts[key] = places
                return best
            }
            guard blocks < CityLayout.blockLimit(area) else { return nil }
            let next = min(CityLayout.blockLimit(area), blocks + CityLayout.blocksPerCycle(area))
            places += CityLayout.places(profile, area, blocks: blocks..<next)
            blocks = next
        }
    }
}

public extension GameEngine {
    mutating func settleCity() {
        update { s, d, _ in s.settleCityPlaces(data: d) }
    }

    mutating func cityRegistrationItems() -> [CityRegistrationItem] {
        settleCity()
        return state.cityRecords().compactMap { record in
            guard let id = record.detail[BuildingDetail.cityPlace]?.string, let profile = state.cityProfile(of: record, data: data),
                  let place = CityLayout.place(id: id, city: profile) else { return nil }
            return CityRegistrationItem(kind: record.ref.kind.rawValue, itemID: record.ref.id, countryCode: profile.countryCode, cityID: profile.cityID,
                                        area: place.area.rawValue, placeID: id, tenure: record.owner == state.playerOwner ? .own : .lease,
                                        companyKey: record.usedBy.map { "own.\($0)" })
        }
    }

    mutating func applyCityPlacements(_ placements: [CityPlacement]) {
        update { s, d, _ in
            for placement in placements {
                guard let kind = AssetKind(rawValue: placement.kind) else { continue }
                s.setBuildingDetail(AssetRef(kind: kind, id: placement.itemID), BuildingDetail.cityPlace, .string(placement.placeID))
            }
            s.settleCityPlaces(data: d)
        }
    }

    @discardableResult
    mutating func adoptCityDeed(_ deed: CityDeed) -> AssetRef? {
        settleCity()
        if let held = state.cityRecord(placeID: deed.placeID) { return held.ref }
        guard let profile = cityProfile(cityID: deed.cityID, countryCode: deed.countryCode), let place = CityLayout.place(id: deed.placeID, city: profile) else { return nil }
        var result: AssetRef?
        update { s, d, _ in result = s.addCityHolding(deed, place: place, data: d) }
        return result
    }

    @discardableResult
    mutating func releaseCityDeed(placeID: String) -> Bool {
        settleCity()
        var released = false
        update { s, _, _ in released = s.releaseCityHolding(placeID: placeID) }
        return released
    }
}

extension GameState {
    mutating func releaseCityHolding(placeID: String) -> Bool {
        guard let record = cityRecord(placeID: placeID), !isUnderContract(record.ref) else { return false }
        if record.usedBy != nil { releaseLocation(record.ref) }
        for i in loans.indices where loans[i].security == record.ref { loans[i].security = nil }
        _ = try? holdings.remove(record.ref)
        return true
    }

    mutating func addCityHolding(_ deed: CityDeed, place: CityPlace, data: GameData) -> AssetRef? {
        let district = place.area.district()
        ensureDistricts(country: deed.countryCode, city: deed.cityID)
        let index = districtIndex(country: deed.countryCode, city: deed.cityID, name: district)
        let owned = deed.tenure == .own
        let price = Double(deed.price > 0 ? deed.price : place.basePrice)
        let id = makeID()
        let company = deed.companyID.flatMap { self.company($0) }
        let plot = Plot(id: id, country: deed.countryCode, city: deed.cityID, district: district, sizeM2: Double(place.landM2), price: price, districtIndexAtPricing: index)
        let ref: AssetRef

        if owned && place.isLandOnly && company == nil {
            ref = plot.assetRef
            addPlot(plot, intendedKind: .house, value: price)
        } else if owned && place.kind == .house {
            let kind: BuildingKind = place.floorM2 >= 600 ? .apartments : place.floorM2 >= 240 ? .mansion : .house
            let building = Building(id: id, owner: playerOwner, kind: kind, plot: plot, floors: max(1, place.floors), buildCost: price, use: .empty)
            ref = building.assetRef
            writeBuilding(building, value: price)
        } else {
            ref = AssetRef(kind: .building, id: id)
            let premises = place.uses.first
            let tiers: [CityArea: Int] = [.centre: 4, .oldTown: 3, .riverside: 2, .suburbs: 1, .harbour: 1, .countryside: 0]
            var detail: [String: JSONValue] = [
                BuildingDetail.squareMetres: .number(Double(place.usableM2)), BuildingDetail.city: .string(deed.cityID),
                BuildingDetail.country: .string(deed.countryCode), BuildingDetail.title: .string(place.address),
                BuildingDetail.tierName: .string(place.area.name()), BuildingDetail.tierIndex: .number(Double(tiers[place.area] ?? 1))]
            if let premises { detail[BuildingDetail.placeKind] = .string(premises) }
            if owned {
                detail[BuildingDetail.value] = .number(price)
                detail[BuildingDetail.cost] = .number(price)
            }
            guard (try? holdings.add(HoldingRecord(ref: ref, owner: owned ? playerOwner : .player("city"), detail: detail))) != nil else { return nil }
        }
        setBuildingDetail(ref, BuildingDetail.cityPlace, .string(place.id))
        setBuildingDetail(ref, BuildingDetail.title, .string(place.address))
        if let company, ref.kind == .building, place.uses.first != nil {
            if premisesRecord(ofBusiness: company.id) == nil { useBuilding(ref, forBusiness: company.id) } else { addLocation(ref, toBusiness: company.id) }
            ensureMainLocation(ofBusiness: company.id)
        }
        return ref
    }
}
