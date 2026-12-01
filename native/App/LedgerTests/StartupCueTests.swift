import XCTest
import GameCore
import Events
import Simulation
@testable import Ledger

@MainActor
final class StartupCueTests: XCTestCase {
    private func makeStore() -> GameStore {
        let s = GameStore()
        s.newGame(name: "Cue", countryCode: "UK")
        return s
    }

    func testServerAnswerPendingActionAddsNoOutcomeOnConfirm() {
        let store = makeStore()
        let action = PendingAction(title: "Open?", message: "", button: "Open", waitsForAnswer: true) {
            store.show("Server said yes")
        }
        store.runConfirmed(action)
        XCTAssertTrue(store.outcomes.isEmpty)
    }

    func testLocalPendingActionAddsOutcome() {
        let store = makeStore()
        let action = PendingAction(title: "Sell?", message: "", button: "Sell") {
            store.show("Sold")
        }
        store.runConfirmed(action)
        XCTAssertEqual(store.outcomes.count, 1)
    }
}
