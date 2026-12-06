import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class ManagerSeasonalTests: XCTestCase {
    func testSeasonalCrewIsHiredPartTimeForTheSeasonAndTheBooksBalance() throws {
        var e = try ChainsTests.engine()
        let id = ChainsTests.start(&e, "cafe")
        ChainsTests.hire(&e, id, role: "barista")
        ChainsTests.play(&e, days: 14)
        let co0 = try XCTUnwrap(e.state.company(id))
        let role = try XCTUnwrap(co0.staff.first?.role, "the cafe has the barista it hired")
        let before = co0.staff.count
        var got = 0
        e.update { s, d, _ in got = ManagerModel.hireSeasonalCrew(&s, companyID: id, role: role, months: [6, 7, 8], count: 2, data: d) }
        XCTAssertGreaterThan(got, 0)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.staff.count, before + got)
        let crew = co.staff.filter { !$0.value("seas").isNull }
        XCTAssertEqual(crew.count, got)
        XCTAssertTrue(crew.allSatisfy { ($0.weeklyHours ?? 0) > 0 && $0.value("seas").array.map { $0.int } == [6, 7, 8] })
        ChainsTests.play(&e, days: 8 * 7)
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
