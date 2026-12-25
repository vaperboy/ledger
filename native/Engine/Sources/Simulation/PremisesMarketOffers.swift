import Foundation
import GameCore
import Countries
import Businesses
import Finance
import PlayerMarket
import Property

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

    func premisesCandidates(offer: PlaceMarket.Offer, data: GameData, another: Bool = false) -> [PlaceMarket.Candidate] {
        PlaceMarket.eligible(self, data: data).compactMap { co in
            guard let bd = data.catalog[co.type], PlaceMarket.placeKind(co, bd) == offer.placeKind, another || co.cityID == offer.cityID else { return nil }
            let prem = premises(of: co)
            if another && !prem.hasPlace { return nil }
            let due = offer.price + moveInCharges(co, offer: offer, data: data)
            let back = !another && prem.hasPlace && !prem.owned ? prem.deposit : 0
            return PlaceMarket.Candidate(companyID: co.id, name: co.name, cash: cash, monthlyRent: offer.isSale ? 0 : offer.price,
                                         upfrontRent: offer.isSale ? 0 : due, upfrontBuy: offer.isSale ? due : 0,
                                         canRent: !offer.isSale && cash + back >= due, canBuy: offer.isSale && cash + back >= due, hasPlace: prem.hasPlace)
        }
    }

    func moveInDeposit(_ co: Company, offer: PlaceMarket.Offer) -> Double {
        offer.isSale || co.value(CompanyKey.franchisee)["bld"].bool ? 0 : offer.price * 3
    }

    func moveInFitOut(offer: PlaceMarket.Offer, data: GameData) -> Double {
        (data.catalog.tables.fitOut[offer.placeKind] ?? 0) * offer.listing.squareMetres
    }

    func moveInCharges(_ co: Company, offer: PlaceMarket.Offer, data: GameData) -> Double {
        moveInDeposit(co, offer: offer) + moveInFitOut(offer: offer, data: data)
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
        guard let mover = company(companyID) else { return bad }
        let old = premises(of: mover)
        let back = !another && old.hasPlace && !old.owned ? old.deposit : 0
        if cash + back < offer.price + moveInCharges(mover, offer: offer, data: data) { return PlaceMarket.RentOutcome(result: .notEnoughCash, reference: "") }
        let deposit = moveInDeposit(mover, offer: offer)
        let works = moveInFitOut(offer: offer, data: data)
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
        if another {
            guard holdings.contains(building), let co = company(companyID), let bd = data.catalog[co.type], let kind = PlaceMarket.placeKind(co, bd) else {
                self = backup
                return bad
            }
            addLocation(building, toBusiness: companyID)
            CompanySetup.startFitOut(&self, building: building, kind: kind, squareMetres: offer.listing.squareMetres)
            CompanySetup.payFitOut(&self, companyID: companyID, amount: works, added: true)
        } else {
            CompanySetup.returnDeposit(&self, companyID: companyID)
            releasePremises(ofBusiness: companyID)
            guard useBuilding(building, forBusiness: companyID) else {
                self = backup
                return bad
            }
            CompanySetup.payFitOut(&self, companyID: companyID, amount: works, added: false)
        }
        if deposit > 0 {
            Payments.companyPays(&self, companyID: companyID, amount: deposit, category: nil, label: "Lease deposit (3 months)")
            setBuildingDetail(building, BuildingDetail.deposit, .number(deposit))
        }
        if let spot { setBuildingDetail(building, BuildingDetail.cityPlace, .string(spot)) }
        let reference = recordLease(companyID: companyID, offer: offer, building: building, buy: buy, receiptCompanyID: receiptCompanyID, amount: offer.price)
        return PlaceMarket.RentOutcome(result: .ok, reference: reference)
    }
}

extension GameEngine {
    func cityOfferCandidates(_ offer: PlaceMarket.Offer, another: Bool) -> [PlaceMarket.Candidate] {
        guard let profile = cityProfile(cityID: offer.cityID, countryCode: offer.countryCode),
              let place = CityLayout.place(id: offer.cityPlaceID, city: profile) else { return [] }
        let world = World(state: state, data: data)
        return cityCompanies(for: place, in: profile, addingLocations: another).compactMap { co in
            let old = state.premises(of: co)
            guard let bd = data.catalog[co.type], PlaceMarket.placeKind(co, bd) != nil, !another || old.hasPlace,
                  let made = state.cityListing(place, profile: profile, companyID: co.id, amount: offer.price, buying: false, data: data),
                  let terms = CompanySetup.premisesTerms(co, made.listing, data: data, world: world) else { return nil }
            let upfront = terms.deposit + terms.fitOut
            let back = !another && old.hasPlace && !old.owned ? old.deposit : 0
            return PlaceMarket.Candidate(companyID: co.id, name: co.name, cash: state.cash, monthlyRent: terms.monthlyRent, upfrontRent: upfront, upfrontBuy: 0,
                                         canRent: state.cash + back >= upfront, canBuy: false, hasPlace: old.hasPlace)
        }
    }
}

public extension GameEngine {
    func offerRefusal(_ offer: PlaceMarket.Offer) -> String? {
        guard offer.fromCity, let profile = cityProfile(cityID: offer.cityID, countryCode: offer.countryCode),
              let place = CityLayout.place(id: offer.cityPlaceID, city: profile) else { return nil }
        return starterRefusal(place, profile: profile)
    }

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
        case .taken, .unsuitable, .refused, .reserved: return bad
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
        guard let read = cityMap(cityID: parts[1], countryCode: parts[0], holders: town.holders, openBlocks: town.openBlocks, taxPercent: town.taxPercent, demandMille: town.demandMille),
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
