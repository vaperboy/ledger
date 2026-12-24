import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class PlaceDirectoryTests: XCTestCase {
    private func shelf(_ kinds: [String], _ offers: [PlaceMarket.Offer]) -> [PlaceMarket.Offer] {
        offers.filter { kinds.contains($0.placeKind) && $0.fromLandlord }
    }

    private func cafeGame() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        return (e, id)
    }

    func testEveryCategoryShowsAFairNumberOfPlaces() throws {
        let (e, _) = try cafeGame()
        let all = e.placeDirectory()
        for kinds in [["shop", "gym"], ["office", "clinic"], ["kitchen"], ["warehouse", "industrial", "yard"]] {
            let n = shelf(kinds, all).count
            XCTAssertGreaterThanOrEqual(n, 4, "\(kinds)")
            XCTAssertLessThanOrEqual(n, 8, "\(kinds)")
        }
        let hotels = shelf(["hotel"], all).count
        XCTAssertGreaterThanOrEqual(hotels, 2)
        XCTAssertLessThan(hotels, 4)
        XCTAssertEqual(all.map(\.id), e.placeDirectory().map(\.id))
        XCTAssertTrue(all.filter(\.fromLandlord).allSatisfy { $0.price > 0 && !$0.isSale })
    }

    func testAFittingPlaceCanBeRentedAndTheOthersCannot() throws {
        var (e, id) = try cafeGame()
        let all = e.placeDirectory()
        let fitting = try XCTUnwrap(all.first { o in o.fromLandlord && e.placeCandidates(for: o).contains { $0.companyID == id && $0.canRent } })
        let other = try XCTUnwrap(all.first { $0.fromLandlord && e.placeCandidates(for: $0).isEmpty })
        XCTAssertEqual(e.takePlace(companyID: id, offer: other, buy: false, receiptCompanyID: id).result, .bad)
        XCTAssertEqual(e.takePlace(companyID: id, offer: fitting, buy: true, receiptCompanyID: id).result, .bad)
        XCTAssertEqual(e.takePlace(companyID: id, offer: fitting, buy: false, receiptCompanyID: id).result, .ok)
        XCTAssertFalse(e.placeDirectory().contains { $0.id == fitting.id })
        XCTAssertEqual(e.state.premises(ofBusiness: id).building, fitting.listing.building)
    }
}
