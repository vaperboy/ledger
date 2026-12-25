import XCTest
import GameCore
import Finance
import LateGame
@testable import Businesses
@testable import Simulation

final class GroupOfficeTests: XCTestCase {
    private func group(_ count: Int) throws -> GameEngine {
        var e = try ScenarioTests.engine("UK", seed: 11)
        for _ in 0..<count { XCTAssertGreaterThan(ScenarioTests.start(&e, "cafe"), 0) }
        e.update { s, _, _ in for i in s.companies.indices { s.companies[i].status = .open } }
        return e
    }

    private func seat(_ e: GameEngine, _ role: String) throws -> DirectorSeatRead {
        try XCTUnwrap(e.groupOffice().seats.first { $0.role == role })
    }

    private func appoint(_ e: inout GameEngine, _ role: String, skill: Double) {
        e.update { s, _, _ in
            var p = Person(raw: [:])
            p.id = s.makeID()
            p.name = "Director " + role
            p.skill = skill
            p.employerID = -3
            s.people[p.id] = p
            s.hireHeadOfficeStaff(personID: p.id, role: role, name: p.name, monthlyWage: 5_000)
        }
    }

    func testDirectorSeatsStayLockedUpToTenCompanies() throws {
        var e = try group(10)
        XCTAssertEqual(e.rentOffice(tier: "small"), .ok)
        XCTAssertFalse(e.groupOffice().seatsOpen)
        XCTAssertEqual(e.groupOffice().seats.map(\.unlocked), [false, false, false])
        XCTAssertEqual(e.directorRoom(role: "acc"), .locked)
        XCTAssertGreaterThan(ScenarioTests.start(&e, "cafe"), 0)
        XCTAssertEqual(e.groupOffice().seats.map(\.unlocked), [true, true, true])
        XCTAssertEqual(e.directorRoom(role: "prop"), .ok)
        XCTAssertTrue(e.findDirectors(role: "acc", paid: true))
        XCTAssertFalse(e.directorCandidates(role: "acc").isEmpty)
        XCTAssertNotNil(e.groupOffice().office?.placeID)
    }

    func testABetterDirectorSavesMore() throws {
        var low = try group(12)
        var high = try group(12)
        appoint(&low, "acc", skill: 30)
        appoint(&high, "acc", skill: 90)
        XCTAssertGreaterThan(try seat(high, "acc").saves, try seat(low, "acc").saves)
        XCTAssertLessThan(high.state.directorGroupCut, 1)
        XCTAssertGreaterThan(high.state.directorGroupCut, low.state.directorGroupCut)
    }

    func testEachDirectorLowersTheCostOfBeingBig() throws {
        var e = try group(14)
        e.update { s, _, _ in
            var late = s.rest[GameState.lateKey] ?? .object([:])
            late["gs"] = .number(Double(s.week * 7 + s.day - 400))
            s.rest[GameState.lateKey] = late
        }
        let before = e.state.groupCostRate
        appoint(&e, "hr", skill: 90)
        XCTAssertEqual(e.state.groupCostRate, before * 0.7, accuracy: 0.001)
    }

    func testOnlyThePropertyDirectorCutsRent() throws {
        var e = try group(12)
        appoint(&e, "acc", skill: 100)
        XCTAssertEqual(e.state.directorRentCut, 0)
        appoint(&e, "prop", skill: 100)
        XCTAssertEqual(e.state.directorRentCut, 0.05, accuracy: 0.0001)
    }

    func testAnOldSaveHasNoDirectorsAndNoSite() throws {
        var e = try group(3)
        XCTAssertEqual(e.rentOffice(tier: "small"), .ok)
        let data = try JSONEncoder().encode(e.state)
        let loaded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(loaded.directorGroupCut, 0)
        XCTAssertEqual(loaded.directorRentCut, 0)
        XCTAssertEqual(loaded.directorFeeShare, 1)
        XCTAssertNil(Headquarters.ownSite(loaded))
        XCTAssertTrue(Ledger.gaps(loaded).isEmpty, "\(Ledger.gaps(loaded))")
    }
}
