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

    func premisesCandidates(offer: PlaceMarket.Offer, data: GameData) -> [PlaceMarket.Candidate] {
        PlaceMarket.eligible(self, data: data).compactMap { co in
            guard let bd = data.catalog[co.type], PlaceMarket.placeKind(co, bd) == offer.placeKind, co.cityID == offer.cityID else { return nil }
            let prem = premises(of: co)
            return PlaceMarket.Candidate(companyID: co.id, name: co.name, cash: cash, monthlyRent: offer.isSale ? 0 : offer.price,
                                         upfrontRent: offer.isSale ? 0 : offer.price, upfrontBuy: offer.isSale ? offer.price : 0,
                                         canRent: !offer.isSale && cash >= offer.price, canBuy: offer.isSale && cash >= offer.price, hasPlace: prem.hasPlace)
        }
    }

    mutating func takePremises(companyID: Int, offer: PlaceMarket.Offer, buy: Bool, receiptCompanyID: Int, data: GameData) -> PlaceMarket.RentOutcome {
        let bad = PlaceMarket.RentOutcome(result: .bad, reference: "")
        guard companyIndex(companyID) != nil, companyIndex(receiptCompanyID) != nil, buy == offer.isSale,
              premisesCandidates(offer: offer, data: data).contains(where: { $0.companyID == companyID }),
              let live = marketWorld.market.listing(offer.listingID), live.unitPrice == offer.price else { return bad }
        if cash < offer.price { return PlaceMarket.RentOutcome(result: .notEnoughCash, reference: "") }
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
        CompanySetup.returnDeposit(&self, companyID: companyID)
        releasePremises(ofBusiness: companyID)
        guard useBuilding(building, forBusiness: companyID) else {
            self = backup
            return bad
        }
        if let spot { setBuildingDetail(building, BuildingDetail.cityPlace, .string(spot)) }
        let id = makeID()
        let reference = Receipts.reference(prefix: "AS", year: GameCalendar.year(week: week), id: id)
        let payer = companies[companyIndex(companyID) ?? 0].name
        Receipts.add(&self, receiptCompanyID: receiptCompanyID, number: reference, kind: "lease", title: (buy ? "Purchase: " : "Lease: ") + offer.title,
                     detail: payer + " \u{00B7} " + String(Int(offer.listing.squareMetres)) + " m² \u{00B7} " + offer.listing.landlord + " \u{00B7} " + offer.cityName,
                     amount: offer.price, payer: payer)
        setBuildingDetail(building, BuildingDetail.receipt, .string(reference))
        setBuildingDetail(building, BuildingDetail.receiptCompany, .number(Double(receiptCompanyID)))
        return PlaceMarket.RentOutcome(result: .ok, reference: reference)
    }
}
