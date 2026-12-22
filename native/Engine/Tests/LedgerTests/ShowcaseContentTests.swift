import XCTest
@testable import Simulation
import GameCore

final class ShowcaseContentTests: XCTestCase {
    func testShowcaseHasAPlaceTheCafeCanRent() throws {
        var e = try GameEngine.showcase(wealthy: true, board: true, extraTrades: ["factory"])
        let offer = try XCTUnwrap(e.placeOffers().first { !$0.isSale })
        let cafe = try XCTUnwrap(e.placeCandidates(for: offer).first { $0.canRent })
        let outcome = e.takePlace(companyID: cafe.companyID, offer: offer, buy: false, receiptCompanyID: cafe.companyID)
        XCTAssertEqual(outcome.result, .ok)
    }

    func testShowcaseHasAMachineThatCanBeBoughtOutright() throws {
        let e = try GameEngine.showcase(wealthy: true, board: true, extraTrades: ["factory"])
        let buyable = e.marketListings(kind: .equipmentOrVehicle, countryCode: "UK").filter { row in
            var trial = e
            if case .refused = trial.buyMachines(listingID: row.id, quantity: 1, room: nil) { return false }
            return row.assets.first?.kind == .equipment
        }
        XCTAssertFalse(buyable.isEmpty, "no machine in Marketplace can be bought")
        print("PROBE buyable", buyable.map(\.title))
    }
}
