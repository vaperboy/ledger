import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class ManagerAskNextTimeTests: XCTestCase {
    private func company() throws -> (GameEngine, Int) {
        var e: GameEngine = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 11)
        let id: Int = ScenarioTests.start(&e, "cafe")
        e.update { s, data, _ in
            guard let ci = s.companyIndex(id) else { return }
            ManagerModel.setAuthority(&s, companyID: id, authority: .fullTrust)
            ManagerModel.recordAction(&s, companyIndex: ci, kind: "price", title: "Raised a price", reason: "one step")
            ManagerModel.recordAction(&s, companyIndex: ci, kind: "letgo", title: "Let someone go", reason: "low load")
        }
        return (e, id)
    }

    func testAskNextTimeMakesTheManagerAskInsteadOfActing() throws {
        var (e, id) = try company()
        XCTAssertEqual(ManagerModel.gate(e.state, try XCTUnwrap(e.state.company(id)), power: .prices, data: e.data), .go)
        XCTAssertTrue(e.judgeManagerAction(companyID: id, actionID: 0, verdict: .askNextTime))
        let after: Company = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(ManagerModel.gate(e.state, after, power: .prices, data: e.data), .ask)
        XCTAssertEqual(ManagerModel.actions(after).first?.verdict, .askNextTime)
        XCTAssertTrue(e.judgeManagerAction(companyID: id, actionID: 0, verdict: .goodCall))
        XCTAssertEqual(ManagerModel.gate(e.state, try XCTUnwrap(e.state.company(id)), power: .prices, data: e.data), .go)
    }

    func testLettingGoAlreadyAsksSoItCannotBeTaught() throws {
        var (e, id) = try company()
        XCTAssertFalse(e.judgeManagerAction(companyID: id, actionID: 1, verdict: .askNextTime))
        XCTAssertFalse(e.judgeManagerAction(companyID: id, actionID: 9, verdict: .goodCall))
    }
}
