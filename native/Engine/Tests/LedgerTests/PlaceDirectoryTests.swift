import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import PlayerMarket
@testable import Simulation
import Property

final class PlaceDirectoryTests: XCTestCase {
    private func shelf(_ kinds: [String], _ offers: [PlaceMarket.Offer]) -> [PlaceMarket.Offer] {
        offers.filter { kinds.contains($0.placeKind) && $0.fromCity }
    }

    private func cafeGame() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        return (e, id)
    }

    private func listedForRent(_ e: inout GameEngine, _ id: Int) throws -> PlaceMarket.Offer {
        let city = try XCTUnwrap(e.state.company(id)).cityID
        let country = e.state.homeCountryCode
        let owner = OwnerRef.player("landlady")
        e.update { s, _, _ in
            let ref = AssetRef(kind: .building, id: s.makeID())
            try? s.holdings.add(HoldingRecord(ref: ref, owner: owner, detail: [
                BuildingDetail.placeKind: .string("kitchen"), BuildingDetail.city: .string(city), BuildingDetail.country: .string(country),
                BuildingDetail.squareMetres: .number(80), BuildingDetail.value: .number(250_000), BuildingDetail.title: .string("Corner kitchen")]))
            var world = s.marketWorld
            world.market.listings.append(Listing(id: 900_001, seller: owner, kind: .buildingForRent, countryCode: country, good: nil, assets: [ref], quantity: 1,
                                                 unitPrice: 1500, listedOnDay: s.marketToday, expiresOnDay: s.marketToday + 30, leaseTermMonths: 12, bundle: nil))
            s.marketWorld = world
        }
        return try XCTUnwrap(e.placeDirectory().first { $0.listingID == 900_001 })
    }

    func testAPlaceListedOnTheMarketTakesTheSameDepositAndFitOutAsATownPlace() throws {
        var (e, id) = try cafeGame()
        let offer = try listedForRent(&e, id)
        let fitOut = (e.data.catalog.tables.fitOut[offer.placeKind] ?? 0) * offer.listing.squareMetres
        let deposit = offer.price * 3
        XCTAssertGreaterThan(fitOut, 0)
        let old = e.state.premises(ofBusiness: id)
        let back = old.hasPlace && !old.owned ? old.deposit : 0
        let asked = try XCTUnwrap(e.placeCandidates(for: offer).first { $0.companyID == id })
        XCTAssertEqual(asked.upfrontRent, offer.price + deposit + fitOut, accuracy: 1)
        let cash = e.state.cash
        XCTAssertEqual(e.takePlace(companyID: id, offer: offer, buy: false, receiptCompanyID: id).result, .ok)
        XCTAssertEqual(cash - e.state.cash, offer.price + deposit + fitOut - back, accuracy: 2)
        XCTAssertEqual(e.state.premises(ofBusiness: id).deposit, deposit, accuracy: 0.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAListedPlaceNeedsCashForTheDepositAndTheFitOutToo() throws {
        var (e, id) = try cafeGame()
        let offer = try listedForRent(&e, id)
        e.update { s, _, _ in Ledger.move(&s, offer.price * 2 - s.cash, why: "Test cash") }
        let before = e.state.premises(ofBusiness: id).building
        XCTAssertEqual(e.takePlace(companyID: id, offer: offer, buy: false, receiptCompanyID: id).result, .notEnoughCash)
        XCTAssertEqual(e.state.premises(ofBusiness: id).building, before)
    }

    func testEveryCategoryShowsAFairNumberOfPlaces() throws {
        let (e, _) = try cafeGame()
        let all = e.placeDirectory()
        for kinds in [["shop", "gym"], ["office", "clinic"], ["kitchen"], ["warehouse", "industrial", "yard"]] {
            let n = shelf(kinds, all).count
            XCTAssertGreaterThanOrEqual(n, 4, "\(kinds)")
            XCTAssertLessThanOrEqual(n, PlaceMarket.shelfLimit, "\(kinds)")
        }
        XCTAssertGreaterThanOrEqual(shelf(["hotel"], all).count, 1)
        XCTAssertEqual(all.map(\.id), e.placeDirectory().map(\.id))
        XCTAssertTrue(all.filter(\.fromCity).allSatisfy { $0.price > 0 && !$0.isSale })
    }

    func testListedPlacesAreTheFreeOnesOnTheMap() throws {
        let (e, _) = try cafeGame()
        let read = try XCTUnwrap(e.cityMap(cityID: e.state.player.cityID, countryCode: e.state.homeCountryCode))
        let offers = e.placeDirectory().filter(\.fromCity)
        XCTAssertFalse(offers.isEmpty)
        for offer in offers {
            let place = try XCTUnwrap(read.place(offer.cityPlaceID))
            XCTAssertEqual(place.status, .free)
            XCTAssertEqual(offer.title, place.place.address)
            XCTAssertEqual(offer.price, Double(place.monthlyRent), accuracy: max(1, offer.price * 0.01))
        }
    }

    func testAPlaceHeldByAnotherPlayerIsNotListed() throws {
        let (e, _) = try cafeGame()
        let first = try XCTUnwrap(e.placeDirectory().first(where: \.fromCity))
        let holder = CityHolder(placeID: first.cityPlaceID, name: "B", mine: false, tenure: .lease)
        let key = first.countryCode + "." + first.cityID
        XCTAssertFalse(e.placeDirectory(towns: [key: CityTownState(holders: [holder])]).contains { $0.cityPlaceID == first.cityPlaceID })
    }

    func testAFittingPlaceCanBeRentedAndTheOthersCannot() throws {
        var (e, id) = try cafeGame()
        let all = e.placeDirectory()
        let fitting = try XCTUnwrap(all.first { o in o.fromCity && e.placeCandidates(for: o).contains { $0.companyID == id && $0.canRent } })
        let other = try XCTUnwrap(all.first { $0.fromCity && e.placeCandidates(for: $0).isEmpty })
        XCTAssertEqual(e.takePlace(companyID: id, offer: other, buy: false, receiptCompanyID: id).result, .bad)
        XCTAssertEqual(e.takePlace(companyID: id, offer: fitting, buy: true, receiptCompanyID: id).result, .bad)
        let outcome = e.takePlace(companyID: id, offer: fitting, buy: false, receiptCompanyID: id)
        XCTAssertEqual(outcome.result, .ok)
        XCTAssertFalse(outcome.reference.isEmpty)
        XCTAssertFalse(e.placeDirectory().contains { $0.id == fitting.id })
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        XCTAssertEqual(e.state.cityPlaceID(of: building), fitting.cityPlaceID)
        XCTAssertEqual(e.cityMap(cityID: fitting.cityID, countryCode: fitting.countryCode)?.place(fitting.cityPlaceID)?.status, .mine)
    }

    func testEveryFreeBuildingOnTheMapOpensByItsOwnId() throws {
        let (e, _) = try cafeGame()
        let read = try XCTUnwrap(e.cityMap(cityID: e.state.player.cityID, countryCode: e.state.homeCountryCode))
        let listed = Set(e.placeDirectory().map(\.cityPlaceID))
        let unlisted = try XCTUnwrap(read.places.first {
            $0.status == .free && $0.place.floorM2 > 0 && $0.place.kind != .house && !listed.contains($0.id)
                && $0.place.uses.contains { e.data.catalog.tables.premises[$0] != nil }
        })
        let offer = try XCTUnwrap(e.placeOffer(id: "city:" + unlisted.id))
        XCTAssertEqual(offer.cityPlaceID, unlisted.id)
        XCTAssertEqual(offer.title, unlisted.place.address)
        XCTAssertEqual(offer.price, Double(unlisted.monthlyRent), accuracy: max(1, offer.price * 0.01))
        XCTAssertNil(e.placeOffer(id: "city:" + unlisted.id + ".nowhere"))
    }

    func testEveryCompanyTheMapWouldOfferCanSignTheSameListing() throws {
        let (e, _) = try cafeGame()
        let cityID = e.state.player.cityID
        let country = e.state.homeCountryCode
        let read = try XCTUnwrap(e.cityMap(cityID: cityID, countryCode: country))
        let profile = try XCTUnwrap(e.cityProfile(cityID: cityID, countryCode: country))
        var checked = 0
        for place in read.places where place.status == .free && place.place.floorM2 > 0 && place.place.kind != .house {
            let companies = e.cityCompanies(for: place.place, in: profile)
            guard !companies.isEmpty else { continue }
            let offer = try XCTUnwrap(e.placeOffer(id: "city:" + place.id))
            XCTAssertEqual(e.placeCandidates(for: offer).map(\.companyID), companies.map(\.id))
            for candidate in e.placeCandidates(for: offer) {
                let terms = try XCTUnwrap(e.cityDealTerms(placeID: place.id, companyID: candidate.companyID, cityID: cityID, countryCode: country,
                                                          rent: place.monthlyRent, price: place.price))
                XCTAssertEqual(candidate.upfrontRent, terms.deposit + terms.fitOut, accuracy: 0.01)
            }
            checked += 1
            if checked == 5 { break }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testAListingSaysWhyAReservedPlaceCannotBeSigned() throws {
        var (e, _) = try cafeGame()
        let cityID = e.state.player.cityID
        let country = e.state.homeCountryCode
        let read = try XCTUnwrap(e.cityMap(cityID: cityID, countryCode: country))
        let profile = try XCTUnwrap(e.cityProfile(cityID: cityID, countryCode: country))
        let starter = try XCTUnwrap(read.places.first { $0.status == .free && $0.place.starter && $0.place.floorM2 > 0 && $0.place.kind != .house })
        let offer = try XCTUnwrap(e.placeOffer(id: "city:" + starter.id))
        XCTAssertEqual(e.offerRefusal(offer), e.starterRefusal(starter.place, profile: profile))
        e.update { s, _, _ in s.week += 520 }
        XCTAssertNotNil(e.offerRefusal(offer))
        XCTAssertEqual(e.offerRefusal(offer), e.starterRefusal(starter.place, profile: profile))
    }
}
