import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class GroupPagesTests: XCTestCase {
    func testWorkHeadlineSaysHowManyAreLate() {
        XCTAssertEqual(WorkWords.headline(total: 3, late: 1), "Three jobs going, one late")
        XCTAssertEqual(WorkWords.headline(total: 1, late: 0), "One job going")
        XCTAssertEqual(WorkWords.headline(total: 14, late: 2), "14 jobs going, two late")
    }

    func testFacesLeaveRoomForEmptyPlacesAndCountTheRest() {
        let full = PeopleFaces.shown(people: 6, staff: 14, empty: 0)
        XCTAssertEqual(full.faces, 6)
        XCTAssertEqual(full.places, 0)
        XCTAssertEqual(full.more, 8)
        let open = PeopleFaces.shown(people: 5, staff: 5, empty: 7)
        XCTAssertEqual(open.faces, 3)
        XCTAssertEqual(open.places, 2)
        XCTAssertEqual(open.more, 2)
    }

    func testCrewFacesAreTheStaffOfThatCompany() throws {
        let e = try GameEngine.showcase(wealthy: false)
        for crew in GroupCrewSummary.make(e).crews {
            let ids = e.state.staff(ofBusiness: crew.id).map { $0.id }
            XCTAssertEqual(crew.people.map { $0.id }, Array(ids.prefix(PeopleFaces.slots)))
        }
    }

    func testResultsAddUpToTheGroup() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let list = GroupEntities.build(e)
        let sum = GroupResultsSummary.make(e, list: list)
        XCTAssertEqual(sum.lines.count, list.count)
        XCTAssertEqual(sum.profit, list.reduce(0) { $0 + $1.profit }, accuracy: 0.01)
        XCTAssertEqual(sum.series.last, sum.profit)
        XCTAssertEqual(sum.series.count, sum.months.count)
        XCTAssertEqual(sum.lines.map { $0.profit }, sum.lines.map { $0.profit }.sorted(by: >))
        if let problem = sum.problem { XCTAssertTrue(problem.sentence.hasPrefix(problem.name)) }
    }

    func testTheBiggestLossIsTheProblem() {
        let lines = [GroupResultsSummary.Line(id: "1", name: "A", profit: -10),
                     GroupResultsSummary.Line(id: "2", name: "B", profit: -40),
                     GroupResultsSummary.Line(id: "3", name: "C", profit: 90)]
        XCTAssertEqual(GroupResultsSummary.worst(lines)?.name, "B")
        XCTAssertNil(GroupResultsSummary.worst([lines[2]]))
    }

    func testMonthChangeNeedsTwoClosedMonths() {
        XCTAssertNil(GroupResultsSummary.change([100]))
        XCTAssertNil(GroupResultsSummary.change([0, 100]))
        XCTAssertEqual(GroupResultsSummary.change([100, 108]) ?? 0, 0.08, accuracy: 0.0001)
        XCTAssertEqual(GroupResultsSummary.labelled([0, 1, 2, 3, 4, 5, 6]).count, 4)
    }

    func testBrandNamesAreOrderedByHowWellTheyAreKnown() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let sum = GroupBrandSummary.make(e)
        XCTAssertEqual(sum.names.map { $0.awareness }, sum.names.map { $0.awareness }.sorted(by: >))
        if let best = sum.names.first { XCTAssertTrue(sum.headline.hasPrefix(best.name)) }
        XCTAssertEqual(GroupBrandSummary.line(units: 4, reviews: 9, rating: 4.4, awareness: 50), "4 franchise units")
        XCTAssertEqual(GroupBrandSummary.line(units: 0, reviews: 9, rating: 4.4, awareness: 50), "Rated 4.4 of 5")
    }

    func testAClosedGoalSaysWhereYouGot() throws {
        let money: (Double) -> String = { (v: Double) -> String in "\(Int(v))" }
        func goal(_ json: String) throws -> YearGoalRecord { try JSONDecoder().decode(YearGoalRecord.self, from: Data(json.utf8)) }
        XCTAssertEqual(GoalWords.ended(try goal(#"{"kind":"profit","title":"","target":46,"done":false,"got":45}"#), money: money), "You got to 45 of 46")
        XCTAssertEqual(GoalWords.ended(try goal(#"{"kind":"directors","title":"","target":3,"done":false,"got":2}"#), money: money), "2 of 3 seats filled")
        XCTAssertEqual(GoalWords.ended(try goal(#"{"kind":"noLosers","title":"","target":0,"done":false}"#), money: money), "Cost nothing")
    }

    func testTheGapBoxStaysWhenThereAreManyMakers() {
        let makers = (1...4).map { ChainDrawing.Box(id: "co-\($0)", title: "", detail: "", tradeID: "factory", gap: false) }
        let gap = ChainDrawing.Box(id: "gap-cheese", title: "", detail: "", tradeID: "", gap: true)
        XCTAssertEqual(ChainDrawing.shownMakers(makers + [gap]).map { $0.id }, ["co-1", "co-2", "gap-cheese"])
    }
}
