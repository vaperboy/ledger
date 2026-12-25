import XCTest
import GameCore
@testable import Ledger

@MainActor
final class IdentityTests: XCTestCase {
    func testProfitableBusinessKeepsEngineReading() {
        let standing = CompanyStanding(health: .thriving)
        XCTAssertEqual(standing.word, BusinessHealth.thriving.title)
        XCTAssertEqual(standing.tone, .good)
    }

    func testStrugglingStaysStruggling() {
        let standing = CompanyStanding(health: .struggling)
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

    func testProfileIdentityLine() {
        XCTAssertEqual(ProfileWords.line(level: 4, title: "Shopkeeper", country: "Norway"), "Level 4, Shopkeeper, Norway")
        XCTAssertEqual(ProfileWords.line(level: nil, title: "", country: "Norway"), "Norway")
    }

    func testCompanyBannerLine() {
        let identity = CompanyIdentity.listed(id: "a", name: "Albion", crest: nil, tradeID: "cafe", trade: "Cafe", city: "Leeds", ownerName: "Alex")
        XCTAssertEqual(identity.bannerLine, "Cafe \u{00B7} Leeds \u{00B7} owner Alex")
    }

    func testEveryOutfitHasACollarBehindTheNeck() {
        XCTAssertFalse(AvatarParts.outfits.isEmpty)
        for outfit in AvatarParts.outfits {
            XCTAssertNotNil(ArtIndex.url("avatar.body.\(outfit.id)"), outfit.id)
            XCTAssertNotNil(ArtIndex.url("avatar.body.\(outfit.id).back"), outfit.id)
        }
    }
}
