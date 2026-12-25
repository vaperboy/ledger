import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class ManagerSetupHiringTests: XCTestCase {
    private func managedSetupCafe(_ authority: Authority) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 90_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        let cands = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.2), .ok)
        e.setManagerAuthority(companyID: id, authority: authority)
        XCTAssertEqual(e.state.company(id)?.status, .setup)
        XCTAssertEqual(teamStep(e, id)?.isDone, false)
        return (e, id)
    }

    private func teamStep(_ e: GameEngine, _ id: Int) -> OpeningChecklist.Item? { e.openingChecklist(companyID: id).first { $0.id == "team" } }

    private func staff(_ e: GameEngine, _ id: Int) -> [StaffMember] { e.state.company(id).map { e.state.staff(of: $0) } ?? [] }

    private func runUntilOpen(_ e: inout GameEngine, _ id: Int) {
        var days = 0
        while e.state.company(id)?.status != .open, days < 300 { _ = e.nextDay(); days += 1 }
    }

    func testAManagerWithAuthorityHiresTheMissingPersonAndTheCompanyOpens() throws {
        var (e, id) = try managedSetupCafe(.fullTrust)
        _ = e.nextDay()
        XCTAssertEqual(teamStep(e, id)?.isDone, true)
        XCTAssertEqual(staff(e, id).map(\.role), ["barista"])
        runUntilOpen(&e, id)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAManagerWithoutAuthorityLeavesTheStepNamingWhoIsMissing() throws {
        var (e, id) = try managedSetupCafe(.asksFirst)
        for _ in 0..<60 { _ = e.nextDay() }
        XCTAssertTrue(staff(e, id).isEmpty)
        XCTAssertEqual(e.state.company(id)?.status, .setup)
        XCTAssertEqual(teamStep(e, id)?.isDone, false)
        XCTAssertEqual(teamStep(e, id)?.detail, "1 more as barista")
        e.hireOpeningTeam(companyID: id)
        runUntilOpen(&e, id)
        XCTAssertEqual(e.state.company(id)?.status, .open)
    }
}
