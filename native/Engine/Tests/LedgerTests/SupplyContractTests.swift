import XCTest
import GameCore
import Finance
import Production
@testable import Businesses
@testable import Simulation

final class SupplyContractTests: XCTestCase {
    private func farm() throws -> (GameEngine, Int, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let id = ScenarioTests.start(&e, "farm")
        for _ in 0..<(4 * 7) { _ = e.nextDay() }
        let line = try XCTUnwrap(FarmFactory.lines(e.state, companyID: id).first)
        return (e, id, line.id)
    }

    func testASupplyContractDeliversEveryWeekAtTheAgreedPrice() throws {
        var (e, id, line) = try farm()
        let offer = try XCTUnwrap(e.supplyContractOffer(line: line))
        XCTAssertFalse(offer.buyers.isEmpty)
        let price = ForwardSales.highestPrice(marketPrice: offer.marketPrice, weeks: 4)
        _ = try e.offerSupplyContract(line: line, buyer: offer.buyers[0], units: 1, price: price, weeks: 4).get()
        XCTAssertEqual(e.forwardOrders(companyID: id).count, 4)
        XCTAssertEqual(e.forwardOrders(companyID: id).map(\.dueWeek), (1...4).map { e.state.week + $0 })
        XCTAssertNil(e.supplyContractOffer(line: line))
        for _ in 0..<(5 * 7) { _ = e.nextDay() }
        XCTAssertTrue(e.forwardOrders(companyID: id).isEmpty)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testTheBuyerRefusesTooMuchTooDearOrTooLong() throws {
        var (e, _, line) = try farm()
        let offer = try XCTUnwrap(e.supplyContractOffer(line: line))
        let dear = ForwardSales.highestPrice(marketPrice: offer.marketPrice, weeks: 8) + 1
        let buyer = offer.buyers[0]
        if case .failure(.priceTooHigh) = e.offerSupplyContract(line: line, buyer: buyer, units: 1, price: dear, weeks: 8) {} else { XCTFail("price") }
        if case .failure(.tooMuch) = e.offerSupplyContract(line: line, buyer: buyer, units: offer.mostUnits + 1, price: 0.01, weeks: 8) {} else { XCTFail("units") }
        if case .failure(.weeks) = e.offerSupplyContract(line: line, buyer: buyer, units: 1, price: 0.01, weeks: 30) {} else { XCTFail("weeks") }
    }

    func testOnlyTheDeliveriesDueSoonAreHeldBack() throws {
        var (e, _, line) = try farm()
        let offer = try XCTUnwrap(e.supplyContractOffer(line: line))
        _ = try e.offerSupplyContract(line: line, buyer: offer.buyers[0], units: 1, price: 0.01, weeks: 12).get()
        XCTAssertEqual(ForwardSales.promised(e.state, good: offer.good), Double(ForwardSales.weeksAhead), accuracy: 1e-9)
    }

    func testSignedPapersAreKeptAndCanMoveToTheirHome() throws {
        var (e, _, _) = try farm()
        XCTAssertTrue(e.signedDeeds.isEmpty)
        e.keepSignedDeed(title: "Contract of sale", heading: "Flat", party: "A player", amount: 100, key: "listing.a", signature: "s1")
        e.keepSignedDeed(title: "Contract of sale", heading: "Shop", party: "The seller", amount: 200, key: "property.1.2", signature: "s2")
        XCTAssertEqual(e.signedDeeds.map(\.heading), ["Shop", "Flat"])
        e.rekeySignedDeeds(from: "listing.a", to: "b7")
        XCTAssertEqual(e.signedDeeds(key: "b7").map(\.signature), ["s1"])
        XCTAssertTrue(e.signedDeeds(key: "listing.a").isEmpty)
    }
}
