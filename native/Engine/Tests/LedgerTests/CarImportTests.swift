import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class CarImportTests: XCTestCase {
    private func dealer() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cardealer", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        var days = 0
        while e.state.company(id)?.status != .open && days < 90 { _ = e.nextDay(); days += 1 }
        return (e, id)
    }

    func testACarDealerWithoutAContractOrdersFromTheGovernmentImport() throws {
        let (e, id) = try dealer()
        XCTAssertEqual(e.carDealerSupplier(companyID: id), ComputerLandlords.governmentImportsName)
    }

    func testTheGovernmentImportIsAlwaysDearerThanABrand() {
        XCTAssertTrue(CarBrands.all.allSatisfy { $0.margin > CarBrands.distributorMargin })
    }

    func testASaveWithCarsOnOrderOpensWithTheSameMoneyAndStock() throws {
        var (e, id) = try dealer()
        let offer = try XCTUnwrap(e.carDealerOffers(companyID: id).first)
        XCTAssertEqual(e.carDealerOrder(companyID: id, brandID: offer.brandID, modelID: offer.modelID), .applied)
        for _ in 0 ..< 21 { _ = e.nextDay() }
        let saved = try JSONEncoder().encode(e.state)
        let opened = GameEngine(state: try JSONDecoder().decode(GameState.self, from: saved), data: e.data, events: e.events, marketing: e.marketing)
        XCTAssertEqual(opened.state.cash, e.state.cash, accuracy: 0.01)
        XCTAssertEqual(opened.carDealerRows(companyID: id), e.carDealerRows(companyID: id))
        XCTAssertEqual(opened.state.carryingValue(of: id), e.state.carryingValue(of: id), accuracy: 0.01)
    }
}
