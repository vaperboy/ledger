import XCTest
@testable import Simulation

final class ProjectPeopleBusyTests: XCTestCase {
    private func board(people: Int, booked: Double, week: Double) -> ProjectBoard {
        var b = ProjectBoard()
        b.people = people
        b.bookedHours = booked
        b.hoursPerWeek = week
        return b
    }

    func testBusyPeopleFollowTheWorkBookedForTheWeek() {
        XCTAssertEqual(board(people: 9, booked: 300, week: 337.5).peopleBusy, 8)
        XCTAssertEqual(board(people: 9, booked: 675, week: 337.5).peopleBusy, 9)
        XCTAssertEqual(board(people: 9, booked: 0, week: 337.5).peopleBusy, 0)
        XCTAssertEqual(board(people: 9, booked: 1, week: 337.5).peopleBusy, 1)
        XCTAssertEqual(board(people: 0, booked: 100, week: 37.5).peopleBusy, 0)
        XCTAssertEqual(board(people: 4, booked: 75, week: 150).peopleBusy, 2)
    }

    func testTheBoardCountsTheTeam() throws {
        let (_, e, id) = try ProjectTradeTests.play("plumber", seed: 7, years: 1)
        let b = try XCTUnwrap(e.projectBoard(companyID: id))
        XCTAssertEqual(b.people, e.state.company(id).map { e.state.staff(of: $0).count })
        XCTAssertLessThanOrEqual(b.peopleBusy, b.people)
    }
}
