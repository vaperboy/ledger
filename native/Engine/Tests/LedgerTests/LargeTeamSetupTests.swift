import XCTest
import GameCore
import Businesses
@testable import Simulation

final class LargeTeamSetupTests: XCTestCase {
    private func opened(_ tradeID: String) throws -> (GameEngine, Company) {
        var e = try BuildTestSupport.engine()
        guard case .success(let id) = e.startCompany(tradeID: tradeID, cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("no \(tradeID)") }
        _ = e.quickSetup(companyID: id)
        return (e, try XCTUnwrap(e.state.company(id)))
    }

    private func assertOpensWithItsWholeFirstPost(_ tradeID: String, team: Int) throws {
        var (e, company) = try opened(tradeID)
        let first = try XCTUnwrap(CompanySetup.standardStaff(try XCTUnwrap(e.data.catalog[tradeID]), size: company.size).first)
        XCTAssertGreaterThanOrEqual(first.count, team, tradeID)
        XCTAssertGreaterThanOrEqual(e.state.staff(of: company).filter { $0.role == first.role }.count, first.count, "\(tradeID) left posts of its first role empty")
        XCTAssertEqual(e.openCompany(companyID: company.id), .ok, tradeID)
        XCTAssertEqual(e.state.company(company.id)?.status, .open, tradeID)
    }

    func testOilAndGasFinishesQuickSetupAndOpensWithItsTeam() throws {
        try assertOpensWithItsWholeFirstPost("oilgas", team: 10)
    }

    func testTheSkiResortFinishesQuickSetupAndOpensWithItsTeam() throws {
        try assertOpensWithItsWholeFirstPost("skires", team: 8)
    }
}
