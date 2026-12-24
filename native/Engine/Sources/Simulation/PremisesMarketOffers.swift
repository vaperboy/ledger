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

    func premisesDirectory(data: GameData) -> [PlaceMarket.Offer] {
        let listed = premisesOffers(data: data)
        return listed + landlordPlaces(data: data, except: Set(listed.map(\.listing.building)))
    }

    private func landlordPlaces(data: GameData, except listed: Set<AssetRef>) -> [PlaceMarket.Offer] {
        let firms = PlaceMarket.eligible(self, data: data)
        var cities: [(country: String, city: String)] = []
        for spot in [(country: homeCountryCode, city: player.cityID)] + firms.map({ (country: $0.countryCode, city: $0.cityID) })
        where !spot.city.isEmpty && !cities.contains(where: { $0.city == spot.city && $0.country == spot.country }) {
            cities.append(spot)
        }
        let world = World(state: self, data: data)
        var out: [PlaceMarket.Offer] = []
        var seen = listed
        for spot in cities {
            let country = data.countries.resolve(spot.country, orHome: homeCountryCode)
            let cityName = data.countries.city(spot.city, preferring: spot.country)?.city.name ?? spot.city
            for shelf in PlaceMarket.shelves {
                var wanted: [(kind: String, squareMetres: Double)] = []
                for co in firms where co.cityID == spot.city && co.countryCode == spot.country {
                    guard let bd = data.catalog[co.type], let kind = PlaceMarket.placeKind(co, bd), shelf.kinds.contains(kind) else { continue }
                    let size = PremisesExtras.wantedPremisesSquareMetres(self, co, bd)
                    if !wanted.contains(where: { $0.kind == kind && $0.squareMetres == size }) { wanted.append((kind, size)) }
                }
                for extra in shelf.sizes where wanted.count < shelf.sizes.count { wanted.append(extra) }
                var onShelf = 0
                for size in wanted {
                    let records = ComputerLandlords.offers(self, cityID: spot.city, countryCode: spot.country, kind: size.kind,
                                                           wantedSquareMetres: size.squareMetres, tables: data.catalog.tables, country: country)
                    for record in records where onShelf < PlaceMarket.shelfLimit {
                        guard PlaceMarket.shelfTiers.contains(record.detail[BuildingDetail.tierIndex]?.int ?? -1), !seen.contains(record.ref),
                              let premises = data.catalog.tables.premises[size.kind] else { continue }
                        seen.insert(record.ref)
                        onShelf += 1
                        let line = CompanySetup.listing(record, index: record.ref.id, countries: data.countries)
                        let city = data.countries.city(spot.city, preferring: spot.country)?.city
                        let yearly = premises.rentPerM2Year * line.rentFactor * (city?.rent ?? 1) * world.inflationIndex
                        let rent = Currency(country: country, rates: world.rates).tidy(yearly * line.squareMetres / 12)
                        var offer = PlaceMarket.Offer(id: "landlord:\(record.ref.id)", originCompanyID: 0, listing: line, placeKind: size.kind,
                                                      category: PlaceMarket.category(kind: size.kind, squareMetres: line.squareMetres), buildingType: premises.name,
                                                      cityID: spot.city, cityName: cityName, canBuy: false, title: line.title.isEmpty ? line.name : line.title,
                                                      photoSlot: line.photoSlot, listingID: 0, price: rent, isSale: false)
                        offer.fromLandlord = true
                        offer.wantedSquareMetres = size.squareMetres
                        offer.countryCode = country.code
                        out.append(offer)
                    }
                }
            }
        }
        return out
    }

    private func landlordTerms(_ co: Company, offer: PlaceMarket.Offer, data: GameData) -> (upfront: Double, rent: Double, refund: Double)? {
        guard let terms = CompanySetup.premisesTerms(co, offer.listing, data: data, world: World(state: self, data: data)) else { return nil }
        let old = premises(of: co)
        return (terms.deposit + terms.fitOut, terms.monthlyRent, old.hasPlace && !old.owned ? old.deposit : 0)
    }

    func premisesCandidates(offer: PlaceMarket.Offer, data: GameData, another: Bool = false) -> [PlaceMarket.Candidate] {
        if offer.fromLandlord {
            return PlaceMarket.eligible(self, data: data).compactMap { co in
                guard let bd = data.catalog[co.type], PlaceMarket.placeKind(co, bd) == offer.placeKind, another ? premises(of: co).hasPlace && co.countryCode == (offer.countryCode.isEmpty ? co.countryCode : offer.countryCode) : co.cityID == offer.cityID,
                      let t = landlordTerms(co, offer: offer, data: data) else { return nil }
                return PlaceMarket.Candidate(companyID: co.id, name: co.name, cash: cash, monthlyRent: t.rent, upfrontRent: t.upfront, upfrontBuy: 0,
                                             canRent: cash + (another ? 0 : t.refund) >= t.upfront, canBuy: false, hasPlace: premises(of: co).hasPlace)
            }
        }
        return PlaceMarket.eligible(self, data: data).compactMap { co in
            guard let bd = data.catalog[co.type], PlaceMarket.placeKind(co, bd) == offer.placeKind, another || co.cityID == offer.cityID else { return nil }
            let prem = premises(of: co)
            if another && !prem.hasPlace { return nil }
            let works = another ? (data.catalog.tables.fitOut[offer.placeKind] ?? 0) * offer.listing.squareMetres : 0
            let due = offer.price + works
            return PlaceMarket.Candidate(companyID: co.id, name: co.name, cash: cash, monthlyRent: offer.isSale ? 0 : offer.price,
                                         upfrontRent: offer.isSale ? 0 : due, upfrontBuy: offer.isSale ? due : 0,
                                         canRent: !offer.isSale && cash >= due, canBuy: offer.isSale && cash >= due, hasPlace: prem.hasPlace)
        }
    }

    private mutating func rentFromLandlord(companyID: Int, offer: PlaceMarket.Offer, receiptCompanyID: Int, data: GameData, another: Bool) -> PlaceMarket.RentOutcome {
        let bad = PlaceMarket.RentOutcome(result: .bad, reference: "")
        guard let company = company(companyID), companyIndex(receiptCompanyID) != nil,
              premisesCandidates(offer: offer, data: data, another: another).contains(where: { $0.companyID == companyID }),
              let record = landlordRecord(offer, data: data), let t = landlordTerms(company, offer: offer, data: data) else { return bad }
        let backup = self
        if !holdings.contains(record.ref) { try? holdings.add(record) }
        let result = CompanySetup.setPremises(&self, companyID: companyID, listing: offer.listing, data: data, additionalLocationIn: another ? offer.cityID : nil)
        guard result == .ok else {
            self = backup
            return PlaceMarket.RentOutcome(result: result, reference: "")
        }
        return PlaceMarket.RentOutcome(result: .ok, reference: recordLease(companyID: companyID, offer: offer, buy: false,
                                                                          receiptCompanyID: receiptCompanyID, amount: max(0, backup.cash + (another ? 0 : t.refund) - cash)))
    }

    private func landlordRecord(_ offer: PlaceMarket.Offer, data: GameData) -> HoldingRecord? {
        if let held = holdings.record(offer.listing.building) { return held.usedBy == nil && lease(on: held.ref) == nil && held.owner != playerOwner ? held : nil }
        let country = data.countries.resolve(offer.countryCode, orHome: homeCountryCode)
        return ComputerLandlords.offers(self, cityID: offer.cityID, countryCode: country.code, kind: offer.placeKind,
                                        wantedSquareMetres: offer.wantedSquareMetres, tables: data.catalog.tables, country: country)
            .first { $0.ref == offer.listing.building }
    }

    private mutating func recordLease(companyID: Int, offer: PlaceMarket.Offer, buy: Bool, receiptCompanyID: Int, amount: Double) -> String {
        let id = makeID()
        let reference = Receipts.reference(prefix: "AS", year: GameCalendar.year(week: week), id: id)
        let payer = companies[companyIndex(companyID) ?? 0].name
        Receipts.add(&self, receiptCompanyID: receiptCompanyID, number: reference, kind: "lease", title: (buy ? "Purchase: " : "Lease: ") + offer.title,
                     detail: payer + " \u{00B7} " + String(Int(offer.listing.squareMetres)) + " m² \u{00B7} " + offer.listing.landlord + " \u{00B7} " + offer.cityName,
                     amount: amount, payer: payer)
        setBuildingDetail(offer.listing.building, BuildingDetail.receipt, .string(reference))
        setBuildingDetail(offer.listing.building, BuildingDetail.receiptCompany, .number(Double(receiptCompanyID)))
        return reference
    }

    mutating func takePremises(companyID: Int, offer: PlaceMarket.Offer, buy: Bool, receiptCompanyID: Int, data: GameData, another: Bool = false) -> PlaceMarket.RentOutcome {
        if offer.fromLandlord {
            return buy ? PlaceMarket.RentOutcome(result: .bad, reference: "") : rentFromLandlord(companyID: companyID, offer: offer, receiptCompanyID: receiptCompanyID, data: data, another: another)
        }
        let bad = PlaceMarket.RentOutcome(result: .bad, reference: "")
        guard companyIndex(companyID) != nil, companyIndex(receiptCompanyID) != nil, buy == offer.isSale,
              premisesCandidates(offer: offer, data: data, another: another).contains(where: { $0.companyID == companyID }),
              let live = marketWorld.market.listing(offer.listingID), live.unitPrice == offer.price else { return bad }
        if cash < offer.price + (another ? (data.catalog.tables.fitOut[offer.placeKind] ?? 0) * offer.listing.squareMetres : 0) { return PlaceMarket.RentOutcome(result: .notEnoughCash, reference: "") }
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
            let works = (data.catalog.tables.fitOut[kind] ?? 0) * offer.listing.squareMetres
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
        }
        let reference = recordLease(companyID: companyID, offer: offer, buy: buy, receiptCompanyID: receiptCompanyID, amount: offer.price)
        return PlaceMarket.RentOutcome(result: .ok, reference: reference)
    }
}
