import XCTest
import GameCore
import Employees
import Property
@testable import Simulation

final class CityPlacePagesTests: XCTestCase {
    private func home(_ residents: Int, area: CityArea = .suburbs) -> PeopleHome {
        PeopleHome(placeID: "NO.bergen.a4.b0.l1", residents: residents, surroundings: PeopleSurroundings(area: area))
    }

    private let names = PeopleNames(first: ["Ida", "Thea", "Live", "Hanna"], last: ["Halvorsen", "Bakken", "Kowalski", "Jones"])

    func testEightResidentsOfOneHouseHaveEightFaces() {
        for country in ["NO", "SE", "PL", "LT", "UK", "US"] {
            for house in 0..<40 {
                let around = PeopleHome(placeID: "\(country).town.a4.b0.l\(house)", residents: 8, surroundings: PeopleSurroundings(area: .suburbs))
                let people = CityResidents.residents(of: around, names: names)
                let faces = CityPeopleFaces.keys(people)
                XCTAssertEqual(faces.count, 8)
                XCTAssertEqual(Set(faces.values).count, 8, "\(country) house \(house)")
                XCTAssertEqual(CityPeopleFaces.keys(people), faces)
            }
        }
    }

    func testResidentsAreGroupedIntoTheirHouseholds() {
        let people = CityResidents.residents(of: home(7), names: names)
        let households = CityResidents.households(people)
        XCTAssertEqual(households.map(\.people.count), [2, 2, 2, 1])
        XCTAssertEqual(households.flatMap(\.people), people)
        for household in households {
            XCTAssertTrue(household.people.allSatisfy { $0.name.hasSuffix(household.surname) })
        }
        XCTAssertEqual(households.last?.title, households.last?.surname)
        XCTAssertEqual(CityResidents.households(Array(people.prefix(2))).first?.title.hasPrefix("The "), true)
    }

    func testHomesAreNotToldTheyHaveNoParking() {
        XCTAssertTrue(AreaWhy.lines(AreaWhyInput(neighbours: [], home: true)).contains("No car park nearby"))
        XCTAssertFalse(AreaWhy.lines(AreaWhyInput(neighbours: [], home: true)).contains("No parking"))
        XCTAssertTrue(AreaWhy.lines(AreaWhyInput(neighbours: [])).contains("No parking"))
    }

    func testWhoWouldLiveHereSaysWhichWayEachThingPushesAndAddsUpToAHundred() throws {
        var e = try BuildTestSupport.engine()
        _ = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let places = try XCTUnwrap(e.cityMap()).places.filter { $0.place.floorM2 == 0 }.prefix(60)
        XCTAssertFalse(places.isEmpty)
        for read in places {
            let seekers = e.cityWantsHome(placeID: read.id)
            XCTAssertEqual(seekers.map(\.outOfHundred).reduce(0, +), 100)
            XCTAssertEqual(seekers.map(\.outOfHundred), seekers.map(\.outOfHundred).sorted(by: >))
            for seeker in seekers {
                XCTAssertFalse(seeker.note.contains(" min away"), seeker.note)
                XCTAssertFalse(seeker.note.contains(" 1 minutes"), seeker.note)
                XCTAssertFalse(seeker.note.hasSuffix("minutes to the offices"), seeker.note)
                XCTAssertNotEqual(seeker.note, "No school close by")
            }
            if read.place.area == .suburbs || read.place.area == .countryside {
                XCTAssertEqual(seekers.first { $0.stage == .student }?.note, "Few students live out here")
            }
        }
    }
}
