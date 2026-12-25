import Foundation
import GameCore
import Countries
import Businesses
import Finance
import Property

public enum HomeRefusal: Error, Equatable, Sendable {
    case unknownPlace, gone, notEnoughCash, graceHold, notOwned, underContract, frozen, isLet, isMain, notPossible, noSpace, noStock, inventoryFull, noRoom, rented
    case refused(String)
    case doesNotFit(String)

    public var message: String {
        switch self {
        case .doesNotFit(let why): return why
        case .unknownPlace: return "That city has no homes for sale."
        case .gone: return "That home is no longer for sale."
        case .notEnoughCash: return "You do not have the cash for this."
        case .graceHold: return "The bank holds big purchases for now."
        case .notOwned: return "That is not yours."
        case .underContract: return "Pay off the contract on it first."
        case .frozen: return "It is frozen until the late payments are made."
        case .isLet: return "It is let. End the letting first."
        case .isMain: return "You live here. Move out first."
        case .notPossible: return "That is not possible."
        case .noSpace: return "There is no free space."
        case .noStock: return "You have none in your warehouse."
        case .inventoryFull: return "Your inventory is full."
        case .noRoom: return "This home has no such room."
        case .rented: return "You rent this home."
        case .refused(let text): return text
        }
    }
}

public struct HomeOffer: Identifiable, Equatable, Sendable {
    public var id: String
    public var classID: HomeClassID
    public var title: String
    public var countryCode: String
    public var cityID: String
    public var district: String
    public var area: Double
    public var plotArea: Double
    public var price: Double
    public var averagePrice: Double
    public var averageRent: Double
    public var weeklyCost: Double
    public var driveSpaces: Int
    public var garageSpaces: Int
}

public struct HomeAverages: Equatable, Sendable {
    public var buy: Double
    public var sell: Double
    public var rent: Double
}

public struct HomeSaleQuote: Equatable, Sendable {
    public var price: Double
    public var fee: Double
    public var cars: Int
    public var carsThatMove: Int
    public var things: Int
    public var refusal: HomeRefusal?
}

struct HomePricing {
    let rules: BuildRules
    let data: GameData

    init(state: GameState, data: GameData) {
        rules = BuildRules(state: state, data: data)
        self.data = data
    }

    var property: PropertyTuning { rules.property }

    func structure(_ design: HomeDesign, country: Country) -> Double {
        (design.baseCost * country.costIndex).rounded()
    }

    func plot(id: Int, _ design: HomeDesign, country: Country, city: Country.City, district: District) -> Plot {
        PlotPricing.plot(id: id, country: country.code, city: city.id, district: district, sizeM2: design.plot, cityPriceLevel: city.rent, tuning: property)
    }

    func total(plot: Plot, structure: Double) -> Double { plot.price + structure }
}

extension GameState {
    func weeklyHomeCost(area: Double, value: Double, costIndex: Double) -> Double {
        jsRound(value * HomeCatalog.yearlyPropertyTax / 52 + area * HomeCatalog.weeklyPowerPerSquareMetre * costIndex * economy.power)
    }
}

public extension GameEngine {
    func homeCities(countryCode: String) -> [(id: String, name: String)] {
        (data.countries[countryCode]?.coreCities ?? []).map { ($0.id, $0.name) }
    }

    private func pricingState(country: String, city: String) -> GameState {
        var trial = state
        trial.ensureDistricts(country: country, city: city)
        return trial
    }

    func homeAverages(classID: HomeClassID, countryCode: String, cityID: String) -> HomeAverages? {
        guard let country = data.countries[countryCode], let city = country.city(cityID) else { return nil }
        let design = HomeCatalog.design(countryCode: countryCode, classID)
        let pricing = HomePricing(state: state, data: data)
        let trial = pricingState(country: countryCode, city: cityID)
        let districts = trial.districts(country: countryCode, city: cityID)
        guard !districts.isEmpty else { return nil }
        let structure = pricing.structure(design, country: country)
        let total = districts.reduce(0.0) { sum, d in
            sum + pricing.total(plot: pricing.plot(id: 0, design, country: country, city: city, district: d), structure: structure)
        }
        let average = (total / Double(districts.count)).rounded()
        return HomeAverages(buy: average, sell: (average * (1 - HomeCatalog.sellFee)).rounded(), rent: (average * MarketCatalog.fairRentShare).rounded())
    }

    func homeDesignAverage(_ classID: HomeClassID, countryCode: String) -> Double? {
        let averages = homeCities(countryCode: countryCode).compactMap { homeAverages(classID: classID, countryCode: countryCode, cityID: $0.id)?.buy }
        return averages.isEmpty ? nil : (averages.reduce(0, +) / Double(averages.count)).rounded()
    }

    func homePlotRoom(_ design: HomeDesign) -> Bool {
        (landRead()?.leftM2 ?? 0) >= design.plot || state.plotsOwned().contains { $0.sizeM2 >= design.plot }
    }

    func homeBuildCost(_ classID: HomeClassID, countryCode: String) -> Double {
        let country = data.countries[countryCode] ?? homeCountry
        return HomePricing(state: state, data: data).structure(HomeCatalog.design(countryCode: country.code, classID), country: country)
    }

    func homeOffers(countryCode: String, cityID: String) -> [HomeOffer] {
        guard data.countries[countryCode]?.city(cityID) != nil else { return [] }
        let taken = Set(state.homesRecord.taken)
        return HomeCatalog.classes.flatMap { c in (0..<2).compactMap { n -> HomeOffer? in
            let id = "o\(state.week / 13).\(countryCode).\(cityID).\(c.id.rawValue).\(n)"
            return taken.contains(id) ? nil : homeOffer(id)
        } }
    }

    func homeOffer(_ id: String) -> HomeOffer? {
        let parts = id.split(separator: ".").map(String.init)
        guard parts.count == 5, parts[0] == "o\(state.week / 13)", let classID = HomeClassID(rawValue: parts[3]), let n = Int(parts[4]), (0..<2).contains(n),
              let country = data.countries[parts[1]], let city = country.city(parts[2]) else { return nil }
        let design = HomeCatalog.design(countryCode: country.code, classID)
        let trial = pricingState(country: country.code, city: city.id)
        let districts = trial.districts(country: country.code, city: city.id).sorted { $0.name < $1.name }
        guard !districts.isEmpty, let averages = homeAverages(classID: classID, countryCode: country.code, cityID: city.id) else { return nil }
        var random = HashedRandom("\(state.seed):home:\(id)")
        let district = districts[min(districts.count - 1, Int(random.next() * Double(districts.count)))]
        let pricing = HomePricing(state: state, data: data)
        let street = HomeCatalog.streets[min(HomeCatalog.streets.count - 1, Int(random.next() * Double(HomeCatalog.streets.count)))]
        let number = 1 + Int(random.next() * 90)
        let price = pricing.total(plot: pricing.plot(id: 0, design, country: country, city: city, district: district), structure: pricing.structure(design, country: country)).rounded()
        return HomeOffer(id: id, classID: classID, title: "\(number) \(street)", countryCode: country.code, cityID: city.id, district: district.name, area: design.area, plotArea: design.plot,
                         price: price, averagePrice: averages.buy, averageRent: averages.rent,
                         weeklyCost: state.weeklyHomeCost(area: design.area, value: price, costIndex: homeCountry.costIndex), driveSpaces: design.driveSpaces, garageSpaces: design.garageSpaces)
    }

    private func addHome(_ offer: HomeOffer, to s: inout GameState) -> AssetRef {
        let design = HomeCatalog.design(countryCode: offer.countryCode, offer.classID)
        let country = data.countries[offer.countryCode] ?? homeCountry
        let city = country.city(offer.cityID) ?? country.cities[0]
        s.ensureDistricts(country: offer.countryCode, city: offer.cityID)
        let district = s.district(country: offer.countryCode, city: offer.cityID, name: offer.district) ?? s.districts(country: offer.countryCode, city: offer.cityID)[0]
        let pricing = HomePricing(state: s, data: data)
        var plot = pricing.plot(id: s.makeID(), design, country: country, city: city, district: district)
        let structure = max(offer.price * 0.4, offer.price - plot.price)
        plot.price = offer.price - structure
        let index = district.valueIndex
        let building = Building(id: s.makeID(), owner: s.playerOwner, kind: design.buildingKind, plot: plot, floors: design.floors,
                                buildCost: structure / pow(index, pricing.property.valuation.districtExponent))
        s.addLandUsed(country: offer.countryCode, m2: design.plot)
        s.writeBuilding(building, value: BuildingValuation.value(building, districtIndex: index, tuning: pricing.property).total)
        s.setBuildingDetail(building.assetRef, HomeDetail.homeClass, .string(offer.classID.rawValue))
        s.setBuildingDetail(building.assetRef, HomeDetail.paid, .number(offer.price))
        s.setBuildingDetail(building.assetRef, HomeDetail.title, .string(offer.title))
        var record = s.homesRecord
        record.taken = Array((record.taken + [offer.id]).suffix(60))
        s.homesRecord = record
        return building.assetRef
    }

    @discardableResult
    mutating func buyHome(offerID: String) -> Result<String, HomeRefusal> {
        guard !state.homesRecord.taken.contains(offerID), let offer = homeOffer(offerID) else { return .failure(.gone) }
        guard state.cash >= offer.price else { return .failure(.notEnoughCash) }
        return holdingBigPurchaseDuringGrace(refused: .failure(.graceHold)) { engine in
            var key = ""
            let builder = engine
            engine.update { s, _, _ in
                Payments.playerPays(&s, offer.price, label: "Home: \(offer.title)")
                key = HomeKey.building(builder.addHome(offer, to: &s).id)
                if s.homesRecord.main == nil { Self.moveIn(&s, key: key) }
            }
            engine.refreshHomeCollections()
            return .success(key)
        }
    }

    private func homeContract(_ offer: HomeOffer, daily: Double?) -> (GameState, PaymentContract) {
        var trial = state
        let ref = addHome(offer, to: &trial)
        let lines = Self.split(offer.price, [("legal", "Legal work and registration", PaymentContractTuning.premisesLegalShare)], rest: ("home", "Home"))
        let cityName = data.countries[offer.countryCode]?.city(offer.cityID)?.name ?? offer.cityID
        let contract = PaymentContract(id: trial.makeID(), subject: .home, title: offer.title, sellerName: "\(cityName) Homes", lines: lines,
                                       startDay: trial.contractDay, dailyPayment: daily, assets: [ref])
        return (trial, contract)
    }

    func quoteHomeContract(offerID: String) -> ContractQuote? {
        guard let offer = homeOffer(offerID) else { return nil }
        return quote(homeContract(offer, daily: nil).1)
    }

    @discardableResult
    mutating func signHomeContract(offerID: String, dailyPayment: Double? = nil) -> Result<String, HomeRefusal> {
        guard !state.homesRecord.taken.contains(offerID), let offer = homeOffer(offerID) else { return .failure(.gone) }
        var (trial, contract) = homeContract(offer, daily: dailyPayment)
        if let why = signBlock(contract) { return .failure(.refused(why.message)) }
        ContractPayments.payDeposit(&trial, contract: contract)
        trial.storeContract(contract)
        let key = contract.assets.first.map { HomeKey.building($0.id) } ?? ""
        if trial.homesRecord.main == nil { Self.moveIn(&trial, key: key) }
        commit(trial)
        refreshHomeCollections()
        return .success(key)
    }

    static func moveIn(_ s: inout GameState, key: String) {
        var record = s.homesRecord
        if let old = record.main.flatMap(HomeKey.buildingID), var b = s.building(AssetRef(kind: .building, id: old)), b.use == .ownerLivesIn {
            b.use = .empty
            s.writeBuilding(b, value: s.buildingValue(b.assetRef))
        }
        if let id = HomeKey.buildingID(key), var b = s.building(AssetRef(kind: .building, id: id)) {
            b.use = .ownerLivesIn
            s.writeBuilding(b, value: s.buildingValue(b.assetRef))
        }
        record.main = key
        s.homesRecord = record
    }

    @discardableResult
    mutating func moveIntoHome(_ key: String) -> Result<Void, HomeRefusal> {
        guard let home = home(key) else { return .failure(.notOwned) }
        guard !home.isLet else { return .failure(.isLet) }
        update { s, _, _ in Self.moveIn(&s, key: key) }
        return .success(())
    }

    @discardableResult
    mutating func moveOutOfHome() -> Result<Void, HomeRefusal> {
        guard state.homesRecord.main != nil else { return .failure(.notPossible) }
        update { s, _, _ in
            if let old = s.homesRecord.main.flatMap(HomeKey.buildingID), var b = s.building(AssetRef(kind: .building, id: old)), b.use == .ownerLivesIn {
                b.use = .empty
                s.writeBuilding(b, value: s.buildingValue(b.assetRef))
            }
            var record = s.homesRecord
            record.main = nil
            s.homesRecord = record
        }
        return .success(())
    }

    @discardableResult
    mutating func letHome(_ key: String, monthlyRent: Double) -> Result<Void, HomeRefusal> {
        guard let home = home(key) else { return .failure(.notOwned) }
        guard !home.isRented else { return .failure(.rented) }
        guard !home.isMain else { return .failure(.isMain) }
        guard !home.isLet else { return .failure(.isLet) }
        if let id = HomeKey.luxuryID(key) {
            setLuxuryUse(pieceID: id, use: "rent")
            return .success(())
        }
        guard let ref = home.buildingRef else { return .failure(.notPossible) }
        if case .refused(let why) = letPlace(building: ref, monthlyRent: monthlyRent, termMonths: 12) { return .failure(.refused(why)) }
        return .success(())
    }

    @discardableResult
    mutating func stopLettingHome(_ key: String) -> Result<Void, HomeRefusal> {
        guard let home = home(key) else { return .failure(.notOwned) }
        if let id = HomeKey.luxuryID(key) {
            setLuxuryUse(pieceID: id, use: nil)
            return .success(())
        }
        guard case .offered(_, let listingID) = home.letting else { return .failure(.isLet) }
        if case .refused(let why) = withdrawMarketListing(listingID) { return .failure(.refused(why)) }
        return .success(())
    }

    private func homeSaleRefusal(_ home: Home) -> HomeRefusal? {
        if home.isRented { return .rented }
        if let ref = home.buildingRef {
            if state.isFrozen(ref) { return .frozen }
            if state.isUnderContract(ref) { return .underContract }
            if home.isLet { return .isLet }
            let listed = state.marketWorld.market.listings.contains { $0.seller == state.playerOwner && $0.assets.contains(ref) && $0.isLive(on: state.marketToday) }
            if listed { return .refused("It is listed in Marketplace. Withdraw the listing first.") }
        }
        return nil
    }

    private func carMoves(from key: String) -> [(car: String, home: String, onDrive: Bool)] {
        let targets = homes().filter { $0.id != key && !$0.isLet }
        var drive: [String: Int] = [:]
        var garage: [String: Int] = [:]
        for target in targets {
            let here = parkedCars(in: target.id)
            drive[target.id] = here.filter(\.onDrive).count
            garage[target.id] = here.filter { !$0.onDrive }.count
        }
        var moves: [(car: String, home: String, onDrive: Bool)] = []
        for car in parkedCars(in: key).sorted(by: { ($0.style.size.length, $1.id) > ($1.style.size.length, $0.id) }) {
            for target in targets {
                if drive[target.id, default: 0] < target.driveSpaces && HomeParking.verdict(car.style, target.driveBay) == .fits {
                    drive[target.id, default: 0] += 1
                    moves.append((car.id, target.id, true))
                } else if garage[target.id, default: 0] < target.garageSpaces && HomeParking.verdict(car.style, target.garageBay) == .fits {
                    garage[target.id, default: 0] += 1
                    moves.append((car.id, target.id, false))
                } else {
                    continue
                }
                break
            }
        }
        return moves
    }

    func homeSaleQuote(_ key: String) -> HomeSaleQuote? {
        guard let home = home(key) else { return nil }
        let share = home.isLuxury ? Luxury.sellFee : HomeCatalog.sellFee
        let parked = parkedCars(in: key)
        let things = state.homesRecord.homes[key]?.rooms.values.reduce(0) { $0 + $1.items.count } ?? 0
        return HomeSaleQuote(price: jsRound(home.value), fee: jsRound(home.value * share), cars: parked.count, carsThatMove: carMoves(from: key).count, things: things,
                             refusal: homeSaleRefusal(home))
    }

    @discardableResult
    mutating func sellHome(_ key: String, moveCars: Bool = true) -> Result<Double, HomeRefusal> {
        guard let home = home(key) else { return .failure(.notOwned) }
        if let why = homeSaleRefusal(home) { return .failure(why) }
        let moves = carMoves(from: key)
        var got = 0.0
        if let id = HomeKey.luxuryID(key) {
            got = sellLuxury(pieceID: id)
            guard got > 0 else { return .failure(.notPossible) }
        } else if let ref = home.buildingRef, let building = state.building(ref) {
            got = jsRound(home.value * (1 - HomeCatalog.sellFee))
            update { s, _, _ in
                Payments.playerReceives(&s, got, label: "Sold: \(home.title)")
                if got > home.paid { s.tax.gains += got - home.paid }
                _ = try? s.holdings.remove(ref)
                s.addLandUsed(country: building.plot.country, m2: -building.plot.sizeM2)
            }
        } else {
            return .failure(.notPossible)
        }
        update { s, _, _ in
            var record = s.homesRecord
            record.homes[key] = nil
            record.shown[key] = nil
            if record.main == key { record.main = nil }
            s.homesRecord = record
        }
        if moveCars {
            for move in moves { _ = parkCar(move.car, in: move.home, onDrive: move.onDrive) }
        }
        return .success(got)
    }
}
