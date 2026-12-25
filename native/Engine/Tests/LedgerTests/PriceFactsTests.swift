import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class PriceFactsTests: XCTestCase {
    private let range: ClosedRange<Double> = 10...100

    func testAPriceNobodyTouchedIsNotAChange() {
        XCTAssertFalse(PriceDraft.changed(42, from: 42, range: range, cent: 0.01))
        XCTAssertFalse(PriceDraft.changed(42.13, from: 42.1311, range: range, cent: 0.01))
        XCTAssertFalse(PriceDraft.changed(10, from: 4, range: range, cent: 0.01))
        XCTAssertFalse(PriceDraft.changed(100, from: 140, range: range, cent: 0.01))
        XCTAssertTrue(PriceDraft.changed(43, from: 42, range: range, cent: 0.01))
        XCTAssertTrue(PriceDraft.changed(12, from: 4, range: range, cent: 0.01))
    }

    private func cafe(revenue: Double) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 21)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var week = s.companies[i].lastWeek
            week.raw["rev"] = .number(revenue)
            s.companies[i].lastWeek = week
        }
        return (e, id)
    }

    private func weeklyCost(_ e: GameEngine, _ id: Int) throws -> Double {
        e.context.weeklyCost(try XCTUnwrap(e.state.company(id)), e.state)
    }

    func testSalesThatCoverMaterialsButNotWagesAndRentSayWhy() throws {
        var (e, id) = try cafe(revenue: 1_000)
        let cost = try weeklyCost(e, id)
        (e, id) = try cafe(revenue: cost * 0.8)
        let reason = try XCTUnwrap(e.priceLossReason(companyID: id, price: 100, unitCost: 30))
        XCTAssertTrue(reason.hasPrefix("Each sale pays for its materials"), reason)
        XCTAssertTrue(reason.contains("wages") || reason.contains("rent"), reason)
    }

    func testTheBiggestCostIsTheOneNamed() throws {
        let (first, firstID) = try cafe(revenue: 1_000)
        let cost = try weeklyCost(first, firstID)
        let (e, id) = try cafe(revenue: cost * 0.8)
        let parts = e.priceParts(companyID: id, price: 100, unitCost: 30)
        let biggest = [("wages cost the most", parts.staff), ("rent costs the most", parts.rent), ("the other running costs are the biggest", parts.running)].max { $0.1 < $1.1 }
        let reason = try XCTUnwrap(e.priceLossReason(companyID: id, price: 100, unitCost: 30))
        XCTAssertTrue(reason.contains(try XCTUnwrap(biggest).0), reason)
    }

    func testAProfitableWeekOrASaleBelowMaterialsGivesNoSuchReason() throws {
        var (e, id) = try cafe(revenue: 1_000)
        XCTAssertNil(e.priceLossReason(companyID: id, price: 100, unitCost: 120))
        let cost = try weeklyCost(e, id)
        (e, id) = try cafe(revenue: cost * 20)
        XCTAssertNil(e.priceLossReason(companyID: id, price: 100, unitCost: 30))
    }
}
