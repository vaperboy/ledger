import XCTest
@testable import Simulation

final class CityTownsPageTests: XCTestCase {
    private func row(_ id: String, open: Bool, next: Bool = false, home: Bool = false, properties: Int = 0) -> CityTownRow {
        CityTownRow(fact: CityTownFact(id: id, countryCode: "NO", name: id, home: home, properties: properties), opening: open ? .open : .after("Oslo"), next: next)
    }

    func testOnlyTheOpenCitiesCanBeSettledAndTheRestAreListedOnce() {
        let plan = CityTownsPlan([row("Oslo", open: true), row("Stavanger", open: false, properties: 1), row("Bergen", open: false, next: true),
                                  row("Trondheim", open: false), row("Tromso", open: false), row("Molde", open: false, home: true)])
        XCTAssertEqual(plan.open.map(\.id), ["Oslo"])
        XCTAssertEqual(plan.held.map(\.id), ["Stavanger"])
        XCTAssertEqual(plan.home.map(\.id), ["Molde"])
        XCTAssertEqual(plan.next?.id, "Bergen")
        XCTAssertEqual(plan.later.map(\.id), ["Trondheim", "Tromso"])
    }

    func testTheWordsSayHowManyAreOpenAndWhatStaysYours() {
        XCTAssertEqual(CityTownText.headline(open: [row("Oslo", open: true)]), "Only Oslo is open now")
        XCTAssertEqual(CityTownText.headline(open: [row("Oslo", open: true), row("Bergen", open: true)]), "Two cities are open")
        XCTAssertEqual(CityTownText.held(row("Stavanger", open: false, properties: 1)), "Opens later. Your 1 place there stays yours")
        XCTAssertEqual(CityTownText.later([row("A", open: false), row("B", open: false), row("C", open: false)]), "A, B and 1 more")
    }
}
