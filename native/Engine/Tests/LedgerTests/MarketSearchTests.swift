import XCTest
import PlayerMarket

final class MarketSearchTests: XCTestCase {
    private let espresso = MarketSearchEntry(name: "Espresso machine, 2 group", seller: "Highlwell Ltd", category: "Machines", kind: "equipment")
    private let van = MarketSearchEntry(name: "Citro\u{00EB}n Berlingo van", seller: "Bj\u{00F8}rn Aas", category: "Vehicles", kind: "van")
    private let bakery = MarketSearchEntry(name: "Corner Bakery", seller: "Government", category: "Businesses", kind: "business")

    func testEmptyQueryKeepsEverything() {
        XCTAssertTrue(MarketSearch.matches(espresso, query: ""))
        XCTAssertTrue(MarketSearch.matches(espresso, query: "   "))
    }

    func testMatchesTheNameIgnoringCase() {
        XCTAssertTrue(MarketSearch.matches(espresso, query: "ESPRESSO"))
        XCTAssertTrue(MarketSearch.matches(espresso, query: "machine"))
        XCTAssertFalse(MarketSearch.matches(espresso, query: "oven"))
    }

    func testMatchesTheSeller() {
        XCTAssertTrue(MarketSearch.matches(espresso, query: "highlwell"))
        XCTAssertTrue(MarketSearch.matches(bakery, query: "gover"))
        XCTAssertFalse(MarketSearch.matches(espresso, query: "government"))
    }

    func testMatchesTheCategoryAndTheKind() {
        XCTAssertTrue(MarketSearch.matches(espresso, query: "machines"))
        XCTAssertTrue(MarketSearch.matches(espresso, query: "equipment"))
        XCTAssertTrue(MarketSearch.matches(van, query: "vehicles"))
        XCTAssertTrue(MarketSearch.matches(van, query: "van"))
        XCTAssertFalse(MarketSearch.matches(van, query: "equipment"))
    }

    func testAccentsAreIgnoredBothWays() {
        XCTAssertTrue(MarketSearch.matches(van, query: "citroen"))
        XCTAssertTrue(MarketSearch.matches(van, query: "CITRO\u{00CB}N"))
        XCTAssertTrue(MarketSearch.matches(van, query: "bjorn"))
        XCTAssertTrue(MarketSearch.matches(van, query: "Bj\u{00D8}rn"))
        let cafe = MarketSearchEntry(name: "Caf\u{00E9} counter", seller: "A", category: "Machines", kind: "equipment")
        XCTAssertTrue(MarketSearch.matches(cafe, query: "cafe"))
        XCTAssertTrue(MarketSearch.matches(cafe, query: "caf\u{00E9}"))
    }

    func testEveryWordMustMatchSomewhereInAnyOrder() {
        XCTAssertTrue(MarketSearch.matches(espresso, query: "group espresso"))
        XCTAssertTrue(MarketSearch.matches(espresso, query: "espresso highlwell"))
        XCTAssertTrue(MarketSearch.matches(espresso, query: "machines, espresso"))
        XCTAssertFalse(MarketSearch.matches(espresso, query: "espresso oven"))
    }

    func testTheCategoryChipCombinesWithTheQuery() {
        XCTAssertTrue(MarketSearch.matches(espresso, query: "espresso", category: "Machines"))
        XCTAssertFalse(MarketSearch.matches(espresso, query: "espresso", category: "Vehicles"))
        XCTAssertTrue(MarketSearch.matches(espresso, query: "", category: "Machines"))
        XCTAssertFalse(MarketSearch.matches(espresso, query: "", category: "Places"))
        XCTAssertTrue(MarketSearch.matches(espresso, query: "espresso", category: nil))
    }

    func testFilterKeepsTheOrderAndDropsTheRest() {
        let all = [espresso, van, bakery]
        XCTAssertEqual(MarketSearch.filter(all, query: "machine", entry: { $0 }), [espresso])
        XCTAssertEqual(MarketSearch.filter(all, query: "van", entry: { $0 }), [van])
        XCTAssertEqual(MarketSearch.filter(all, query: "zzz", entry: { $0 }), [])
        XCTAssertEqual(MarketSearch.filter(all, query: "", category: "Businesses", entry: { $0 }), [bakery])
    }
}
