import XCTest
import GameCore
import Businesses
import Countries
import Property
@testable import PlayerMarket
@testable import Simulation

final class CityMapDealTests: XCTestCase {
    private func cafe() throws -> (engine: GameEngine, company: Int, city: String, country: String) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let company = try XCTUnwrap(e.state.company(id))
        return (e, id, company.cityID, company.countryCode)
    }

    private func map(_ e: GameEngine, _ city: String) throws -> CityMapRead { try XCTUnwrap(e.cityMap(cityID: city)) }

    private func freeShop(_ read: CityMapRead) throws -> CityPlaceRead {
        try XCTUnwrap(read.places.filter { CityPlaceNeed(trade: "cafe", cityID: read.cityID, countryCode: read.countryCode).keeps($0) }.min { $0.monthlyRent < $1.monthlyRent })
    }

    func testEveryPlaceHasOneIdentityAcrossReads() throws {
        let game = try cafe()
        let first = try map(game.engine, game.city), second = try map(game.engine, game.city)
        XCTAssertEqual(first.places.map(\.id), second.places.map(\.id))
        XCTAssertEqual(Set(first.places.map(\.id)).count, first.places.count)
        XCTAssertEqual(Set(first.places.map { "\($0.place.x),\($0.place.y)" }).count, first.places.count)
    }

    func testFiltersKeepOnlyWhatTheyName() throws {
        let game = try cafe()
        let read = try map(game.engine, game.city)
        let plots = read.places.filter { CityMapFilter.freePlots.keeps($0) }
        let buildings = read.places.filter { CityMapFilter.freeBuildings.keeps($0) }
        let mine = read.places.filter { CityMapFilter.mine.keeps($0) }
        XCTAssertFalse(plots.isEmpty)
        XCTAssertFalse(buildings.isEmpty)
        XCTAssertFalse(mine.isEmpty)
        XCTAssertTrue(plots.allSatisfy { $0.status == .free && $0.place.floorM2 == 0 })
        XCTAssertTrue(buildings.allSatisfy { $0.status == .free && $0.place.floorM2 > 0 })
        XCTAssertTrue(mine.allSatisfy { $0.status == .mine })
        XCTAssertEqual(read.places.filter { CityMapFilter.all.keeps($0) }.count, read.places.count)
        XCTAssertTrue(read.places.filter { CityMapFilter.forRent.keeps($0) }.count >= buildings.count)
        XCTAssertTrue(read.places.filter { CityMapFilter.forSale.keeps($0) }.allSatisfy { $0.offer?.isSale == true || $0.forSaleByPlayer })
    }

    func testRentingAFreeShopChargesTheRulesAndShowsItAsMine() throws {
        var game = try cafe()
        let shop = try freeShop(try map(game.engine, game.city))
        let terms = try XCTUnwrap(game.engine.cityDealTerms(placeID: shop.id, companyID: game.company, cityID: game.city, countryCode: game.country, rent: shop.monthlyRent, price: shop.price))
        XCTAssertEqual(terms.monthlyRent, Double(shop.monthlyRent), accuracy: Double(shop.monthlyRent) * 0.02 + 20)
        XCTAssertEqual(terms.price, Double(shop.price), accuracy: Double(shop.price) * 0.02 + 20)
        game.engine.update { s, _, _ in s.cash += terms.toRent * 2 }
        let places = game.engine.state.locationCount(ofBusiness: game.company)
        let result = game.engine.takeCityPlace(placeID: shop.id, companyID: game.company, cityID: game.city, countryCode: game.country, amount: shop.monthlyRent, buy: false, keepOtherPlaces: true)
        let ref = try XCTUnwrap(result.ref, "\(result)")
        XCTAssertEqual(game.engine.state.cityPlaceID(of: ref), shop.id)
        XCTAssertEqual(game.engine.state.locationCount(ofBusiness: game.company), places + 1)
        XCTAssertNotNil(game.engine.state.lease(on: ref))
        XCTAssertEqual(try map(game.engine, game.city).place(shop.id)?.status, .mine)
        XCTAssertEqual(game.engine.takeCityPlace(placeID: shop.id, companyID: game.company, cityID: game.city, countryCode: game.country, amount: shop.monthlyRent, buy: false, keepOtherPlaces: true), .taken)
    }

    func testRentingWithoutMoneyChangesNothing() throws {
        var game = try cafe()
        let shop = try freeShop(try map(game.engine, game.city))
        game.engine.update { s, _, _ in s.cash = 0 }
        let before = game.engine.state
        XCTAssertEqual(game.engine.takeCityPlace(placeID: shop.id, companyID: game.company, cityID: game.city, countryCode: game.country, amount: shop.monthlyRent, buy: false, keepOtherPlaces: true), .notEnoughCash)
        XCTAssertEqual(game.engine.state, before)
    }

    func testBuyingAFreePlotPaysTheShownPriceAndPutsItThere() throws {
        var game = try cafe()
        let plot = try XCTUnwrap(try map(game.engine, game.city).places.first { $0.status == .free && $0.place.kind == .emptyPlot })
        game.engine.update { s, _, _ in s.cash += Double(plot.price) * 2 }
        let cash = game.engine.state.cash
        let ref = try XCTUnwrap(game.engine.buyCityPlace(placeID: plot.id, cityID: game.city, countryCode: game.country, price: plot.price).ref)
        XCTAssertEqual(ref.kind, .plot)
        XCTAssertEqual(game.engine.state.cash, cash - Double(plot.price), accuracy: 0.5)
        XCTAssertEqual(try map(game.engine, game.city).place(plot.id)?.status, .mine)
    }

    func testEveryOfferInAirStayStandsAtOnePlaceAndKeepsItWhenTaken() throws {
        var game = try cafe()
        let owner = OwnerRef.player("landlady")
        game.engine.update { s, _, _ in
            let ref = AssetRef(kind: .building, id: s.makeID())
            try? s.holdings.add(HoldingRecord(ref: ref, owner: owner, detail: [
                BuildingDetail.placeKind: .string("kitchen"), BuildingDetail.city: .string(game.city), BuildingDetail.country: .string(game.country),
                BuildingDetail.squareMetres: .number(80), BuildingDetail.value: .number(250_000), BuildingDetail.title: .string("Corner kitchen")]))
            var world = s.marketWorld
            world.market.listings.append(Listing(id: 900_001, seller: owner, kind: .buildingForRent, countryCode: game.country, good: nil, assets: [ref], quantity: 1,
                                                 unitPrice: 1500, listedOnDay: s.marketToday, expiresOnDay: s.marketToday + 30, leaseTermMonths: 12, bundle: nil))
            s.marketWorld = world
        }
        let offers = game.engine.state.premisesOffers(data: game.engine.data).filter { $0.cityID == game.city }
        XCTAssertFalse(offers.isEmpty)
        let read = try map(game.engine, game.city)
        let placed = read.places.compactMap { place in place.offer.map { (place.id, $0) } }
        XCTAssertEqual(Set(placed.map { $0.1.offerID }), Set(offers.map(\.id)))
        XCTAssertEqual(try map(game.engine, game.city).places.compactMap { $0.offer?.offerID }, read.places.compactMap { $0.offer?.offerID })
        let rental = try XCTUnwrap(placed.first { !$0.1.isSale })
        let offer = try XCTUnwrap(offers.first { $0.id == rental.1.offerID })
        game.engine.update { s, _, _ in s.cash += offer.price * 20 }
        var outcome: PlaceMarket.RentOutcome?
        game.engine.update { s, d, _ in outcome = s.takePremises(companyID: offer.originCompanyID, offer: offer, buy: false, receiptCompanyID: offer.originCompanyID, data: d) }
        XCTAssertEqual(outcome?.result, .ok)
        XCTAssertEqual(game.engine.state.cityPlaceID(of: offer.listing.building), rental.0)
        XCTAssertEqual(try map(game.engine, game.city).place(rental.0)?.status, .mine)
    }

    func testAPlotCanBeBoughtOnAPaymentContract() throws {
        var game = try cafe()
        let plot = try XCTUnwrap(try map(game.engine, game.city).places.first { $0.status == .free && $0.place.kind == .emptyPlot })
        game.engine.update { s, _, _ in s.cash += Double(plot.price) }
        let quote = try game.engine.quoteCityPlaceContract(placeID: plot.id, cityID: game.city, countryCode: game.country, price: plot.price).get()
        XCTAssertNil(quote.signBlock, "\(String(describing: quote.signBlock))")
        XCTAssertEqual(quote.cashPrice, Double(plot.price), accuracy: 2)
        let cash = game.engine.state.cash
        let id = try game.engine.signCityPlaceContract(placeID: plot.id, cityID: game.city, countryCode: game.country, price: plot.price).get()
        XCTAssertLessThan(cash - game.engine.state.cash, Double(plot.price) * 0.5)
        XCTAssertNotNil(game.engine.contractStatus(id))
        let record = try XCTUnwrap(game.engine.state.cityRecord(placeID: plot.id))
        XCTAssertTrue(game.engine.state.isUnderContract(record.ref))
        XCTAssertFalse(game.engine.releaseCityDeed(placeID: plot.id))
        XCTAssertEqual(try map(game.engine, game.city).place(plot.id)?.status, .mine)
        XCTAssertThrowsError(try game.engine.signCityPlaceContract(placeID: plot.id, cityID: game.city, countryCode: game.country, price: plot.price).get())
    }

    func testLeavingARentedPlaceReturnsTheDepositOnce() throws {
        var game = try cafe()
        let shop = try freeShop(try map(game.engine, game.city))
        game.engine.update { s, _, _ in s.cash += Double(shop.monthlyRent) * 200 }
        let ref = try XCTUnwrap(game.engine.takeCityPlace(placeID: shop.id, companyID: game.company, cityID: game.city, countryCode: game.country, amount: shop.monthlyRent, buy: false, keepOtherPlaces: true).ref)
        let deposit = game.engine.state.holdings.record(ref)?.detail[BuildingDetail.deposit]?.double ?? 0
        XCTAssertGreaterThan(deposit, 0)
        let cash = game.engine.state.cash
        game.engine.leaveRentedPlace(ref, companyID: game.company)
        game.engine.leaveRentedPlace(ref, companyID: game.company)
        XCTAssertEqual(game.engine.state.cash, cash + deposit, accuracy: 1)
        XCTAssertNil(game.engine.state.lease(on: ref))
        XCTAssertEqual(try map(game.engine, game.city).place(shop.id)?.status, .free)
    }
}
