import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Property
import LateGame

public struct CityOffer: Equatable, Sendable {
    public var offerID: String
    public var isSale: Bool
    public var price: Int
    public var landlord: String
    public var title: String
}

public enum CityMapFilter: String, CaseIterable, Sendable, Identifiable {
    case all, freePlots, freeBuildings, mine, forRent, forSale

    public var id: String { rawValue }

    public func keeps(_ read: CityPlaceRead) -> Bool {
        switch self {
        case .all: return true
        case .freePlots: return read.status == .free && read.place.isLandOnly
        case .freeBuildings: return read.status == .free && !read.place.isLandOnly
        case .mine: return read.status == .mine
        case .forRent: return read.offer.map { !$0.isSale } ?? (read.status == .free && !read.place.isLandOnly)
        case .forSale: return read.offer?.isSale == true || read.forSaleByPlayer
        }
    }
}

public enum CityShow: String, CaseIterable, Sendable {
    case rent, buy, mine
}

public enum CitySeller: String, CaseIterable, Sendable, Identifiable {
    case anyone, city, players

    public var id: String { rawValue }
}

public extension CityPlaceRead {
    var forBuying: Bool {
        guard status != .mine else { return false }
        if let offer { return offer.isSale }
        if status == .free { return place.isLandOnly || place.kind == .house }
        return forSaleByPlayer
    }

    var forRenting: Bool {
        guard status != .mine else { return false }
        if let offer { return !offer.isSale }
        return status == .free && !place.isLandOnly && place.kind != .house
    }

    var asked: Int {
        if let offer { return offer.price }
        if status == .taken, let ask = holder?.askPrice { return ask }
        return forBuying ? price : monthlyRent
    }

    var fromCity: Bool { offer == nil && status == .free }

    func shows(_ show: CityShow, from seller: CitySeller = .anyone) -> Bool {
        let wanted: Bool
        switch show {
        case .rent: wanted = forRenting
        case .buy: wanted = forBuying
        case .mine: return status == .mine
        }
        switch seller {
        case .anyone: return wanted
        case .city: return wanted && fromCity
        case .players: return wanted && !fromCity
        }
    }
}

public struct CityPlaceNeed: Equatable, Hashable, Sendable {
    public var companyID: Int?
    public var trade: String?
    public var use: String?
    public var cityID: String
    public var countryCode: String

    public init(companyID: Int? = nil, trade: String? = nil, use: String? = nil, cityID: String, countryCode: String) {
        self.companyID = companyID
        self.trade = trade
        self.use = use
        self.cityID = cityID
        self.countryCode = countryCode
    }

    public func keeps(_ read: CityPlaceRead) -> Bool {
        guard read.status == .free, !read.place.isLandOnly || use == "yard" || use == "slope" else { return false }
        if let use { return read.place.uses.contains(use) && (trade.map { read.refusal(trade: $0) == nil } ?? true) }
        if let trade { return read.place.suits(trade: trade) && read.refusal(trade: trade) == nil }
        return true
    }
}

public struct CityDealTerms: Equatable, Sendable {
    public var monthlyRent: Double
    public var deposit: Double
    public var fitOut: Double
    public var price: Double
    public var downPayment: Double

    public var toRent: Double { deposit + fitOut }
    public var toBuy: Double { downPayment + fitOut }
}

public enum CityDealResult: Equatable, Sendable {
    case done(AssetRef)
    case notEnoughCash
    case taken
    case unsuitable
    case refused
    case reserved(String)

    public var ref: AssetRef? { if case .done(let ref) = self { return ref } else { return nil } }
}

extension GameState {
    func cityOfferPlaces(_ profile: CityProfile, taken: Set<String>, data: GameData) -> [String: CityOffer] {
        var used = taken
        var layouts: [String: [CityPlace]] = [:]
        var out: [String: CityOffer] = [:]
        for offer in premisesOffers(data: data).sorted(by: { $0.listingID < $1.listingID }) where offer.cityID == profile.cityID {
            guard let record = holdings.record(offer.listing.building), record.detail[BuildingDetail.cityPlace] == nil,
                  let wish = cityWish(for: record, data: data), wish.profile.countryCode == profile.countryCode,
                  let place = Self.freePlace(wish, taken: used, layouts: &layouts) else { continue }
            used.insert(place.id)
            out[place.id] = CityOffer(offerID: offer.id, isSale: offer.isSale, price: Int(saturating: offer.price.rounded()), landlord: offer.listing.landlord, title: offer.title)
        }
        return out
    }

    func cityOfferPlace(offerID: String, cityID: String, data: GameData) -> String? {
        guard let offer = premisesOffers(data: data).first(where: { $0.id == offerID }), let record = holdings.record(offer.listing.building),
              let profile = cityProfile(of: record, data: data), profile.cityID == cityID else { return nil }
        var placed = self
        placed.settleCityPlaces(data: data)
        let taken = Set(placed.localCityHolders().map(\.placeID))
        return placed.cityOfferPlaces(profile, taken: taken, data: data).first { $0.value.offerID == offerID }?.key
    }
}

public extension GameEngine {
    func cityPlace(of ref: AssetRef) -> CityPlace? {
        guard let record = state.holdings.record(ref), let id = record.detail[BuildingDetail.cityPlace]?.string,
              let profile = state.cityProfile(of: record, data: data) else { return nil }
        return CityLayout.place(id: id, city: profile)
    }

    func cityPlace(_ placeID: String, need: CityPlaceNeed) -> (profile: CityProfile, place: CityPlace)? {
        guard let profile = cityProfile(cityID: need.cityID, countryCode: need.countryCode),
              let place = CityLayout.place(id: placeID, city: profile) else { return nil }
        return (profile, place)
    }

    func cityCompanies(for place: CityPlace, in profile: CityProfile, addingLocations: Bool = false) -> [Company] {
        state.companies.filter { company in
            guard company.status == .open || company.status == .setup,
                  company.cityID == profile.cityID || addingLocations && canOpenLocations && state.premises(ofBusiness: company.id).hasPlace,
                  company.countryCode == profile.countryCode,
                  let trade = data.catalog[company.type], let use = PremisesExtras.wantedPlaceKind(trade) else { return false }
            return place.uses.contains(use)
                && CityZones.refusal(trade: company.type, at: place, country: profile.countryCode, city: profile.cityID) == nil
        }
    }

    func cityDealTerms(placeID: String, companyID: Int, cityID: String, countryCode: String, rent: Int, price: Int) -> CityDealTerms? {
        let need = CityPlaceNeed(companyID: companyID, cityID: cityID, countryCode: countryCode)
        guard let found = cityPlace(placeID, need: need),
              let loan = state.areaView(countryCode: countryCode, cityID: cityID, engine: self)?.loanPercent(placeID),
              let renting = state.cityListing(found.place, profile: found.profile, companyID: companyID, amount: Double(rent), buying: false, data: data),
              let buying = state.cityListing(found.place, profile: found.profile, companyID: companyID, amount: Double(price), buying: true, loanShare: Double(loan) / 100, data: data) else { return nil }
        let world = World(state: state, data: data)
        guard let company = state.company(companyID),
              let lease = CompanySetup.premisesTerms(company, renting.listing, data: data, world: world),
              let sale = CompanySetup.premisesTerms(company, buying.listing, data: data, world: world) else { return nil }
        return CityDealTerms(monthlyRent: lease.monthlyRent, deposit: lease.deposit, fitOut: lease.fitOut, price: sale.purchasePrice, downPayment: sale.downPayment)
    }

    mutating func takeCityPlace(placeID: String, companyID: Int, cityID: String, countryCode: String, amount: Int, buy: Bool, keepOtherPlaces: Bool) -> CityDealResult {
        settleCity()
        let need = CityPlaceNeed(companyID: companyID, cityID: cityID, countryCode: countryCode)
        guard let found = cityPlace(placeID, need: need), cityCompanies(for: found.place, in: found.profile, addingLocations: keepOtherPlaces).contains(where: { $0.id == companyID }) else { return .unsuitable }
        guard !found.place.role.heldByState, state.cityRecord(placeID: placeID) == nil else { return .taken }
        if let why = starterRefusal(found.place, profile: found.profile) { return .reserved(why) }
        if buy {
            return holdingBigPurchaseDuringGrace(refused: CityDealResult.refused) { engine in
                engine.leaseCityPlace(found.place, profile: found.profile, companyID: companyID, amount: amount, buy: true, keepOtherPlaces: keepOtherPlaces)
            }
        }
        return leaseCityPlace(found.place, profile: found.profile, companyID: companyID, amount: amount, buy: false, keepOtherPlaces: keepOtherPlaces)
    }

    mutating func buyCityPlace(placeID: String, cityID: String, countryCode: String, price: Int) -> CityDealResult {
        settleCity()
        let need = CityPlaceNeed(cityID: cityID, countryCode: countryCode)
        guard let found = cityPlace(placeID, need: need), found.place.isLandOnly || found.place.kind == .house else { return .unsuitable }
        guard !found.place.role.heldByState, state.cityRecord(placeID: placeID) == nil else { return .taken }
        if let why = starterRefusal(found.place, profile: found.profile) { return .reserved(why) }
        guard price > 0, state.cash >= Double(price) else { return .notEnoughCash }
        return holdingBigPurchaseDuringGrace(refused: CityDealResult.refused) { engine in
            var result = CityDealResult.refused
            engine.update { s, d, _ in
                let district = found.place.area.district()
                let plot = Plot(id: s.nextID, country: countryCode, city: cityID, district: district, sizeM2: Double(found.place.landM2), price: Double(price), districtIndexAtPricing: 1)
                BuildEffects.apply(PlotPricing.purchase(plot), to: &s, name: district)
                let deed = CityDeed(placeID: placeID, countryCode: countryCode, cityID: cityID, tenure: .own, price: price)
                if let ref = s.addCityHolding(deed, place: found.place, data: d) {
                    s.addLandUsed(country: countryCode, m2: Double(found.place.landM2))
                    result = .done(ref)
                }
            }
            return result
        }
    }
}

public extension GameEngine {
    func starterRefusal(_ place: CityPlace, profile: CityProfile) -> String? {
        guard place.starter else { return nil }
        let held = state.holdsStarter(besides: place, profile: profile) ? 1 : 0
        if state.newPlayerProtection && NewPlayerRule.mayTakeStarterPlace(playerDay: state.lateDay, level: playerLevel.level, starterPlacesHeld: held) { return nil }
        if held > 0 { return CityZones.starterRefusal }
        let rules = LateTuning.bundled.newPlayer
        return "Starter places are for new players, in their first \(rules.days) days and below level \(rules.level)."
    }

    func quoteCityPlaceContract(placeID: String, cityID: String, countryCode: String, price: Int) -> Result<ContractQuote, ContractRefusal> {
        cityContractDraft(placeID: placeID, cityID: cityID, countryCode: countryCode, price: price).map { quote($0.contract) }
    }

    @discardableResult
    mutating func signCityPlaceContract(placeID: String, cityID: String, countryCode: String, price: Int) -> Result<Int, ContractRefusal> {
        settleCity()
        switch cityContractDraft(placeID: placeID, cityID: cityID, countryCode: countryCode, price: price) {
        case .failure(let why): return .failure(why)
        case .success((var trial, let contract)):
            if let why = signBlock(contract) { return .failure(why) }
            ContractPayments.payDeposit(&trial, contract: contract)
            trial.storeContract(contract)
            commit(trial)
            return .success(contract.id)
        }
    }
}

extension GameEngine {
    private func cityContractDraft(placeID: String, cityID: String, countryCode: String, price: Int) -> Result<(state: GameState, contract: PaymentContract), ContractRefusal> {
        let need = CityPlaceNeed(cityID: cityID, countryCode: countryCode)
        guard price > 0, let found = cityPlace(placeID, need: need), found.place.isLandOnly || found.place.kind == .house else {
            return .failure(.refused("This place cannot be bought on a contract."))
        }
        guard !found.place.role.heldByState else { return .failure(.refused("This place has just been taken.")) }
        if let why = starterRefusal(found.place, profile: found.profile) { return .failure(.refused(why)) }
        var trial = state
        trial.settleCityPlaces(data: data)
        guard trial.cityRecord(placeID: placeID) == nil else { return .failure(.refused("This place has just been taken.")) }
        let id = trial.makeID()
        let deed = CityDeed(placeID: placeID, countryCode: countryCode, cityID: cityID, tenure: .own, price: price)
        guard let ref = trial.addCityHolding(deed, place: found.place, data: data) else { return .failure(.refused("This place cannot be bought on a contract.")) }
        trial.addLandUsed(country: countryCode, m2: Double(found.place.landM2))
        let house = !found.place.isLandOnly
        let lines = Self.split(Double(price), [("legal", "Legal work and permits", PaymentContractTuning.plotLegalShare)], rest: house ? ("property", "House") : ("land", "Land"))
        let cityName = data.countries[countryCode]?.city(cityID)?.name ?? cityID
        let contract = PaymentContract(id: id, subject: .plot, title: found.place.address, sellerName: "\(cityName) Land Office", lines: lines,
                                       startDay: trial.contractDay, assets: [ref])
        return .success((trial, contract))
    }

    mutating func leaseCityPlace(_ place: CityPlace, profile: CityProfile, companyID: Int, amount: Int, buy: Bool, keepOtherPlaces: Bool) -> CityDealResult {
        var result = CityDealResult.refused
        let loan = state.areaView(countryCode: profile.countryCode, cityID: profile.cityID, engine: self)?.loanPercent(place.id) ?? 100
        update { s, d, _ in
            let backup = s
            guard let made = s.cityListing(place, profile: profile, companyID: companyID, amount: Double(amount), buying: buy, loanShare: Double(loan) / 100, data: d) else {
                result = .unsuitable
                return
            }
            let additional = keepOtherPlaces && s.premises(ofBusiness: companyID).hasPlace
            let id = s.makeID()
            var record = made.record
            record.ref = AssetRef(kind: .building, id: id)
            var listing = made.listing
            listing.building = record.ref
            guard (try? s.holdings.add(record)) != nil else {
                s = backup
                return
            }
            switch CompanySetup.setPremises(&s, companyID: companyID, listing: listing, buy: buy, data: d, additionalLocationIn: additional ? profile.cityID : nil) {
            case .ok:
                s.setBuildingDetail(record.ref, BuildingDetail.cityPlace, .string(place.id))
                result = .done(record.ref)
            case .notEnoughCash:
                s = backup
                result = .notEnoughCash
            case .bad:
                s = backup
                result = .refused
            }
        }
        return result
    }
}

extension GameState {
    func holdsStarter(besides place: CityPlace, profile: CityProfile) -> Bool {
        place.starter && cityRecords().contains { record in
            guard let id = record.detail[BuildingDetail.cityPlace]?.string, id != place.id else { return false }
            return CityLayout.place(id: id, city: profile)?.starter == true
        }
    }

    func cityListing(_ place: CityPlace, profile: CityProfile, companyID: Int, amount: Double, buying: Bool, loanShare: Double = 1, data: GameData) -> (listing: CompanySetup.Listing, record: HoldingRecord)? {
        guard let company = company(companyID), let trade = data.catalog[company.type], let use = PremisesExtras.wantedPlaceKind(trade),
              place.uses.contains(use) else { return nil }
        return cityListing(place, profile: profile, use: use, amount: amount, buying: buying, loanShare: loanShare, data: data)
    }

    func cityListing(_ place: CityPlace, profile: CityProfile, use: String, amount: Double, buying: Bool, loanShare: Double = 1, data: GameData) -> (listing: CompanySetup.Listing, record: HoldingRecord)? {
        guard let premises = data.catalog.tables.premises[use],
              let city = data.countries.city(profile.cityID, preferring: profile.countryCode)?.city else { return nil }
        let world = World(state: self, data: data)
        let size = Double(place.usableM2)
        let unit = buying
            ? premises.pricePerM2 * pow(city.rent, 0.9) * size * world.economy.housing
            : premises.rentPerM2Year * city.rent * world.inflationIndex * size / 12
        guard unit > 0, amount > 0 else { return nil }
        let tiers: [CityArea: Int] = [.centre: 4, .oldTown: 3, .riverside: 2, .suburbs: 1, .harbour: 1, .countryside: 0]
        let ref = AssetRef(kind: .building, id: -1)
        let detail: [String: JSONValue] = [
            BuildingDetail.squareMetres: .number(size), BuildingDetail.city: .string(profile.cityID), BuildingDetail.country: .string(profile.countryCode),
            BuildingDetail.title: .string(place.address), BuildingDetail.tierName: .string(place.area.name()),
            BuildingDetail.tierIndex: .number(Double(tiers[place.area] ?? 1)), BuildingDetail.placeKind: .string(use), "rf": .number(amount / unit), "aloan": .number(loanShare)]
        let record = HoldingRecord(ref: ref, owner: ComputerLandlords.cityOwner, detail: detail)
        return (CompanySetup.listing(record, index: 0, countries: data.countries), record)
    }
}
