import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class FriendsFaultTests: XCTestCase {
    func testAnOldListDoesNotSayItCouldNotLoad() {
        let failure = "Could not load friends. Check your connection and try again."
        let old = OnlineScreenBody<Int, EmptyView>.failureWords(failure, hasStale: true)
        XCTAssertFalse(old.contains("Could not load"))
        XCTAssertEqual(OnlineScreenBody<Int, EmptyView>.failureWords(failure, hasStale: false), failure)
    }

    func testTheRaceWordsArePlain() {
        for words in [FriendPlayWords.race, FriendPlayWords.raceRules] {
            XCTAssertFalse(words.contains("per game week"), words)
            XCTAssertFalse(words.contains("net worth"), words)
        }
    }

    func testTheSharedGoalPrizeHasAPicture() throws {
        let prize = try XCTUnwrap(GoldCosmetics.everything.first)
        XCTAssertNotNil(FriendPlayWords.prizePicture(prize.item.id))
        XCTAssertNil(FriendPlayWords.prizePicture(""))
    }
}
