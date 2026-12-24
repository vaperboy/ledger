import XCTest
import Businesses
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class NextDayHoldTests: XCTestCase {
    func testAnOpenEventInTheInboxNeverHoldsNextDay() throws {
        var e: GameEngine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 5, story: .fresh, tradeID: "cafe")
        e.update { s, _, _ in
            for ev in ["g_it", "e_spill"] {
                let id: Int = s.addMessage(kind: "decision", from: "Test", title: ev, body: "", status: "open",
                                           options: [JSONValue.option("Take the hit", "", effects: [:]), JSONValue.option("Pay", "", effects: [:])])
                if let k = s.messages.firstIndex(where: { $0.id == id }) { s.messages[k].set("ev", ev) }
            }
        }
        let store = GameStore()
        store.engine = e
        XCTAssertNil(store.dayHold)
    }

    func testTheTabLabelFitsUnderTheButton() {
        for hold in [DayHold.alarm(title: "x"), .moment(title: "x"), .report] {
            XCTAssertLessThanOrEqual(hold.tabTitle.count, 11, hold.tabTitle)
        }
    }

    func testLoadingTipsGiveNoLevelToWhatIsOpenFromTheStart() {
        XCTAssertTrue(FeatureUnlocks.opensAtStart(.suppliers))
        XCTAssertFalse(LoadingTips.all.contains { $0.localizedCaseInsensitiveContains("supplier") && $0.contains("level") })
    }
}
