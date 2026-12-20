import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class ManagerSeasonalTests: XCTestCase {
    func testSeasonalCrewIsHiredPartTimeForTheSeasonAndTheBooksBalance() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.hire(&e, id, role: "barista")
        ScenarioTests.play(&e, days: 14)
        for _ in 0..<10 where e.state.company(id).map({ e.state.staff(of: $0).isEmpty }) == true {
            ScenarioTests.hire(&e, id, role: "barista")
        }
        let co0 = try XCTUnwrap(e.state.company(id))
        let role = try XCTUnwrap(e.state.staff(of: co0).first?.role, "the cafe has the barista it hired")
        let before = e.state.staff(of: co0).count
        var got = 0
        for _ in 0..<10 where got == 0 {
            e.update { s, d, _ in got = ManagerModel.hireSeasonalCrew(&s, companyID: id, role: role, months: [6, 7, 8], count: 2, data: d) }
        }
        XCTAssertGreaterThan(got, 0)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.state.staff(of: co).count, before + got)
        let crew = e.state.staff(of: co).filter { !$0.value("seas").isNull }
        XCTAssertEqual(crew.count, got)
        XCTAssertTrue(crew.allSatisfy { ($0.weeklyHours ?? 0) > 0 && $0.value("seas").array.map { $0.int } == [6, 7, 8] })
        ScenarioTests.play(&e, days: 8 * 7)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testFurnitureWorkshopsTenderForVolumeAndNoTradeTendersToAnInventedBuyer() {
        let offers = ProjectTenders.catalog["furniture"] ?? []
        XCTAssertFalse(offers.isEmpty)
        XCTAssertTrue(offers.allSatisfy { $0.volume })
        XCTAssertNil(ProjectTenders.catalog["factory"])
        XCTAssertNil(ProjectTenders.catalog["farm"])
        XCTAssertTrue(ProjectTenders.catalog.values.joined().filter { $0.volume }.allSatisfy { $0.buyer != "priv" })
    }
}
