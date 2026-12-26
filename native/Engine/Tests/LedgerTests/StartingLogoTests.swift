import XCTest
import GameCore
import Businesses
@testable import Simulation

final class StartingLogoTests: XCTestCase {
    private func threeCafes() throws -> (GameEngine, [Int]) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let ids = [ScenarioTests.start(&e, "cafe"), ScenarioTests.start(&e, "cafe"), ScenarioTests.start(&e, "cafe")]
        return (e, ids)
    }

    func testCompaniesWithoutAChosenLogoNeverShareOne() throws {
        let (e, ids) = try threeCafes()
        let logos = ids.map { e.companyLogoID(companyID: $0) }
        XCTAssertEqual(Set(logos).count, 3, "\(logos)")
        XCTAssertTrue(logos.allSatisfy { LogoCatalogue.logo($0)?.source == .free })
    }

    func testTheGivenLogoIsSavedOnceAndAChosenOneNeverChanges() throws {
        var (e, ids) = try threeCafes()
        _ = e.setCompanyLogo(companyID: ids[1], logoID: "anchor")
        let before = ids.map { e.companyLogoID(companyID: $0) }
        e.update { s, _, _ in s.giveStartingLogos() }
        XCTAssertEqual(ids.map { e.state.company($0)!.value("logo").string }, before)
        XCTAssertEqual(before[1], "anchor")
        XCTAssertEqual(Set(before).count, 3, "\(before)")
        _ = e.nextDay()
        XCTAssertEqual(ids.map { e.companyLogoID(companyID: $0) }, before)
    }
}
