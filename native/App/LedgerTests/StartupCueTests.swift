import XCTest
import Simulation
@testable import Ledger

@MainActor
final class StartupCueTests: XCTestCase {
    private func makeStore() async -> GameStore {
        let s = GameStore()
        _ = await s.newGame(name: "Cue", countryCode: "UK")
        return s
    }

    private func postedCount(_ store: GameStore) -> Int {
        store.events.toasts.count + store.events.heldToasts.count
    }

    func testServerAnswerPendingActionPostsNothingOnConfirm() async {
        let store = await makeStore()
        let before: Int = postedCount(store)
        let action = PendingAction(title: "Open?", message: "", button: "Open", waitsForAnswer: true) {
            store.show("Server said yes")
        }
        store.runConfirmed(action)
        XCTAssertEqual(postedCount(store), before)
    }

    func testLocalPendingActionPostsOutcome() async {
        let store = await makeStore()
        let before: Int = postedCount(store)
        let action = PendingAction(title: "Sell?", message: "", button: "Sell") {
            store.show("Sold")
        }
        store.runConfirmed(action)
        XCTAssertEqual(postedCount(store), before + 1)
    }
}
