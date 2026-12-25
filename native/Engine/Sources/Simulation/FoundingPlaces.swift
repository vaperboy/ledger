import Foundation
import GameCore
import Businesses
import Property

public struct FoundingPlace: Hashable, Sendable {
    public var placeID: String
    public var countryCode: String
    public var cityID: String
    public var address: String
    public var monthlyRent: Int
    public var price: Int
    public var loanShare: Double

    public init(placeID: String, countryCode: String, cityID: String, address: String, monthlyRent: Int, price: Int, loanShare: Double = 1) {
        self.placeID = placeID
        self.countryCode = countryCode
        self.cityID = cityID
        self.address = address
        self.monthlyRent = monthlyRent
        self.price = price
        self.loanShare = loanShare
    }
}

public extension NewCompanyPlan.Pick {
    static let mapIndex = 100

    static func onMap(_ place: FoundingPlace, buy: Bool) -> NewCompanyPlan.Pick {
        var pick = NewCompanyPlan.Pick(listingIndex: mapIndex, buy: buy)
        pick.place = place
        return pick
    }
}

extension GameState {
    mutating func seatFoundingPlace(_ spot: FoundingPlace, companyID: Int, buy: Bool, data: GameData) -> CompanySetup.Listing? {
        settleCityPlaces(data: data)
        guard let company = company(companyID), let country = data.countries[spot.countryCode], let city = country.city(spot.cityID), company.cityID == city.id else { return nil }
        let profile = CityProfile(countryCode: country.code, city: city)
        guard let place = CityLayout.place(id: spot.placeID, city: profile), !place.role.heldByState, cityRecord(placeID: place.id) == nil,
              !holdsStarter(besides: place, profile: profile),
              CityZones.refusal(trade: company.type, at: place, country: profile.countryCode, city: profile.cityID) == nil,
              let made = cityListing(place, profile: profile, companyID: companyID, amount: Double(buy ? spot.price : spot.monthlyRent), buying: buy,
                                     loanShare: spot.loanShare, data: data) else { return nil }
        var record = made.record
        record.ref = AssetRef(kind: .building, id: makeID())
        var listing = made.listing
        listing.index = NewCompanyPlan.Pick.mapIndex
        listing.building = record.ref
        listing.name = place.address
        guard (try? holdings.add(record)) != nil else { return nil }
        setBuildingDetail(record.ref, BuildingDetail.cityPlace, .string(place.id))
        return listing
    }
}

extension GameEngine {
    func mapOption(_ spot: FoundingPlace, tradeID: String, cityID: String, size: Double, countryCode: String?) -> NewCompanyPlan.PremisesOption? {
        guard let bd = data.catalog[tradeID], let made = previewCompany(tradeID: tradeID, cityID: cityID, size: size, countryCode: countryCode) else { return nil }
        var trial = made.state
        guard let listing = trial.seatFoundingPlace(spot, companyID: made.companyID, buy: false, data: data), let company = trial.company(made.companyID) else { return nil }
        var sale = trial
        guard let renting = CompanySetup.premisesTerms(company, listing, data: data, world: World(state: trial, data: data)) else { return nil }
        var buying: CompanySetup.PremisesTerms?
        sale = made.state
        if let forSale = sale.seatFoundingPlace(spot, companyID: made.companyID, buy: true, data: data) {
            buying = CompanySetup.premisesTerms(company, forSale, data: data, world: World(state: sale, data: data))
        }
        let price = buying?.purchasePrice ?? 0
        let down = buying?.downPayment ?? 0
        return .init(index: NewCompanyPlan.Pick.mapIndex, name: spot.address, landlord: ComputerLandlords.shownName(ComputerLandlords.cityOwner, role: .land, countries: data.countries),
                     squareMetres: listing.squareMetres, location: listing.location, monthlyRent: renting.monthlyRent, rentUpfront: renting.deposit + renting.fitOut,
                     deposit: renting.deposit, fitOut: renting.fitOut, purchasePrice: price, buyUpfront: down + renting.fitOut, downPayment: down,
                     canBuy: buying != nil && bd.premisesKind != "slope", sellerDeposit: PaymentContract.deposit(contractPrice: PaymentContract.contractPrice(cashPrice: price)),
                     unavailable: nil)
    }
}

public extension GameEngine {
    func foundingPlaceRefusal(_ spot: FoundingPlace, tradeID: String, size: Double) -> String? {
        guard let bd = data.catalog[tradeID], let use = PremisesExtras.wantedPlaceKind(bd), let profile = cityProfile(cityID: spot.cityID, countryCode: spot.countryCode),
              let place = CityLayout.place(id: spot.placeID, city: profile) else { return "This place cannot be used." }
        if place.role.heldByState { return "This place is not for rent." }
        if !place.uses.contains(use) { return "This business cannot use this place. Pick another one." }
        return CityZones.refusal(trade: tradeID, at: place, country: profile.countryCode, city: profile.cityID) ?? starterRefusal(place, profile: profile)
    }

    func foundingPlace(placeID: String, cityID: String, countryCode: String, address: String, monthlyRent: Int, price: Int) -> FoundingPlace {
        let loan = state.areaView(countryCode: countryCode, cityID: cityID, engine: self)?.loanPercent(placeID) ?? 100
        return FoundingPlace(placeID: placeID, countryCode: countryCode, cityID: cityID, address: address, monthlyRent: monthlyRent, price: price,
                             loanShare: Double(loan) / 100)
    }
}
