import XCTest
import GameCore
@testable import Ledger

@MainActor
final class IdentityTests: XCTestCase {
    func testLossMakingBusinessIsNeverGood() {
        for health in BusinessHealth.allCases {
            let standing = CompanyStanding(health: health, weekProfit: -1)
            XCTAssertNotEqual(standing.tone, .good, health.title)
        }
    }

    func testProfitableBusinessKeepsEngineReading() {
        let standing = CompanyStanding(health: .thriving, weekProfit: 10)
        XCTAssertEqual(standing.word, BusinessHealth.thriving.title)
        XCTAssertEqual(standing.tone, .good)
    }

    func testStrugglingStaysStruggling() {
        let standing = CompanyStanding(health: .struggling, weekProfit: -5)
        XCTAssertEqual(standing.word, BusinessHealth.struggling.title)
        XCTAssertEqual(standing.tone, .bad)
    }

    func testUnknownStandingHasNoWord() {
        XCTAssertFalse(CompanyStanding.unknown.isKnown)
        XCTAssertEqual(CompanyStanding.unknown.word, "")
    }

    func testPlayerIsShownAsYou() {
        let me = PlayerIdentity(id: "1", name: "Alex", isYou: true)
        let other = PlayerIdentity(id: "2", name: "Sam", isYou: false)
        XCTAssertEqual(me.shownName, "You")
        XCTAssertEqual(other.shownName, "Sam")
    }

    func testComputerAndRealPlayersShareTheRow() {
        let computer = PlayerIdentity(id: "bot-1", name: "Rival Ltd", isYou: false, worthText: "10k", rank: 3)
        XCTAssertEqual(computer.rank, 3)
        XCTAssertEqual(computer.worthText, "10k")
    }

    func testBannerIdentityLine() {
        XCTAssertEqual(PlayerBanner.identityLine(level: 4, country: "Norway"), "Lv 4 \u{00B7} Shopkeeper \u{00B7} Norway")
        XCTAssertEqual(PlayerBanner.identityLine(level: nil, country: "Norway"), "Norway")
    }

    func testCompanyBannerLine() {
        let identity = CompanyIdentity.listed(id: "a", name: "Albion", crest: nil, tradeID: "cafe", trade: "Cafe", city: "Leeds", ownerName: "Alex")
        XCTAssertEqual(identity.bannerLine, "Cafe \u{00B7} Leeds \u{00B7} owner Alex")
    }
}
