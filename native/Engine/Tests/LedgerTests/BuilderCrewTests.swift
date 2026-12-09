import XCTest
import GameCore
import Finance
import Property
@testable import Simulation

final class BuilderCrewTests: XCTestCase {
    func testBuildersAreHiredAsStaffContractsAndStayOutOfTheHeadOfficeList() throws {
        var e = try BuildTestSupport.engine()
        let ids = BuildTestSupport.hireBuilders(&e, count: 3)
        XCTAssertEqual(e.state.builderCrew().map(\.id), ids.sorted())
        XCTAssertTrue(e.state.headOfficeStaff().isEmpty)
        XCTAssertFalse(e.state.hasHeadOffice(StaffMember.builderRole))
        XCTAssertEqual(e.state.allStaffContracts.count, 3)
        for id in ids { XCTAssertEqual(e.state.holdings.record(AssetRef(kind: .employmentContract, id: id))?.owner, e.state.playerOwner) }
    }

    func testBuildersAreNotMovedToABusinessWithTheHeadOfficeStaff() throws {
        var e = try BuildTestSupport.engine()
        _ = BuildTestSupport.hireBuilders(&e, count: 2)
        let company = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in s.moveHeadOfficeStaff(toBusiness: company) }
        XCTAssertEqual(e.state.builderCrew().count, 2)
        XCTAssertTrue(e.state.builderCrew().allSatisfy { e.state.contractBusiness(ofPerson: $0.id) == nil })
    }

    func testTheCrewIsPaidEveryWeekWhetherOrNotAProjectRuns() throws {
        var e = try BuildTestSupport.engine()
        _ = BuildTestSupport.hireBuilders(&e, count: 4)
        let weekly = e.state.builderWeeklyPay
        XCTAssertEqual(weekly, 4 * BuildTestSupport.rules(e).property.crewWeeklyWage, accuracy: 1)
        let before = e.state.cash
        BuildTestSupport.week(&e, count: 3)
        XCTAssertEqual(before - e.state.cash, weekly * 3, accuracy: 4)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testDismissingABuilderEndsTheContractAndFreesTheProjectSeat() throws {
        var e = try BuildTestSupport.engine()
        let ids = BuildTestSupport.hireBuilders(&e, count: 2)
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get()
        let project = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .selfManaged).get()
        try e.assignBuildCrew(projectID: project, personIDs: ids).get()
        XCTAssertEqual(e.state.buildProject(project)?.crewIDs, ids.sorted())
        XCTAssertTrue(e.dismissBuilder(personID: ids[0]))
        XCTAssertEqual(e.state.buildProject(project)?.crewIDs, [ids[1]])
        XCTAssertEqual(e.state.builderCrew().map(\.id), [ids[1]])
        XCTAssertFalse(e.dismissBuilder(personID: ids[0]))
    }

    func testOnlyBuildersOnTheCrewCanBeAssignedAndOnlyToOneProjectAtATime() throws {
        var e = try BuildTestSupport.engine()
        let ids = BuildTestSupport.hireBuilders(&e, count: 2)
        let city = BuildTestSupport.cityID(e)
        let first = try e.startBuild(plot: try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get(), kind: .house, floors: 1, mode: .selfManaged).get()
        let second = try e.startBuild(plot: try e.buyPlot(cityID: city, district: "Riverside", intendedKind: .house).get(), kind: .house, floors: 1, mode: .selfManaged).get()
        XCTAssertEqual(e.assignBuildCrew(projectID: first, personIDs: [999_999]).failure, .notABuilder)
        try e.assignBuildCrew(projectID: first, personIDs: [ids[0]]).get()
        XCTAssertEqual(e.assignBuildCrew(projectID: second, personIDs: [ids[0]]).failure, .crewTaken)
        try e.assignBuildCrew(projectID: second, personIDs: [ids[1]]).get()
        XCTAssertEqual(e.assignBuildCrew(projectID: 424_242, personIDs: []).failure, .projectNotFound)
    }
}
