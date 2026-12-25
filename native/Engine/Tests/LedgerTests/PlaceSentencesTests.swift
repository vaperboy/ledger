import XCTest
@testable import Simulation

final class PlaceSentencesTests: XCTestCase {
    func testAFreePlaceNeverHasResidentsInItsWords() {
        XCTAssertEqual(PlaceSentences.lives(residents: 0, homes: 0, flats: false), "Nobody lives here.")
        XCTAssertEqual(PlaceSentences.overline(kind: "House", residents: 0, free: true), "Free house")
        XCTAssertEqual(PlaceSentences.overline(kind: "Block of flats", residents: 8, free: true), "Block of flats")
    }

    func testAWholeHouseFromTheCityIsOnlySold() {
        XCTAssertEqual(PlaceSentences.city(house: true, free: true, built: true), "The city sells it.")
        XCTAssertEqual(PlaceSentences.city(house: false, free: true, built: true), "The city rents it out.")
        XCTAssertEqual(PlaceSentences.city(house: true, free: false, built: true), "")
    }

    func testPeopleAreCountedInWords() {
        XCTAssertEqual(PlaceSentences.lives(residents: 5, homes: 3, flats: true), "Five people live here, in three flats.")
        XCTAssertEqual(PlaceSentences.headline(residents: 8, homes: 4, flats: true), "Eight people in four flats")
        XCTAssertEqual(PlaceSentences.known(2), "You know two of them.")
        XCTAssertEqual(PlaceSentences.floors(1), "on one floor")
        XCTAssertEqual(PlaceSentences.together(["Ida", "Oskar", "Thea"]), "Ida, Oskar and Thea")
        XCTAssertEqual(PlaceSentences.about(name: "Ida Halvorsen", age: 37, job: "Accountant"), "Ida is 37 and an accountant. Rents a home here.")
        XCTAssertEqual(PlaceSentences.about(name: "Live Bakken", age: 74, job: "Retired"), "Live is 74 and retired. Rents a home here.")
    }
}
