import XCTest
import GameCore
import Property
@testable import Simulation

final class CityShowTests: XCTestCase {
    private func places() throws -> [CityPlaceRead] {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        return try XCTUnwrap(engine.cityMap()).places
    }

    func testAFreeHouseAndAFreePlotAreForBuyingAndAFreeShopIsForRenting() throws {
        let all = try places()
        let plot = try XCTUnwrap(all.first { $0.status == .free && $0.place.isLandOnly })
        let house = try XCTUnwrap(all.first { $0.status == .free && $0.place.kind == .house && !$0.place.isLandOnly })
        let shop = try XCTUnwrap(all.first { $0.status == .free && !$0.place.isLandOnly && $0.place.kind != .house })
        XCTAssertTrue(plot.shows(.buy) && !plot.shows(.rent))
        XCTAssertTrue(house.shows(.buy) && !house.shows(.rent))
        XCTAssertTrue(shop.shows(.rent) && !shop.shows(.buy))
        XCTAssertEqual(shop.asked, shop.monthlyRent)
        XCTAssertEqual(plot.asked, plot.price)
    }

    func testEveryPlaceToRentOrBuyComesFromTheCityOrFromAPlayer() throws {
        var all = try places()
        let at = try XCTUnwrap(all.firstIndex { $0.status == .free && !$0.place.isLandOnly && $0.place.kind != .house })
        all[at].offer = CityOffer(offerID: "o1", isSale: false, price: 900, landlord: "Player", title: "Shop")
        all[at].status = .taken
        for show in [CityShow.rent, .buy] {
            let anyone = all.filter { $0.shows(show) }.count
            let city = all.filter { $0.shows(show, from: .city) }.count
            let players = all.filter { $0.shows(show, from: .players) }.count
            XCTAssertEqual(anyone, city + players)
        }
        XCTAssertTrue(all[at].shows(.rent, from: .players))
        XCTAssertEqual(all[at].asked, 900)
    }

    func testYourOwnPlacesAreNeitherToRentNorToBuy() throws {
        var mine = try XCTUnwrap(try places().first { $0.status == .free })
        mine.status = .mine
        XCTAssertTrue(mine.shows(.mine))
        XCTAssertFalse(mine.shows(.rent) || mine.shows(.buy))
    }
}
