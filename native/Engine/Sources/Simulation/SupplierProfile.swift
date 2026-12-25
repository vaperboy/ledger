import Countries
import Foundation
import GameCore
import Property
import Businesses
import PlayerMarket
import Production

public struct SupplierMilestone: Equatable, Sendable {
    public var week: Int?
    public var dateText: String
    public var title: String
}

public struct SupplierTrackRecord: Equatable, Sendable {
    public var deliveryReliability: Double?
    public var qualityScore: Double
    public var clientCount: Int
    public var clientLimit: Int?
    public var rating: Double?
    public var reviewCount: Int
    public var missFreeWeeks: Int
    public var unitsDelivered: Int
    public var cheapestWeeks: Int
}

public struct SupplierProfile: Equatable, Sendable {
    public var sellerID: String
    public var name: String
    public var source: SupplierSourceKind
    public var companyID: Int?
    public var backdropID: String
    public var logoID: String
    public var tradeName: String
    public var ownerName: String
    public var cityName: String
    public var countryName: String
    public var establishedDate: String
    public var establishedWeek: Int?
    public var staffCount: Int
    public var locationCount: Int
    public var milestones: [SupplierMilestone]
    public var track: SupplierTrackRecord
    public var funFacts: [String]
}

struct SupplierFactInputs {
    var goodName = ""
    var tradeName = ""
    var cityName = ""
    var countryName = ""
    var week = 0
    var foundedWeek = 0
    var rivalFoundedWeeks: [Int] = []
    var clients = 0
    var rivalClients: [Int] = []
    var quality = 1.0
    var rivalQualities: [Double] = []
    var hasDelivered = false
    var missFreeWeeks = 0
    var cheapestWeeks = 0
    var biggestClientTrade: String? = nil
    var biggestClientCity: String? = nil
    var rating = 0.0
    var reviewCount = 0
    var price = 0.0
    var governmentPrice: Double? = nil
    var staff = 0
    var locations = 1
    var unitsDelivered = 0
}

enum SupplierFunFact: CaseIterable {
    case biggestClientInCity, neverMissedADelivery, cheapestInTheCountry, oldestInTheCountry, mostClients, highestQuality, wellReviewed
    case cheaperThanGovernment, openForYears, bigTeam, severalLocations, manyUnitsDelivered, severalClients

    func line(_ i: SupplierFactInputs) -> String? {
        switch self {
        case .biggestClientInCity:
            guard let trade = i.biggestClientTrade, let city = i.biggestClientCity else { return nil }
            return "Supplies the biggest \(trade.lowercased()) in \(city)."
        case .neverMissedADelivery:
            guard i.hasDelivered, i.missFreeWeeks >= SupplierRules.factMinimumWeeks else { return nil }
            return "Never missed a delivery in \(Figures.counted(i.missFreeWeeks, "week", "weeks"))."
        case .cheapestInTheCountry:
            guard i.cheapestWeeks >= SupplierRules.factMinimumWeeks else { return nil }
            return "Cheapest \(i.goodName.lowercased()) in \(i.countryName) for \(Figures.counted(i.cheapestWeeks, "week", "weeks"))."
        case .oldestInTheCountry:
            guard let oldest = i.rivalFoundedWeeks.min(), i.foundedWeek < oldest else { return nil }
            return "The oldest \(i.goodName.lowercased()) supplier in \(i.countryName)."
        case .mostClients:
            guard i.clients >= 2, i.clients > (i.rivalClients.max() ?? 0), !i.rivalClients.isEmpty else { return nil }
            return "Has more clients than any other \(i.goodName.lowercased()) supplier in \(i.countryName): \(i.clients)."
        case .highestQuality:
            guard let best = i.rivalQualities.max(), i.quality > best else { return nil }
            return "The highest quality \(i.goodName.lowercased()) supplier in \(i.countryName)."
        case .wellReviewed:
            guard i.reviewCount >= Reviews.minimumShown, i.rating >= SupplierRules.factMinimumRating else { return nil }
            return "Rated \(NumberStyle.home.rating(i.rating)) stars from \(Figures.counted(i.reviewCount, "review", "reviews"))."
        case .cheaperThanGovernment:
            guard let gov = i.governmentPrice, gov > 0, i.price > 0 else { return nil }
            let percent = Int(((1 - i.price / gov) * 100).rounded())
            guard percent >= 1 else { return nil }
            return "\(Figures.percentPoints(Double(percent), decimals: 0)) cheaper than Government imports."
        case .openForYears:
            let years = (i.week - i.foundedWeek) / 52
            guard years >= SupplierRules.factMinimumYears else { return nil }
            return "Open for \(years) year\(years == 1 ? "" : "s")."
        case .bigTeam:
            guard i.staff >= SupplierRules.factMinimumTeam else { return nil }
            return "A team of \(i.staff) people."
        case .severalLocations:
            guard i.locations > 1 else { return nil }
            return "Runs \(i.locations) locations."
        case .manyUnitsDelivered:
            guard i.unitsDelivered >= SupplierRules.factMinimumUnits else { return nil }
            return "Has delivered \(i.unitsDelivered) units of \(i.goodName.lowercased()) so far."
        case .severalClients:
            guard i.clients >= SupplierRules.factMinimumClients else { return nil }
            return "Supplies \(Figures.counted(i.clients, "company", "companies"))."
        }
    }

    static func lines(_ i: SupplierFactInputs) -> [String] { allCases.compactMap { $0.line(i) } }
}

extension GameState {
    func supplierMissFreeWeeks(_ st: SupplierStanding) -> Int {
        guard st.firstClientWeek > 0 else { return 0 }
        return week - (st.weeksMissed > 0 ? st.lastMissWeek : st.firstClientWeek)
    }

    mutating func supplierUpdateStanding(companyIndex i: Int, data: GameData) {
        let co = companies[i]
        guard co.status == .open, let good = ExternalSupply.good(of: co.type), let bd = data.catalog[co.type],
              let mine = ExternalSupply.offer(self, co, bd, World(state: self, data: data)) else { return }
        let others = supplierExternalOffers(good: good, buyer: co, data: data).map(\.offer.unitPrice)
            + supplierOfferListings(good: good, countryCode: co.countryCode, world: marketWorld).map(\.unitPrice)
        let cheapest = !others.isEmpty && mine.unitPrice < (others.min() ?? 0)
        SupplierBook.updateStanding(&self, sellerID: Self.externalPrefix + String(co.id)) { $0.cheapestWeeks = cheapest ? $0.cheapestWeeks + 1 : 0 }
    }
}

public extension GameEngine {
    func supplierProfile(sellerID: String, good asked: GoodID? = nil) -> SupplierProfile? {
        let catalog = MarketCatalog(state: state, data: data)
        guard state.supplierIsExternal(sellerID), let id = Int(sellerID.dropFirst(GameState.externalPrefix.count)), let co = state.company(id) else {
            guard !sellerID.isEmpty else { return nil }
            let owner = OwnerRef.player(sellerID)
            let government = sellerID == DeliveryRules.importSeller
            let code = ComputerLandlords.countryCode(of: owner)
            let city = government ? nil : CityPorts.firmPlace(seller: sellerID, among: profiles(code))?.city.cityID
            return SupplierProfile(sellerID: sellerID, name: ComputerLandlords.supplierName(owner, good: asked, countries: data.countries), source: government ? .government : .otherPlayer,
                                                companyID: nil, backdropID: "", logoID: "",
                                                tradeName: government ? "" : ComputerLandlords.wholesalerCharacter(owner), ownerName: "",
                                                cityName: city.flatMap { data.countries[code]?.city($0)?.name } ?? "", countryName: government ? "" : data.countries[code]?.name ?? "",
                                                establishedDate: "", establishedWeek: nil, staffCount: 0, locationCount: 0,
                                                milestones: [], track: SupplierTrackRecord(deliveryReliability: nil, qualityScore: 1, clientCount: 0, clientLimit: nil, rating: nil, reviewCount: 0,
                                                                                           missFreeWeeks: 0, unitsDelivered: 0, cheapestWeeks: 0), funFacts: [])
        }
        let standing = SupplierBook.standing(state, sellerID: sellerID)
        let good = ExternalSupply.good(of: co.type)
        let goodName = good.flatMap { catalog.production.good($0)?.name } ?? ""
        let country = data.countries[co.countryCode]
        let cityName = data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? co.cityID
        let tradeName = data.catalog[co.type]?.name ?? co.type
        let bd = data.catalog[co.type]
        let offer = bd.flatMap { ExternalSupply.offer(state, co, $0, World(state: state, data: data)) }
        let capacity = Int(offer?.unitsPerWeek ?? 0)
        let contracts = SupplierBook.contracts(state).filter { $0.sellerID == sellerID }
        let clients = Set(contracts.map(\.companyID)).count
        let typicalOrder = contracts.isEmpty ? max(1, capacity) : max(1, contracts.reduce(0) { $0 + $1.unitsPerWeek } / contracts.count)
        let limit = SupplierRules.clientLimit(capacity: capacity, order: typicalOrder)
        let quality = state.supplierBaseQuality(co) * SupplierRules.overbookedShare(limit: limit, clients: clients)
        let rivals = good.map { g in state.supplierExternalOffers(good: g, buyer: co, data: data).map(\.seller) } ?? []
        let rivalQualities = rivals.map { r -> Double in
            let rc = SupplierBook.clients(state, sellerID: GameState.externalPrefix + String(r.id))
            return state.supplierBaseQuality(r) * SupplierRules.overbookedShare(limit: limit, clients: rc)
        }
        let governmentPrice = good.flatMap { g in state.supplierOfferListings(good: g, countryCode: co.countryCode, world: state.marketWorld).first { $0.seller == MarketFiller.owner }?.unitPrice }
        let big = contracts.compactMap { c in state.company(c.companyID) }.first { client in
            let mates = state.companies.filter { $0.id != client.id && $0.status == .open && $0.type == client.type && $0.cityID == client.cityID }
            return !mates.isEmpty && client.lastWeekRevenue > 0 && mates.allSatisfy { $0.lastWeekRevenue < client.lastWeekRevenue }
        }
        let inputs = SupplierFactInputs(
            goodName: goodName, tradeName: tradeName, cityName: cityName, countryName: country?.name ?? co.countryCode, week: state.week, foundedWeek: co.foundedWeek,
            rivalFoundedWeeks: rivals.map(\.foundedWeek), clients: clients, rivalClients: rivals.map { SupplierBook.clients(state, sellerID: GameState.externalPrefix + String($0.id)) },
            quality: quality, rivalQualities: rivalQualities, hasDelivered: standing.weeksDelivered > 0, missFreeWeeks: state.supplierMissFreeWeeks(standing),
            cheapestWeeks: standing.cheapestWeeks, biggestClientTrade: big.flatMap { data.catalog[$0.type]?.name }, biggestClientCity: big.map { data.countries.city($0.cityID, preferring: $0.countryCode)?.city.name ?? $0.cityID },
            rating: Reviews.rating(co), reviewCount: Reviews.count(co), price: offer?.unitPrice ?? 0, governmentPrice: governmentPrice,
            staff: state.staff(of: co).count, locations: max(1, state.locationCount(ofBusiness: co.id)), unitsDelivered: standing.unitsDelivered)
        var milestones: [SupplierMilestone] = []
        func add(_ week: Int?, _ title: String) {
            milestones.append(SupplierMilestone(week: week, dateText: week.map { GameCalendar.dateString(week: $0) } ?? "", title: title))
        }
        add(co.openedWeek ?? co.foundedWeek, "Opened")
        if standing.firstClientWeek > 0 { add(standing.firstClientWeek, "Signed its first business client") }
        if standing.peakClients >= SupplierRules.factMinimumClients { add(standing.peakClientsWeek, "Reached \(standing.peakClients) clients") }
        if standing.biggestOrder > 0, let client = state.company(standing.biggestOrderClientID) { add(standing.biggestOrderWeek, "Won \(client.name) as a big client") }
        if inputs.locations > 1 { add(nil, "Expanded to \(inputs.locations) locations") }
        milestones.sort { ($0.week ?? Int.max) < ($1.week ?? Int.max) }
        let served = standing.weeksDelivered + standing.weeksMissed
        return SupplierProfile(
            sellerID: sellerID, name: co.name, source: .ownCompany, companyID: co.id, backdropID: companyBackdrop(companyID: co.id), logoID: companyLogoID(companyID: co.id),
            tradeName: tradeName, ownerName: state.player.name, cityName: cityName, countryName: inputs.countryName,
            establishedDate: GameCalendar.dateString(week: co.foundedWeek), establishedWeek: co.foundedWeek, staffCount: inputs.staff, locationCount: inputs.locations,
            milestones: milestones,
            track: SupplierTrackRecord(deliveryReliability: served > 0 ? Double(standing.weeksDelivered) / Double(served) : nil, qualityScore: quality, clientCount: clients, clientLimit: limit,
                                       rating: Reviews.rating(co), reviewCount: Reviews.count(co), missFreeWeeks: inputs.missFreeWeeks, unitsDelivered: standing.unitsDelivered,
                                       cheapestWeeks: standing.cheapestWeeks),
            funFacts: SupplierFunFact.lines(inputs))
    }
}
