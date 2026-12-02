import XCTest
import GameCore
import Finance
@testable import Simulation
@testable import Businesses

final class RenameHoldTests: XCTestCase {
    private func game() throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, .me, 900_000_000, why: "Test funds") }
        return e
    }

    func testRenameMovesTheHold() throws {
        var e = try game()
        XCTAssertEqual(e.holdForDeal(dealID: "r-1", amount: 100, label: "Hold"), .applied)
        XCTAssertTrue(e.renameDealHold(from: "r-1", to: "deal-9"))
        XCTAssertEqual(e.inventoryHeld(dealID: "r-1"), 0)
        XCTAssertEqual(e.inventoryHeld(dealID: "deal-9"), 100)
        XCTAssertEqual(e.releaseDealHold(dealID: "deal-9"), 100)
    }

    func testMissingSourceReturnsFalse() throws {
        var e = try game()
        XCTAssertFalse(e.renameDealHold(from: "none", to: "deal-9"))
    }

    func testExistingTargetReturnsFalse() throws {
        var e = try game()
        _ = e.holdForDeal(dealID: "a", amount: 10, label: "Hold")
        _ = e.holdForDeal(dealID: "b", amount: 20, label: "Hold")
        XCTAssertFalse(e.renameDealHold(from: "a", to: "b"))
    }
}
