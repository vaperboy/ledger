import XCTest
import Simulation
@testable import Ledger

final class LuxuryBrandShelfTests: XCTestCase {
    private func page(_ id: String, _ brand: String) -> LuxuryShowroomSummary.Page {
        LuxuryShowroomSummary.Page(id: id, name: id, category: "Cars", trend: "", percent: "", growth: 0, price: 1, upkeep: 0, owned: false, photo: nil, brand: brand)
    }

    func testCarsAreShelvedByBrandWithoutTheCover() {
        let s = LuxuryShowroomSummary(pages: [page("a", "Apex"), page("b", "Brandt"), page("c", "Apex"), page("d", "Brandt")], open: true, threshold: 0, netWorth: 0)
        XCTAssertEqual(s.brands.map { $0.id }, ["Brandt", "Apex"])
        XCTAssertEqual(s.brands.flatMap { $0.pages.map { $0.id } }, ["b", "d", "c"])
    }

    func testAMixedShelfIsNotGroupedByBrand() {
        let s = LuxuryShowroomSummary(pages: [page("a", "Apex"), page("w", "")], open: true, threshold: 0, netWorth: 0)
        XCTAssertTrue(s.brands.isEmpty)
    }
}
