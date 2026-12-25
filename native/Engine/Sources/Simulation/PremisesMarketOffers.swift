import Foundation
import GameCore
import Countries
import Businesses
import Finance
import PlayerMarket

extension GameState {
    func premisesOffers(data: GameData) -> [PlaceMarket.Offer] {
        let today = marketToday
        let live = marketWorld.market.listings.filter { ($0.kind == .buildingForRent || $0.kind == .buildingForSale) && $0.isLive(on: today) && $0.seller != playerOwner }
        var out: [PlaceMarket.Offer] = []
        for listing in live.sorted(by: { $0.id < $1.id }) {
            guard let ref = listing.assets.first, let record = holdings.record(ref), let kind = record.detail[BuildingDetail.placeKind]?.string else { continue }
            let cityID = record.detail[BuildingDetail.city]?.string ?? ""
            guard let origin = PlaceMarket.eligible(self, data: data).first(where: { co in
                guard let bd = data.catalog[co.type] else { return false }
                return PlaceMarket.placeKind(co, bd) == kind && co.cityID == cityID
            }) else { continue }
            let m2 = record.detail[BuildingDetail.squareMetres]?.double ?? 0
            let cityName = data.countries.city(cityID, preferring: origin.countryCode)?.city.name ?? cityID
            let typeName = data.catalog.tables.premises[kind]?.name ?? "Premises"
            let line = CompanySetup.listing(record, index: listing.id, countries: data.countries)
            out.append(PlaceMarket.Offer(id: "\(listing.id)", originCompanyID: origin.id, listing: line, placeKind: kind,
                                         category: PlaceMarket.category(kind: kind, squareMetres: m2), buildingType: typeName, cityID: cityID, cityName: cityName,
                                         canBuy: listing.kind == .buildingForSale, title: line.title.isEmpty ? line.name : line.title, photoSlot: listing.id % 3,
                                         listingID: listing.id, price: listing.unitPrice, isSale: listing.kind == .buildingForSale,
                                         contractAvailable: listing.kind == .buildingForSale && ComputerLandlords.isComputerPlayer(listing.seller)))
        }
        return out
    }

    fileprivate func cityTerms(_ co: Company, offer: PlaceMarket.Offer, data: GameData) -> (upfront: Double, rent: Double, refund: Double)? {
        guard let terms = CompanySetup.premisesTerms(co, offer.listing, data: data, world: World(state: self, data: data)) else { return nil }
        let old = premises(of: co)
        return (terms.deposit + terms.fitOut, terms.monthlyRent, old.hasPlace && !old.owned ? old.deposit : 0)
    }

    func premisesCandidates(offer: PlaceMarket.Offer, data: GameData, another: Bool = false) -> [PlaceMarket.Candidate] {
        if offer.fromCity {
            return PlaceMarket.eligible(self, data: data).compactMap { co in
                guard let bd = data.catalog[co.type], PlaceMarket.placeKind(co, bd) == offer.placeKind, another ? premises(of: co).hasPlace && co.countryCode == offer.countryCode : co.cityID == offer.cityID && co.countryCode == offer.countryCode,
                      let t = cityTerms(co, offer: offer, data: data) else { return nil }
                return PlaceMarket.Candidate(companyID: co.id, name: co.name, cash: cash, monthlyRent: t.rent, upfrontRent: t.upfront, upfrontBuy: 0,
                                             canRent: cash + (another ? 0 : t.refund) >= t.upfront, canBuy: false, hasPlace: premises(of: co).hasPlace)
            }
        }
        return PlaceMarket.eligible(self, data: data).compactMap { co in
            guard let bd = data.catalog[co.type], PlaceMarket.placeKind(co, bd) == offer.placeKind, another || co.cityID == offer.cityID else { return nil }
            let prem = premises(of: co)
            if another && !prem.hasPlace { return nil }
            let fits = another || CompanySetup.movingIn(self, companyID: co.id, additional: false)
            let works = fits ? (data.catalog.tables.fitOut[offer.placeKind] ?? 0) * offer.listing.squareMetres : 0
            let due = offer.price + works
            let rent = offer.price * (CompanySetup.rentsThroughFranchisor(co) ? CompanySetup.franchiseRentFactor : 1)
            return PlaceMarket.Candidate(companyID: co.id, name: co.name, cash: cash, monthlyRent: offer.isSale ? 0 : rent,
                                         upfrontRent: offer.isSale ? 0 : due, upfrontBuy: offer.isSale ? due : 0,
                                         canRent: !offer.isSale && cash >= due, canBuy: offer.isSale && cash >= due, hasPlace: prem.hasPlace)
        }
    }

    mutating func recordLease(companyID: Int, offer: PlaceMarket.Offer, building: AssetRef, buy: Bool, receiptCompanyID: Int, amount: Double) -> String {
        let id = makeID()
        let reference = Receipts.reference(prefix: "AS", year: GameCalendar.year(week: week), id: id)
        let payer = companies[companyIndex(companyID) ?? 0].name
        Receipts.add(&self, receiptCompanyID: receiptCompanyID, number: reference, kind: "lease", title: (buy ? "Purchase: " : "Lease: ") + offer.title,
                     detail: payer + " \u{00B7} " + String(Int(offer.listing.squareMetres)) + " m² \u{00B7} " + offer.listing.landlord + " \u{00B7} " + offer.cityName,
                     amount: amount, payer: payer)
        setBuildingDetail(building, BuildingDetail.receipt, .string(reference))
        setBuildingDetail(building, BuildingDetail.receiptCompany, .number(Double(receiptCompanyID)))
        return reference
    }

    mutating func takePremises(companyID: Int, offer: PlaceMarket.Offer, buy: Bool, receiptCompanyID: Int, data: GameData, another: Bool = false) -> PlaceMarket.RentOutcome {
        let bad = PlaceMarket.RentOutcome(result: .bad, reference: "")
        guard companyIndex(companyID) != nil, companyIndex(receiptCompanyID) != nil, buy == offer.isSale,
              premisesCandidates(offer: offer, data: data, another: another).contains(where: { $0.companyID == companyID }),
              let live = marketWorld.market.listing(offer.listingID), live.unitPrice == offer.price else { return bad }
        let moving = CompanySetup.movingIn(self, companyID: companyID, additional: another)
        if moving && Stores.isMoving(self, businessID: companyID) { return bad }
        let fitsFirst = moving || (another && premises(ofBusiness: companyID).hasPlace)
        let works = fitsFirst ? (data.catalog.tables.fitOut[offer.placeKind] ?? 0) * offer.listing.squareMetres : 0
        if cash < offer.price + works { return PlaceMarket.RentOutcome(result: .notEnoughCash, reference: "") }
        let spot = cityOfferPlace(offerID: offer.id, cityID: offer.cityID, data: data)
        let backup = self
        var world = marketWorld
        let catalog = MarketCatalog(state: self, data: data)
        guard case .success = marketBuy(listingID: offer.listingID, buyer: playerOwner, quantity: nil, buyerCountryCode: homeCountryCode, world: &world, catalog: catalog) else {
            self = backup
            return bad
        }
        marketWorld = world
        let building = offer.listing.building
        if !offer.isSale, let co = company(companyID), CompanySetup.rentsThroughFranchisor(co), let n = leases.firstIndex(where: { $0.building == building && $0.tenant == playerOwner }) {
            leases[n].monthlyRent *= CompanySetup.franchiseRentFactor
        }
        CompanySetup.leaveOldPlace(&self, companyID: companyID, additional: another)
        guard holdings.contains(building),
              CompanySetup.occupy(&self, companyID: companyID, building: building, kind: offer.placeKind, squareMetres: offer.listing.squareMetres, fitOut: works,
                                  additional: another, moving: moving, fitsFirst: fitsFirst) else {
            self = backup
            return bad
        }
        if let spot { setBuildingDetail(building, BuildingDetail.cityPlace, .string(spot)) }
        let reference = recordLease(companyID: companyID, offer: offer, building: building, buy: buy, receiptCompanyID: receiptCompanyID, amount: offer.price)
        return PlaceMarket.RentOutcome(result: .ok, reference: reference)
    }
}

public extension GameEngine {
    func placeDirectory(towns: [String: CityTownState] = [:]) -> [PlaceMarket.Offer] {
        state.premisesOffers(data: data) + freeCityOffers(towns: towns)
    }

    @discardableResult
    mutating func takePlace(companyID: Int, offer: PlaceMarket.Offer, buy: Bool, receiptCompanyID: Int, another: Bool = false) -> PlaceMarket.RentOutcome {
        let bad = PlaceMarket.RentOutcome(result: .bad, reference: "")
        if another && !canOpenLocations { return bad }
        guard offer.fromCity else {
            var outcome = bad
            update { s, d, _ in outcome = s.takePremises(companyID: companyID, offer: offer, buy: buy, receiptCompanyID: receiptCompanyID, data: d, another: another) }
            return outcome
        }
        guard !buy, state.companyIndex(receiptCompanyID) != nil, placeCandidates(for: offer, another: another).contains(where: { $0.companyID == companyID }) else { return bad }
        let before = state.cash
        switch takeCityPlace(placeID: offer.cityPlaceID, companyID: companyID, cityID: offer.cityID, countryCode: offer.countryCode,
                             amount: Int(offer.price), buy: false, keepOtherPlaces: another) {
        case .done(let building):
            return PlaceMarket.RentOutcome(result: .ok, reference: recordPlaceLease(companyID: companyID, offer: offer, building: building,
                                                                                    receiptCompanyID: receiptCompanyID, amount: max(0, before - state.cash)))
        case .notEnoughCash: return PlaceMarket.RentOutcome(result: .notEnoughCash, reference: "")
        case .taken, .unsuitable, .refused: return bad
        }
    }

    @discardableResult
    mutating func recordPlaceLease(companyID: Int, offer: PlaceMarket.Offer, building: AssetRef, receiptCompanyID: Int, amount: Double) -> String {
        var reference = ""
        update { s, _, _ in
            reference = s.recordLease(companyID: companyID, offer: offer, building: building, buy: false, receiptCompanyID: receiptCompanyID, amount: amount)
        }
        return reference
    }

    mutating func leaveRentedPlace(_ building: AssetRef, companyID: Int) {
        update { s, _, _ in
            guard let record = s.holdings.record(building), record.usedBy == companyID, record.owner != s.playerOwner else { return }
            let deposit = record.detail[BuildingDetail.deposit]?.double ?? 0
            if deposit > 0 {
                Payments.companyReceives(&s, companyID: companyID, amount: deposit, category: nil, label: "Lease deposit returned")
                s.setBuildingDetail(building, BuildingDetail.deposit, nil)
            }
            s.releaseLocation(building)
        }
    }
}

extension GameEngine {
    private func freeCityOffers(towns: [String: CityTownState]) -> [PlaceMarket.Offer] {
        let firms = PlaceMarket.eligible(state, data: data)
        var cities: [(country: String, city: String)] = []
        for spot in [(country: state.homeCountryCode, city: state.player.cityID)] + firms.map({ (country: $0.countryCode, city: $0.cityID) })
        where !spot.city.isEmpty && !cities.contains(where: { $0.city == spot.city && $0.country == spot.country }) {
            cities.append(spot)
        }
        let world = World(state: state, data: data)
        var out: [PlaceMarket.Offer] = []
        for spot in cities {
            let town = towns[spot.country + "." + spot.city] ?? CityTownState()
            guard let read = cityMap(cityID: spot.city, countryCode: spot.country, holders: town.holders, openBlocks: town.openBlocks, taxPercent: town.taxPercent, demandMille: town.demandMille),
                  let profile = cityProfile(cityID: read.cityID, countryCode: read.countryCode) else { continue }
            let free = read.places.filter { $0.status == .free && $0.place.floorM2 > 0 && $0.place.kind != .house }
            var seen: Set<String> = []
            for shelf in PlaceMarket.shelves {
                var wanted: [(kind: String, squareMetres: Double)] = []
                for co in firms where co.cityID == spot.city && co.countryCode == spot.country {
                    guard let bd = data.catalog[co.type], let kind = PlaceMarket.placeKind(co, bd), shelf.kinds.contains(kind) else { continue }
                    let size = PremisesExtras.wantedPremisesSquareMetres(state, co, bd)
                    if !wanted.contains(where: { $0.kind == kind && $0.squareMetres == size }) { wanted.append((kind, size)) }
                }
                for extra in shelf.sizes where wanted.count < shelf.sizes.count { wanted.append(extra) }
                let share = max(1, PlaceMarket.shelfLimit / wanted.count)
                var onShelf = 0
                for size in wanted {
                    let fitting = free.filter { !seen.contains($0.id) && $0.place.uses.contains(size.kind) }
                        .sorted { (abs(Double($0.place.usableM2) - size.squareMetres), $0.id) < (abs(Double($1.place.usableM2) - size.squareMetres), $1.id) }
                    for place in fitting.prefix(min(share, PlaceMarket.shelfLimit - onShelf)) {
                        guard let premises = data.catalog.tables.premises[size.kind],
                              let made = state.cityListing(place.place, profile: profile, use: size.kind, amount: Double(place.monthlyRent), buying: false, data: data) else { continue }
                        seen.insert(place.id)
                        onShelf += 1
                        out.append(cityOffer(place, line: made.listing, kind: size.kind, building: premises.name, city: spot.city, read: read))
                    }
                }
            }
        }
        return out
    }

    private func cityOffer(_ place: CityPlaceRead, line: CompanySetup.Listing, kind: String, building: String, city: String, read: CityMapRead) -> PlaceMarket.Offer {
        var offer = PlaceMarket.Offer(id: "city:" + place.id, originCompanyID: 0, listing: line, placeKind: kind,
                                      category: PlaceMarket.category(kind: kind, squareMetres: line.squareMetres), buildingType: building,
                                      cityID: city, cityName: read.cityName, canBuy: false, title: place.place.address,
                                      photoSlot: place.place.lot % 3, listingID: 0, price: Double(place.monthlyRent), isSale: false)
        offer.cityPlaceID = place.id
        offer.countryCode = read.countryCode
        return offer
    }
}

public extension GameEngine {
    func placeOffer(id: String, towns: [String: CityTownState] = [:]) -> PlaceMarket.Offer? {
        if let found = placeDirectory(towns: towns).first(where: { $0.id == id }) { return found }
        return freeCityOffer(id: id, towns: towns)
    }

    private func freeCityOffer(id: String, towns: [String: CityTownState]) -> PlaceMarket.Offer? {
        guard id.hasPrefix("city:") else { return nil }
        let placeID = String(id.dropFirst(5))
        let parts = placeID.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return nil }
        let town = towns[parts[0] + "." + parts[1]] ?? CityTownState()
        guard let read = cityMap(cityID: parts[1], countryCode: parts[0], holders: town.holders, openBlocks: town.openBlocks, taxPercent: town.taxPercent),
              let profile = cityProfile(cityID: read.cityID, countryCode: read.countryCode), let place = read.place(placeID),
              place.status == .free, place.place.floorM2 > 0, place.place.kind != .house else { return nil }
        let wanted = PlaceMarket.eligible(state, data: data).filter { $0.cityID == parts[1] && $0.countryCode == parts[0] }
            .compactMap { co in data.catalog[co.type].flatMap { PlaceMarket.placeKind(co, $0) } }
        let kind = wanted.first { place.place.uses.contains($0) } ?? place.place.uses.first { data.catalog.tables.premises[$0] != nil }
        guard let kind, let premises = data.catalog.tables.premises[kind],
              let made = state.cityListing(place.place, profile: profile, use: kind, amount: Double(place.monthlyRent), buying: false, data: data) else { return nil }
        return cityOffer(place, line: made.listing, kind: kind, building: premises.name, city: parts[1], read: read)
    }
}
