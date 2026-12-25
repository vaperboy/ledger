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

    func testLoadingTipsNameTheLevelsTheTableHas() {
        for tip in LoadingTips.all where tip.contains("at level") {
            let named: Bool = FeatureUnlocks.table.contains { tip.contains("at level \($0.level)") }
            XCTAssertTrue(named, tip)
        }
        XCTAssertFalse(LoadingTips.all.contains { $0.hasPrefix("Marketing opens") || $0.hasPrefix("Insurance opens") || $0.hasPrefix("The Marketplace opens") })
        XCTAssertTrue(LoadingTips.all.contains { $0.hasPrefix("The Store opens at level \(FeatureUnlocks.unlockLevel(.store))") })
    }

    func testTheBuildTabIsCalledMap() {
        XCTAssertEqual(AppTab.build.title, "Map")
        XCTAssertEqual(AppTab.build.rawValue, "build")
        XCTAssertEqual(AppTab.build.mbIcon, .worldMap)
        XCTAssertEqual(MBArea.build.title, "Map")
    }
}
