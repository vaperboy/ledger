import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class ManagerLetDecideTests: XCTestCase {
    private func ask(_ e: inout GameEngine, _ id: Int, kind: String, cost: Double) throws -> Int {
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            ManagerModel.askOwner(&s, companyIndex: i, kind: kind, id: "test", cost: cost, title: "Buy something", reason: "we need it", data: d)
        }
        return try XCTUnwrap(ManagerModel.pendingAsks(e.state, companyID: id).first { $0.title == "Buy something" }).id
    }

    func testSayingDecideItYourselfRaisesAuthorityAndBudgetEnoughForTheQuestion() throws {
        var (e, id) = try ManagerOpeningTests.openedWithManager("gym", authority: .asksFirst)
        e.setWeeklyBudget(companyID: id, amount: 100)
        let message = try ask(&e, id, kind: "eq", cost: 5000)
        let limit = try XCTUnwrap(e.managerWeeklyLimit(toAllow: message, companyID: id))
        XCTAssertGreaterThanOrEqual(limit, 5000)
        XCTAssertTrue(e.letManagerDecide(companyID: id, messageID: message))
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(ManagerModel.authority(of: co), .withinBudget)
        XCTAssertEqual(e.managerDesk(companyID: id)?.weeklyBudget, limit)
        XCTAssertFalse(ManagerModel.pendingAsks(e.state, companyID: id).contains { $0.id == message })
    }

    func testThereIsNoLimitToOfferForAQuestionThatSpendsNothingOrAfterFullTrust() throws {
        var (e, id) = try ManagerOpeningTests.openedWithManager("gym", authority: .asksFirst)
        let free = try ask(&e, id, kind: "price", cost: 0)
        XCTAssertNil(e.managerWeeklyLimit(toAllow: free, companyID: id))
        XCTAssertFalse(e.letManagerDecide(companyID: id, messageID: free))
        e.setManagerAuthority(companyID: id, authority: .fullTrust)
        let spend = try ask(&e, id, kind: "veh", cost: 5000)
        XCTAssertNil(e.managerWeeklyLimit(toAllow: spend, companyID: id))
    }
}
