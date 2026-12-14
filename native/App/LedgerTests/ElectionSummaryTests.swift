import XCTest
import GameCore
import Simulation
import Countries
@testable import Ledger

@MainActor
final class ElectionSummaryTests: XCTestCase {
    private func fixture(status: String, winner: String?) -> String {
        let win: String = winner.map { "\"\($0)\"" } ?? "null"
        return """
        {"country":"GB","election":{"id":"e1","office":"president","status":"\(status)","nominateUntil":"2026-01-01T00:00:00Z","votingUntil":"2026-02-01T00:00:00Z","winnerID":\(win),"winnerName":null,"turnout":null,"iVoted":false,"canVote":true,"canStand":true,"candidates":[]},"president":null}
        """
    }

    private func decode(_ json: String) throws -> ServerElection {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(ServerElection.self, from: Data(json.utf8))
    }

    private func summary(_ s: ServerElection) throws -> ElectionSummary {
        let e = try GameEngine.showcase(wealthy: false)
        return ElectionSummary.server(s, country: nil, isMe: { (_: String) -> Bool in false }, cash: 0, currency: e.homeCurrency, saveID: "test")
    }

    func testServerPhases() throws {
        XCTAssertEqual(try summary(try decode(fixture(status: "voting", winner: nil))).phase, .voting)
        XCTAssertEqual(try summary(try decode(fixture(status: "closed", winner: "p1"))).phase, .decided)
        XCTAssertEqual(try summary(try decode(fixture(status: "closed", winner: nil))).phase, .none)
    }

    func testDecidedChecksAllSteps() {
        for i in 0..<4 { XCTAssertTrue(ElectionPhase.decided.checked(i)) }
        XCTAssertTrue(ElectionPhase.voting.checked(0))
        XCTAssertFalse(ElectionPhase.voting.checked(1))
        XCTAssertTrue(ElectionPhase.voting.current(1))
    }

    func testMaxPromises() throws {
        XCTAssertEqual(try summary(try decode(fixture(status: "voting", winner: nil))).maxPromises, 2)
        var e = try GameEngine.showcase(wealthy: false)
        e.update { s, _, ctx in GovernmentBridge.ensureHome(&s, admins: [], context: ctx) }
        let r = try XCTUnwrap(e.worldRead())
        XCTAssertEqual(ElectionSummary.local(e, r).maxPromises, 3)
    }
}
