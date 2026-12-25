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
        XCTAssertEqual(PlaceSentences.headline(residents: 1, homes: 1, flats: false), "One person, one home")
        XCTAssertEqual(PlaceSentences.together(["Ida", "Oskar", "Thea"]), "Ida, Oskar and Thea")
        XCTAssertEqual(PlaceSentences.jobs(["Tutor", "Florist"]), "Tutor and florist")
        XCTAssertEqual(PlaceSentences.about(name: "Anna Berg", age: 34, job: "Nurse", street: "Møllegata"), "Anna is 34, works as: nurse, and rents a home on Møllegata.")
    }
}
